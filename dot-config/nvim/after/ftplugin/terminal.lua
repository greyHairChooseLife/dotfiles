vim.cmd("startinsert")

-- window look, winbar, highlights are applied by builtin_terminal/function.lua
-- keymap
vim.keymap.set("n", "cc", [[i<C-u>]], { buffer = true })
vim.keymap.set("n", "<C-r>", RenameCurrentTerminal, { buffer = true })
-- NEW WINDOW & TAB
vim.keymap.set("t", "<A-x>", "<Cmd>rightbelow new<CR>", { buffer = true })
vim.keymap.set("t", "<A-v>", "<Cmd>vnew<CR>", { buffer = true })
vim.keymap.set("t", "<A-t>", NewTab, { buffer = true })
vim.keymap.set("t", "<A-r>", RenameCurrentTab, { buffer = true })
vim.keymap.set("t", "<A-C-]>", MoveTabRight, { buffer = true })
vim.keymap.set("t", "<A-C-[>", MoveTabLeft, { buffer = true })
-- FOCUS TABS: normal mode only (global mappings)
-- MOVE WINDOW PtSITION
vim.keymap.set("t", "<A-H>", "<Cmd>WinShift left<CR>", { buffer = true })
vim.keymap.set("t", "<A-J>", "<Cmd>WinShift down<CR>", { buffer = true })
vim.keymap.set("t", "<A-K>", "<Cmd>WinShift up<CR>", { buffer = true })
vim.keymap.set("t", "<A-L>", "<Cmd>WinShift right<CR>", { buffer = true })
vim.keymap.set("t", ",mt", "<C-w>T", { buffer = true }) -- move window to tab
vim.keymap.set("t", ",st", "<Cmd>sp<CR><C-w>T", { buffer = true }) -- copy window to tab
-- WINDOW RESIZEt
vim.keymap.set("t", "<A-Left>", "<Cmd>vertical resize -2<CR>", { buffer = true })
vim.keymap.set("t", "<A-Right>", "<Cmd>vertical resize +2<CR>", { buffer = true })
vim.keymap.set("t", "<A-Down>", "<Cmd>horizontal resize -2<CR>", { buffer = true })
vim.keymap.set("t", "<A-Up>", "<Cmd>horizontal resize +2<CR>", { buffer = true })
-- WINDOW RESIZEtHARD
vim.keymap.set("t", "<A-S-Left>", "<Cmd>vertical resize -8<CR>", { buffer = true })
vim.keymap.set("t", "<A-S-Right>", "<Cmd>vertical resize +8<CR>", { buffer = true })
vim.keymap.set("t", "<A-S-Down>", "<Cmd>horizontal resize -8<CR>", { buffer = true })
vim.keymap.set("t", "<A-S-Up>", "<Cmd>horizontal resize +8<CR>", { buffer = true })
