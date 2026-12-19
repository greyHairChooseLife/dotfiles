local M = {}

local LOG_LIMIT = 256
local namespace = vim.api.nvim_create_namespace("GitFugitivePushedSection")
local remembered_toggle = {}
local git_cache = {}

vim.api.nvim_set_hl(0, "FugitivePushedOff", { fg = 0x8b95bb, default = true })
vim.api.nvim_set_hl(0, "FugitivePushedMismatch", { fg = 0xff3000, bold = true, default = true })
vim.api.nvim_set_hl(0, "FugitivePushedMismatchOff", { fg = 0xdb4b4b, default = true })

local function git_lines(repo, args)
    local cmd = { "git", "-C", repo, "--no-optional-locks" }
    vim.list_extend(cmd, args)
    local result = vim.system(cmd, { text = true }):wait()
    if result.code ~= 0 then return nil end
    local lines = {}
    for line in (result.stdout or ""):gmatch("[^\r\n]+") do
        lines[#lines + 1] = line
    end
    return lines
end

local function first_line(out)
    if out and out[1] and out[1] ~= "" then return out[1] end
    return nil
end

local function ref_name(repo, ref)
    local name = first_line(git_lines(repo, { "rev-parse", "--abbrev-ref", ref }))
    if not name or name == "HEAD" then return nil end
    return name
end

local function fetch_log(repo, range_args)
    local args = { "log", "--no-decorate", "--format=%h %s", "-n", tostring(LOG_LIMIT) }
    vim.list_extend(args, range_args)
    local commits = {}
    for _, line in ipairs(git_lines(repo, args) or {}) do
        if line ~= "" then commits[#commits + 1] = line end
    end
    return commits
end

local function status_repo(buf)
    local ok, work_tree = pcall(vim.fn.FugitiveWorkTree, buf)
    if ok and work_tree and work_tree ~= "" then return work_tree end
    local stat = vim.b[buf].fugitive_status
    if stat and stat.work_tree and stat.work_tree ~= "" then return stat.work_tree end
    return nil
end

local function resolve_target(repo)
    local push_ref = ref_name(repo, "@{push}")
    local upstream_ref = ref_name(repo, "@{upstream}")

    if push_ref then
        return {
            label = "Pushed to " .. push_ref,
            range_args = { push_ref },
            default_show = false,
            mismatch = push_ref ~= upstream_ref,
            kind = "pushed",
            detached = false,
        }
    end
    if upstream_ref then
        return {
            label = "Pushed to " .. upstream_ref,
            range_args = { upstream_ref },
            default_show = false,
            mismatch = false,
            kind = "pushed",
            detached = false,
        }
    end

    local head = ref_name(repo, "HEAD")
    return {
        label = "Commits (local)",
        range_args = { "HEAD" },
        default_show = true,
        mismatch = false,
        kind = "local",
        detached = head == nil,
    }
end

local function serialize_config(config)
    if type(config) ~= "table" then return "" end
    local keys = {}
    for key, value in pairs(config) do
        if type(key) == "string" and type(value) ~= "function"
            and key ~= "Get" and key ~= "GetAll" and key ~= "GetRegexp" then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do
        local value = config[key]
        if value == vim.NIL then
            parts[#parts + 1] = key .. "="
        elseif type(value) == "table" then
            parts[#parts + 1] = key .. "=" .. table.concat(value, ",")
        else
            parts[#parts + 1] = key .. "=" .. tostring(value)
        end
    end
    return table.concat(parts, ";")
end

local function file_stamp(path)
    if not path or path == "" then return "" end
    local stat = vim.uv.fs_stat(path)
    if not stat then return "" end
    return table.concat({ tostring(stat.mtime.sec), tostring(stat.mtime.nsec), tostring(stat.size) }, ":")
end

local function git_cache_key(buf, repo)
    local stat = vim.b[buf].fugitive_status
    if not stat then return repo end
    local props = stat.props or {}
    local git_dir = stat.git_dir or (stat.cmd and stat.cmd[1]) or vim.fn.FugitiveGitDir(buf)
    return table.concat({
        repo,
        tostring(stat.branch or ""),
        tostring(stat.merge or ""),
        tostring(stat.push or ""),
        tostring(stat.push_remote or ""),
        tostring(stat.fetch_remote or ""),
        tostring(props["branch.oid"] or ""),
        tostring(props["branch.ab"] or ""),
        tostring(props["branch.head"] or ""),
        tostring(props["branch.upstream"] or ""),
        file_stamp(git_dir ~= "" and (git_dir .. "/config") or nil),
        serialize_config(stat.config),
    }, "\0")
end

local function needs_force_push(repo, target)
    if target.kind ~= "pushed" then return false end
    local ref = target.range_args[1]
    if not ref then return false end
    local line = first_line(git_lines(repo, { "rev-list", "--left-right", "--count", "HEAD..." .. ref }))
    if not line then return false end
    local ahead, behind = line:match("^(%d+)%s+(%d+)$")
    return ahead ~= nil and behind ~= nil and tonumber(ahead) > 0 and tonumber(behind) > 0
end

local function cache_entry(buf, repo)
    local key = git_cache_key(buf, repo)
    local entry = git_cache[repo]
    if not entry or entry.key ~= key then
        local target = resolve_target(repo)
        entry = {
            key = key,
            target = target,
            needs_force_push = needs_force_push(repo, target),
            logs = {},
        }
        git_cache[repo] = entry
    end
    return entry
end

local function fetch_log_cached(entry, repo, range_args)
    local key = table.concat(range_args, "\0")
    if entry.logs[key] then return entry.logs[key] end
    local commits = fetch_log(repo, range_args)
    entry.logs[key] = commits
    return commits
end

local function set_buffer_diff(buf, old_lines, new_lines)
    local prefix = 0
    local max_prefix = math.min(#old_lines, #new_lines)
    while prefix < max_prefix and old_lines[prefix + 1] == new_lines[prefix + 1] do
        prefix = prefix + 1
    end
    local suffix = 0
    local max_suffix = math.min(#old_lines - prefix, #new_lines - prefix)
    while suffix < max_suffix and old_lines[#old_lines - suffix] == new_lines[#new_lines - suffix] do
        suffix = suffix + 1
    end

    local replacement = {}
    for i = prefix + 1, #new_lines - suffix do
        replacement[#replacement + 1] = new_lines[i]
    end
    local old_end = #old_lines - suffix
    if #replacement == 0 and old_end == prefix then return end

    vim.bo[buf].readonly = false
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, prefix, old_end, false, replacement)
    vim.bo[buf].modifiable = false
    vim.bo[buf].readonly = true
    vim.bo[buf].modified = false
end

local function find_insert_index(lines)
    local prefixes = { "Unpushed ", "Staged ", "Unstaged ", "Untracked " }
    local best_end = nil
    for i, line in ipairs(lines) do
        for _, prefix in ipairs(prefixes) do
            if line:sub(1, #prefix) == prefix then
                local j = i + 1
                while j <= #lines and lines[j] ~= "" do j = j + 1 end
                best_end = j - 1
                break
            end
        end
    end
    return best_end or #lines
end

local function collect_unpushed_hashes(lines)
    local hashes = {}
    local i = 1
    while i <= #lines do
        if lines[i]:match("^Unpushed ") then
            local j = i + 1
            while j <= #lines and lines[j] ~= "" do
                local hash = lines[j]:match("^(%x%x%x%x+)%s")
                if hash then hashes[hash] = true end
                j = j + 1
            end
            i = j
        else
            i = i + 1
        end
    end
    return hashes
end

local function apply_pushed_section(buf)
    if not vim.api.nvim_buf_is_valid(buf) then return false end
    local repo = status_repo(buf)
    if not repo then return false end

    local entry = cache_entry(buf, repo)
    local target = entry.target
    local show = vim.b[buf].fugitive_status_show_pushed
    if show == nil then
        show = remembered_toggle[repo]
        if show == nil then show = target.default_show end
        vim.b[buf].fugitive_status_show_pushed = show
    end
    show = show == true

    local raw_commits = fetch_log_cached(entry, repo, target.range_args)

    local all = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local old_insert = vim.b[buf].fugitive_pushed_insert_lnum
    local old_count = vim.b[buf].fugitive_pushed_line_count
    local old_header_lnum = vim.b[buf].fugitive_pushed_header_lnum
    local old_header_text = vim.b[buf].fugitive_pushed_header_text
    local old_valid = false
    if old_insert and old_count and old_header_lnum and old_header_text then
        if old_insert >= 1 and old_header_lnum >= old_insert
            and old_header_lnum <= old_insert + old_count - 1
            and all[old_header_lnum] == old_header_text then
            old_valid = true
        end
    end

    local base = {}
    if old_valid then
        local old_end = old_insert + old_count - 1
        for i, line in ipairs(all) do
            if i < old_insert or i > old_end then base[#base + 1] = line end
        end
    else
        base = all
    end

    local commits = raw_commits
    if target.kind == "local" and #raw_commits > 0 then
        local shown = collect_unpushed_hashes(base)
        local filtered = {}
        for _, line in ipairs(raw_commits) do
            local hash = line:match("^(%x%x%x%x+)%s")
            if not (hash and shown[hash]) then filtered[#filtered + 1] = line end
        end
        commits = filtered
    end

    -- All local commits are already listed by fugitive (e.g. "Unpushed to *").
    local skip_section = target.kind == "local" and #raw_commits > 0 and #commits == 0
    if skip_section then
        local win = vim.fn.bufwinid(buf)
        local cursor_row = win ~= -1 and vim.api.nvim_win_get_cursor(win)[1] or nil
        if cursor_row and old_valid then
            local old_s = old_insert
            local old_e = old_insert + old_count - 1
            if cursor_row >= old_s and cursor_row <= old_e then
                cursor_row = math.max(1, old_s - 1)
            elseif cursor_row > old_e then
                cursor_row = cursor_row - old_count
            end
        end
        set_buffer_diff(buf, all, base)
        vim.b[buf].fugitive_pushed_insert_lnum = nil
        vim.b[buf].fugitive_pushed_line_count = nil
        vim.b[buf].fugitive_pushed_header_lnum = nil
        vim.b[buf].fugitive_pushed_header_text = nil
        vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
        if win ~= -1 and cursor_row then
            pcall(vim.api.nvim_win_set_cursor, win, { math.min(cursor_row, math.max(1, #base)), 0 })
        end
        return false
    end

    local count = tostring(#commits) .. (#raw_commits >= LOG_LIMIT and "+" or "")
    local header = target.label .. " (" .. count .. ")"

    local insert_index = find_insert_index(base)
    local section = {}
    if insert_index > 0 and base[insert_index] ~= "" then section[#section + 1] = "" end
    local header_rel = #section + 1
    section[#section + 1] = header

    local hint_rel = nil
    if show then
        if target.kind == "pushed" and entry.needs_force_push and #commits > 0 then
            section[#section + 1] = "force push needed: :Git push --force-with-lease"
            hint_rel = #section
        end
        if #commits == 0 then
            section[#section + 1] = "(none)"
        else
            vim.list_extend(section, commits)
        end
    else
        section[#section + 1] = "enable: t"
    end

    local new_all = {}
    for i = 1, insert_index do new_all[#new_all + 1] = base[i] end
    vim.list_extend(new_all, section)
    for i = insert_index + 1, #base do new_all[#new_all + 1] = base[i] end

    local new_insert = insert_index + 1
    local new_count = #section
    local new_header_lnum = new_insert + header_rel - 1

    local win = vim.fn.bufwinid(buf)
    local cursor_row = win ~= -1 and vim.api.nvim_win_get_cursor(win)[1] or nil
    if cursor_row then
        if old_valid then
            local old_s = old_insert
            local old_e = old_insert + old_count - 1
            local new_s = new_insert
            local new_e = new_insert + new_count - 1
            if cursor_row >= old_s and cursor_row <= old_e then
                cursor_row = math.max(new_s, math.min(cursor_row, new_e))
            elseif cursor_row > old_e then
                cursor_row = cursor_row + (new_count - old_count)
            end
        elseif cursor_row >= new_insert then
            cursor_row = cursor_row + new_count
        end
        cursor_row = math.max(1, math.min(cursor_row, math.max(1, #new_all)))
    end

    set_buffer_diff(buf, all, new_all)

    vim.b[buf].fugitive_pushed_insert_lnum = new_insert
    vim.b[buf].fugitive_pushed_line_count = new_count
    vim.b[buf].fugitive_pushed_header_lnum = new_header_lnum
    vim.b[buf].fugitive_pushed_header_text = header

    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)

    if target.detached then
        for i, line in ipairs(new_all) do
            if line:match("^Head: ") then
                vim.api.nvim_buf_set_extmark(buf, namespace, i - 1, 0, {
                    end_col = #line,
                    hl_group = "FugitivePushedOff",
                })
                break
            end
        end
    end

    local header_row = new_header_lnum - 1
    if not show then
        local header_hl = target.mismatch and "FugitivePushedMismatchOff" or "FugitivePushedOff"
        vim.api.nvim_buf_set_extmark(buf, namespace, header_row, 0, {
            end_col = #header,
            hl_group = header_hl,
        })
        local enable_row = header_row + 1
        local prefix = "enable: "
        vim.api.nvim_buf_set_extmark(buf, namespace, enable_row, 0, {
            end_col = #prefix,
            hl_group = "FugitivePushedOff",
        })
        vim.api.nvim_buf_set_extmark(buf, namespace, enable_row, #prefix, {
            end_col = #prefix + 1,
            hl_group = "Tag",
        })
    else
        if target.mismatch then
            vim.api.nvim_buf_set_extmark(buf, namespace, header_row, 0, {
                end_col = #header,
                hl_group = "FugitivePushedMismatch",
            })
        end
        if hint_rel then
            local hint_row = new_insert + hint_rel - 2
            vim.api.nvim_buf_set_extmark(buf, namespace, hint_row, 0, {
                end_col = #section[hint_rel],
                hl_group = "FugitivePushedOff",
            })
        end
    end

    if win ~= -1 and cursor_row then
        pcall(vim.api.nvim_win_set_cursor, win, { math.min(cursor_row, math.max(1, #new_all)), 0 })
    end
    return true
end

function M.toggle_status_pushed(buf)
    if not vim.api.nvim_buf_is_valid(buf) then return end
    local repo = status_repo(buf)
    local show = vim.b[buf].fugitive_status_show_pushed
    if show == nil then
        if repo then
            local entry = cache_entry(buf, repo)
            show = remembered_toggle[repo]
            if show == nil then show = entry.target.default_show end
        else
            show = false
        end
    end
    local new_show = not show
    vim.b[buf].fugitive_status_show_pushed = new_show
    if repo then remembered_toggle[repo] = new_show end
    if new_show and not repo then
        vim.b[buf].fugitive_status_show_pushed = false
        vim.notify("fugitive: cannot determine repository", vim.log.levels.WARN)
        return
    end
    apply_pushed_section(buf)
end

vim.api.nvim_create_autocmd("User", {
    pattern = "FugitiveIndex",
    group = vim.api.nvim_create_augroup("GitFugitivePushedSection", { clear = true }),
    callback = function(args)
        local buf = tonumber(args.buf) or vim.api.nvim_get_current_buf()
        if not vim.api.nvim_buf_is_valid(buf) then return end
        local visible = apply_pushed_section(buf)
        if visible then
            vim.keymap.set("n", "t", function() M.toggle_status_pushed(buf) end, {
                buffer = buf,
                silent = true,
                nowait = true,
                desc = "fugitive: toggle pushed commits",
            })
        else
            pcall(vim.keymap.del, "n", "t", { buffer = buf })
        end
    end,
})

return M
