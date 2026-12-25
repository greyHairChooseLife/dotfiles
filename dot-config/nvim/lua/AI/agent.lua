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

local function agent_alive(buf)
    local job = buf and vim.b[buf].terminal_job_id
    if not job or job <= 0 then return false end
    return vim.fn.jobwait({ job }, 0)[1] == -1
end

local function read_proc(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

-- 터미널 잡 본인이나 그 자손 프로세스 중 pi-bolt가 떠 있는지 본다.
-- 쉘을 거쳐 `pi-bolt`를 켠 일반 터미널 버퍼도 잡아내기 위해서다.
local function pid_runs_pi_bolt(pid, seen, depth)
    if not pid or pid <= 0 or seen[pid] or depth > 8 then return false end
    seen[pid] = true
    local cmd = read_proc("/proc/" .. pid .. "/cmdline")
    if cmd and cmd:find("pi-bolt", 1, true) then return true end
    local children = read_proc("/proc/" .. pid .. "/task/" .. pid .. "/children") or ""
    for child in children:gmatch("%d+") do
        if pid_runs_pi_bolt(tonumber(child), seen, depth + 1) then return true end
    end
    return false
end

local function buf_runs_pi_bolt(buf)
    local job = vim.b[buf].terminal_job_id
    if not job or job <= 0 then return false end
    local pid = vim.fn.jobpid(job)
    if not pid or pid <= 0 then return false end
    return pid_runs_pi_bolt(pid, {}, 0)
end

-- 에이전트 버퍼 찾기. 우선순위: 현재 탭의 pi-bolt 터ми널 > 현재 탭의 이름 일치 버퍼
-- > 마지막으로 쓴 에이전트 > 다른 탭의 pi-bolt 터미널 > 이름 일치 버퍼.
-- 이름 일치는 spawn 경로의 폴백이다.
-- terminal rename은 cwd 기준 절대경로로 저장되므로 basename으로 비교한다.
local last_agent_buf = nil
local function find_agent_buf()
    local cur_tab_wins = vim.api.nvim_tabpage_list_wins(0)
    local function in_current_tab(buf)
        for _, w in ipairs(cur_tab_wins) do
            if vim.api.nvim_win_get_buf(w) == buf then return true end
        end
        return false
    end
    local named_current, pi_anywhere, named_anywhere = nil, nil, nil
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(buf) and agent_alive(buf) then
            local named = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t") == AGENT_NAME
            local pi = buf_runs_pi_bolt(buf)
            if pi and in_current_tab(buf) then
                last_agent_buf = buf
                return buf
            end
            if named and not named_current and in_current_tab(buf) then named_current = buf end
            if pi and not pi_anywhere then pi_anywhere = buf end
            if named and not named_anywhere then named_anywhere = buf end
        end
    end
    local anywhere = pi_anywhere or named_anywhere
    if last_agent_buf and vim.api.nvim_buf_is_valid(last_agent_buf) and agent_alive(last_agent_buf) then
        local last_named =
            vim.fn.fnamemodify(vim.api.nvim_buf_get_name(last_agent_buf), ":t") == AGENT_NAME
        if last_named or buf_runs_pi_bolt(last_agent_buf) then anywhere = last_agent_buf end
    end
    local result = named_current or anywhere
    if result then last_agent_buf = result end
    return result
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
    if buf then return buf end
    -- 죽은 이름 일치 버퍼가 남으면 spawn의 rename이 실패하므로 정리한다
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if
            vim.api.nvim_buf_is_valid(b)
            and vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t") == AGENT_NAME
            and not agent_alive(b)
        then
            pcall(vim.api.nvim_buf_delete, b, { force = true })
        end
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

-- 현재 탭에서 에이전트 버퍼를 보여주는 창들. 다른 탭의 창은 세지 않는다.
-- 같은 버퍼는 탭마다 동시에 떠 있을 수 있고, 보이기 판정은 현재 탭 기준이다.
local function agent_wins(buf)
    local wins = {}
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_buf(w) == buf then wins[#wins + 1] = w end
    end
    return wins
end

-- show without focusing. no-op when already visible in current tab or no live agent.
local function reveal_agent(buf)
    if not buf or not agent_alive(buf) then return false end
    if #agent_wins(buf) > 0 then return true end
    local cur = vim.api.nvim_get_current_win()
    vim.cmd("vert belowright sbuffer " .. buf)
    if vim.api.nvim_win_is_valid(cur) then vim.api.nvim_set_current_win(cur) end
    vim.cmd("stopinsert")
    return true
end

function AgentToggle()
    local buf = find_agent_buf()
    if not buf then
        -- fresh spawn (or dead replace): spawn leaves its window open
        ensure_agent_buf()
        return
    end
    local wins = agent_wins(buf)
    if #wins == 0 then
        reveal_agent(buf)
        return
    end
    -- 현재 탭에 보이는 에이전트 창만 닫는다. 다른 탭의 같은 버퍼는 건드리지 않는다.
    -- 마지막 탭의 마지막 창까지 닫으면 에디터가 종료되므로 막는다.
    if #wins >= #vim.api.nvim_tabpage_list_wins(0) and #vim.api.nvim_list_tabpages() == 1 then
        vim.notify("Cannot close the agent: it is the only window", vim.log.levels.WARN)
        return
    end
    for _, w in ipairs(wins) do
        if vim.api.nvim_win_is_valid(w) then pcall(vim.api.nvim_win_close, w, false) end
    end
end

function AgentFocus()
    local buf = ensure_agent_buf()
    if not buf then return end
    local w = agent_wins(buf)[1]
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

-- 탭 레퍼런스 대상: 일반 버퍼와 help 버퍼. 이름 없는 버퍼(diff 중인 무명 버퍼 등)도 포함한다.
-- 터미널과 NvimTree 같은 UI성 nofile 버퍼는 제외한다. 특수 버퍼 하나를 보내려면
-- #buffer로 직접 추가하면 된다(AgentAdd에는 buftype 제한이 없다).
local function tab_buffers(tabid)
    local bufs, seen = {}, {}
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tabid)) do
        local b = vim.api.nvim_win_get_buf(w)
        if not seen[b] and vim.api.nvim_buf_is_valid(b) then
            seen[b] = true
            local bt = vim.bo[b].buftype
            if bt == "" or bt == "help" then bufs[#bufs + 1] = b end
        end
    end
    return bufs
end

function AgentAddTab(tabid)
    tabid = tabid or vim.api.nvim_get_current_tabpage()
    local bufs = tab_buffers(tabid)
    if #bufs == 0 then
        vim.notify("No buffers in tab", vim.log.levels.WARN)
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
