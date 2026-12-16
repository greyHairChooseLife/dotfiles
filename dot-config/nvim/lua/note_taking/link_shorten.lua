-- 긴 bare URL autolink(`<https://...>`) 표시를 최대 80셀로 줄임.
-- render-markdown에 길이 제한 옵션이 없어 자체 conceal 오버레이로 처리.
-- 앞 45자 + … + 뒤 34자. 커서가 있는 줄은 전체 표시.
local M = {}

local MAX_WIDTH = 80
local HEAD_CHARS = 45
local TAIL_CHARS = 34

local ns = vim.api.nvim_create_namespace("markdown_link_shorten")
local state = {} -- buf -> { tick = changedtick, cursor = line }

local function find_long_urls(buf)
    local out = {}
    for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        local s, e, url = line:find("<(%w+://[^%s<>]+)>")
        if url and #url > HEAD_CHARS + TAIL_CHARS + 1 and vim.fn.strdisplaywidth(url) > MAX_WIDTH then
            out[#out + 1] = { row = i, s = s, e = e, url = url }
        end
    end
    return out
end

local function place(buf, item)
    local head = item.url:sub(1, HEAD_CHARS)
    local tail = item.url:sub(-TAIL_CHARS)
    local sc = item.s + #head -- '<' 포함 1-indexed 바이트
    local ec = item.e - #tail - 1
    if ec <= sc then return end
    vim.api.nvim_buf_set_extmark(buf, ns, item.row - 1, sc - 1, {
        end_row = item.row - 1,
        end_col = ec - 1,
        conceal = "",
    })
    vim.api.nvim_buf_set_extmark(buf, ns, item.row - 1, sc - 1, {
        virt_text = { { "…", "RenderMarkdownWebLink" } },
        virt_text_pos = "overlay",
    })
end

local function refresh(buf, force)
    if not vim.api.nvim_buf_is_valid(buf) then return end
    local st = state[buf] or {}
    local tick = vim.api.nvim_buf_get_changedtick(buf)
    local cur = vim.api.nvim_win_get_cursor(0)[1]
    if not force and st.tick == tick and st.cursor == cur then return end
    st.tick, st.cursor = tick, cur
    state[buf] = st
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    if vim.fn.mode():sub(1, 1) ~= "n" or vim.api.nvim_get_current_buf() ~= buf then return end
    for _, item in ipairs(find_long_urls(buf)) do
        if item.row ~= cur then place(buf, item) end
    end
end

function M.attach(buf)
    local group = vim.api.nvim_create_augroup("markdown_link_shorten." .. buf, { clear = true })
    vim.api.nvim_create_autocmd({ "BufWinEnter", "TextChanged", "InsertLeave", "CursorMoved" }, {
        group = group,
        buffer = buf,
        callback = function() vim.schedule(function() refresh(buf, false) end) end,
    })
    vim.api.nvim_create_autocmd("InsertEnter", {
        group = group,
        buffer = buf,
        callback = function()
            if vim.api.nvim_buf_is_valid(buf) then vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
        end,
    })
    vim.schedule(function() refresh(buf, true) end)
end

return M
