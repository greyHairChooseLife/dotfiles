-- MEMO:: nice reference
-- https://www.youtube.com/watch?v=ooTcnx066Do

local map = vim.keymap.set

map({ "n", "v" }, "<C-t>", NewTermInCurrentWindow)
map({ "n", "v" }, "<C-\\><C-\\>", ToggleFloatTerm)
-- Terminal mode uses TermCtrlBackslash: the 70ms 'timeoutlen' there would
-- make the two-key chord unreachable between human key presses.
map("t", "<C-\\>", TermCtrlBackslash)
