-- <leader>r grubu: lua/runner.lua (tuşlar lua/config/keymaps.lua'da)
return {
  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader>r", group = "run", icon = { icon = " ", color = "green" } },
      },
    },
  },
}
