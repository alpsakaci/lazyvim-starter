-- Çok repolu çalışma alanı (lua/workspace/*): sağda claude terminali, birden
-- fazla debug oturumu, tüm repolar için git. Düzen lua/config/autocmds.lua'da
-- başlatılır; kapatmak için options.lua'ya: vim.g.workspace_autostart = false
return {
  -- Açılışta LazyVim dashboard'u yok; ortada lazygit açılır (lua/workspace/layout.lua).
  { "folke/snacks.nvim", opts = { dashboard = { enabled = false } } },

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
      -- Sekme 2: [dap-ui yan paneli | gezgin | kod | terminal], altta REPL.
      -- Console yok: tüm diller çıktıyı REPL'e gönderir (go: outputMode=remote,
      -- python: console=internalConsole; bkz. lua/plugins/dap.lua).
      layouts = {
        {
          position = "left",
          size = 40,
          elements = {
            { id = "scopes", size = 0.35 },
            { id = "watches", size = 0.2 },
            { id = "stacks", size = 0.25 },
            { id = "breakpoints", size = 0.2 },
          },
        },
        { position = "bottom", size = 12, elements = { { id = "repl", size = 1 } } },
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
