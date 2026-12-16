local utils = require("utils")

-- TODO::
-- 1. 종료 시 relativenumber 하이라이트가 바뀐다.
-- 2. 버퍼 또는 윈도우마다 별도의 상태를 가지는데, 이럼 안된다.
function ShareCursor()
    if vim.o.cursorline then
        vim.o.cursorline = false
        vim.o.cursorcolumn = false
        vim.o.relativenumber = false
    else
        vim.o.cursorline = true
        vim.o.cursorcolumn = true
        vim.o.relativenumber = true
        vim.cmd([[
      highlight CursorColumn guifg=white guibg=#AB82A5
      highlight CursorLine guifg=white guibg=#AB82A5
    ]])
    end
end
vim.cmd("command! ShareCursor lua ShareCursor()")

function HilightSearch()
    local text = utils.get_visual_text()
    if text and #text > 0 then
        vim.cmd("normal! bh")
        -- local pos = vim.api.nvim_win_get_cursor(0)
        -- vim.api.nvim_win_set_cursor(0, { pos[1] - 1, 1 })

        local keys = "/" .. text .. "\n"
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "n", true)
    end
end

local function IsCursorOnEmptySpace()
    -- 현재 커서 위치 가져오기 (1-based index)
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    -- 현재 줄 텍스트 가져오기
    local line = vim.api.nvim_get_current_line()
    -- 커서 위치의 문자 확인
    local char = line:sub(col + 1, col + 1) -- Lua는 1-based, col은 0-based
    return char == " " or char == ""
end

function ToggleHilightSearch()
    if vim.v.hlsearch == 1 then
        vim.cmd("nohlsearch | echon")
    else
        if not IsCursorOnEmptySpace() then
            vim.cmd("normal! viw")
            HilightSearch()
        end
    end
end

function BlinkCursorLine(duration)
    duration = duration or 50 -- 기본값 50ms
    vim.cmd("highlight CursorLine guibg=#ffff00")
    vim.wo.cursorline = true
    vim.defer_fn(function()
        local palette = require("UI.palette").get()
        local restore = vim.bo.filetype == "NvimTree" and palette.bg_note or palette.bg_cursorline
        vim.cmd("highlight CursorLine guibg=" .. restore)
        if vim.bo.filetype ~= "NvimTree" then vim.wo.cursorline = false end
    end, duration)
end

function ReloadLayout(force)
    local _, restore = utils.get_window_preserver()

    if force then require("UI.modules.window_size").unfixAllWindows() end

    local win_count_curr_tab = #vim.api.nvim_tabpage_list_wins(0)
    local is_tree_open = require("utils").tree:is_visible()

    if win_count_curr_tab == 1 and is_tree_open then
        require("nvim-tree.api").tree.reload()
        return
    end

    -- 공통
    vim.cmd("wincmd = | echon")

    -- check nvim-tree
    if is_tree_open then NvimTreeResetUI() end

    if utils.is_filetype_open("aerial") then
        vim.cmd("AerialToggle")
        vim.cmd("AerialToggle")
    end

    restore()
end

function SearchWithBrowser()
    local selected = utils.get_visual_text()
    if selected == "" then
        print("No text selected!")
        return
    end

    local encoded_text = utils.url_encode(selected)
    local search_url = "--app=https://www.google.com/search?q=" .. encoded_text

    vim.fn.system("brave " .. search_url)

    -- 이런것도 가능하다. xdg-open으로 열기!
    -- vim.ui.open(search_url2)
end

function RemoveTrailingWhitespace()
    local pos = vim.api.nvim_win_get_cursor(0)
    vim.cmd([[%s/\s\+$//e]])
    vim.api.nvim_win_set_cursor(0, pos)
end

function Insert_console_log()
    local log_message = "console.log();"
    local current_pos = vim.api.nvim_win_get_cursor(0)
    vim.api.nvim_put({ log_message }, "c", true, true)
    vim.api.nvim_win_set_cursor(0, { current_pos[1], current_pos[2] + #log_message - 2 })
end

function Insert_console_log_Visual()
    local file_path = vim.fn.expand("%:~:.") -- 상대경로
    local line_number = vim.fn.line(".")

    local selected_text = utils.get_visual_text()
    local log_message = string.format("console.log('At: %s: %d\\n', '%s: ', %s);", file_path, line_number, selected_text, selected_text)

    vim.api.nvim_put({ log_message }, "l", true, true)
    vim.api.nvim_input("k")
end

function UpdateCommandWindowHistory()
    vim.fn.histdel("cmd", -1)
    for i = 1, vim.fn.line("$") do
        local cmd = vim.fn.getline(i)
        if cmd ~= "" then -- 빈 줄은 무시
            vim.fn.histadd("cmd", cmd)
        end
    end
    print("Command-line history updated.")
end

-->>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
-- Shell command insdie Vim Buffer
-->>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>

-- 전용 결과 버퍼. 우측 윈도우에 계속 덮어쓴다. 누적 추가 없음
local run_result_bufnr = nil

---@param cmd string 실행할 셸 명령 한 줄
---@return string[] 출력 라인 (ANSI 제거됨)
local function exec_shell(cmd)
    local result = vim.system({ "bash", "-ic", cmd }, { text = true }):wait()
    local out = (result.stdout or ""):gsub("\27%[[0-9;]*[mK]", "")
    return vim.split(out:gsub("\n$", ""), "\n", { plain = true })
end

---visual 선택을 명령 라인 배열로 반환. char는 선택 구간만, line은 통째 라인, block은 컬럼 슬라이스
---@return string[] 선택된 명령 라인들
---@return integer 선택 끝 라인
local function get_visual_selection()
    local m = vim.fn.mode()
    local vmode, s, e
    if m == "v" or m == "V" or m == "\22" then
        -- 매핑 실행 중에는 아직 visual 상태. '< '> 마크는 비어있고 v/. 에 실시간 선택이 있음
        vmode = m
        s = vim.fn.getpos("v")
        e = vim.fn.getpos(".")
    else
        vmode = vim.fn.visualmode()
        if vmode == "" then vmode = "V" end
        s = vim.fn.getpos("'<")
        e = vim.fn.getpos("'>")
    end
    local sline, scol = s[2], s[3]
    local eline, ecol = e[2], e[3]
    if sline > eline or (sline == eline and scol > ecol) then
        sline, eline = eline, sline
        scol, ecol = ecol, scol
    end
    local buf_lines = vim.api.nvim_buf_get_lines(0, sline - 1, eline, false)
    if vmode == "\22" then -- visual block: 선택된 컬럼만 실행
        for i, line in ipairs(buf_lines) do
            buf_lines[i] = line:sub(scol, ecol)
        end
    elseif vmode == "v" then -- charwise: 선택 구간만 실행
        if #buf_lines == 1 then
            buf_lines[1] = buf_lines[1]:sub(scol, ecol)
        else
            buf_lines[1] = buf_lines[1]:sub(scol)
            buf_lines[#buf_lines] = buf_lines[#buf_lines]:sub(1, ecol)
        end
    end
    -- 선택 유지를 원치 않으므로 visual 종료. 값은 위에서 이미 확보함
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
    return buf_lines, eline
end

---@param body_lines string[] 결과 버퍼에 덮어쓸 내용
local function show_result_right(body_lines)
    local current_win = vim.api.nvim_get_current_win()
    local target_win = nil
    if run_result_bufnr and vim.api.nvim_buf_is_valid(run_result_bufnr) then
        for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.api.nvim_win_get_buf(win) == run_result_bufnr then
                target_win = win
                break
            end
        end
    end
    if not target_win then
        vim.cmd("wincmd l")
        target_win = vim.api.nvim_get_current_win()
        if target_win == current_win then vim.cmd("vert belowright new") end
        target_win = vim.api.nvim_get_current_win()
        if not (run_result_bufnr and vim.api.nvim_buf_is_valid(run_result_bufnr)) then
            run_result_bufnr = vim.api.nvim_create_buf(false, true)
        end
        vim.api.nvim_win_set_buf(target_win, run_result_bufnr)
        vim.api.nvim_set_current_win(current_win)
    end
    vim.bo[run_result_bufnr].modifiable = true
    vim.api.nvim_buf_set_lines(run_result_bufnr, 0, -1, false, body_lines)
    vim.bo[run_result_bufnr].modifiable = false
end

---@param opt? { selected?: boolean }
function RunBufferToRight(opt)
    opt = opt or {}
    local cmds
    if opt.selected then
        cmds = get_visual_selection()
    else
        cmds = { vim.api.nvim_get_current_line() } -- normal: 커서 라인만 실행
    end
    local time = vim.fn.strftime("%T")
    local out = { "==========================", "===== time: " .. time .. " =====", "==========================" }
    for _, line in ipairs(cmds) do
        if line:match("%S") then -- 빈 줄 무시
            out[#out + 1] = line
            for _, oline in ipairs(exec_shell(line)) do
                out[#out + 1] = oline
            end
            out[#out + 1] = ""
        end
    end
    show_result_right(out)
end

-- 선택(visual) 또는 커서 라인(normal)을 하나의 명령으로 실행하고 그 아래에 결과 삽입
function RunBufferUnderline()
    local lines, eline
    local m = vim.fn.mode()
    if m == "v" or m == "V" or m == "\22" then
        lines, eline = get_visual_selection()
    else
        lines = { vim.api.nvim_get_current_line() } -- normal: 커서 라인만 실행
        eline = vim.fn.line(".")
    end
    local cmd = table.concat(lines, "\n")
    if cmd:gsub("%s", "") == "" then
        vim.notify("Empty selection", vim.log.levels.WARN)
        return
    end
    local output = exec_shell(cmd)
    vim.api.nvim_win_set_cursor(0, { eline, 0 })
    vim.api.nvim_put(output, "l", true, true)
end
--<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<

-->>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
-- Quickfix
-->>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
function QF_ToggleList() -- Quickfix list toggle 함수 정의
    -- Quickfix 창이 열려있는지 확인
    local is_open = false
    for _, win in pairs(vim.fn.getwininfo()) do
        if win.quickfix == 1 then
            is_open = true
            break
        end
    end

    if is_open then
        vim.cmd("cclose")
    else
        vim.cmd("copen | wincmd p")
    end
end

function QF_RemoveItem(number, stop_auto_open) -- Quickfix 항목 제거 함수 정의
    local curqfidx = (number or vim.fn.line(".")) - 1
    local qfall = vim.fn.getqflist()
    if #qfall == 1 then
        vim.fn.setqflist({}, "r")
        vim.api.nvim_command("cclose")
        vim.notify("Quickfix clear!", 2, { render = "minimal" })
    else
        table.remove(qfall, curqfidx + 1) -- Lua에서 table 인덱스는 1부터 시작함에 주의
        vim.fn.setqflist(qfall, "r")
        if not stop_auto_open then
            if curqfidx < #qfall then
                vim.api.nvim_command(tostring(curqfidx) .. "cfirst")
            else
                vim.api.nvim_command(tostring(#qfall) .. "cfirst")
            end
        end
        if #qfall == 0 then
            vim.api.nvim_command("cclose")
            vim.notify("Quickfix clear!", 2, { render = "minimal" })
        else
            vim.api.nvim_command("copen")
        end
    end
end

function QF_ClearList() -- Quickfix list clear all 함수 정의
    vim.fn.setqflist({}, "r")
    vim.api.nvim_command("cclose")
    vim.api.nvim_echo({ { "Quickfix list cleared", "MoreMsg" } }, false, {})
end

function QF_MoveNext() -- Quickfix 리스트 순환 이동
    local qf_list = vim.fn.getqflist()
    if #qf_list == 0 then
        -- Notify("List is empty", 3, { title = "Quickfix" })
        return
    end -- Quickfix 리스트가 비어있는 경우 아무 동작도 하지 않음
    local qf_info = vim.fn.getqflist({ idx = 0 })
    local qf_index = qf_info.idx
    if qf_index == #qf_list then
        vim.cmd("cfirst")
    else
        vim.cmd("cnext")
    end
    vim.cmd("wincmd p")
end

function QF_MovePrev()
    local qf_list = vim.fn.getqflist()
    if #qf_list == 0 then
        -- Notify("List is empty", 3, { title = "Quickfix" })
        return
    end -- Quickfix 리스트가 비어있는 경우 아무 동작도 하지 않음
    local qf_info = vim.fn.getqflist({ idx = 0 })
    local qf_index = qf_info.idx
    if qf_index == 1 then
        vim.cmd("clast")
    else
        vim.cmd("cprev")
    end
    vim.cmd("wincmd p")
end

function QF_append()
    vim.notify("Added to QuickFix")
    vim.cmd("caddexpr printf('%s:%d:%s', expand('%'), line('.'), getline('.'))")
end

function QF_prev()
    -- if quickfix is empty, do nothing
    if #vim.fn.getqflist() == 0 then return end
    -- if first quickfix item, move to last
    if vim.fn.getqflist({ idx = 0 }).idx == 1 then
        vim.cmd("clast")
    else
        vim.cmd("cprev")
    end
    -- Print the current index and total
    local current_idx = vim.fn.getqflist({ idx = 0 }).idx
    local total = #vim.fn.getqflist()
    print(string.format("qf: %d/%d", current_idx, total))
end

function QF_next()
    -- if quickfix is empty, do nothing
    if #vim.fn.getqflist() == 0 then return end

    -- if last quickfix item, move to first
    if vim.fn.getqflist({ idx = 0 }).idx == #vim.fn.getqflist() then
        vim.cmd("cfirst")
    else
        vim.cmd("cnext")
    end

    -- Print the current index and total
    local current_idx = vim.fn.getqflist({ idx = 0 }).idx
    local total = #vim.fn.getqflist()
    print(string.format("qf: %d/%d", current_idx, total))
end
--<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<

-- 검색 결과가 존재하는지 확인하여, 없더라도 에러가 발생하지 않도록 한다.
function Safe_search(direction)
    local prev_cursor = vim.api.nvim_win_get_cursor(0) -- 현재 커서 위치 저장
    local success, _ = pcall(function() vim.cmd("normal! " .. direction) end) -- 검색 실행

    if success then
        vim.cmd("normal! zz") -- 화면 중앙 정렬
        -- vim.cmd("match Search /\\%#\\zs\\k\\+/") -- 검색 결과 강조
        -- vim.defer_fn(function()
        -- 	vim.cmd("match none")
        -- end, 300) -- 0.3초 후 강조 해제
    else
        vim.api.nvim_win_set_cursor(0, prev_cursor) -- 실패 시 커서 원위치
    end
end

---Format the selected JSON text using the 'jq' command line tool
---Replaces the current visual selection with properly formatted JSON
---
---Requirements:
--- - 'jq' must be installed on the system
--- - Text must be selected in visual mode
--- - Selected text must be valid JSON
---
---@return nil
---@error Will show error notification if JSON is invalid or jq fails
function Format_json_with_jq()
    if vim.fn.executable("jq") ~= 1 then
        vim.notify("jq not found", vim.log.levels.ERROR)
        return
    end
    local start_line = vim.fn.line("'<")
    local end_line = vim.fn.line("'>")
    local text = table.concat(vim.api.nvim_buf_get_lines(0, start_line - 1, end_line, false), "\n")
    local result = vim.system({ "jq", "." }, { stdin = text, text = true }):wait()
    if result.code ~= 0 then
        vim.notify("jq failed: " .. ((result.stderr or ""):gsub("\n$", "")), vim.log.levels.ERROR)
        return
    end
    -- jq 성공했을 때만 교체. 원자성 보장, 임시 파일 없음
    local formatted = (result.stdout or ""):gsub("\n$", "")
    vim.api.nvim_buf_set_lines(0, start_line - 1, end_line, false, vim.split(formatted, "\n", { plain = true }))
    vim.notify("Formatted JSON with jq", vim.log.levels.INFO)
end

---@param opt? { selected?: boolean }
---@param opt? { selected?: boolean, cmd?: string }
function RunBufferToTerminalRight(opt)
    opt = opt or {}
    local cmd
    if opt.cmd then
        cmd = opt.cmd -- 직접 지정 (palette 등에서 호출)
    else
        local lines
        if opt.selected then
            lines = get_visual_selection()
        else
            lines = { vim.api.nvim_get_current_line() } -- normal: 커서 라인만 실행
        end
        cmd = table.concat(lines, "\n")
    end
    if cmd:gsub("%s", "") == "" then
        vim.notify("Empty selection", vim.log.levels.WARN)
        return
    end
    local current_win = vim.api.nvim_get_current_win()
    vim.cmd("vert belowright new")
    local win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_get_current_buf()
    local job = vim.fn.jobstart({ vim.o.shell }, { term = true })
    if job <= 0 then
        vim.notify("Failed to start terminal", vim.log.levels.ERROR)
        pcall(vim.api.nvim_win_close, win, true)
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
        if vim.api.nvim_win_is_valid(current_win) then vim.api.nvim_set_current_win(current_win) end
        return
    end
    vim.bo[buf].filetype = "terminal"
    ApplyTerminalWindow(win)
    -- 프롬프트가 찍힌 뒤에 전송. 바로 보내면 입력이 최상단에 고아로 남음
    vim.wait(1500, function()
        if not vim.api.nvim_buf_is_valid(buf) then return true end
        for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
            if l:gsub("%s", "") ~= "" then return true end
        end
        return false
    end, 20)
    vim.api.nvim_chan_send(job, cmd .. "\r")
    vim.api.nvim_set_current_win(current_win)
    vim.cmd("stopinsert")
end
