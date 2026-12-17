-- Çalışma alanındaki tüm repolar için git: repo listesi, birleşik değişiklik
-- listesi ve sekme 1'deki lazygit'in reposunu değiştirme.
--
-- lazygit tek bir repoda çalışır; root klasör repo olmadığı için burada
-- repoları ve tüm repolardaki değişiklikleri tek yerde gösterip lazygit'i ilgili
-- repoya geçiriyoruz. lazygit içinde <C-r> çalışma alanındaki repoları listeler
-- (lazygit'in "son repolar" listesinin yerine; bkz. workspace/layout.lua).
local repos = require("workspace.repos")

local M = {}

local function git(dir, args)
  local res = vim.system(vim.list_extend({ "git", "-C", dir }, args), { text = true }):wait()
  return res.code == 0 and res.stdout or nil, res.stderr
end

local state_file = vim.fn.stdpath("state") .. "/workspace.json"

local function read_state()
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(state_file), "\n"))
  end)
  return ok and type(data) == "table" and data or {}
end

--- Bu çalışma alanında lazygit ile en son açılan repoyu kaydet.
local function remember(dir)
  local data = read_state()
  data[repos.root()] = dir
  pcall(vim.fn.writefile, { vim.json.encode(data) }, state_file)
end

--- lazygit sekme 1'de kalıcı olarak çalışır (bkz. workspace/layout.lua).
--- Verilen repoya geçir (farklıysa yeniden başlat) ve ona odaklan.
--- lazygit'ten terminale: <C-l>; terminalden lazygit'e: <C-h>.
---@param dir string
function M.lazygit(dir)
  remember(dir)
  local layout = require("workspace.layout")
  local lg = layout.lg
  if lg.dir ~= dir or not (lg.buf and vim.api.nvim_buf_is_valid(lg.buf)) then
    layout.lazygit(dir)
  end
  layout.focus_lazygit()
end

--- Açılışta lazygit'in açılacağı repo: bu çalışma alanında en son açılan;
--- yoksa değişikliği olan ilk repo; o da yoksa ilk repo.
---@return string?
function M.startup_repo()
  local list = repos.list()
  local last = read_state()[repos.root()]
  for _, repo in ipairs(list) do
    if repo.dir == last then
      return repo.dir
    end
  end
  for _, repo in ipairs(list) do
    local out = git(repo.dir, { "status", "--porcelain" })
    if out and out ~= "" then
      return repo.dir
    end
  end
  return list[1] and list[1].dir
end

--- Aktif dosyanın reposunda lazygit; dosya bir repoda değilse repo seçici.
function M.lazygit_current()
  local repo = repos.find()
  if repo then
    return M.lazygit(repo.dir)
  end
  local list = repos.list()
  if #list == 1 then
    return M.lazygit(list[1].dir)
  end
  M.repos()
end

---@param repo workspace.Repo
local function repo_item(repo)
  local out = git(repo.dir, { "status", "--porcelain=v1", "--branch" }) or ""
  local lines = vim.split(out, "\n", { trimempty = true })
  local head = table.remove(lines, 1) or ""
  local branch = head:match("^## ([^%.%s]+)") or head:gsub("^## ", "")
  local ahead = head:match("ahead (%d+)")
  local behind = head:match("behind (%d+)")
  local staged, unstaged, untracked = 0, 0, 0
  for _, l in ipairs(lines) do
    local x, y = l:sub(1, 1), l:sub(2, 2)
    if x == "?" then
      untracked = untracked + 1
    else
      staged = staged + (x ~= " " and 1 or 0)
      unstaged = unstaged + (y ~= " " and 1 or 0)
    end
  end
  local log = git(repo.dir, { "log", "--oneline", "--decorate", "-15" }) or ""
  return {
    text = repo.name .. " " .. branch,
    repo = repo,
    dir = repo.dir,
    file = repo.dir,
    branch = branch,
    ahead = tonumber(ahead),
    behind = tonumber(behind),
    staged = staged,
    unstaged = unstaged,
    untracked = untracked,
    preview = {
      text = (#lines > 0 and table.concat(lines, "\n") or "clean") .. "\n\n" .. log,
      ft = "git",
    },
  }
end

--- Seçili (yoksa imleçteki) repolarda git komutu çalıştırır, sonra listeyi yeniler.
local function run_on_selected(picker, args, label)
  local items = picker:selected({ fallback = true })
  local pending = #items
  for _, item in ipairs(items) do
    vim.system(vim.list_extend({ "git", "-C", item.dir }, args), { text = true }, function(res)
      vim.schedule(function()
        local level = res.code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
        local msg = vim.trim((res.stdout or "") .. "\n" .. (res.stderr or ""))
        vim.notify(item.repo.name .. ": " .. label .. (msg ~= "" and ("\n" .. msg) or ""), level, { title = "git" })
        pending = pending - 1
        if pending == 0 and not picker.closed then
          picker:find()
        end
      end)
    end)
  end
end

--- Çalışma alanındaki repolar: dal, ileri/geri, değişiklik sayısı.
---   <CR>    lazygit'i bu repoya geçir (sekme 1)
---   <a-f>   git fetch (seçililer, <Tab> ile çoklu seçim)
---   <a-p>   git pull --ff-only
---   <a-c>   o repodaki değişiklikler
function M.repos()
  Snacks.picker({
    title = "Repos",
    finder = function()
      return vim.tbl_map(repo_item, repos.list())
    end,
    format = function(item)
      local ret = {}
      ret[#ret + 1] = { string.format("%-24s", item.repo.name), "SnacksPickerDirectory" }
      ret[#ret + 1] = { " " .. item.branch, "SnacksPickerGitBranch" }
      if item.ahead then
        ret[#ret + 1] = { " ↑" .. item.ahead, "DiagnosticInfo" }
      end
      if item.behind then
        ret[#ret + 1] = { " ↓" .. item.behind, "DiagnosticWarn" }
      end
      if item.staged > 0 then
        ret[#ret + 1] = { "  +" .. item.staged, "Added" }
      end
      if item.unstaged > 0 then
        ret[#ret + 1] = { "  ~" .. item.unstaged, "Changed" }
      end
      if item.untracked > 0 then
        ret[#ret + 1] = { "  ?" .. item.untracked, "Comment" }
      end
      if item.staged + item.unstaged + item.untracked == 0 then
        ret[#ret + 1] = { "  clean", "Comment" }
      end
      return ret
    end,
    preview = "preview",
    confirm = function(picker, item)
      picker:close()
      if item then
        M.lazygit(item.dir)
      end
    end,
    actions = {
      repo_fetch = function(picker)
        run_on_selected(picker, { "fetch", "--all", "--prune" }, "fetch")
      end,
      repo_pull = function(picker)
        run_on_selected(picker, { "pull", "--ff-only" }, "pull")
      end,
      repo_changes = function(picker, item)
        picker:close()
        if item then
          M.changes({ only = item.repo })
        end
      end,
    },
    win = {
      input = {
        keys = {
          ["<a-f>"] = { "repo_fetch", mode = { "n", "i" }, desc = "git fetch" },
          ["<a-p>"] = { "repo_pull", mode = { "n", "i" }, desc = "git pull --ff-only" },
          ["<a-c>"] = { "repo_changes", mode = { "n", "i" }, desc = "Changes" },
        },
      },
    },
  })
end

--- Tüm repolardaki değişiklikler tek listede (diff önizlemesiyle).
---   <CR>    dosyayı aç (sekme 2)
---   <Tab>   stage / unstage
---   <c-r>   değişikliği geri al (git restore)
---   <a-g>   o dosyanın reposunda lazygit
---@param opts? {only?: workspace.Repo}
function M.changes(opts)
  opts = opts or {}
  local root = repos.root()
  Snacks.picker({
    title = opts.only and ("Changes: " .. opts.only.name) or "Changes (all repos)",
    cwd = root,
    finder = function()
      local items = {}
      for _, repo in ipairs(opts.only and { opts.only } or repos.list()) do
        local out = git(repo.dir, { "--no-pager", "status", "-uall", "--porcelain=v1", "-z" }) or ""
        local parts = vim.split(out, "\0", { trimempty = true })
        local i = 1
        while i <= #parts do
          local status, file = parts[i]:match("^(..) (.+)$")
          if status then
            local item = { text = repo.name .. "/" .. file, cwd = repo.dir, file = file, status = status, repo = repo }
            if status:find("R") then
              item.rename = parts[i + 1] -- -z: yeniden adlandırmada eski ad sonraki parçada
              i = i + 1
            end
            items[#items + 1] = item
          end
          i = i + 1
        end
      end
      return items
    end,
    format = "git_status", -- yol root'a göre gösterilir: <repo>/<dosya>
    preview = "git_status",
    -- Dosyalar her zaman kod sekmesinde (sekme 2) açılır.
    confirm = function(picker, item)
      picker:close()
      if item then
        require("workspace.layout").open_file(item.cwd .. "/" .. item.file)
      end
    end,
    actions = {
      repo_lazygit = function(picker, item)
        picker:close()
        if item then
          M.lazygit(item.cwd)
        end
      end,
    },
    win = {
      input = {
        keys = {
          ["<Tab>"] = { "git_stage", mode = { "n", "i" } },
          ["<c-r>"] = { "git_restore", mode = { "n", "i" }, nowait = true },
          ["<a-g>"] = { "repo_lazygit", mode = { "n", "i" }, desc = "lazygit" },
        },
      },
    },
  })
end

return M
