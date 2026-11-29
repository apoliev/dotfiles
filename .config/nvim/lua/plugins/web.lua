-- Web stack extras: JSON schemas for jsonls (package.json, .eslintrc,
-- tsconfig, GitHub workflows, ...) resolved locally by schemastore.
return {
  -- Must be available before jsonls attaches to the first JSON buffer,
  -- hence not lazy-loaded (the plugin itself is tiny).
  {
    "b0o/schemastore.nvim",
    lazy = false,
    config = function()
      -- Deep-merges with the default nvim-lspconfig jsonls config.
      vim.lsp.config("jsonls", {
        settings = {
          json = {
            schemas = require("schemastore").json.schemas(),
            validate = { enable = true },
          },
        },
      })
    end,
  },
}
