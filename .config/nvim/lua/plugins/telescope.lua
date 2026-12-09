-- Telescope: fuzzy finder (fzf-native for speed, built with make)
return {
  "nvim-telescope/telescope.nvim",
  dependencies = {
    "nvim-lua/plenary.nvim",
    { "nvim-telescope/telescope-fzf-native.nvim", build = "make" },
  },
  keys = {
    -- the same maps the old fzf.vim config had
    { "<C-p>", function() require("telescope.builtin").find_files() end, desc = "Find files" },
    {
      "<C-w>f",
      mode = { "n", "v" },
      function()
        local opts
        if vim.fn.mode():find("^[vV\22]") then
          local text = table.concat(
            vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos(".")), "\n")
          vim.api.nvim_feedkeys(
            vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
          opts = { default_text = text }
        end
        require("telescope.builtin").live_grep(opts)
      end,
      desc = "Live grep",
    },
    { "<leader>fb", function() require("telescope.builtin").buffers() end, desc = "Buffers" },
    { "<leader>fh", function() require("telescope.builtin").help_tags() end, desc = "Help tags" },
  },
  config = function()
    local telescope = require("telescope")
    telescope.setup({
      defaults = {
        path_display = { "truncate" },
      },
    })
    telescope.load_extension("fzf")
  end,
}
