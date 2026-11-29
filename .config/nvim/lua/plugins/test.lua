-- Test runner: neotest with rspec (Rails specs via `bundle exec rspec`)
-- and vitest (Vue/Vite projects) adapters.
return {
  {
    "nvim-neotest/neotest",
    -- The adapters parse test files through treesitter, which this config
    -- only ships on nvim >= 0.12 (see plugins/treesitter.lua).
    enabled = function()
      return vim.fn.has("nvim-0.12") == 1
    end,
    event = "VeryLazy",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-neotest/nvim-nio", -- required by neotest's async core
      "nvim-treesitter/nvim-treesitter",
      "olimorris/neotest-rspec",
      "marilari88/neotest-vitest",
    },
    keys = {
      { "<leader>tt", function() require("neotest").run.run() end, desc = "Test: nearest" },
      { "<leader>tf", function() require("neotest").run.run(vim.fn.expand("%")) end, desc = "Test: file" },
      { "<leader>ts", function() require("neotest").summary.toggle() end, desc = "Test: summary" },
      { "<leader>to", function() require("neotest").output.open({ enter = true }) end, desc = "Test: output" },
    },
    -- The adapters must not be required in the spec itself: lazy parses
    -- specs before dependencies are cloned, and the require would abort
    -- loading this file entirely. Returning them from a function defers
    -- it to neotest's setup, when the adapters are already available.
    opts = function()
      return {
        adapters = {
          require("neotest-rspec"),
          require("neotest-vitest"),
        },
      }
    end,
  },
}
