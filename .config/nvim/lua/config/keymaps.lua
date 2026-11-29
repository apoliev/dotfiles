-- Global keymaps. LSP maps are buffer-local (plugins/lsp.lua); telescope,
-- the file tree and the TODO list load on their keys in their plugin specs.
local map = vim.keymap.set

-- Jump back through the jumplist (gd/gD/gr push onto it). This must NOT be a
-- `remap` alias to <C-o>: neo-tree rebinds <C-o> to its toggle when it
-- lazy-loads, and the alias then starts toggling the tree (it did). Instead
-- feed the builtin key with noremap — mappings cannot hijack it, and the
-- queued key executes as soon as the mapping returns. <C-i>/<Tab> stay the
-- native "jump forward".
map("n", "<C-t>", function()
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-o>", true, false, true), "n", false)
end, { desc = "Jump back (jumplist)" })

-- nvim 0.12: the menu that <RightMouse> opens is the classic PopUp.* menu
-- (Inspect, Go to definition, Diagnostics, Cut/Copy/Paste, Select All). Shift
-- +F10 is the Windows "context menu" shortcut: feed the mouse event so the
-- same menu opens at the cursor. `:emenu PopUp.` lists items directly.
map({ "n", "v" }, "<S-F10>", function()
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<RightMouse>", true, false, true), "n", false)
end, { desc = "Context menu (PopUp)" })

map("n", "<Esc>", "<cmd>nohlsearch<cr>", { desc = "Clear search highlight" })

-- Diagnostics (VSCode "Problems")
map("n", "]d", function() vim.diagnostic.jump({ count = 1, float = true }) end,
  { desc = "Next diagnostic" })
map("n", "[d", function() vim.diagnostic.jump({ count = -1, float = true }) end,
  { desc = "Previous diagnostic" })
map("n", "<leader>d", vim.diagnostic.open_float, { desc = "Diagnostic details" })
