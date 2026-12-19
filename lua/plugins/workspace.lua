-- Çok repolu çalışma alanı (lua/workspace/*): sağda claude terminali, birden
-- fazla debug oturumu, tüm repolar için git. Düzen lua/config/autocmds.lua'da
-- başlatılır; kapatmak için options.lua'ya: vim.g.workspace_autostart = false
return {
  -- Açılışta LazyVim dashboard'u yok; ortada lazygit açılır (lua/workspace/layout.lua).
  { "folke/snacks.nvim", opts = { dashboard = { enabled = false } } },

  -- En üst satır: solda ekranlar (tıklanabilir), yanında açık dosyalar (yalnızca
  -- kod ekranlarında). bufferline'ın kendi sekme listesi ve gezgin boşluğu yok:
  -- ekran etiketleri her ekranda aynı yerde dursun.
  {
    "akinsho/bufferline.nvim",
    optional = true,
    opts = function(_, opts)
      local o = opts.options or {}
      opts.options = o
      o.always_show_bufferline = true
      o.show_tab_indicators = false
      o.show_close_icon = false
      o.offsets = {}
      o.custom_areas = o.custom_areas or {}
      o.custom_areas.left = function()
        return require("workspace.layout").bar()
      end
      local filter = o.custom_filter
      o.custom_filter = function(buf, bufs)
        if not require("workspace.layout").show_buffers() then
          return false
        end
        return not filter or filter(buf, bufs)
      end
    end,
  },

  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader>a", group = "workspace", icon = { icon = " ", color = "orange" } },
      },
    },
  },

  -- dap-ui kod sekmesinde (sekme 2) hep açık; oturum bitince kapanmaz.
  {
    "rcarriga/nvim-dap-ui",
    optional = true,
    -- stylua: ignore
    keys = {
      { "<leader>du", function() require("workspace.debug").toggle_ui() end, desc = "Dap UI" },
    },
    opts = {
      -- Ekran 3: [gezgin | kod | dap-ui sütunu]. Sütun, 2. ekrandaki claude
      -- terminaliyle aynı genişlikte tutulur (lua/workspace/layout.lua pin()):
      -- gezgin ve kod iki ekranda aynı yerde kalır.
      -- Console yok: tüm diller çıktıyı REPL'e gönderir (go: outputMode=remote,
      -- python: console=internalConsole; bkz. lua/plugins/dap.lua).
      layouts = {
        {
          position = "right",
          size = 80, -- pin() claude terminalinin genişliğine ayarlar
          elements = {
            { id = "scopes", size = 0.25 },
            { id = "watches", size = 0.1 },
            { id = "stacks", size = 0.15 },
            { id = "breakpoints", size = 0.1 },
            { id = "repl", size = 0.4 },
          },
        },
      },
    },
    config = function(_, opts)
      require("workspace.debug").setup_ui(opts)
    end,
  },

  {
    "mfussenegger/nvim-dap",
    optional = true,
    -- stylua: ignore
    keys = {
      { "<leader>dn", function() require("workspace.debug").new_session() end, desc = "New Session (parallel)" },
      { "<leader>ds", function() require("workspace.debug").pick_session() end, desc = "Switch Session" },
      { "<leader>dT", function() require("workspace.debug").terminate_all() end, desc = "Terminate All Sessions" },
    },
  },

  {
    "nvim-lualine/lualine.nvim",
    optional = true,
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return require("workspace.debug").statusline()
        end,
        cond = function()
          return package.loaded["dap"] ~= nil
        end,
        color = function()
          return { fg = Snacks.util.color("Debug") }
        end,
      })
    end,
  },
}
