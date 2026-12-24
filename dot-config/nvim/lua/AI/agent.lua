-- pi agent in the internal terminal. Replaces codecompanion.nvim.
-- Reference protocol (see dot-pi/agent/extensions/nvim-context.ts):
--   #buffer{nr} whole buffer, #buffer{nr}:{line}, #buffer{nr}:{s}-{e}, #tab{id}

local AGENT_NAME = "Term: agent"

-- The diagnostics prompt pairs with the nvim_read_diagnostics tool
-- in dot-pi/agent/extensions/nvim-context.ts, like #buffer/#tab refs above.
local registered_prompts = {
    "Explain it for beginner",
    "Explain it for intermediate",
    "Improve readability",
    "Add short, concise comment for intent",
    "Explain the LSP diagnostics on the selected lines concisely",
}

-- terminal rename은 cwd 기준 절대경로로 저장되므로 basename으로 비교
local function find_agent_buf()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if
            vim.api.nvim_buf_is_valid(buf)
            and vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t") == AGENT_NAME
        then
            return buf
        end
    end
    return nil
end

local function agent_alive(buf)
    local job = buf and vim.b[buf].terminal_job_id
    if not job or job <= 0 then return false end
    return vim.fn.jobwait({ job }, 0)[1] == -1
end

local function spawn_agent()
    local cur = vim.api.nvim_get_current_win()
    vim.cmd("vert belowright new")
    local win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_get_current_buf()
    vim.b[buf].term_no_auto_name = true
    local job = vim.fn.jobstart({ "pi-bolt", "--name", "editor-based" }, { term = true })
    if job <= 0 then
        vim.notify("Failed to start pi agent", vim.log.levels.ERROR)
        pcall(vim.api.nvim_win_close, win, true)
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
        if vim.api.nvim_win_is_valid(cur) then vim.api.nvim_set_current_win(cur) end
        return nil
    end
    local oldname = vim.api.nvim_buf_get_name(buf)
    pcall(vim.api.nvim_buf_set_name, buf, AGENT_NAME)
    -- rename은 구 term:// 이름을 빈 ghost 버퍼로 남김. job 없는 쪽만 정리
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if
            b ~= buf
            and vim.api.nvim_buf_get_name(b) == oldname
            and not vim.api.nvim_buf_is_loaded(b)
        then
            pcall(vim.api.nvim_buf_delete, b, { force = true })
        end
    end
    vim.bo[buf].filetype = "terminal"
    ApplyTerminalWindow(win)
    vim.api.nvim_set_current_win(cur)
    vim.cmd("stopinsert")
    return buf
end

local function ensure_agent_buf()
    local buf = find_agent_buf()
    if buf then
        if agent_alive(buf) then return buf end
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
    return spawn_agent()
end

-- pi TUI가 켜진 뒤에 입력. 바로 보내면 최상단에 고아로 남음
local function wait_agent_ready(buf)
    vim.wait(3000, function()
        if not vim.api.nvim_buf_is_valid(buf) then return true end
        for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
            if l:gsub("%s", "") ~= "" then return true end
        end
        return false
    end, 20)
end

local function send_to_agent(text, submit)
    local buf = ensure_agent_buf()
    if not buf then return false end
    wait_agent_ready(buf)
    local job = vim.b[buf].terminal_job_id
    if not job or job <= 0 then return false end
    vim.api.nvim_chan_send(job, text .. (submit and "\r" or " "))
    return true
end

local function agent_win()
    local buf = find_agent_buf()
    if not buf then return nil end
    for _, w in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_get_buf(w) == buf then return w end
    end
    return nil
end

function AgentToggle()
    local buf = find_agent_buf()
    if buf and agent_alive(buf) then
        local cur = vim.api.nvim_get_current_win()
        if vim.api.nvim_win_get_buf(cur) == buf then
            if require("utils").is_last_window() then return end
            vim.api.nvim_win_close(cur, false)
            return
        end
        if agent_win() then
            vim.api.nvim_win_close(agent_win(), false)
            return
        end
        reveal_agent()
        return
    end
    -- fresh spawn (or dead replace): spawn leaves its window open
    if buf then pcall(vim.api.nvim_buf_delete, buf, { force = true }) end
    spawn_agent()
end

-- show without focusing. no-op when already visible or no live agent.
local function reveal_agent()
    local buf = find_agent_buf()
    if not buf or not agent_alive(buf) then return false end
    if agent_win() then return true end
    local cur = vim.api.nvim_get_current_win()
    vim.cmd("vert belowright sbuffer " .. buf)
    if vim.api.nvim_win_is_valid(cur) then vim.api.nvim_set_current_win(cur) end
    vim.cmd("stopinsert")
    return true
end

function AgentFocus()
    local buf = ensure_agent_buf()
    if not buf then return end
    local w = agent_win()
    if w then
        vim.api.nvim_set_current_win(w)
    else
        vim.cmd("vert belowright sbuffer " .. buf)
    end
    vim.cmd("startinsert")
end

local function visual_range()
    local m = vim.fn.mode()
    local s, e
    if m == "v" or m == "V" or m == "\22" then
        s = vim.fn.getpos("v")[2]
        e = vim.fn.getpos(".")[2]
    else
        s = vim.fn.getpos("'<")[2]
        e = vim.fn.getpos("'>")[2]
    end
    if s > e then
        s, e = e, s
    end
    return s, e
end

local function buf_ref(bufnr, selected)
    if not selected then return string.format("#buffer%d", bufnr) end
    local s, e = visual_range()
    if s == e then return string.format("#buffer%d:%d", bufnr, s) end
    return string.format("#buffer%d:%d-%d", bufnr, s, e)
end

function AgentAdd(opt)
    opt = opt or {}
    local ref = buf_ref(vim.api.nvim_get_current_buf(), opt.selected)
    if send_to_agent(ref, false) then vim.notify("added '" .. ref .. "' to agent", vim.log.levels.INFO) end
end

local function tab_file_buffers(tabid)
    local bufs, seen = {}, {}
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tabid)) do
        local b = vim.api.nvim_win_get_buf(w)
        if not seen[b] and vim.api.nvim_buf_is_valid(b) then
            seen[b] = true
            if vim.bo[b].buftype == "" and vim.api.nvim_buf_get_name(b) ~= "" then bufs[#bufs + 1] = b end
        end
    end
    return bufs
end

function AgentAddTab(tabid)
    tabid = tabid or vim.api.nvim_get_current_tabpage()
    local bufs = tab_file_buffers(tabid)
    if #bufs == 0 then
        vim.notify("No file buffers in tab", vim.log.levels.WARN)
        return
    end
    local ref = string.format("#tab%d", tabid)
    if send_to_agent(ref, false) then
        vim.notify(string.format("added tab (%d buffers) to agent", #bufs), vim.log.levels.INFO)
    end
end

function AgentRun()
    local ref = buf_ref(vim.api.nvim_get_current_buf(), true)
    vim.ui.select(registered_prompts, { prompt = "Run with prompt:" }, function(choice)
        if not choice then return end
        if send_to_agent(ref .. " " .. choice, true) then
            AgentFocus()
            vim.notify("sent to agent: " .. choice, vim.log.levels.INFO)
        end
    end)
end
