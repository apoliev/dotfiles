-- LSP: mason installs the servers, nvim-lspconfig ships their default
-- configs (`lsp/<name>.lua` on the runtimepath), mason-lspconfig enables
-- them via vim.lsp.enable once installed.
--
-- Servers: ruby-lsp (Ruby/Rails, runs the project's RuboCop addon for lint +
-- format when the bundle has it), gopls (Go), pyright (Python),
-- typescript-language-server (JavaScript/TypeScript), vue_ls (Volar for
-- .vue SFCs, pairs with ts_ls), jsonls (schemas come from schemastore, see
-- plugins/web.lua), bashls (shellcheck diagnostics when installed),
-- lemminx (XML), dockerls + docker_compose_language_service (Docker).
local servers = {
  "ruby_lsp", "gopls", "pyright", "ts_ls",
  "vue_ls", "jsonls", "bashls", "lemminx",
  "dockerls", "docker_compose_language_service",
}

-- lspconfig server name -> mason registry package name
local packages = {
  ruby_lsp = "ruby-lsp",
  gopls = "gopls",
  pyright = "pyright",
  ts_ls = "typescript-language-server",
  vue_ls = "vue-language-server",
  jsonls = "json-lsp", -- mason package for vscode-json-language-server
  bashls = "bash-language-server",
  lemminx = "lemminx",
  dockerls = "dockerfile-language-server",
  docker_compose_language_service = "docker-compose-language-service",
}

local function missing_packages()
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return {}
  end
  local missing = {}
  for _, server in ipairs(servers) do
    local ok_pkg, pkg = pcall(registry.get_package, packages[server])
    if ok_pkg and not pkg:is_installed() then
      table.insert(missing, packages[server])
    end
  end
  return missing
end

-- Install missing servers. `block` waits for completion (headless bootstrap
-- from nvim/install.sh must not quit while installs are still running).
local function install_missing(block)
  local missing = missing_packages()
  if #missing == 0 then
    return
  end
  -- pcall: installer progress output (e.g. `go install` download lines)
  -- surfaces as a vim.cmd error and must never abort startup or the wait
  pcall(vim.cmd, "MasonInstall " .. table.concat(missing, " "))
  if block then
    vim.wait(300000, function()
      return #missing_packages() == 0
    end, 2000)
  end
end

-- Headless-friendly bootstrap: nvim/install.sh calls it with +qa, but it is
-- handy manually after adding a server to the list above.
vim.api.nvim_create_user_command("MasonInstallAll", function()
  install_missing(true)
end, { desc = "Install all configured LSP servers via mason" })

return {
  {
    -- Not lazy: mason's README explicitly recommends against it, and
    -- :MasonInstallAll must exist in headless runs too.
    "mason-org/mason.nvim",
    lazy = false,
    dependencies = {
      "mason-org/mason-lspconfig.nvim",
      "neovim/nvim-lspconfig",
      -- completion capabilities must be in place before the first LSP attach
      "hrsh7th/cmp-nvim-lsp",
    },
    config = function()
      require("mason").setup({})
      require("mason-lspconfig").setup({
        automatic_enable = true, -- enable every installed server
      })

      -- Vue: canonical setup from the vuejs/language-tools wiki. ts_ls loads
      -- the @vue/typescript-plugin (ships inside the mason vue-language-server
      -- package; node resolves the plugin name from that dir's node_modules)
      -- and attaches to .vue buffers, so volar's forwarded `tsserver/request`s
      -- find a TS client on the same buffer and tsserver itself understands
      -- .vue SFCs. vue_ls needs no overrides: recent lspconfig ships the
      -- tsserver/request forwarder, and takeover/hybridMode toggles are gone
      -- in Vue Language Tools v3.
      local vue_plugin = {
        name = "@vue/typescript-plugin",
        location = vim.fn.stdpath("data")
          .. "/mason/packages/vue-language-server/node_modules/@vue/language-server",
        languages = { "vue" },
        configNamespace = "typescript",
      }
      vim.lsp.config("ts_ls", {
        init_options = { plugins = { vue_plugin } },
        filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "vue" },
        on_attach = function(client)
          -- volar >= 3.0.2 provides semantic tokens for .vue itself; silence
          -- the tsserver ones there to avoid doubled highlighting
          if vim.bo.filetype == "vue" then
            client.server_capabilities.semanticTokensProvider.full = false
          end
        end,
      })

      -- nvim-cmp capabilities for every server ("*" = the default overlay)
      vim.lsp.config("*", {
        capabilities = require("cmp_nvim_lsp").default_capabilities(),
      })

      -- The maps the old vim-lsp config had, plus code actions
      vim.api.nvim_create_autocmd("LspAttach", {
        callback = function(args)
          local map = function(lhs, rhs, desc)
            vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = "LSP: " .. desc })
          end
          map("gd", vim.lsp.buf.definition, "go to definition")
          map("gD", vim.lsp.buf.declaration, "go to declaration")
          map("K", vim.lsp.buf.hover, "hover docs")
          map("gr", vim.lsp.buf.references, "references")
          map("<leader>rn", vim.lsp.buf.rename, "rename symbol")
          map("<leader>ca", vim.lsp.buf.code_action, "code action")
        end,
      })

      -- Self-healing: fetch servers that are still missing (fresh machines).
      -- Deferred so the mason config itself always completes cleanly.
      vim.schedule(function()
        install_missing(false)
      end)
    end,
  },
}
