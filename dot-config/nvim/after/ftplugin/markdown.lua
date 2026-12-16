-- Markdown custom folding
-- BufWinEnter autocmd 사용 이유:
--   ftplugin 실행 시점에는 BufReadPost autocmd 체인이 아직 진행 중이다.
--   vim.schedule만으로는 nvim-tree 등 플러그인이 창에 버퍼를 표시하면서
--   foldexpr를 전역값으로 재설정하는 경우를 막지 못한다.
--   BufWinEnter는 버퍼가 실제로 창에 표시된 직후 발생하므로
--   어떤 경로(직접 열기, nvim-tree, picker 등)로 열어도 마지막에 실행된다.
--   once = false: split/vsplit/tab 등 새 윈도우에서도 fold 옵션이 설정되어야 함
local ok, err = pcall(require, "note_taking.markdown_fold")
if not ok then vim.notify("markdown_fold load error: " .. tostring(err), vim.log.levels.ERROR) end

local bufnr = vim.api.nvim_get_current_buf()
vim.api.nvim_create_autocmd("BufWinEnter", {
    buffer = bufnr,
    callback = function()
        -- 접기 열 1 + 사인 열 2 = 3칸. 다른 마크다운 창과 같은 폭을 유지하면서
        -- gitsigns 사인을 보이게 한다.
        vim.cmd([[
            setlocal foldmethod=expr
            setlocal foldexpr=v:lua.MarkdownFoldExpr()
            setlocal foldtext=v:lua.MarkdownFoldText()
            setlocal foldlevel=99
            setlocal foldcolumn=1
            setlocal signcolumn=yes
        ]])
    end,
})

local map = vim.keymap.set

vim.opt_local.tabstop = 4
vim.opt_local.shiftwidth = 4
vim.opt_local.softtabstop = 4
vim.opt_local.expandtab = true
vim.opt_local.textwidth = 95
-- BUG:: not working as expected
-- n: 리스트 인식, j: 주석 리더 제거, c: 긴 줄 자동 래핑
vim.opt_local.formatoptions:append("n")
-- 리스트 패턴 설정 (불렛 포인트 및 숫자 리스트 대응)
vim.opt_local.formatlistpat = [[^\s*[-*+]\s\+]]
-- 특정 플러그인이 설정한 formatexpr이 있다면 초기화 (gq가 내장 기능을 쓰도록 함)
vim.opt_local.formatexpr = ""

map({ "n", "v" }, "<Right>", "<Esc>WviWo", { buffer = true })
map({ "n", "v" }, "<Left>", "<Esc>BviWo", { buffer = true })

local function ToggleBracket()
    local cursor_pos = vim.api.nvim_win_get_cursor(0)
    local line_num = cursor_pos[1]
    local col_num = cursor_pos[2]
    local line = vim.api.nvim_get_current_line()

    local unchecked_pattern = "%[% %]"
    local checked_pattern = "%[x%]"
    local canceled_pattern = "%[c%]"
    local td_pattern = "%[!td%]"
    local tdd_pattern = "%[!tdd%]"
    local tdc_pattern = "%[!tdc%]"

    -- 2. 라인에 '[-]'가 있는지 확인
    if string.match(line, unchecked_pattern) then
        line = string.gsub(line, unchecked_pattern, "[x]")
    elseif string.match(line, checked_pattern) then
        line = string.gsub(line, checked_pattern, "[c]")
    elseif string.match(line, canceled_pattern) then
        line = string.gsub(line, canceled_pattern, "[ ]")
    elseif string.match(line, td_pattern) then
        line = string.gsub(line, td_pattern, "[!tdd]")
    elseif string.match(line, tdd_pattern) then
        line = string.gsub(line, tdd_pattern, "[!tdc]")
    elseif string.match(line, tdc_pattern) then
        line = string.gsub(line, tdc_pattern, "[!td]")
    end

    vim.api.nvim_set_current_line(line)
    vim.api.nvim_win_set_cursor(0, { line_num, col_num })
end

map("n", "<Space><Space>", ToggleBracket, { buffer = true })

require("note_taking.link_shorten").attach(vim.api.nvim_get_current_buf())

-- MEMO:: callout/표준 양식은 snippets/markdown.json. render-markdown 표준 방식 확정 시 prefix/body 재조정.
-- ,t ,d ,D는 markdown 전용. 코드 주석 ,,T..는 lua/qol/snip.lua 유지.
map("i", ",t", function()
    vim.api.nvim_put({ "- [ ]   " }, "c", false, true)
end, { noremap = true, silent = true, buffer = true })

map("i", ",d", function()
    local date_text = vim.fn.system('date "+%Y-%m-%d"'):gsub("\n$", "")
    vim.api.nvim_put({ date_text }, "c", false, true)
end, { noremap = true, silent = true, buffer = true })

map("i", ",D", function()
    local days = { Sun = "일", Mon = "월", Tue = "화", Wed = "수", Thu = "목", Fri = "금", Sat = "토" }
    local eng_day = vim.fn.system('date "+%a"'):gsub("\n$", "")
    local kor_day = "(" .. (days[eng_day] or eng_day) .. ")"
    local date_text = vim.fn.system('date "+%Y-%m-%d"'):gsub("\n$", "")
    local time_text = vim.fn.system('date "+%H:%M"'):gsub("\n$", "")
    vim.api.nvim_put({ date_text .. " " .. kor_day .. " " .. time_text }, "c", false, true)
end, { noremap = true, silent = true, buffer = true })

map("v", "<C-b>", ":lua require('note_taking.markdown_surround').bold()<cr>", { buffer = true })
map("v", "<C-i>", ":lua require('note_taking.markdown_surround').italic()<cr>", { buffer = true })
map("v", "<C-c>", ":lua require('note_taking.markdown_surround').cancel()<cr>", { buffer = true })
map("v", "<C-k>", ":lua require('note_taking.markdown_surround').link()<cr>", { buffer = true })
map("v", "<C-e>", ":lua require('note_taking.markdown_surround').code()<cr>", { buffer = true })

map("n", "<CR>", "<cmd>RenderMarkdown buf_toggle<CR>", { buffer = true })

-- 다음/이전 마크다운 링크로 이동 ([text](url) 또는 [[wikilink]] 패턴)
map("n", "<C-n>", function() vim.fn.search("]\\s*(\\|\\[\\[", "sW") end, { buffer = true })
map("n", "<C-p>", function() vim.fn.search("]\\s*(\\|\\[\\[", "sbW") end, { buffer = true })
