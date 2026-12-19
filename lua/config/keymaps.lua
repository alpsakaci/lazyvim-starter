-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua

local map = vim.keymap.set

-- Helper to close current Vim tabpage if multiple exist, or current buffer tab via Snacks.bufdelete()
local function close_tab_or_buffer()
  -- Çalışma alanının kod sekmesinde (sekme 2) sekmeyi değil, buffer'ı kapat;
  -- pencere ve düzen (gezgin, dap-ui, terminal) yerinde kalsın.
  local layout = package.loaded["workspace.layout"]
  local in_code_tab = layout and layout.code_tab == vim.api.nvim_get_current_tabpage()
  if #vim.api.nvim_list_tabpages() > 1 and not in_code_tab then
    vim.cmd("tabclose")
  else
    Snacks.bufdelete()
  end
end

vim.api.nvim_create_user_command("Tabclose", close_tab_or_buffer, { desc = "Close current tab or buffer" })

-- Command alias so typing :tabclose or :tc safely closes the buffer tab
vim.cmd("cnoreabbrev <expr> tabclose (getcmdtype() == ':' && getcmdline() == 'tabclose') ? 'Tabclose' : 'tabclose'")
vim.cmd("cnoreabbrev <expr> tc (getcmdtype() == ':' && getcmdline() == 'tc') ? 'Tabclose' : 'tc'")

-- Keymaps:
map("n", "<leader>tc", close_tab_or_buffer, { desc = "Close Tab / Buffer" })
map("n", "<leader>x", close_tab_or_buffer, { desc = "Close Buffer (<leader>x)" })


-- Çoklu proje çalıştırıcı (lua/runner.lua): cwd ve alt klasörlerindeki projelerin görevleri
map("n", "<leader>rr", function() require("runner").pick() end, { desc = "Run Task (all projects)" })
map("n", "<leader>rp", function() require("runner").pick({ only_current = true }) end, { desc = "Run Task (current project)" })
map("n", "<leader>rl", function() require("runner").rerun() end, { desc = "Restart Last Task" })
map("n", "<leader>rt", function() require("runner").toggle() end, { desc = "Toggle Last Task Terminal" })

-- Çalışma alanı (lua/workspace/*): sağdaki claude terminali
-- Terminalden sola geçiş: <C-h>, normal mod: <C-\><C-n>
map("n", "<leader>aa", function() require("workspace.layout").focus() end, { desc = "Focus Terminal (claude)" })
map("n", "<leader>al", function() require("workspace.layout").focus_lazygit() end, { desc = "Focus Lazygit" })

-- Sekmeler: 1 = lazygit + claude terminali, 2 = kod + debug.
-- Her modda (claude terminalinde ve lazygit'te de) çalışan tuşlar: Option-1 / Option-2
--   * Option Meta olarak ayarlı değilse (macOS varsayılanı) U.S. düzende "¡" / "™" gelir
--   * Ghostty / kitty / WezTerm'de Option "alt" olarak ayarlıysa <M-1> / <M-2> gelir
-- (iTerm2'nin "Esc+" ayarı ESC+1 gönderir; nvim bunu terminal modunda Alt-1 olarak tanımaz.)
local function goto_agent() require("workspace.layout").goto_agent() end
local function goto_code() require("workspace.layout").goto_code() end
for _, lhs in ipairs({ "<M-1>", "¡" }) do
  map({ "n", "t", "i" }, lhs, goto_agent, { desc = "Tab 1: lazygit + terminal" })
end
for _, lhs in ipairs({ "<M-2>", "™" }) do
  map({ "n", "t", "i" }, lhs, goto_code, { desc = "Tab 2: code" })
end
-- Ekranı yeniden çiz: Terminal.app'te Cmd+K ekranı nvim'in haberi olmadan siler ve arayüz
-- bozuk kalır (tuş nvim'e ulaşmaz, engellenemez). Option-K ile her modda düzelt.
-- :redraw! yetmez (önbellekte aynı görünen hücreleri yeniden göndermez); :mode önbelleği de
-- sıfırlayıp her şeyi baştan çizer. U.S. düzende Option-K "˚" gönderir. <M-k> eşlenmedi: LazyVim'de "satırı yukarı taşı".
map({ "n", "t", "i", "x" }, "˚", "<Cmd>mode<CR>", { desc = "Redraw screen (after Cmd+K)" })

map("n", "<leader>1", goto_agent, { desc = "Tab 1: lazygit + terminal" })
map("n", "<leader>2", goto_code, { desc = "Tab 2: code" })

-- Arama: LazyVim'in "root dir"i (aktif buffer'ın reposu) yerine nvim'in açıldığı
-- klasörde ara (lua/workspace/repos.lua root(); sonradan :cd yapılsa da değişmez).
local function pick_in_root(source)
  return function()
    LazyVim.pick(source, { cwd = require("workspace.repos").root() })()
  end
end
map("n", "<leader><space>", pick_in_root("files"), { desc = "Find Files (Workspace)" })
map("n", "<leader>ff", pick_in_root("files"), { desc = "Find Files (Workspace)" })
map("n", "<leader>/", pick_in_root("live_grep"), { desc = "Grep (Workspace)" })
map("n", "<leader>sg", pick_in_root("live_grep"), { desc = "Grep (Workspace)" })
map({ "n", "x" }, "<leader>sw", pick_in_root("grep_word"), { desc = "Visual selection or word (Workspace)" })

-- Git: tüm repolar
map("n", "<leader>gg", function() require("workspace.git").lazygit_current() end, { desc = "Lazygit (file's repo / pick)" })
map("n", "<leader>gw", function() require("workspace.git").repos() end, { desc = "Workspace Repos" })
map("n", "<leader>gW", function() require("workspace.git").changes() end, { desc = "Workspace Changes (all repos)" })
