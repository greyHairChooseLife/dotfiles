local M = {}

local state = {
    win = nil,
    buf = nil,
    path = nil,
}

local MIN_WIDTH = 100
local MAX_WIDTH = 160
local MIN_HEIGHT = 12
local MAX_HEIGHT = 40

local WINHL = table.concat({
    "Normal:NvimTreePreviewNormal",
    "NormalNC:NvimTreePreviewNormal",
    "FloatBorder:NvimTreePreviewBorder",
    "EndOfBuffer:NvimTreePreviewNormal",
    "FoldColumn:NvimTreePreviewNormal",
    "SignColumn:NvimTreePreviewNormal",
}, ",")

local function close()
    if state.win and vim.api.nvim_win_is_valid(state.win) then
        vim.api.nvim_win_close(state.win, true)
    end
    if state.buf and vim.api.nvim_buf_is_valid(state.buf) then
        vim.api.nvim_buf_delete(state.buf, { force = true })
    end
    state.win, state.buf, state.path = nil, nil, nil
end

local function fill_buf(buf, path)
    vim.bo[buf].modifiable = true
    local ok, lines = pcall(vim.fn.readfile, path)
    if not ok then lines = { "Could not read file: " .. path } end
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    local ft = vim.filetype.match({ filename = path })
    vim.bo[buf].filetype = ft or ""
    vim.bo[buf].modifiable = false
end

local function build_buf(path)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    fill_buf(buf, path)
    return buf
end

local function geometry(tree_win)
    local tree_pos = vim.api.nvim_win_get_position(tree_win)
    local tree_width = vim.api.nvim_win_get_width(tree_win)
    local tree_right = tree_pos[2] + tree_width
    local remaining = vim.o.columns - tree_right

    local height = math.floor(vim.o.lines * 0.6)
    height = math.max(MIN_HEIGHT, math.min(height, MAX_HEIGHT))
    height = math.min(height, math.max(5, vim.o.lines - vim.o.cmdheight - 3))

    local width, col
    if remaining <= 0 then
        -- nvim-tree가 화면 전체 너비를 차지할 때는 좌측에서 50칸 위치에 배치
        width = math.floor(vim.o.columns * 0.4)
        width = math.max(MIN_WIDTH, math.min(width, MAX_WIDTH))
        col = math.min(50, math.max(1, vim.o.columns - 12))
        width = math.min(width, math.max(10, vim.o.columns - col - 2))
    else
        -- tree 오른쪽 끝에 border가 붙도록 해서 1칸 padding 효과
        col = tree_right + 1
        width = math.floor(remaining * 0.4)
        width = math.max(MIN_WIDTH, math.min(width, MAX_WIDTH))
        width = math.min(width, math.max(10, vim.o.columns - col - 2))
    end

    local cursor = vim.api.nvim_win_get_cursor(tree_win)
    local pos = vim.fn.screenpos(tree_win, cursor[1], 1)
    local cursor_row = (pos and pos.row and pos.row > 0) and (pos.row - 1) or 1
    local max_row = math.max(1, vim.o.lines - vim.o.cmdheight - height - 2)

    return {
        row = math.max(1, math.min(cursor_row, max_row)),
        col = col,
        width = width,
        height = height,
    }
end

local function apply_window_options(win)
    vim.api.nvim_set_option_value("winhighlight", WINHL, { win = win })
    vim.api.nvim_set_option_value("foldcolumn", "1", { win = win })
    vim.api.nvim_set_option_value("foldmethod", "manual", { win = win })
    vim.api.nvim_set_option_value("foldenable", false, { win = win })
end

local function find_tree_window(tree_bufnr)
    local cur = vim.api.nvim_get_current_win()
    if vim.api.nvim_win_get_buf(cur) == tree_bufnr then return cur end
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_config(win).relative == "" and vim.api.nvim_win_get_buf(win) == tree_bufnr then
            return win
        end
    end
end

local function update(tree_bufnr)
    if not (state.win and vim.api.nvim_win_is_valid(state.win)) then return end
    if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then return end

    local node = require("nvim-tree.api").tree.get_node_under_cursor()
    if not node or node.type ~= "file" then return end

    local tree_win = find_tree_window(tree_bufnr)
    if not tree_win then return end

    local path = node.absolute_path
    if path ~= state.path then
        fill_buf(state.buf, path)
        state.path = path
    end

    local g = geometry(tree_win)
    vim.api.nvim_win_set_config(state.win, {
        relative = "editor",
        row = g.row,
        col = g.col,
        width = g.width,
        height = g.height,
    })
end

function M.setup(bufnr)
    local group = vim.api.nvim_create_augroup("NvimTreePreview_" .. bufnr, { clear = true })
    vim.api.nvim_create_autocmd("CursorMoved", {
        group = group,
        buffer = bufnr,
        callback = function() update(bufnr) end,
    })
    vim.api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buffer = bufnr,
        callback = close,
    })
end

function M.toggle(node, tree_bufnr)
    if state.win and vim.api.nvim_win_is_valid(state.win) then
        close()
        return
    end

    if not node or node.type ~= "file" then return end

    close()

    local tree_win = find_tree_window(tree_bufnr)
    if not tree_win then return end

    local path = node.absolute_path
    local buf = build_buf(path)
    local g = geometry(tree_win)
    local win = vim.api.nvim_open_win(buf, false, {
        relative = "editor",
        row = g.row,
        col = g.col,
        width = g.width,
        height = g.height,
        border = "rounded",
        style = "minimal",
        focusable = false,
        zindex = 40,
    })
    apply_window_options(win)
    state.win, state.buf, state.path = win, buf, path
end

return M
