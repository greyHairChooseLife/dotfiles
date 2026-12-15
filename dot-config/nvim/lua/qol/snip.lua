local map = vim.keymap.set
local opt = { noremap = true, silent = true }

local function Insert_comment(comment)
    vim.cmd("normal! ^")
    local current_line, indent_level = unpack(vim.api.nvim_win_get_cursor(0))
    local is_cursor_char_blank = vim.api.nvim_buf_get_lines(0, current_line - 1, current_line, false)[1]:sub(indent_level + 1, indent_level + 1) == " "

    if is_cursor_char_blank then indent_level = indent_level + 1 end
    local indent_word = string.rep(" ", indent_level)

    vim.api.nvim_buf_set_lines(0, current_line - 1, current_line, false, { indent_word })
    vim.api.nvim_put({ comment }, "c", true, false)
    vim.api.nvim_input("<Esc>gccA")
end

map("i", ",,T", function() Insert_comment("TODO:: ") end)
map("i", ",,P", function() Insert_comment("PSEUDO_CODE:: ") end)
map("i", ",,M", function() Insert_comment("MEMO:: ") end)
map("i", ",,W", function() Insert_comment("WARN:: ") end)
map("i", ",,B", function() Insert_comment("BUG:: ") end)
map("i", ",,db", function()
    local comment_text_start = "START_debug:"
    local comment_text_end = "END___debug:"
    Insert_comment(comment_text_start)
    vim.cmd("normal! o")
    Insert_comment(comment_text_end)
    vim.api.nvim_input("<Esc>O<Esc>cc")
end)
map("i", ",,dp", function()
    local date = vim.fn.system('date "+%Y-%m-%d"'):gsub("\n$", "")
    local text = string.format("DEPRECATED:: %s", date)
    Insert_comment(text)
    vim.api.nvim_input("<Esc>o")
end)
