-- Markdown: sadece biçimli görünüm (render-markdown), hata/uyarı gösterme
return {
  -- lang.markdown extra'sının eklediği markdownlint-cli2 lint'ini kapat
  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = function(_, opts)
      opts.linters_by_ft = opts.linters_by_ft or {}
      opts.linters_by_ft.markdown = {}
      opts.linters_by_ft["markdown.mdx"] = {}
    end,
  },
  -- marksman LSP gibi diğer kaynaklardan gelen tanıları da markdown buffer'larında gizle
  {
    "LazyVim/LazyVim",
    init = function()
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("markdown_no_diagnostics", { clear = true }),
        pattern = { "markdown", "markdown.mdx" },
        callback = function(ev)
          vim.diagnostic.enable(false, { bufnr = ev.buf })
        end,
      })
    end,
  },
}
