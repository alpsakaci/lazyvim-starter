return {
  {
    "neovim/nvim-lspconfig",
    -- Go dosyalarında inlay hint'ler varsayılan olarak kapalı gelsin.
    -- gopls hint üretmeye devam ettiği için <leader>uh ile açıp kapatabiliriz.
    opts = function(_, opts)
      table.insert(opts.inlay_hints.exclude, "go")
    end,
  },
  {
    "leoluz/nvim-dap-go",
    optional = true,
    -- Büyük projelerde delve'in ilk derlemesi varsayılan 20 sn'yi aşabiliyor.
    opts = { delve = { initialize_timeout_sec = 120 } },
  },
}
