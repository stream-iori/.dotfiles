-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
--
--
local map = vim.keymap.set

-- Keep split resizing under the window prefix to avoid system shortcut conflicts.
for _, key in ipairs({ "<C-Up>", "<C-Down>", "<C-Left>", "<C-Right>" }) do
  pcall(vim.keymap.del, "n", key)
end
map("n", "<leader>w<lt>", "<cmd>vertical resize -2<cr>", { desc = "Decrease Window Width" })
map("n", "<leader>w>", "<cmd>vertical resize +2<cr>", { desc = "Increase Window Width" })
map("n", "<leader>w-", "<cmd>resize -2<cr>", { desc = "Decrease Window Height" })
map("n", "<leader>w+", "<cmd>resize +2<cr>", { desc = "Increase Window Height" })

-- Use the jump list for all everyday navigation returns, including LSP jumps.
map("n", "<C-t>", "<C-o>", { desc = "Back to Previous Location" })

local selection = require("config.text-selection")
map("n", "S", selection.expand, { desc = "Expand Structural Selection" })
map({ "n", "x" }, "<C-Space>", selection.expand, { desc = "Expand Structural Selection" })
map("x", "<BS>", selection.shrink, { desc = "Shrink Structural Selection" })

local reference = require("config.copy-reference")
map("n", "<leader>fy", reference.copy_symbol, { desc = "Copy Reference" })
map("n", "<leader>fY", reference.copy_path, { desc = "Copy File or Dependency Path" })
