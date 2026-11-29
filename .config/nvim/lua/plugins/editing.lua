-- Editing quality-of-life: surround operations and harpoon file slots.
return {
  -- ys/cs/ds for tags, quotes and brackets (ERB/Slim/HTML editing)
  {
    "kylechui/nvim-surround",
    event = "VeryLazy",
    opts = {},
  },

  -- harpoon2: pin the few files of the current work slice (routes ->
  -- model -> controller -> view) and jump between slots from anywhere.
  -- <leader>h does not collide with the gitsigns maps (hs/hr/hp/hb).
  {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    event = "VeryLazy",
    dependencies = { "nvim-lua/plenary.nvim" },
    keys = {
      { "<leader>ha", function() require("harpoon"):list():add() end, desc = "Harpoon: add file" },
      { "<leader>he", function()
          local harpoon = require("harpoon")
          harpoon.ui:toggle_quick_menu(harpoon:list())
        end, desc = "Harpoon: menu" },
      { "<leader>h1", function() require("harpoon"):list():select(1) end, desc = "Harpoon: slot 1" },
      { "<leader>h2", function() require("harpoon"):list():select(2) end, desc = "Harpoon: slot 2" },
      { "<leader>h3", function() require("harpoon"):list():select(3) end, desc = "Harpoon: slot 3" },
      { "<leader>h4", function() require("harpoon"):list():select(4) end, desc = "Harpoon: slot 4" },
    },
    opts = {
      settings = {
        save_on_toggle = true,
      },
    },
  },
}
