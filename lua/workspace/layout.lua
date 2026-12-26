-- Çalışma alanı düzeni: dört ekran (sekme), ortak bir claude terminali.
--
--   1 Git                          2 Code
--   ┌──────────────┬───────────┐   ┌────────┬──────────┬───────────┐
--   │ lazygit      │ terminal  │   │ gezgin │ kod      │ terminal  │
--   │ (kalıcı; q   │ (claude)  │   │        │          │ (aynı     │
--   │  ile çıkılır-│  ekranın  │   │        │          │  claude)  │
--   │  sa yeniden  │   %40'ı   │   │        │          │           │
--   │  başlar)     │           │   │        │          │           │
--   └──────────────┴───────────┘   └────────┴──────────┴───────────┘
--   3 Debug                        4 Term
--   ┌────────┬──────────┬───────────┐   ┌────────┬──────────┬───────────┐
--   │ gezgin │ kod      │ dap-ui    │   │ gezgin │ kod      │ kabuk     │
--   │        │          │ (scopes,  │   │        │          │ (kök      │
--   │        │          │  stacks,  │   │        │          │  klasörde;│
--   │        │          │  REPL...) │   │        │          │  kalıcı)  │
--   └────────┴──────────┴───────────┘   └────────┴──────────┴───────────┘
--
-- Ekranlar en üst satırdaki bar'dan (fareyle) ya da Option-1..4 ile seçilir.
-- Aynı claude terminali 1 ve 2'de gösterilir. nvim terminal boyutunu onu
-- gösteren pencereye göre ayarlar; iki pencere de aynı boyutta (aynı genişlik,
-- tam yükseklik) tutulduğu için ekran değiştirmek claude'u yeniden boyutlandırmaz.
-- 2, 3 ve 4 aynı buffer'ları gösterir (imleç konumu her ekranda ayrı); gezginin
-- açık klasörleri ortaktır. Gezgin ve kod üç ekranda da aynı yerde ve aynı
-- boyuttadır: sağ sütun (claude, dap-ui, kabuk) hep aynı genişliktedir.
--
-- 1'de yalnızca lazygit ve claude bulunur: oraya açılan dosyalar 2'ye gider.
local repos = require("workspace.repos")

local M = {}

---@type integer?
M.agent_tab = nil
---@type integer?
M.code_tab = nil
---@type integer?
M.debug_tab = nil
---@type integer?
M.shell_tab = nil

--- 4. ekrandaki kabuk.
M.shell = { buf = nil }

--- Sekme 1'deki lazygit: kalıcı pencere, içindeki süreç değişebilir.
M.lg = { win = nil, buf = nil, job = nil, dir = nil, started = 0 }

--- Claude terminalinin genişliği (1 ve 2'de aynı): varsayılan ekranın %40'ı.
--- Değiştirmek için options.lua'da: vim.g.workspace_terminal_width = 80
function M.width()
  return vim.g.workspace_terminal_width or math.floor(vim.o.columns * 0.4)
end

--- Gezgin genişliği (sekme 2).
M.explorer_width = 40

local function tab_valid(tab)
  return tab ~= nil and vim.api.nvim_tabpage_is_valid(tab)
end

local function win_valid(win)
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

local function is_float(win)
  return vim.api.nvim_win_get_config(win).relative ~= ""
end

--- Boş, listelenmeyen bir buffer (bufferline'da "[No Name]" sekmesi çıkmasın).
local function scratch_buf()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.b[buf].workspace_scratch = true
  return buf
end

--- Terminal pencereleri (lazygit, claude) yatay kaymasın: normal modda ya da
--- touchpad ile yana kaydırınca nvim içeriği sola kaydırabiliyor. wrap açıkken
--- nvim yatay kaydırma yapmaz; sidescrolloff da imleci kenardan uzak tutmaya
--- çalışıp kaydırmayı tetiklemesin.
local function no_hscroll(win)
  vim.wo[win].wrap = true
  vim.wo[win].sidescrolloff = 0
end

-- ── Terminal ────────────────────────────────────────────────────────────────

--- Terminalde çalışacak komut: kabuk açılır ve içinde claude başlar; claude'dan
--- çıkınca kabuk açık kalır. Kapatmak için options.lua'da:
--- vim.g.workspace_agent_cmd = false   (ya da başka bir komut: "claude --continue")
local function term_cmd()
  local agent = vim.g.workspace_agent_cmd
  if agent == false then
    return nil
  end
  agent = agent or "claude"
  local shell = vim.o.shell
  return { shell, "-ic", agent .. "; exec " .. vim.fn.shellescape(shell) }
end

local function term_opts(extra)
  return vim.tbl_deep_extend("force", {
    cwd = repos.root(),
    count = 9000, -- runner terminalleri ve <C-/> terminaliyle karışmasın
    start_insert = true,
    auto_insert = true,
    auto_close = true, -- kabuktan çıkılırsa pencere kapanır; <leader>aa yeniden açar
    win = {
      position = "right",
      width = function()
        return M.width()
      end,
      wo = { winfixwidth = true },
      keys = {
        -- Claude'un kendi kısayolları terminale ulaşsın:
        -- Esc Esc (geri sar), Ctrl-K/L/J, Ctrl-_ (geri al).
        -- Normal moda geçmek için: <C-\><C-n>; sola geçmek için: <C-h>.
        term_normal = false,
        nav_j = false,
        nav_k = false,
        nav_l = false,
        hide_slash = false,
        hide_underscore = false,
      },
    },
  }, extra or {})
end

--- Terminal (yoksa ve create=true ise oluşturur ve mevcut sekmede gösterir).
---@param create? boolean
---@return snacks.win?
function M.get(create)
  return Snacks.terminal.get(term_cmd(), term_opts({ create = create == true }))
end

--- Terminal buffer'ı.
---@return integer?
function M.term_buf()
  local term = M.get(false)
  return term and term:buf_valid() and term.buf or nil
end

--- Mevcut sekmede terminali gösteren pencere.
---@param tab? integer
---@return integer?
function M.win(tab)
  local buf = M.term_buf()
  if not buf then
    return nil
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab or 0)) do
    if vim.api.nvim_win_get_buf(win) == buf and not is_float(win) then
      return win
    end
  end
end

--- Terminali (claude ya da 4'teki kabuk) mevcut sekmenin en sağına, tam yükseklikte ve sabit genişlikte
--- yerleştir; gezgini de sabit genişliğe döndür. Senkron çalışır: aradaki
--- durum ekrana çizilmez, terminal boyut değişikliği görmez.
function M.pin()
  -- Sağ sütun: 1 ve 2'de claude terminali, 4'te kabuk.
  local term = M.win()
  if not term and M.shell.buf then
    local win = vim.fn.bufwinid(M.shell.buf)
    term = win ~= -1 and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage() and win or nil
  end
  if term then
    local layout = vim.fn.winlayout()
    local last = layout[1] == "row" and layout[2][#layout[2]]
    if layout[1] ~= "leaf" and not (last and last[1] == "leaf" and last[2] == term) then
      vim.api.nvim_win_call(term, function()
        vim.cmd("wincmd L")
      end)
    end
    if vim.api.nvim_win_get_width(term) ~= M.width() then
      vim.api.nvim_win_set_width(term, M.width())
    end
  end
  local dapui_wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
    if not is_float(win) and ft == "snacks_layout_box" then
      if vim.api.nvim_win_get_width(win) ~= M.explorer_width then
        vim.api.nvim_win_set_width(win, M.explorer_width)
      end
    end
    if not is_float(win) and (ft:match("^dapui_") or ft == "dap-repl") then
      dapui_wins[#dapui_wins + 1] = win
    end
  end
  if #dapui_wins == 0 or not package.loaded["dapui"] then
    return
  end
  -- dap-ui bölme boyutlarını kalan alana göre yeniden dağıt.
  pcall(require("dapui").open, { reset = true })
  -- dap-ui sütunu (3. ekran) claude terminaliyle (2. ekran) aynı genişlikte:
  -- gezgin ve kod iki ekranda aynı yerde ve aynı boyutta kalır.
  for _, win in ipairs(dapui_wins) do
    if vim.api.nvim_win_is_valid(win) then
      vim.wo[win].winfixwidth = true
      -- Loglar (REPL paneli) dar sütunda kesilmesin: uzun satırlar kelime
      -- sınırından alta kaysın. dap-ui pencereyi wrap=false ile açar.
      if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "dap-repl" then
        vim.wo[win].wrap = true
        vim.wo[win].linebreak = true
        vim.wo[win].breakindent = true
      end
    end
  end
  local col = dapui_wins[1]
  if vim.api.nvim_win_is_valid(col) and vim.api.nvim_win_get_width(col) ~= M.width() then
    vim.api.nvim_win_set_width(col, M.width())
  end
end

--- Sekme 2'de terminali (sekme 1'deki ile aynı buffer) sağda göster.
local function show_term_in_code_tab()
  local buf = M.term_buf()
  if not buf or M.win() then
    return
  end
  local agent_win = M.win(M.agent_tab)
  local win = vim.api.nvim_open_win(buf, false, { split = "right", win = -1, width = M.width() })
  vim.wo[win].winfixwidth = true
  no_hscroll(win)
  vim.wo[win].winfixbuf = true -- buraya dosya açılmasın
  for _, opt in ipairs({ "number", "relativenumber", "signcolumn", "foldcolumn", "statuscolumn", "winbar", "winhighlight" }) do
    if agent_win then
      vim.wo[win][opt] = vim.wo[agent_win][opt]
    end
  end
  M.pin()
end

--- Sekme 1'e geç, terminali göster ve odaklan.
function M.focus()
  M.goto_agent()
  local term = M.get(true)
  if term and not M.win() then
    term:show()
  end
  local win = M.win()
  if win then
    vim.api.nvim_set_current_win(win)
    vim.cmd.startinsert()
  end
end

-- ── lazygit (sekme 1) ───────────────────────────────────────────────────────

--- lazygit'in `e` (düzenle) komutu dosyayı bu nvim'de, sekme 2'de açsın.
--- Kullanıcının kendi lazygit ayarları ve snacks teması korunur.
local function lazygit_config()
  local dir = vim.fn.stdpath("cache") .. "/workspace"
  vim.fn.mkdir(dir, "p")
  local script = dir .. "/lazygit-edit.sh"
  vim.fn.writefile({
    "#!/bin/sh",
    "# lazygit -> nvim: dosyayı çalışma alanının kod sekmesinde aç",
    'file="$1"; line="${2:-0}"',
    'case "$file" in /*) ;; *) file="$PWD/$file" ;; esac',
    "esc=$(printf '%s' \"$file\" | sed \"s/'/''/g\")",
    [[exec nvim --server "$NVIM" --remote-expr "v:lua.require'workspace.layout'.open_file('$esc', $line)" >/dev/null]],
  }, script)
  vim.uv.fs_chmod(script, 493) -- 0755
  local overlay = dir .. "/lazygit.yml"
  vim.fn.writefile({
    "os:",
    ("  edit: '%s {{filename}}'"):format(script),
    ("  editAtLine: '%s {{filename}} {{line}}'"):format(script),
    ("  openDirInEditor: '%s {{dir}}'"):format(script),
    -- lazygit sekme 1'in kalıcı paneli: q / Ctrl-c / Q ile kapanmasın.
    "keybinding:",
    "  universal:",
    "    quit: <disabled>",
    "    quit-alt1: <disabled>",
    "    quitWithoutChangingDirectory: <disabled>",
  }, overlay)

  local files = {}
  local user = vim.trim(vim.fn.system({ "lazygit", "-cd" })) .. "/config.yml"
  if vim.uv.fs_stat(user) then
    files[#files + 1] = user
  end
  local theme = vim.fn.stdpath("cache") .. "/lazygit-theme.yml" -- snacks.nvim teması
  if vim.uv.fs_stat(theme) then
    files[#files + 1] = theme
  end
  files[#files + 1] = overlay
  return table.concat(files, ",")
end

local lg_config ---@type string?

--- Sekme 1'in sol penceresi (lazygit'in kalıcı penceresi).
local function lazygit_window()
  local lg = M.lg
  if win_valid(lg.win) and vim.api.nvim_win_get_tabpage(lg.win) == M.agent_tab then
    return lg.win
  end
  -- Pencere kaybolduysa sol tarafa yeniden aç.
  lg.win = vim.api.nvim_open_win(scratch_buf(), false, { split = "left", win = -1 })
  M.pin()
  return lg.win
end

--- Sekme 1'de lazygit'i verilen repoda (yeniden) başlat.
---@param dir string
function M.lazygit(dir)
  M.goto_agent()
  local lg = M.lg
  lg_config = lg_config or lazygit_config()
  local win = lazygit_window()
  local old_buf, old_job = lg.buf, lg.job

  local buf = vim.api.nvim_create_buf(false, true)
  lg.buf, lg.dir, lg.started = buf, dir, vim.uv.now()
  vim.api.nvim_win_set_buf(win, buf)
  -- Sekme 1'de açılan seçiciler dosyayı bu pencereye açsın (claude terminaline
  -- değil: winfixbuf yüzünden hata verir); BufWinEnter dosyayı sekme 2'ye taşır.
  vim.w[win].snacks_main = true
  for opt, val in pairs({
    number = false,
    relativenumber = false,
    signcolumn = "no",
    foldcolumn = "0",
    statuscolumn = "",
    spell = false,
    list = false,
    cursorline = false,
  }) do
    vim.wo[win][opt] = val
  end
  no_hscroll(win)

  if vim.api.nvim_win_get_buf(win) ~= buf then
    vim.notify("Could not prepare the lazygit window", vim.log.levels.ERROR, { title = "workspace" })
    return
  end
  vim.api.nvim_win_call(win, function()
    lg.job = vim.fn.jobstart({ "lazygit" }, {
      term = true,
      cwd = dir,
      env = { LG_CONFIG_FILE = lg_config },
      on_exit = function(job)
        vim.schedule(function()
          if M.exiting or lg.job ~= job then
            return
          end
          -- q ile çıkıldı: aynı yerde yeniden başlat (sekme düzeni bozulmasın).
          -- Hemen çöktüyse (ör. repo değil) döngüye girme.
          if vim.uv.now() - lg.started > 1500 then
            M.lazygit(lg.dir)
          end
        end)
      end,
    })
  end)

  no_hscroll(win) -- jobstart terminal seçeneklerini sıfırlayabiliyor; sonra uygula

  vim.keymap.set("t", "<C-l>", function()
    M.focus()
  end, { buffer = buf, desc = "Go to terminal (claude)" })

  -- Çift Esc: normal mod. İlk Esc gecikmeden lazygit'e gider (geri çıkma vb.);
  -- 200 ms içinde ikincisi gelirse normal moda geçilir. Claude terminalinde yok:
  -- orada çift Esc claude'un kendi kısayolu.
  local last_esc = 0
  vim.keymap.set("t", "<Esc>", function()
    local now = vim.uv.hrtime()
    if now - last_esc < 200e6 then
      last_esc = 0
      return "<C-\\><C-n>"
    end
    last_esc = now
    return "<Esc>"
  end, { buffer = buf, expr = true, desc = "Double Esc: normal mode" })

  -- lazygit'in kendi <C-r>'ı (son repolar) yerine çalışma alanındaki repolar:
  -- seçilen repoda lazygit yeniden başlar.
  vim.keymap.set("t", "<C-r>", function()
    require("workspace.git").repos()
  end, { buffer = buf, desc = "Workspace Repos" })

  if old_job then
    pcall(vim.fn.jobstop, old_job)
  end
  if old_buf and vim.api.nvim_buf_is_valid(old_buf) then
    pcall(vim.api.nvim_buf_delete, old_buf, { force = true })
  end
end

--- Sekme 1'e geç ve lazygit'e odaklan.
function M.focus_lazygit()
  M.goto_agent()
  if win_valid(M.lg.win) then
    vim.api.nvim_set_current_win(M.lg.win)
    vim.cmd.startinsert()
  end
end

-- ── Sekmeler ────────────────────────────────────────────────────────────────

--- Başlangıçtaki pencereyi temizle: `nvim .` ile açılınca LazyVim'in gezgini
--- (snacks explorer, netrw yerine) ve bir klasör buffer'ı açılmış olur; boş
--- "[No Name]" buffer'ları da bufferline'da sekme olarak görünür.
local function clean_start()
  pcall(function()
    for _, picker in ipairs(Snacks.picker.get({ source = "explorer" })) do
      picker:close()
    end
  end)
  -- Gezginin kendi penceresi (snacks_*) değil, normal bir pencere seç.
  local target
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
    if not is_float(win) and not ft:match("^snacks_") then
      target = win
      break
    end
  end
  if not target then
    vim.cmd("vnew")
    target = vim.api.nvim_get_current_win()
  end
  vim.api.nvim_set_current_win(target)
  vim.cmd("silent! only")
  vim.api.nvim_win_set_buf(0, scratch_buf())
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buf)
    local empty = name == "" and vim.bo[buf].buftype == "" and not vim.bo[buf].modified
    if (empty or (name ~= "" and vim.fn.isdirectory(name) == 1)) and vim.fn.bufwinid(buf) == -1 then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
end

--- Sekme 1'i (lazygit + terminal) mevcut sekmede kurar.
local function build_agent()
  clean_start()
  M.agent_tab = vim.api.nvim_get_current_tabpage()
  M.lg.win = vim.api.nvim_get_current_win()
  M.get(true) -- terminal: sağda, sabit genişlik; içinde claude başlar
  local term = M.win()
  if term then
    no_hscroll(term)
  end
  local dir = require("workspace.git").startup_repo()
  if dir then
    M.lazygit(dir)
  end
end

--- Dosya açmaya uygun pencere mi (terminal, gezgin, dap-ui paneli değil)?
local function usable(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local ft = vim.bo[buf].filetype
  return not is_float(win)
    and not vim.wo[win].winfixbuf
    and not ft:match("^dap") -- dap-ui panelleri (watches vb. buftype'ı boş)
    and not ft:match("^snacks_")
    and (vim.bo[buf].buftype == "" or vim.b[buf].workspace_scratch == true)
end

--- Sekmedeki kod penceresi (önce snacks_main işaretli olan).
---@param tab? integer
---@return integer?
local function find_code_window(tab)
  local wins = vim.api.nvim_tabpage_list_wins(tab or 0)
  for _, win in ipairs(wins) do
    if vim.w[win].snacks_main and usable(win) then
      return win
    end
  end
  for _, win in ipairs(wins) do
    if usable(win) then
      return win
    end
  end
end

-- ── Ekranlar ─────────────────────────────────────────────────────────────

M.screens = {
  { key = "agent_tab", name = "Git" },
  { key = "code_tab", name = "Code" },
  { key = "debug_tab", name = "Debug" },
  { key = "shell_tab", name = "Term" },
}

--- Sekme kaçıncı ekran (değilse nil)?
---@param tab? integer
---@return integer?
function M.screen_of(tab)
  tab = tab or vim.api.nvim_get_current_tabpage()
  for i, sc in ipairs(M.screens) do
    if M[sc.key] == tab then
      return i
    end
  end
end

--- Kod gösteren ekran mı (2, 3 ya da 4)?
---@param tab? integer
function M.is_code_tab(tab)
  local n = M.screen_of(tab)
  return n ~= nil and n ~= 1
end

--- n. ekran için yeni sekme aç; sekmeler ekran sırasına göre dizilsin.
---@param n integer
local function new_screen_tab(n)
  local after = 0
  for i = 1, n - 1 do
    local tab = M[M.screens[i].key]
    if tab_valid(tab) then
      after = math.max(after, vim.api.nvim_tabpage_get_number(tab))
    end
  end
  vim.cmd(after .. "tabnew")
  local tab = vim.api.nvim_get_current_tabpage()
  M[M.screens[n].key] = tab
  return tab
end

--- Ekran varsa ona geç ve true döndür.
local function switch_to(tab)
  if not tab_valid(tab) then
    return false
  end
  if vim.api.nvim_get_current_tabpage() ~= tab then
    vim.api.nvim_set_current_tabpage(tab)
  end
  return true
end

function M.goto_agent()
  if switch_to(M.agent_tab) then
    return
  end
  new_screen_tab(1)
  build_agent()
end

local start_shell ---@type fun(win: integer)

--- Kod ekranı (2, 3 ya da 4) kur: gezgin + kod; sağda 2'de claude terminali,
--- 3'te dap-ui, 4'te kabuk (hepsi aynı genişlikte). `on_ready` ekran hazır olunca (gezgin gösterildikten sonra) çağrılır.
---@param n integer
---@param on_ready? fun()
local function build_code_screen(n, on_ready)
  new_screen_tab(n)
  local code = vim.api.nvim_get_current_win()
  -- Snacks seçicileri (gezgin, dosya bul, grep) dosyayı bu pencerede açsın;
  -- yoksa buftype'ı boş olan ilk pencereyi seçiyor (ör. dap-ui watches).
  vim.w[code].snacks_main = true
  local tabnew_buf = vim.api.nvim_get_current_buf()
  -- 3 ve 4 2'deki dosyayla açılsın.
  local first = scratch_buf()
  if n ~= 2 and tab_valid(M.code_tab) then
    local win = find_code_window(M.code_tab)
    local buf = win and vim.api.nvim_win_get_buf(win)
    if buf and vim.bo[buf].buftype == "" then
      first = buf
    end
  end
  vim.api.nvim_win_set_buf(code, first)
  pcall(vim.api.nvim_buf_delete, tabnew_buf, { force = true })
  if n == 2 then
    show_term_in_code_tab()
  elseif n == 4 then
    local win = vim.api.nvim_open_win(scratch_buf(), false, { split = "right", win = -1, width = M.width() })
    vim.wo[win].winfixwidth = true
    start_shell(win)
  end

  local function ready()
    -- 3'te dap-ui hep açık (bkz. workspace/debug.lua).
    if n == 3 and (package.loaded["dapui"] or pcall(require, "dapui")) then
      pcall(require("workspace.debug").open_ui_here)
    end
    M.pin()
    if win_valid(code) then
      vim.api.nvim_set_current_win(code) -- odak gezginde değil kodda olsun
    end
    if on_ready then
      on_ready()
    end
  end
  if vim.g.workspace_code_explorer == false then
    return ready()
  end
  Snacks.explorer({
    cwd = repos.root(),
    on_show = function()
      vim.schedule(ready)
    end,
  })
end

--- 2. ekrana (gezgin + kod + claude) geç, yoksa kur. `on_ready` ekran hazır olunca çağrılır.
---@param on_ready? fun()
function M.goto_code(on_ready)
  if switch_to(M.code_tab) then
    return on_ready and on_ready()
  end
  build_code_screen(2, on_ready)
end

--- 3. ekrana (gezgin + kod + dap-ui) geç, yoksa kur.
---@param on_ready? fun()
function M.goto_debug(on_ready)
  if switch_to(M.debug_tab) then
    return on_ready and on_ready()
  end
  build_code_screen(3, on_ready)
end

--- 4. ekranın sağındaki kabuk: kök klasörde. Kabuktan çıkılırsa yeniden başlar.
start_shell = function(win)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.wo[win].winfixbuf = false
  vim.api.nvim_win_set_buf(win, buf)
  M.shell.buf = buf
  vim.api.nvim_win_call(win, function()
    vim.fn.jobstart({ vim.o.shell }, {
      term = true,
      cwd = repos.root(),
      on_exit = function()
        vim.schedule(function()
          if M.exiting or not win_valid(win) or vim.api.nvim_win_get_buf(win) ~= buf then
            return
          end
          start_shell(win)
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
          if vim.api.nvim_get_current_win() == win then
            vim.cmd.startinsert()
          end
        end)
      end,
    })
  end)
  vim.wo[win].winfixbuf = true -- buraya dosya açılmasın
  no_hscroll(win)
  -- Terminal modunda da pencereler arası geçiş (claude terminalindeki gibi).
  vim.keymap.set("t", "<C-h>", "<Cmd>wincmd h<CR>", { buffer = buf, desc = "Go to Left Window" })
  vim.keymap.set("t", "<C-l>", "<Cmd>wincmd l<CR>", { buffer = buf, desc = "Go to Right Window" })
end

--- 4. ekrana (gezgin + kod + kabuk) geç, yoksa kur; kabuğa odaklan.
function M.goto_shell()
  local function focus_shell()
    local win = M.shell.buf and vim.fn.bufwinid(M.shell.buf)
    if win and win ~= -1 then
      vim.api.nvim_set_current_win(win)
      vim.cmd.startinsert()
    end
  end
  if switch_to(M.shell_tab) then
    return focus_shell()
  end
  build_code_screen(4, focus_shell)
end

--- n. ekrana geç.
---@param n integer
function M.goto_screen(n)
  ({ M.goto_agent, M.goto_code, M.goto_debug, M.goto_shell })[n]()
end

-- ── Ekran bar'ı (en üst satır, bufferline'ın solu) ─────────────────────────

function _G.WorkspaceScreenClick(n)
  vim.schedule(function()
    M.goto_screen(n)
  end)
end

--- bufferline custom_areas.left: tıklanabilir ekran etiketleri.
function M.bar()
  local cur = M.screen_of()
  local items = {}
  for i, sc in ipairs(M.screens) do
    items[#items + 1] = {
      text = ("%%%d@v:lua.WorkspaceScreenClick@ %d %s %%X"):format(i, i, sc.name),
      link = i == cur and "TabLineSel" or "TabLine",
    }
  end
  items[#items + 1] = { text = " ", link = "TabLineFill" }
  return items
end

--- bufferline custom_filter: 1'de dosya sekmeleri gösterilmesin.
function M.show_buffers()
  return M.screen_of() ~= 1
end

--- Kod ekranında (2 ya da 3) kod penceresi kapatıldıysa yeniden, açılıştaki yerine aç:
---   * gezgin varsa onun sağına,
---   * yoksa en sola (sağda claude terminali ya da dap-ui sütunu kalır).
--- Seçiciler ve gezgin dosyayı bu pencerede açar; pencere olmazsa claude
--- terminaline açmaya çalışıp (winfixbuf) hata veriyor ya da dap-ui paneline
--- açıyorlardı.
---@param enter? boolean
---@param tab? integer kod ekranı (varsayılan: mevcut sekme kod ekranıysa o, değilse 2)
---@return integer?
function M.ensure_code_window(enter, tab)
  tab = tab or (M.is_code_tab() and vim.api.nvim_get_current_tabpage() or M.code_tab)
  if not tab_valid(tab) then
    return nil
  end
  local win = find_code_window(tab)
  if win then
    return win
  end
  local explorer, repl, term
  local term_buf = M.term_buf()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    if not is_float(w) then
      local buf = vim.api.nvim_win_get_buf(w)
      local ft = vim.bo[buf].filetype
      if ft == "snacks_layout_box" then
        explorer = w
      elseif ft == "dap-repl" then
        repl = w
      elseif buf == term_buf then
        term = w
      end
    end
  end
  local split
  if explorer then
    split = { split = "right", win = explorer }
  else
    split = { split = "left", win = -1 }
  end
  win = vim.api.nvim_open_win(scratch_buf(), enter == true, split)
  vim.w[win].snacks_main = true
  if vim.api.nvim_get_current_tabpage() == tab then
    M.pin()
  end
  return win
end

--- Kod ekranında dosya için kullanılacak pencere.
function M.code_window()
  local cur = vim.api.nvim_get_current_win()
  if usable(cur) then
    return cur
  end
  if M.is_code_tab() then
    return M.ensure_code_window(true)
  end
  local win = find_code_window(0)
  if win then
    return win
  end
  -- Kod penceresi yoksa terminalin soluna aç.
  win = vim.api.nvim_open_win(scratch_buf(), true, { split = "left", win = M.win() or 0 })
  vim.w[win].snacks_main = true
  M.pin()
  return win
end

--- Dosyayı sekme 2'de aç. lazygit'ten (nvim --remote-expr) de çağrılır.
---@param path string
---@param line? integer
function M.open_file(path, line)
  -- remote-expr içinden çağrılabilir: düzenlemeyi ana döngüye bırak.
  vim.schedule(function()
    M.goto_code(function()
      local win = M.code_window()
      vim.api.nvim_set_current_win(win)
      vim.cmd.stopinsert() -- lazygit/terminalden gelindiyse insert modda kalmasın
      vim.cmd.edit(vim.fn.fnameescape(path))
      if line and line > 0 then
        pcall(vim.api.nvim_win_set_cursor, win, { line, 0 })
        vim.cmd("normal! zz")
      end
    end)
  end)
  return ""
end

-- ── Kurulum ─────────────────────────────────────────────────────────────────

local function should_autostart()
  if vim.g.workspace_autostart == false or #vim.api.nvim_list_uis() == 0 then
    return false
  end
  if (vim.env.NVIM or "") ~= "" then
    return false -- başka bir nvim'in terminalinde açılmış (ör. claude'dan Ctrl-G ile editör)
  end
  local argc = vim.fn.argc(-1)
  if argc == 0 then
    -- Boş buffer varsa; `nvim -` (stdin) ile açıldıysa buffer doludur.
    return vim.bo.filetype == "snacks_dashboard"
      or (vim.api.nvim_buf_get_name(0) == "" and vim.api.nvim_buf_line_count(0) <= 1 and not vim.bo.modified)
  end
  return argc == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1
end

function M.setup()
  local group = vim.api.nvim_create_augroup("workspace_layout", { clear = true })

  -- lazygit ve 4. ekrandaki kabuk penceresine girince doğrudan tuşları alsın.
  vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
    group = group,
    callback = function(ev)
      local cur = vim.api.nvim_get_current_buf()
      if (ev.buf == M.lg.buf or ev.buf == M.shell.buf) and cur == ev.buf then
        vim.cmd.startinsert()
      end
    end,
  })

  -- Odak lazygit'te değilken (ör. claude terminalinde) touchpad / tekerlek lazygit
  -- penceresini kaydırmasın. Odak lazygit'teyse olay her zamanki gibi lazygit'e gider.
  -- Alttaki bar (global statusline) ve komut satırı üstünde de kaydırma yok: nvim
  -- orada altındaki sütundaki pencereyi (lazygit ya da claude) kaydırıyor.
  for _, key in ipairs({ "<ScrollWheelUp>", "<ScrollWheelDown>", "<ScrollWheelLeft>", "<ScrollWheelRight>" }) do
    vim.keymap.set({ "n", "i", "x", "t" }, key, function()
      local pos = vim.fn.getmousepos()
      local bar_row = vim.o.lines - vim.o.cmdheight + 1 -- komut satırının ilk satırı
      if vim.o.laststatus == 3 then
        bar_row = bar_row - 1 -- global statusline
      end
      if pos.screenrow >= bar_row then
        return ""
      end
      local lg_win = M.lg.win
      if win_valid(lg_win) and pos.winid == lg_win and vim.api.nvim_get_current_win() ~= lg_win then
        return ""
      end
      return key
    end, { expr = true, replace_keycodes = true, desc = "Scroll (not lazygit when unfocused, not on the bar)" })
  end

  -- lazygit'e tıklayınca (normal moddayken ya da başka pencereden) doğrudan
  -- terminal moduna geç ve tıklamayı lazygit'e ilet; normal mod yalnızca çift
  -- Esc ile. lazygit zaten terminal modunda odaktaysa tıklama olduğu gibi gider.
  local function lg_click_target()
    local lg_win = M.lg.win
    if not win_valid(lg_win) then
      return nil
    end
    local pos = vim.fn.getmousepos()
    if pos.winid ~= lg_win then
      return nil
    end
    if vim.fn.mode() == "t" and vim.api.nvim_get_current_win() == lg_win then
      return nil
    end
    return lg_win, pos
  end
  vim.keymap.set({ "n", "t" }, "<LeftMouse>", function()
    local lg_win, pos = lg_click_target()
    if not lg_win then
      return "<LeftMouse>"
    end
    vim.schedule(function()
      if not win_valid(lg_win) then
        return
      end
      vim.api.nvim_set_current_win(lg_win)
      vim.cmd.startinsert()
      local row, col = pos.screenrow - 1, pos.screencol - 1
      vim.api.nvim_input_mouse("left", "press", "", 0, row, col)
      vim.api.nvim_input_mouse("left", "release", "", 0, row, col)
    end)
    return ""
  end, { expr = true, replace_keycodes = true, desc = "Click lazygit: terminal mode" })
  -- Bu tıklamanın bırakma / sürükleme olayları nvim'e gitmesin (seçim yapmasın).
  for _, key in ipairs({ "<LeftRelease>", "<LeftDrag>" }) do
    vim.keymap.set({ "n", "t" }, key, function()
      return lg_click_target() and "" or key
    end, { expr = true, replace_keycodes = true })
  end

  -- 1. ekrana dosya açılırsa (seçici, :e, gf, ...) 2'ye taşı; orada yalnızca
  -- lazygit ve claude kalsın.
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(ev)
      local screen = M.screen_of()
      if screen ~= 1 or vim.bo[ev.buf].buftype ~= "" then
        return
      end
      local name = vim.api.nvim_buf_get_name(ev.buf)
      local win = vim.api.nvim_get_current_win()
      if name == "" or is_float(win) then
        return
      end
      local line = vim.api.nvim_win_get_cursor(win)[1]
      vim.schedule(function()
        if not win_valid(win) then
          return
        end
        if win == M.lg.win and M.lg.buf and vim.api.nvim_buf_is_valid(M.lg.buf) then
          vim.api.nvim_win_set_buf(win, M.lg.buf)
        elseif win ~= M.lg.win and #vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win)) > 1 then
          pcall(vim.api.nvim_win_close, win, false)
        end
        M.open_file(name, line)
      end)
    end,
  })

  -- Pencere açılıp kapanınca (gezgin, quickfix, görev terminali, ...) terminal
  -- ve gezgin yerinde ve sabit genişlikte kalsın.
  local scheduled = false
  vim.api.nvim_create_autocmd({ "WinNew", "WinClosed", "VimResized" }, {
    group = group,
    callback = function()
      if scheduled then
        return
      end
      scheduled = true
      vim.schedule(function()
        scheduled = false
        if not M.exiting and M.is_code_tab() then
          -- :q sonrası odak gezgine/dap-ui'a düşer; yeni kod penceresine al.
          local tab = vim.api.nvim_get_current_tabpage()
          local had_code = find_code_window(tab) ~= nil
          local ok, win = pcall(M.ensure_code_window, false, tab)
          if ok and win and not had_code and not usable(vim.api.nvim_get_current_win()) then
            vim.api.nvim_set_current_win(win)
          end
        end
        pcall(M.pin)
      end)
    end,
  })

  -- Terminal seçenekleri sonradan (TermOpen, snacks) değişebilir: lazygit ve
  -- claude terminali bir pencerede gösterildiğinde yatay kaymayı yine kapat.
  vim.api.nvim_create_autocmd({ "BufWinEnter", "TermOpen", "WinEnter" }, {
    group = group,
    callback = function()
      vim.schedule(function()
        local term = M.term_buf()
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          local buf = vim.api.nvim_win_get_buf(win)
          if (buf == M.lg.buf or buf == term) and not vim.wo[win].wrap then
            no_hscroll(win)
          end
        end
      end)
    end,
  })

  -- Yine de bir yatay kayma olursa (lazygit / claude terminali) hemen geri al.
  vim.api.nvim_create_autocmd("WinScrolled", {
    group = group,
    callback = function()
      local term = M.term_buf()
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local buf = vim.api.nvim_win_get_buf(win)
        if (buf == M.lg.buf or buf == term) and vim.fn.getwininfo(win)[1].leftcol ~= 0 then
          vim.api.nvim_win_call(win, function()
            vim.fn.winrestview({ leftcol = 0 })
          end)
        end
      end
    end,
  })

  -- Sekmeye girerken de kontrol et (diğer sekmedeyken ekran boyutu değişmiş olabilir).
  vim.api.nvim_create_autocmd("TabEnter", {
    group = group,
    callback = function()
      pcall(M.pin)
    end,
  })

  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      M.exiting = true
    end,
  })

  if should_autostart() then
    -- `nvim ~/projects/linker` gibi başka bir yerden açıldıysa kök o klasör olsun.
    if vim.fn.argc(-1) == 1 then
      vim.fn.chdir(vim.fn.fnamemodify(vim.fn.argv(0), ":p"))
    end
    repos.root() -- kökü şimdi sabitle
    vim.schedule(function()
      build_agent()
      -- Sekme 2'yi hazırla (gezgin, dap-ui, terminal), sonra sekme 1'de claude ile başla.
      M.goto_code(M.focus)
    end)
  else
    repos.root() -- düzen kapalıyken de arama kökü açılış klasörü olsun
  end
end

return M
