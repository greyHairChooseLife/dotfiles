local utils = require("utils")

local NAME_PREFIX = "Term: "
-- terminal winbar: 4-cell gutter padding (3 number digits + 1 gap), then the
-- terminal name chip, then the Normal mode label at the right edge. The picker
-- preview keeps it empty. Normal mode uses the orange variants: the name chip
-- gets an orange background and the line numbers turn orange (the mode label
-- itself is orange in both strings, but empty outside Normal mode).
local TERMINAL_WINBAR = "%#TermWinBar#    %#TermWinBarName#  %{v:lua.TerminalDisplayName()}  %#TermWinBar#%=%#TermModeLabel#%{v:lua.TerminalModeLabel()}  "
local TERMINAL_WINBAR_NORMAL = "%#TermWinBar#    %#TermWinBarNameNormal#  %{v:lua.TerminalDisplayName()}  %#TermWinBar#%=%#TermModeLabel#%{v:lua.TerminalModeLabel()}  "
local TERM_WINHIGHLIGHT = "Normal:TerminalNormal,NormalNC:TerminalNormal,NormalFloat:TerminalNormal,FoldColumn:TerminalSignColumn,SignColumn:TerminalSignColumn,EndOfBuffer:TerminalEOB,LineNr:TerminalLineNr,CursorLineNr:TerminalLineNr,FloatBorder:TerminalFloatBorder"
local TERM_SIGNCOLUMN = "no"
local TERM_NUMBER = true
local TERM_RELATIVENUMBER = false
local TERM_NUMBERWIDTH = 4
local TERM_STATUSCOLUMN = "%#TerminalLineNr#%{v:lua.TerminalLineNumber()}"
local TERM_STATUSCOLUMN_NORMAL = "%#TerminalLineNrNormal#%{v:lua.TerminalLineNumber()}"

local augroup = vim.api.nvim_create_augroup("BuiltinTerminal", { clear = true })

-- vim.wo assignment updates the global value for window-local options in this
-- Neovim build, so set the window-local value explicitly
local function set_local(win, name, value)
    vim.api.nvim_set_option_value(name, value, { win = win, scope = "local" })
end

-- Normal mode in a terminal window is Terminal-Normal (`nt`/`ntT`); plain `n`
-- covers winbar evaluation for inactive terminal windows from a normal buffer.
local function in_normal_mode()
    local mode = vim.api.nvim_get_mode().mode
    return mode == "n" or mode:sub(1, 2) == "nt"
end

local function is_terminal_winbar(value)
    return value == TERMINAL_WINBAR or value == TERMINAL_WINBAR_NORMAL
end

local function is_terminal_statuscolumn(value)
    return value == TERM_STATUSCOLUMN or value == TERM_STATUSCOLUMN_NORMAL
end

local function terminal_statuscolumn()
    return in_normal_mode() and TERM_STATUSCOLUMN_NORMAL or TERM_STATUSCOLUMN
end

local function terminal_winbar(win)
    if vim.w[win].snacks_picker_preview then
        return ""
    end
    return in_normal_mode() and TERMINAL_WINBAR_NORMAL or TERMINAL_WINBAR
end

local function buf_basename(buf)
    return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
end

local function term_name(buf)
    local name = buf_basename(buf)
    if name:sub(1, #NAME_PREFIX) == NAME_PREFIX then
        return name
    end
end

function IsTermBuffer(buf)
    buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
    return vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal" and term_name(buf) ~= nil
end

local function find_buf_by_name(name)
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(buf) and buf_basename(buf) == name then
            return buf
        end
    end
end

local function next_term_name()
    for i = 1, 999 do
        local name = NAME_PREFIX .. i
        if not find_buf_by_name(name) then
            return name
        end
    end
end

local function job_alive(buf)
    local id = vim.b[buf].terminal_job_id
    if not id then
        return false
    end
    -- jobpid() throws E900 once the channel is gone
    local ok, pid = pcall(vim.fn.jobpid, id)
    return ok and pid ~= 0
end

function TerminalJobAlive(buf)
    buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
    return vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal" and job_alive(buf)
end

local function proc_stat_fields(pid)
    local fd = vim.uv.fs_open("/proc/" .. pid .. "/stat", "r", 0)
    if not fd then
        return nil
    end
    local data = vim.uv.fs_read(fd, 4096, 0)
    vim.uv.fs_close(fd)
    if not data then
        return nil
    end
    local rest = data:match("%)%s+(.*)$")
    if not rest then
        return nil
    end
    return vim.split(rest, "%s+")
end

-- /proc files report size 0, so read a fixed window instead of fstat().size
local function proc_args(pid)
    local fd = vim.uv.fs_open("/proc/" .. pid .. "/cmdline", "r", 0)
    if not fd then
        return nil
    end
    local data = vim.uv.fs_read(fd, 4096, 0)
    vim.uv.fs_close(fd)
    if not data or data == "" then
        return nil
    end
    return vim.split((data:gsub("%z+$", "")), "%z")
end

-- Only a bare shell (`:term`) counts as a named terminal. Commands such as
-- `bash -c ...` (fzf pickers) stay unnamed so they do not enter the
-- `Term: ` buffer set.
local function is_plain_shell_args(args)
    if not args or #args ~= 1 then
        return false
    end
    local base = vim.fn.fnamemodify((args[1]:gsub("^-", "")), ":t")
    local known = { sh = true, bash = true, zsh = true, fish = true, dash = true, ksh = true }
    return known[base] == true or base == vim.fn.fnamemodify((vim.o.shell:gsub("^-", "")), ":t")
end

-- True when the terminal job cannot be closed without losing work.
-- A bare shell is busy only when a foreground process group other than the
-- shell owns the tty; an idle shell prompt has tpgid == shell pgrp.
-- A non-shell job launched directly with jobstart {term=true} (pi-bolt,
-- yazi) is its own foreground application: tpgid == its pgrp both while
-- busy and while waiting for prompt input, so it always counts as running.
function TerminalJobRunning(buf)
    buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
    if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "terminal" then
        return false
    end
    local id = vim.b[buf].terminal_job_id
    if not id then
        return false
    end
    local ok, pid = pcall(vim.fn.jobpid, id)
    if not ok or pid == 0 then
        return false
    end
    local args = proc_args(pid)
    if args and not is_plain_shell_args(args) then
        return true
    end
    local fields = proc_stat_fields(pid)
    if not fields or #fields < 6 then
        return false
    end
    local pgrp, tpgid = fields[3], fields[6]
    return tpgid ~= "0" and tpgid ~= pgrp
end

local function proc_args_of(buf)
    local id = vim.b[buf] and vim.b[buf].terminal_job_id
    if not id then
        return nil
    end
    local ok, pid = pcall(vim.fn.jobpid, id)
    if not ok or pid == 0 then
        return nil
    end
    return proc_args(pid)
end

-- /proc is not always ready when TermOpen fires, so retry briefly until the
-- command line is readable.
local function auto_name(buf, attempt)
    attempt = attempt or 0
    if not vim.api.nvim_buf_is_valid(buf) or vim.b[buf].term_no_auto_name then
        return
    end
    if vim.bo[buf].buftype ~= "terminal" then
        return
    end
    local named = term_name(buf)
    if named and vim.bo[buf].filetype == "terminal" then
        return
    end
    local args = proc_args_of(buf)
    if not args or not is_plain_shell_args(args) then
        -- before exec, /proc/<pid>/cmdline may still show the parent nvim
        -- command line, so keep retrying briefly instead of giving up
        if attempt < 25 then
            vim.defer_fn(function() auto_name(buf, attempt + 1) end, 20)
        end
        return
    end
    if not named then
        pcall(vim.api.nvim_buf_set_name, buf, next_term_name())
    end
    if vim.bo[buf].filetype == "" then
        vim.bo[buf].filetype = "terminal"
    end
end

function TerminalDisplayName()
    local buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].buftype ~= "terminal" then
        return ""
    end
    local name = term_name(buf)
    if name then
        return name
    end
    local title = vim.b[buf].term_title
    if title and title ~= "" then
        return title
    end
    -- default terminal names look like "term://cwd//1234:bash"
    return (buf_basename(buf):gsub("^%d+:", ""))
end

-- Right-aligned winbar label, shown only when the terminal window is in Normal
-- mode (`n` outside a terminal, `nt`/`ntT` in Terminal-Normal mode).
function TerminalModeLabel()
    if in_normal_mode() then
        return "- Normal mode -"
    end
    return ""
end

-- Fixed 4-cell number column: 3 right-aligned digits + 1 gap, wrap past 999
function TerminalLineNumber()
    local n = vim.v.lnum
    if n > 999 then
        n = n % 1000
    end
    return string.format("%3d ", n)
end

local function inherited_or(value, terminal_value, global_value)
    if value == terminal_value and global_value ~= terminal_value then
        return global_value
    end
    return value
end

local function save_terminal_window_state(win)
    if vim.w[win].builtin_terminal_saved then
        return
    end
    -- Values equal to the terminal look may be inherited from the terminal
    -- window this window was split from, so fall back to the global default.
    local winhighlight = vim.wo[win].winhighlight
    if winhighlight == TERM_WINHIGHLIGHT or winhighlight:find("StatusLineTerm", 1, true) then
        winhighlight = ""
    end
    local winbar = vim.wo[win].winbar
    if is_terminal_winbar(winbar) then
        winbar = ""
    end
    local statuscolumn = vim.wo[win].statuscolumn
    if is_terminal_statuscolumn(statuscolumn) then
        statuscolumn = vim.go.statuscolumn
    end
    vim.w[win].builtin_terminal_saved = {
        winhighlight = winhighlight,
        winbar = winbar,
        applied_winbar = terminal_winbar(win),
        signcolumn = inherited_or(vim.wo[win].signcolumn, TERM_SIGNCOLUMN, vim.go.signcolumn),
        number = inherited_or(vim.wo[win].number, TERM_NUMBER, vim.go.number),
        relativenumber = inherited_or(vim.wo[win].relativenumber, TERM_RELATIVENUMBER, vim.go.relativenumber),
        numberwidth = inherited_or(vim.wo[win].numberwidth, TERM_NUMBERWIDTH, vim.go.numberwidth),
        statuscolumn = statuscolumn,
    }
end

local function restore_terminal_window(win)
    local saved = vim.w[win].builtin_terminal_saved
    if not saved then
        -- a new window split from a terminal can inherit a subset of its
        -- window-local options; statuscolumn is the reliable signature
        local terminalish = vim.wo[win].winhighlight == TERM_WINHIGHLIGHT
            or is_terminal_winbar(vim.wo[win].winbar)
            or is_terminal_statuscolumn(vim.wo[win].statuscolumn)
        if not terminalish then
            return
        end
        if vim.wo[win].winhighlight == TERM_WINHIGHLIGHT then
            set_local(win, "winhighlight", "")
        end
        if is_terminal_winbar(vim.wo[win].winbar) then
            set_local(win, "winbar", "")
        end
        if vim.wo[win].signcolumn == TERM_SIGNCOLUMN then
            set_local(win, "signcolumn", vim.go.signcolumn)
        end
        if vim.wo[win].number == TERM_NUMBER then
            set_local(win, "number", vim.go.number)
        end
        if vim.wo[win].relativenumber == TERM_RELATIVENUMBER and vim.go.relativenumber ~= TERM_RELATIVENUMBER then
            set_local(win, "relativenumber", vim.go.relativenumber)
        end
        if vim.wo[win].numberwidth == TERM_NUMBERWIDTH then
            set_local(win, "numberwidth", vim.go.numberwidth)
        end
        if is_terminal_statuscolumn(vim.wo[win].statuscolumn) then
            set_local(win, "statuscolumn", vim.go.statuscolumn)
        end
        return
    end
    vim.w[win].builtin_terminal_saved = nil
    if not vim.api.nvim_win_is_valid(win) then
        return
    end
    if vim.wo[win].winhighlight == TERM_WINHIGHLIGHT then
        set_local(win, "winhighlight", saved.winhighlight)
    end
    if vim.wo[win].winbar == saved.applied_winbar or is_terminal_winbar(vim.wo[win].winbar) then
        set_local(win, "winbar", saved.winbar)
    end
    if vim.wo[win].signcolumn == TERM_SIGNCOLUMN then
        set_local(win, "signcolumn", saved.signcolumn)
    end
    if vim.wo[win].number == TERM_NUMBER then
        set_local(win, "number", saved.number)
    end
    if vim.wo[win].relativenumber == TERM_RELATIVENUMBER then
        set_local(win, "relativenumber", saved.relativenumber)
    end
    if vim.wo[win].numberwidth == TERM_NUMBERWIDTH then
        set_local(win, "numberwidth", saved.numberwidth)
    end
    if is_terminal_statuscolumn(vim.wo[win].statuscolumn) then
        set_local(win, "statuscolumn", saved.statuscolumn)
    end
end

-- Window-local options stick to the window when it switches to another buffer,
-- so the terminal look is applied per window and reverted when the window
-- leaves terminal buffers.
function ApplyTerminalWindow(win)
    win = (win == nil or win == 0) and vim.api.nvim_get_current_win() or win
    if not vim.api.nvim_win_is_valid(win) then
        return
    end
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].buftype ~= "terminal" then
        return
    end
    save_terminal_window_state(win)
    set_local(win, "number", true)
    set_local(win, "relativenumber", false)
    set_local(win, "numberwidth", TERM_NUMBERWIDTH)
    set_local(win, "signcolumn", TERM_SIGNCOLUMN)
    set_local(win, "statuscolumn", terminal_statuscolumn())
    set_local(win, "winhighlight", TERM_WINHIGHLIGHT)
    set_local(win, "winbar", terminal_winbar(win))
end

local function refresh_terminal_window(win)
    win = (win == nil or win == 0) and vim.api.nvim_get_current_win() or win
    if not vim.api.nvim_win_is_valid(win) then
        return
    end
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].buftype == "terminal" then
        ApplyTerminalWindow(win)
    else
        restore_terminal_window(win)
    end
end

local function windows_showing(buf)
    local out = {}
    for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_get_buf(win) == buf then
            out[#out + 1] = win
        end
    end
    return out
end

vim.api.nvim_create_autocmd("TermOpen", {
    group = augroup,
    callback = function(ev)
        auto_name(ev.buf, 0)
        -- cover every terminal buffer, including unnamed ones without ft=terminal
        vim.keymap.set("n", "<Tab>", function() TermNavigate("next") end, { buffer = ev.buf })
        vim.keymap.set("n", "<S-Tab>", function() TermNavigate("prev") end, { buffer = ev.buf })
        -- terminal startup can overwrite window-local options set during TermOpen
        vim.schedule(function()
            if not vim.api.nvim_buf_is_valid(ev.buf) then
                return
            end
            for _, win in ipairs(windows_showing(ev.buf)) do
                refresh_terminal_window(win)
            end
        end)
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    group = augroup,
    pattern = "terminal",
    callback = function(ev)
        for _, win in ipairs(windows_showing(ev.buf)) do
            ApplyTerminalWindow(win)
        end
    end,
})

-- 'timeoutlen' is global-only and Terminal mode mappings (jk/kj to leave
-- Terminal mode) use it, not 'ttimeoutlen'. Lower it only while Terminal mode
-- is active so typing a lone j or k does not wait the full timeout.
local saved_timeoutlen
vim.api.nvim_create_autocmd("TermEnter", {
    group = augroup,
    callback = function()
        saved_timeoutlen = vim.o.timeoutlen
        vim.o.timeoutlen = 70
    end,
})

vim.api.nvim_create_autocmd("TermLeave", {
    group = augroup,
    callback = function()
        if saved_timeoutlen then
            vim.o.timeoutlen = saved_timeoutlen
            saved_timeoutlen = nil
        end
    end,
})

vim.api.nvim_create_autocmd("ModeChanged", {
    group = augroup,
    callback = function()
        if vim.bo.buftype == "terminal" then
            -- re-apply so winbar/statuscolumn pick the new mode's variant
            ApplyTerminalWindow(0)
        end
    end,
})

local function refresh_buffer_windows(ev)
    for _, win in ipairs(windows_showing(ev.buf)) do
        refresh_terminal_window(win)
    end
end

local function refresh_terminal_windows_later(buf)
    if vim.bo[buf].buftype ~= "terminal" then
        return
    end
    vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "terminal" then
            return
        end
        for _, win in ipairs(windows_showing(buf)) do
            refresh_terminal_window(win)
        end
    end)
end

vim.api.nvim_create_autocmd("BufWinEnter", {
    group = augroup,
    callback = function(ev)
        refresh_buffer_windows(ev)
        refresh_terminal_windows_later(ev.buf)
    end,
})

vim.api.nvim_create_autocmd("BufEnter", {
    group = augroup,
    callback = refresh_buffer_windows,
})

vim.api.nvim_create_autocmd("BufWinLeave", {
    group = augroup,
    callback = function(ev)
        if vim.bo[ev.buf].buftype ~= "terminal" then
            return
        end
        local win = vim.api.nvim_get_current_win()
        if vim.api.nvim_win_get_buf(win) == ev.buf then
            restore_terminal_window(win)
        end
    end,
})

vim.api.nvim_create_autocmd("WinEnter", {
    group = augroup,
    callback = function() refresh_terminal_window(0) end,
})

local function prompt_rename(buf, on_done)
    local current = term_name(buf)
    local default = current and current:sub(#NAME_PREFIX + 1) or ""
    Snacks.input.input({
        prompt = "Term name",
        default = default,
    }, function(value)
        if value and value ~= "" then
            value = vim.trim((value:gsub("^Term:%s*", "")))
            if value == "" or value:find("/", 1, true) then
                vim.notify("Invalid terminal name", vim.log.levels.WARN)
            else
                local new_name = NAME_PREFIX .. value
                local existing = find_buf_by_name(new_name)
                if existing and existing ~= buf then
                    vim.notify("Terminal name already exists: " .. new_name, vim.log.levels.WARN)
                else
                    local ok, err = pcall(vim.api.nvim_buf_set_name, buf, new_name)
                    if not ok then
                        vim.notify("Rename failed: " .. tostring(err), vim.log.levels.ERROR)
                    end
                end
            end
        end
        if on_done then
            on_done()
        end
    end)
end

function RenameCurrentTerminal()
    local buf = vim.api.nvim_get_current_buf()
    if not IsTermBuffer(buf) then
        vim.notify("Current buffer is not a named terminal", vim.log.levels.WARN)
        return
    end
    prompt_rename(buf)
end

function NewTermInCurrentWindow()
    vim.cmd("term")
end

local float_win

function TermNavigate(direction)
    local terms = {}
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if
            vim.api.nvim_buf_is_valid(buf)
            and vim.api.nvim_buf_is_loaded(buf)
            and vim.bo[buf].buflisted
            and IsTermBuffer(buf)
        then
            terms[#terms + 1] = buf
        end
    end
    if #terms == 0 then
        return
    end

    local current_win = vim.api.nvim_get_current_win()
    local current = vim.api.nvim_get_current_buf()
    local idx = 0
    for i, buf in ipairs(terms) do
        if buf == current then
            idx = i
            break
        end
    end
    if idx == 0 then
        idx = direction == "prev" and 1 or #terms
    end

    -- in the float window, replace its buffer even when the target
    -- terminal is also visible in a split underneath
    local is_float = float_win ~= nil and vim.api.nvim_win_is_valid(float_win) and current_win == float_win
    local step = direction == "prev" and -1 or 1
    for _ = 1, #terms do
        idx = ((idx - 1 + step) % #terms) + 1
        local buf = terms[idx]
        local visible = false
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            if win ~= current_win and vim.api.nvim_win_get_buf(win) == buf then
                visible = true
                break
            end
        end
        if not visible or is_float then
            vim.api.nvim_win_set_buf(current_win, buf)
            utils.print_in_time("  Term .. [" .. idx .. "/" .. #terms .. "]", 1.5)
            return
        end
    end
end

local float_last_buf

local function float_config()
    local cols, lines = vim.o.columns, vim.o.lines
    local width = math.min(cols, math.max(80, cols - 20))
    local height = math.min(lines, math.max(20, lines - 10))
    return {
        relative = "editor",
        width = width,
        height = height,
        col = math.floor((cols - width) / 2),
        row = math.floor((lines - height) / 2),
        style = "minimal",
        border = "rounded",
    }
end

local function is_live_term_buffer(buf)
    if not buf then
        return false
    end
    return vim.api.nvim_buf_is_valid(buf)
        and vim.api.nvim_buf_is_loaded(buf)
        and vim.bo[buf].buflisted
        and IsTermBuffer(buf)
        and job_alive(buf)
end

local function next_live_term_after(buf)
    local terms = {}
    for _, term in ipairs(vim.api.nvim_list_bufs()) do
        if is_live_term_buffer(term) then
            terms[#terms + 1] = term
        end
    end
    if #terms == 0 then
        return
    end
    table.sort(terms)
    if buf then
        for _, term in ipairs(terms) do
            if term > buf then
                return term
            end
        end
    end
    return terms[1]
end

local function close_float()
    if float_win and vim.api.nvim_win_is_valid(float_win) then
        local buf = vim.api.nvim_win_get_buf(float_win)
        if IsTermBuffer(buf) then
            float_last_buf = buf
        end
        vim.cmd.stopinsert()
        vim.api.nvim_win_close(float_win, false)
    end
    float_win = nil
end

local function spawn_float()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buflisted = true
    local win = vim.api.nvim_open_win(buf, true, float_config())
    local job = vim.fn.jobstart({ vim.o.shell }, { term = true })
    if job <= 0 then
        vim.notify("Failed to start terminal", vim.log.levels.ERROR)
        vim.api.nvim_win_close(win, true)
        vim.api.nvim_buf_delete(buf, { force = true })
        return
    end
    if vim.bo[buf].filetype == "" then
        vim.bo[buf].filetype = "terminal"
    end
    ApplyTerminalWindow(win)
    vim.api.nvim_create_autocmd("TermClose", {
        group = augroup,
        buffer = buf,
        once = true,
        callback = function()
            if float_win and vim.api.nvim_win_is_valid(float_win) and vim.api.nvim_win_get_buf(float_win) == buf then
                float_last_buf = buf
                vim.api.nvim_win_close(float_win, false)
                float_win = nil
            end
        end,
    })
    vim.cmd.startinsert()
    return buf, win
end

local function track_float_buffer()
    if not (float_win and vim.api.nvim_win_is_valid(float_win)) then
        return
    end
    if vim.api.nvim_get_current_win() ~= float_win then
        return
    end
    local buf = vim.api.nvim_get_current_buf()
    if IsTermBuffer(buf) then
        float_last_buf = buf
    end
end

vim.api.nvim_create_autocmd({ "BufWinEnter", "BufEnter", "WinEnter" }, {
    group = augroup,
    callback = track_float_buffer,
})

function ToggleFloatTerm()
    if float_win and vim.api.nvim_win_is_valid(float_win) then
        close_float()
        return
    end
    float_win = nil
    local target = is_live_term_buffer(float_last_buf) and float_last_buf or next_live_term_after(float_last_buf)
    if target then
        float_win = vim.api.nvim_open_win(target, true, float_config())
        float_last_buf = target
        ApplyTerminalWindow(float_win)
        vim.cmd.startinsert()
    else
        local buf, win = spawn_float()
        if buf then
            float_last_buf = buf
            float_win = win
        end
    end
end

-- Terminal-mode handler for a lone `<C-\>`. 'timeoutlen' is 70ms in Terminal
-- mode (TermEnter, for `jk`/`kj`), so a `<C-\><C-\>` chord mapping times out
-- between human key presses and the keys leak to the job. Read the second
-- key directly instead, mirroring the built-in `<C-\><C-n>` chord: `<C-n>`
-- leaves Terminal mode, `<C-\>` toggles the float (closing it when pressed
-- inside the float, without killing the terminal buffer), and anything
-- else is sent to the job together with the first `<C-\>`.
function TermCtrlBackslash()
    local key = vim.fn.getchar()
    -- in Terminal mode getchar() returns internal keycodes (e.g. "\128\4\\"
    -- for <C-\>), so compare the readable notation instead of byte values
    local keys = type(key) == "number" and vim.fn.nr2char(key) or key
    local notation = vim.fn.keytrans(keys)
    if notation == "<C-N>" then
        vim.cmd.stopinsert()
    elseif notation == "<C-Bslash>" then
        ToggleFloatTerm()
    else
        local literal = vim.api.nvim_replace_termcodes("<C-\\>", true, false, true) .. keys
        vim.api.nvim_feedkeys(literal, "nt", false)
    end
end

-- Run a command (e.g. yazi) in a one-shot float terminal; closing the
-- float on TermClose only, independent of the ToggleFloatTerm shell float.
function OpenFloatWithCommand(cmd)
    local buf = vim.api.nvim_create_buf(false, true)
    local win = vim.api.nvim_open_win(buf, true, float_config())
    local job = vim.fn.jobstart(cmd, { term = true })
    if job <= 0 then
        vim.notify("Failed to start terminal: " .. table.concat(cmd, " "), vim.log.levels.ERROR)
        vim.api.nvim_win_close(win, true)
        vim.api.nvim_buf_delete(buf, { force = true })
        return
    end
    ApplyTerminalWindow(win)
    vim.api.nvim_create_autocmd("TermClose", {
        group = augroup,
        buffer = buf,
        once = true,
        callback = function()
            if vim.api.nvim_win_is_valid(win) then
                vim.api.nvim_win_close(win, false)
            end
        end,
    })
    vim.cmd.startinsert()
end

