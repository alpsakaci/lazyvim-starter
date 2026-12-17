-- Aynı nvim içinde birden fazla debug oturumu.
--
-- nvim-dap aynı anda birden çok oturumu destekler ama arayüzü tek oturum
-- varsayar: dap-ui ilk oturum bitince kapanır, aynı adlı config yeniden
-- başlatılır. Buradaki yardımcılar:
--   * yeni oturum: açık oturum olsa bile launch.json seçicisini açar
--   * oturum seçici: dap-ui / repl / adım tuşları seçilen oturuma bağlanır
--   * dap-ui yalnızca son oturum bittiğinde kapanır
local M = {}

---@return dap.Session[]
function M.sessions()
  local list = vim.tbl_values(require("dap").sessions())
  table.sort(list, function(a, b)
    return a.id < b.id
  end)
  return list
end

---@param s dap.Session
local function state(s)
  if not s.initialized then
    return "initializing"
  end
  return s.stopped_thread_id and "stopped" or "running"
end

--- Açık oturum olsa bile yeni oturum başlat (launch.json config seçicisi).
function M.new_session()
  require("dap").continue({ new = true })
end

--- Oturumlar arasında geçiş.
function M.pick_session()
  local dap = require("dap")
  local list = M.sessions()
  if #list == 0 then
    return vim.notify("No active debug sessions", vim.log.levels.INFO, { title = "DAP" })
  end
  local current = dap.session()
  vim.ui.select(list, {
    prompt = "Debug session",
    format_item = function(s)
      return string.format("%s %s  [%s]", s == current and "●" or " ", s.config.name, state(s))
    end,
  }, function(s)
    if s then
      dap.set_session(s)
      vim.notify("Active session: " .. s.config.name, vim.log.levels.INFO, { title = "DAP" })
    end
  end)
end

function M.terminate_all()
  require("dap").terminate({ all = true, hierarchy = true })
end

--- lualine bileşeni: birden fazla oturum varken aktif olanı ve sayıyı gösterir.
function M.statusline()
  local ok, dap = pcall(require, "dap")
  if not ok then
    return ""
  end
  local n = vim.tbl_count(dap.sessions())
  if n == 0 then
    return ""
  end
  local s = dap.session()
  local name = s and s.config.name or "?"
  return n > 1 and string.format(" %s (%d sessions)", name, n) or (" " .. name)
end

--- dap-ui sekme 2'de (kod sekmesi) hep açık durur; oturum bitince kapanmaz.
--- reset: dap-ui kapanırken boyutları hatırlar, her açılışta varsayılana döner.
--- Mevcut sekmede aç (kod sekmesinde olunmalı).
function M.open_ui_here()
  require("dapui").open({ reset = true })
  -- dap-ui alt paneli tam genişlikte açılır: terminali hemen (senkron) tekrar
  -- en sağa al ki terminal boyut değişikliği görmesin.
  require("workspace.layout").pin()
end

function M.open_ui()
  require("workspace.layout").goto_code(M.open_ui_here)
end

function M.close_ui()
  require("dapui").close()
  require("workspace.layout").pin()
end

function M.toggle_ui()
  local open = false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype:match("^dapui_") then
      open = true
      break
    end
  end
  if open then
    M.close_ui()
  else
    M.open_ui()
  end
end

function M.setup_ui(opts)
  local dap, dapui = require("dap"), require("dapui")
  dapui.setup(opts)

  -- Debug başlayınca kod sekmesine geç ve dap-ui'ı (boyutları sıfırlayarak) aç.
  dap.listeners.after.event_initialized["dapui_config"] = function()
    M.open_ui()
  end
  -- LazyVim oturum bitince dap-ui'ı kapatıyordu; burada hep açık kalır.
  dap.listeners.before.event_terminated["dapui_config"] = nil
  dap.listeners.before.event_exited["dapui_config"] = nil

  -- Breakpoint'te durunca kod sekmesine geç: nvim-dap durulan satırı mevcut
  -- sekmede açar; sekme 1'de (lazygit + terminal) açılmasın.
  dap.listeners.before.event_stopped["workspace_code_tab"] = function()
    require("workspace.layout").goto_code()
  end
end

return M
