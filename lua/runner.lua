-- Çoklu proje çalıştırıcı.
--
-- nvim hangi klasörde açıldıysa (cwd) onu ve bir alt seviyedeki klasörleri
-- proje olarak tarar (Makefile, go.mod veya pubspec.yaml olan her klasör).
-- Her projenin görevleri bir picker'da listelenir; seçilen görev o projenin
-- klasöründe, alt panelde bir terminalde çalışır.
--
--   Makefile       -> her hedef (`make run`, `make dev`, `make test`, ...)
--   pubspec.yaml   -> flutter run (config/*.json ile --dart-define-from-file), test, analyze
--   go.mod         -> Makefile yoksa: go run ./cmd/<x>, go test ./...
local M = {}

local MARKERS = { "Makefile", "go.mod", "pubspec.yaml" }

---@class runner.Task
---@field project string proje klasör adı
---@field dir string mutlak yol
---@field name string görünen ad
---@field cmd string kabukta çalışacak komut
---@field desc? string

---@type runner.Task?
M.last = nil

local function exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

local function is_project(dir)
  for _, m in ipairs(MARKERS) do
    if exists(dir .. "/" .. m) then
      return true
    end
  end
  return false
end

--- cwd ve doğrudan alt klasörleri içindeki projeler.
---@return string[]
function M.projects()
  local cwd = vim.uv.cwd()
  local dirs = {}
  if is_project(cwd) then
    table.insert(dirs, cwd)
  end
  for name, type in vim.fs.dir(cwd) do
    if type == "directory" and not name:match("^%.") then
      local dir = cwd .. "/" .. name
      if is_project(dir) then
        table.insert(dirs, dir)
      end
    end
  end
  table.sort(dirs)
  return dirs
end

---@return {name:string, desc?:string}[]
local function make_targets(dir)
  local targets, seen = {}, {}
  for line in io.lines(dir .. "/Makefile") do
    local name, rest = line:match("^([%w_%-][%w_%.%-/]*)%s*:(.*)$")
    -- `X := y` / `X ::= y` değişken atamaları hedef değildir.
    if name and not rest:match("^=") and not rest:match("^:=") and not seen[name] then
      seen[name] = true
      table.insert(targets, { name = name, desc = rest:match("##%s*(.-)%s*$") })
    end
  end
  return targets
end

---@return runner.Task[]
local function project_tasks(dir)
  local project = vim.fn.fnamemodify(dir, ":t")
  local tasks = {}
  local function add(name, cmd, desc)
    table.insert(tasks, { project = project, dir = dir, name = name, cmd = cmd, desc = desc })
  end

  if exists(dir .. "/pubspec.yaml") then
    local configs = vim.fn.globpath(dir, "config/*.json", false, true)
    for _, file in ipairs(configs) do
      local env = vim.fn.fnamemodify(file, ":t:r")
      add("flutter run (" .. env .. ")", "flutter run --dart-define-from-file=config/" .. env .. ".json")
    end
    add("flutter run (localhost)", "flutter run --dart-define=API_BASE_URL=http://localhost:8080", "iOS simulator / macOS")
    add("flutter run (android emulator)", "flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080")
    add("flutter test", "flutter test")
    add("flutter analyze", "flutter analyze")
    add("flutter pub get", "flutter pub get")
  end

  if exists(dir .. "/Makefile") then
    local ok, targets = pcall(make_targets, dir)
    for _, t in ipairs(ok and targets or {}) do
      add("make " .. t.name, "make " .. t.name, t.desc)
    end
  elseif exists(dir .. "/go.mod") then
    for name, type in vim.fs.dir(dir .. "/cmd") do
      if type == "directory" then
        add("go run ./cmd/" .. name, "go run ./cmd/" .. name)
      end
    end
    add("go test ./...", "go test ./...")
  end

  return tasks
end

--- Aktif buffer'ın ait olduğu proje (cwd'nin alt klasörlerinden biri).
local function current_project(dirs)
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" then
    return nil
  end
  local best
  for _, dir in ipairs(dirs) do
    if vim.startswith(file, dir .. "/") and (not best or #dir > #best) then
      best = dir
    end
  end
  return best
end

local function term_opts(task)
  return {
    cwd = task.dir,
    count = 1, -- terminal kimliği v:count'a bağlı olmasın
    interactive = false,
    start_insert = true, -- flutter run'da r/R/q tuşları doğrudan çalışsın
    auto_insert = false,
    auto_close = false, -- süreç bitince çıktı ekranda kalsın (make test vb.)
    -- Kod penceresinin altında (relative = "win"): tam genişlikte açılıp sağdaki
    -- claude terminalinin boyutunu değiştirmesin.
    win = { position = "bottom", relative = "win", height = 0.35, title = task.project .. ": " .. task.name },
  }
end

--- Görevi çalıştırır. Aynı görevin terminali açıksa önce kapatır (yeniden başlatır).
---@param task runner.Task
--- Çalışma alanı açıksa görevler kod sekmesinde (sekme 2), kod penceresinin
--- altında çalışır.
local function goto_code_window()
  local ok, layout = pcall(require, "workspace.layout")
  if ok and layout.code_tab and vim.api.nvim_tabpage_is_valid(layout.code_tab) then
    layout.goto_code()
    vim.api.nvim_set_current_win(layout.code_window())
  end
end

function M.run(task)
  goto_code_window()
  M.last = task
  local opts = term_opts(task)
  local existing = Snacks.terminal.get(task.cmd, vim.tbl_extend("force", opts, { create = false }))
  if existing and existing:buf_valid() then
    local job = vim.b[existing.buf].terminal_job_id
    if job then
      vim.fn.jobstop(job)
    end
    vim.api.nvim_buf_delete(existing.buf, { force = true })
  end
  Snacks.terminal.get(task.cmd, opts)
end

function M.rerun()
  if not M.last then
    return vim.notify("No task has been run yet", vim.log.levels.WARN)
  end
  M.run(M.last)
end

--- Son görevin terminalini gizler/gösterir (süreci durdurmaz).
function M.toggle()
  if not M.last then
    return vim.notify("No task has been run yet", vim.log.levels.WARN)
  end
  goto_code_window()
  Snacks.terminal.toggle(M.last.cmd, term_opts(M.last))
end

---@param opts? {only_current?: boolean}
function M.pick(opts)
  opts = opts or {}
  local dirs = M.projects()
  if #dirs == 0 then
    return vim.notify("No projects found under cwd: " .. vim.uv.cwd(), vim.log.levels.WARN)
  end
  local current = current_project(dirs)
  if opts.only_current and current then
    dirs = { current }
  elseif current then
    -- Aktif buffer'ın projesi listede en üstte.
    table.sort(dirs, function(a, b)
      if (a == current) ~= (b == current) then
        return a == current
      end
      return a < b
    end)
  end

  local items = {}
  for _, dir in ipairs(dirs) do
    vim.list_extend(items, project_tasks(dir))
  end

  local width = 0
  for _, t in ipairs(items) do
    width = math.max(width, #t.project)
  end

  vim.ui.select(items, {
    prompt = "Run task",
    format_item = function(t)
      local s = string.format("%-" .. width .. "s  %s", t.project, t.name)
      return t.desc and (s .. "  — " .. t.desc) or s
    end,
  }, function(task)
    if task then
      M.run(task)
    end
  end)
end

return M
