-- MEMO:: nice reference
-- https://www.youtube.com/watch?v=ooTcnx066Do

local map = vim.keymap.set

map({ "n", "v" }, "<C-t>", NewTermInCurrentWindow)
map({ "n", "v", "t" }, "<C-\\><C-\\>", ToggleFloatTerm)
