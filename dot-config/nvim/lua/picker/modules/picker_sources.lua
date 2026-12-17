local g_utils = require("utils")
local SN = require("snacks")
local snp = require("snacks").picker

local M = {}

-- MEMO: CUSTOM PICKER EXAMPLE
-- local function pick_cmd_result(picker_opts)
--     local git_root = SN.git.get_root()
--     local finder = function(opts, ctx)
--         return require("snacks.picker.source.proc").proc({
--             opts,
--             {
--                 cmd = picker_opts.cmd,
--                 args = picker_opts.args,
--                 transform = function(item)
--                     item.cwd = picker_opts.cwd or git_root
--                     item.file = item.text
--                 end,
--             },
--         }, ctx)
--     end
--
--     snp.pick({
--         source = picker_opts.name,
--         finder = finder,
--         preview = picker_opts.preview,
--         title = picker_opts.title,
--     })
-- end
--
-- M.example = function()
--     pick_cmd_result({
--         cmd = "git",
--         args = { "diff-tree", "--no-commit-id", "--name-only", "--diff-filter=d", "HEAD", "-r" },
--         name = "git_show",
--         title = "Git Last Commit",
--         preview = "git_show",
--     })
-- end

-- MEMO: GIT
-- ref(커밋 해시 또는 stash@{n})에 포함된 파일 목록 picker. git_show 프리뷰를 재사용한다.
local files_from_ref = function(ref, parent_picker, opts)
    opts = opts or {}
    ref = ref or "HEAD"
    local git_root = SN.git.get_root()

    local finder = function(finder_opts, ctx)
        return require("snacks.picker.source.proc").proc(
            vim.tbl_extend("force", finder_opts, {
                cmd = "git",
                args = opts.args,
                cwd = git_root,
                transform = function(item)
                    item.file = item.text
                    item.cwd = git_root
                    item.commit = ref
                end,
            }),
            ctx
        )
    end

    local resume_desc = opts.resume_desc or "상위 picker로 복귀"
    -- 부모 picker 크기를 그대로 따른다 (부모에 명시된 layout이 없으면 전역 기본값).
    -- <A-m> maximize는 런타임 상태라 opts.layout에 없으므로 layout.opts.fullscreen도 확인한다.
    local child_layout = parent_picker and parent_picker.opts.layout and vim.deepcopy(parent_picker.opts.layout) or nil
    local parent_fullscreen = parent_picker and parent_picker.layout and parent_picker.layout.opts and parent_picker.layout.opts.fullscreen
    if parent_fullscreen then
        child_layout = child_layout or {}
        child_layout.fullscreen = true
    end
    snp.pick({
        source = opts.source or "git_ref_files",
        finder = finder,
        preview = "git_show",
        title = (opts.title or "Git Ref Files: ") .. ref,
        layout = child_layout,
        actions = {
            quit_and_resume_parent = function(picker)
                picker:close()
                if parent_picker then
                    vim.schedule(function()
                        parent_picker.layout:unhide()
                        parent_picker:focus()
                    end)
                end
            end,
        },
        win = {
            input = {
                keys = {
                    ["gq"] = { "quit_and_resume_parent", mode = { "n", "i" }, desc = resume_desc },
                    ["<Esc>"] = { "quit_and_resume_parent", mode = { "n", "i" }, desc = resume_desc },
                },
            },
            list = {
                keys = {
                    ["gq"] = { "quit_and_resume_parent", desc = resume_desc },
                    ["<Esc>"] = { "quit_and_resume_parent", desc = resume_desc },
                },
            },
            preview = {
                footer_keys = { "gq", "<Esc>" },
                keys = {
                    ["gq"] = { "quit_and_resume_parent", desc = resume_desc },
                    ["<Esc>"] = { "quit_and_resume_parent", desc = resume_desc },
                },
            },
        },
    })
end
-- commit/rebase로 바뀐 working tree와 fugitive 상태를 새로고침
local function refresh_git_ui()
    vim.cmd.checktime()
    pcall(vim.fn["fugitive#ReloadStatus"])
end

-- working tree에 staged/unstaged 잔여 변경이 있으면 true (untracked는 제외, rebase를 막지 않음)
local function worktree_dirty(cwd)
    local out = vim.fn.system({ "git", "-C", cwd, "status", "--porcelain", "--untracked-files=no" })
    return vim.v.shell_error == 0 and out:gsub("%s+", "") ~= ""
end

-- staged 변경이 있으면 true
local function has_staged(cwd)
    vim.fn.system({ "git", "-C", cwd, "diff", "--cached", "--quiet" })
    return vim.v.shell_error ~= 0
end

-- silent autosquash: accept the reordered todo list as-is and the default
-- messages, so the rebase completes without opening any editor.
-- returns true on success, false + output on failure.
local function run_silent_autosquash(cwd, commit)
    -- root commit has no parent: rebase with --root instead of <sha>^
    local has_parent = vim.system(
        { "git", "-C", cwd, "rev-parse", "--verify", "--quiet", commit .. "^" },
        { text = true }
    ):wait().code == 0
    local rebase_args = has_parent
        and { "git", "-C", cwd, "rebase", "--interactive", "--autosquash", commit .. "^" }
        or { "git", "-C", cwd, "rebase", "--interactive", "--autosquash", "--root" }
    local rb = vim.system(rebase_args, { text = true, env = { GIT_SEQUENCE_EDITOR = "true", GIT_EDITOR = "true" } }):wait()
    if rb.code ~= 0 then return false, ((rb.stderr or "") .. (rb.stdout or "")) end
    return true
end

-- 커서 아래 커밋에 대한 fixup! 커밋 생성. rebase는 나중에 수동으로.
local function make_fixup_commit(picker)
    local item = picker:current()
    local commit = item and item.commit
    if not commit or commit == "" then
        Snacks.notify.warn("No commit under cursor", { title = "Snacks Picker" })
        return
    end
    local cwd = picker:cwd()
    if not has_staged(cwd) then
        Snacks.notify.warn("Nothing staged. Stage changes first.", { title = "Snacks Picker" })
        return
    end
    local out = vim.fn.system({ "git", "-C", cwd, "commit", "--no-edit", "--fixup=" .. commit })
    if vim.v.shell_error ~= 0 then
        Snacks.notify.error("git commit --fixup failed:\n" .. out, { title = "Snacks Picker" })
        return
    end
    Snacks.notify.info("fixup! created for " .. commit, { title = "Snacks Picker" })
    refresh_git_ui()
    picker:find()
end

local log_actions = {
    open_picker_files_from_last_commit = function(picker)
        local item = picker:current()
        local select = item and item.commit
        if not select or select == "" then
            Snacks.notify.warn("No commit under cursor", { title = "Snacks Picker" })
            return
        end
        picker.layout:hide()
        vim.schedule(function()
            files_from_ref(select, picker, {
                source = "git_commit_files",
                title = "Git Commit Files: ",
                resume_desc = "Git Log로 복귀",
                args = { "diff-tree", "--no-commit-id", "--name-only", "--diff-filter=d", select, "-r" },
            })
        end)
    end,
    view_in_diffview = function(picker)
        local select = picker:current().commit
        local args = select .. "^!"
        vim.cmd("DiffviewOpen " .. args)
    end,
    rebase_interactively = function(picker)
        local item = picker:current()
        local commit = item and item.commit
        if not commit or commit == "" then
            Snacks.notify.warn("No commit under cursor", { title = "Snacks Picker" })
            return
        end
        local cwd = picker:cwd()
        if worktree_dirty(cwd) then
            Snacks.notify.warn("Working tree is dirty. Stash or commit first.", { title = "Snacks Picker" })
            return
        end
        picker:close()
        vim.schedule(function() vim.cmd("Git rebase -i " .. commit .. "^") end)
    end,
    fixup_commit = function(picker) make_fixup_commit(picker) end,
    -- 커서 커밋 기준으로 silent autosquash rebase. squash!가 범위에 있으면
    -- 메시지가 자동 결합되므로 먼저 확인한다.
    autosquash_rebase = function(picker)
        local item = picker:current()
        local commit = item and item.commit
        if not commit or commit == "" then
            Snacks.notify.warn("No commit under cursor", { title = "Snacks Picker" })
            return
        end
        local cwd = picker:cwd()
        if worktree_dirty(cwd) then
            Snacks.notify.warn("Working tree is dirty. Stash or commit first.", { title = "Snacks Picker" })
            return
        end
        local has_parent = vim.system(
            { "git", "-C", cwd, "rev-parse", "--verify", "--quiet", commit .. "^" },
            { text = true }
        ):wait().code == 0
        local range = has_parent and (commit .. "^..HEAD") or "HEAD"
        local subjects = vim.fn.system({ "git", "-C", cwd, "log", "--format=%s", range })
        if vim.v.shell_error == 0 then
            for line in subjects:gmatch("[^\n]+") do
                if line:match("^squash! ") then
                    local choice = vim.fn.confirm("Range contains squash! commits. Messages will be combined as-is. Continue?", "&Yes\n&No", 2)
                    if choice ~= 1 then return end
                    break
                end
            end
        end
        local ok, detail = run_silent_autosquash(cwd, commit)
        refresh_git_ui()
        if not ok then
            Snacks.notify.error("Autosquash rebase stopped:\n" .. detail .. "\nResolve conflicts, then `git rebase --continue`.", { title = "Snacks Picker" })
            picker:find()
            return
        end
        Snacks.notify.info("Autosquash rebased onto " .. commit .. ".", { title = "Snacks Picker" })
        picker:find()
    end,
    git_checkout_head = function(picker)
        local cwd = picker:cwd()
        local ref = vim.fn.system({ "git", "-C", cwd, "symbolic-ref", "--quiet", "--short", "HEAD" }):gsub("%s+", "")
        if ref == "" then ref = "-" end -- detached인 경우 직전 체크아웃 위치로 복귀
        picker:close()
        Snacks.picker.util.cmd({ "git", "checkout", ref }, function()
            Snacks.notify("Checkout " .. ref, { title = "Snacks Picker" })
            vim.cmd.checktime()
        end, { cwd = cwd })
    end,
}
local log_config = {
    auto_close = false,
    actions = log_actions,
    -- Huge commits freeze the UI for seconds under the default fancy renderer
    -- (unbounded extmark render of full `git show`). Syntax highlight renders
    -- the same output in milliseconds.
    previewers = {
        diff = {
            style = "syntax",
        },
    },
    win = {
        input = {
            keys = {
                ["<c-o>"] = { "open_picker_files_from_last_commit", mode = { "n", "i" }, desc = "커밋 파일 목록" },
                ["<c-t>"] = { "view_in_diffview", mode = { "n", "i" }, desc = "Diffview" },
                ["<c-r>i"] = { "rebase_interactively", mode = { "n", "i" }, desc = "Rebase -i" },
                ["<c-r><c-i>"] = { "rebase_interactively", mode = { "n", "i" }, desc = "Rebase -i" },
                ["<c-r>f"] = { "fixup_commit", mode = { "n", "i" }, desc = "Fixup commit" },
                ["<c-r><c-f>"] = { "fixup_commit", mode = { "n", "i" }, desc = "Fixup commit" },
                ["<c-r>a"] = { "autosquash_rebase", mode = { "n", "i" }, desc = "Autosquash rebase" },
                ["<c-r><c-a>"] = { "autosquash_rebase", mode = { "n", "i" }, desc = "Autosquash rebase" },
                ["<c-r>h"] = { "git_checkout_head", mode = { "n", "i" }, desc = "Checkout HEAD" },
                ["<c-r><c-h>"] = { "git_checkout_head", mode = { "n", "i" }, desc = "Checkout HEAD" },
            },
        },
        preview = {
            footer_keys = { "<c-o>", "<c-t>", "<c-r>i", "<c-r>f", "<c-r>a", "<c-r>h" },
            keys = {
                ["<c-o>"] = { "open_picker_files_from_last_commit", desc = "커밋 파일 목록" },
                ["<c-t>"] = { "view_in_diffview", desc = "Diffview" },
                ["<c-r>i"] = { "rebase_interactively", desc = "Rebase -i" },
                ["<c-r><c-i>"] = { "rebase_interactively", desc = "Rebase -i" },
                ["<c-r>f"] = { "fixup_commit", desc = "Fixup commit" },
                ["<c-r><c-f>"] = { "fixup_commit", desc = "Fixup commit" },
                ["<c-r>a"] = { "autosquash_rebase", desc = "Autosquash rebase" },
                ["<c-r><c-a>"] = { "autosquash_rebase", desc = "Autosquash rebase" },
                ["<c-r>h"] = { "git_checkout_head", desc = "Checkout HEAD" },
                ["<c-r><c-h>"] = { "git_checkout_head", desc = "Checkout HEAD" },
            },
        },
    },
}
M.git_log = function(opts) snp.git_log(vim.tbl_deep_extend("force", log_config, opts or {})) end
M.git_log_line = function() snp.git_log_line(log_config) end
M.git_log_file = function() snp.git_log_file(log_config) end
M.git_diff = function(opts) snp.git_diff(opts or {}) end
M.git_stash = function()
    local config = {
        auto_close = false, -- 자식 picker(파일 목록)를 열 때 부모가 닫히지 않도록 (git log와 동일)
        actions = {
            open_picker_files_from_stash = function(picker)
                local item = picker:current()
                local select = item and item.stash
                if not select or select == "" then
                    Snacks.notify.warn("No stash under cursor", { title = "Snacks Picker" })
                    return
                end
                picker.layout:hide()
                vim.schedule(function()
                    files_from_ref(select, picker, {
                        source = "git_stash_files",
                        title = "Git Stash Files: ",
                        resume_desc = "Stash로 복귀",
                        args = { "stash", "show", "--name-only", "--diff-filter=d", select },
                    })
                end)
            end,
            stash_pop = function(picker)
                local item = picker:current()
                local select = item and item.stash
                if not select then
                    Snacks.notify.warn("No stash under cursor", { title = "Snacks Picker" })
                    return
                end
                picker:close()
                vim.cmd("Git stash pop " .. select)
            end,
            stash_apply = function(picker)
                local item = picker:current()
                local select = item and item.stash
                if not select then
                    Snacks.notify.warn("No stash under cursor", { title = "Snacks Picker" })
                    return
                end
                vim.cmd("Git stash apply " .. select)
                picker:find()
            end,
            stash_drop = function(picker)
                local item = picker:current()
                local select = item and item.stash
                if not select then
                    Snacks.notify.warn("No stash under cursor", { title = "Snacks Picker" })
                    return
                end
                if vim.fn.confirm("Drop stash " .. select .. "?", "&Yes\n&No", 2) ~= 1 then return end
                vim.cmd("Git stash drop " .. select)
                picker:close()
                M.git_stash()
            end,
        },
        win = {
            input = {
                keys = {
                    ["<c-o>"] = { "open_picker_files_from_stash", mode = { "n", "i" }, desc = "Stash 파일 목록" },
                    ["<c-r><c-p>"] = { "stash_pop", mode = { "n", "i" }, desc = "Stash pop" },
                    ["<c-r><c-a>"] = { "stash_apply", mode = { "n", "i" }, desc = "Stash apply" },
                    ["<c-d>"] = { "stash_drop", mode = { "n", "i" }, desc = "Stash 제거" },
                },
            },
            preview = {
                footer_keys = { "<c-o>", "<c-r><c-p>", "<c-r><c-a>", "<c-d>" },
                keys = {
                    ["<c-o>"] = { "open_picker_files_from_stash", desc = "Stash 파일 목록" },
                    ["<c-r><c-p>"] = { "stash_pop", desc = "Stash pop" },
                    ["<c-r><c-a>"] = { "stash_apply", desc = "Stash apply" },
                    ["<c-d>"] = { "stash_drop", desc = "Stash 제거" },
                },
            },
        },
    }
    snp.git_stash(config)
end
M.git_status = function() snp.git_status() end
M.git_branches = function()
    local config = { all = true }
    snp.git_branches(config)
end

-- MEMO: FIND
M.files = function() snp.files() end
M.files_visual = function()
    snp.files({ on_show = function() vim.api.nvim_put({ g_utils.get_visual_text() .. " " }, "c", true, true) end })
end
local function confirm_delete_terminals(items)
    local names = {}
    for _, item in ipairs(items) do
        local buf = item.buf
        if buf and vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal" then
            local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
            names[#names + 1] = name ~= "" and name or ("[" .. buf .. "]")
        end
    end
    if #names == 0 then return true end
    local prompt = #names == 1 and ("Delete terminal buffer %s?"):format(names[1])
        or ("Delete %d terminal buffers?"):format(#names)
    return vim.fn.confirm(prompt, "&Delete\n&Cancel", 2) == 1
end

local function picker_bufdelete(picker)
    local items = picker:selected({ fallback = true })
    if not confirm_delete_terminals(items) then return end

    picker.preview:reset()
    local non_buf_delete_requested = false
    local to_be_closed_win = {}
    for _, item in ipairs(items) do
        local buf = item.buf
        if buf and vim.api.nvim_buf_is_valid(buf) then
            local win = item.info and item.info.windows and item.info.windows[1]
            if vim.bo[buf].buftype == "terminal" then
                Snacks.bufdelete.delete({ buf = buf, force = true })
            else
                Snacks.bufdelete.delete(buf)
            end
            local deleted = not vim.api.nvim_buf_is_valid(buf) or not vim.bo[buf].buflisted
            if deleted and win and not vim.w[win].snacks_picker_preview then
                to_be_closed_win[#to_be_closed_win + 1] = win
            end
        else
            non_buf_delete_requested = true
        end
    end
    if non_buf_delete_requested then Snacks.notify.warn("Only open buffers can be deleted", { title = "Snacks Picker" }) end
    for _, win_id in ipairs(to_be_closed_win) do
        if vim.api.nvim_win_is_valid(win_id) then pcall(vim.api.nvim_win_close, win_id, false) end
    end
    picker:find()
    picker.list:set_selected()
    picker.list:set_target()
end

M.buffers = function()
    g_utils.close_empty_unnamed_buffers()
    -- 창/커서를 지역 핸들로 담아 둔다. 전역 슬롯을 쓰면 이 picker를 거치는 동안
    -- 다른 기능이 같은 슬롯을 덮어써 엉뚱한 창으로 복귀할 수 있다.
    local cursor = g_utils.save_cursor_position()
    local config = {
        current = true,
        sort_lastused = false,
        filter = {
            filter = function(item)
                if item.file then
                    local filename = item.file:match("([^/]+)$")
                    if filename and filename:match("^Term:") then
                        return false -- Filter out this item
                    end
                end
                return true -- Keep this item
            end,
        },
        actions = {
            close_and_stay = function(picker)
                picker:close()
                g_utils.restore_cursor_position(cursor)
            end,
            my_bufdelete = picker_bufdelete,
        },
        win = {
            input = {
                keys = {
                    ["gq"] = { "close_and_stay", mode = { "n", "i" } },
                    ["<c-d>"] = { "my_bufdelete", mode = { "n", "i" }, desc = "버퍼 삭제" },
                    ["<c-x>"] = { "split_multi", mode = { "n", "i" }, desc = "수평 분할" },
                },
            },
            list = {
                keys = {
                    ["<c-d>"] = { "my_bufdelete", desc = "버퍼 삭제" },
                    ["dd"] = { "my_bufdelete", desc = "버퍼 삭제" },
                },
            },
            preview = {
                footer_keys = { "<c-d>" },
                keys = {
                    ["<c-d>"] = { "my_bufdelete", desc = "버퍼 삭제" },
                },
            },
        },
    }

    snp.buffers(config)
end
M.buffers_term_only = function()
    local config = {
        layout = { preset = "right_dropdown" },
        title = "TERMINAL",
        current = true,
        filter = {
            filter = function(item)
                if item.file then
                    local filename = item.file:match("([^/]+)$")
                    if filename and filename:match("^Term:") then return true end
                end
            end,
        },
        actions = {
            my_bufdelete = picker_bufdelete,
        },
        win = {
            input = {
                keys = {
                    ["<c-d>"] = { "my_bufdelete", mode = { "n", "i" }, desc = "버퍼 삭제" },
                    ["<c-x>"] = { "split_multi", mode = { "n", "i" }, desc = "수평 분할" },
                },
            },
            list = {
                keys = {
                    ["<c-d>"] = { "my_bufdelete", desc = "버퍼 삭제" },
                    ["dd"] = { "my_bufdelete", desc = "버퍼 삭제" },
                },
            },
            preview = {
                footer_keys = { "<c-d>" },
                keys = {
                    ["<c-d>"] = { "my_bufdelete", desc = "버퍼 삭제" },
                },
            },
        },
    }
    snp.buffers(config)
end
M.recent = function() snp.recent({ filter = { cwd = true } }) end
M.recent_global = function() snp.recent({ filter = { cwd = false } }) end

-- MEMO: ETC
M.qflist = function()
    local config = {
        actions = {
            remove_select = function(picker)
                local buf_id = picker:current()
                QF_RemoveItem(buf_id.idx, true)
                vim.schedule(M.qflist)
            end,
        },
        win = {
            input = {
                keys = {
                    ["<c-d>"] = { "remove_select", mode = { "n", "i" }, desc = "항목 제거" },
                },
            },
            preview = {
                footer_keys = { "<c-d>" },
                keys = {
                    ["<c-d>"] = { "remove_select", desc = "항목 제거" },
                },
            },
        },
    }
    snp.qflist(config)
end

-- MEMO: GREP
M.grep = function() snp.grep() end
M.grep_visual = function()
    local config = { on_show = function() vim.api.nvim_put({ g_utils.get_visual_text() .. " " }, "c", true, true) end }
    snp.grep(config)
end
M.grep_current_buffer = function() snp.lines() end
M.grep_current_buffer_visual = function()
    local config = { on_show = function() vim.api.nvim_put({ g_utils.get_visual_text() .. " " }, "c", true, true) end }
    snp.lines(config)
end
M.grep_current_buffers = function() snp.grep_buffers({ need_search = true }) end
M.grep_current_buffers_visual = function()
    local config = { on_show = function() vim.api.nvim_put({ g_utils.get_visual_text() .. " " }, "c", true, true) end }
    snp.grep_buffers(config)
end
M.grep_word = function() snp.grep_word() end

-- MEMO: CALL HIERARCHY (D5N9)
-- snacks 내장 lsp_incoming/outgoing_calls는 두 번째 요청에 client 객체를
-- bare `wrap()` (nil global)으로 감싸 크래시함. spinner만 돌고 결과 없음.
-- upstream HEAD(c3c86b1)에도 그대로라 직접 sync finder로 구현.
local call_hierarchy_finder = function(incoming)
    return function(_, ctx)
        local buf = ctx.filter.current_buf
        local win = ctx.filter.current_win
        local clients = vim.tbl_filter(function(c)
            return c:supports_method("textDocument/prepareCallHierarchy", buf)
        end, vim.lsp.get_clients({ bufnr = buf }))
        if #clients == 0 then
            vim.notify("call hierarchy: 지원하는 LSP 없음", vim.log.levels.WARN)
            return {}
        end
        local client = clients[1]
        local params = vim.lsp.util.make_position_params(win, client.offset_encoding)
        local prep = client.request_sync("textDocument/prepareCallHierarchy", params, 5000, buf)
        if not (prep and prep.result and #prep.result > 0) then return {} end
        local method = incoming and "callHierarchy/incomingCalls" or "callHierarchy/outgoingCalls"
        local roots = {}
        for _, root in ipairs(prep.result) do
            local res = client.request_sync(method, { item = root }, 5000, buf)
            for _, call in ipairs(res and res.result or {}) do
                if incoming then
                    for _, range in ipairs(call.fromRanges or {}) do
                        local from = vim.deepcopy(call.from)
                        from.selectionRange = range
                        table.insert(roots, from)
                    end
                else
                    table.insert(roots, call.to)
                end
            end
        end
        return require("snacks.picker.source.lsp").results_to_items(client, roots, { default_uri = prep.result[1].uri })
    end
end
-- MEMO: CALL TREE (D5N9 W1)
-- meow 대체 후보. 호출 흐름 전체를 트리로 보여줌 (평면 gi/go와 달리
-- "흐름에서 내가 어디인지"가 보임). snacks format의 tree 렌더를 재사용.
-- depth 기본 5, count로 조절 (2<Space>lc = 2단계). r을 누르면 커서 항목이
-- 새 root가 됨. 재귀 함수는 방문 기록으로 한 번만 펼침.
-- 필터는 기본 fuzzy 실시간 필터(!문자열 제외, 공백 AND, | OR 지원).
-- 고정 제외 목록은 없다. item.text에 경로가 들어가 있다.
-- 같은 호출자가 여러 번 부르면 ×N 뱃지 + e로 호출 지점 펼치기.
-- <A-1>..<A-9> = 해당 레벨까지만 표시, <A-0> = 전체.
-- 점프는 호출 지점, 정의는 d/<C-d>의 하위 picker preview로 peek. gq/q/Esc로 트리 복귀.
local function call_tree_peek(picker)
    local cur = picker:current()
    if not cur then return end
    local raw = cur.item or {}
    local uri = raw.uri or (cur._def_file and vim.uri_from_fname(cur._def_file))
    local range = raw.selectionRange or raw.range
    if not uri or not range then
        vim.notify("정의 위치 없음", vim.log.levels.WARN)
        return
    end
    local fname = vim.uri_to_fname(uri)
    local line = range.start.line + 1
    local layout = picker.opts.layout and vim.deepcopy(picker.opts.layout) or nil
    local parent_fullscreen = picker.layout and picker.layout.opts and picker.layout.opts.fullscreen
    if parent_fullscreen then
        layout = layout or {}
        layout.fullscreen = true
    end
    picker.layout:hide()
    vim.schedule(function()
        local actions = {
            quit_and_resume_parent = function(child)
                child:close()
                vim.schedule(function()
                    picker.layout:unhide()
                    picker:focus()
                end)
            end,
        }
        local input_keys = {
            -- git log 자식 picker처럼 gq/Esc로만 복귀 (toggle 없음).
            ["gq"] = { "quit_and_resume_parent", mode = { "i", "n" }, desc = "트리로 복귀" },
            ["<Esc>"] = { "quit_and_resume_parent", mode = { "i", "n" }, desc = "트리로 복귀" },
        }
        local nav_keys = {
            ["gq"] = { "quit_and_resume_parent", desc = "트리로 복귀" },
            ["q"] = { "quit_and_resume_parent", desc = "트리로 복귀" },
            ["<Esc>"] = { "quit_and_resume_parent", desc = "트리로 복귀" },
        }
        snp.pick({
            source = "call_tree_definition",
            items = { {
                text = tostring(cur.name),
                name = cur.name,
                file = fname,
                pos = { line, range.start.character },
                loc = { uri = uri, range = range, encoding = "utf-16" },
            } },
            preview = "file",
            title = "Definition: " .. vim.fn.fnamemodify(fname, ":~:.") .. ":" .. line,
            layout = layout,
            actions = actions,
            format = function(it)
                return { { tostring(it.name) .. "    " .. vim.fn.fnamemodify(fname, ":~:.") .. ":" .. line, "SnacksPickerDimmed" } }
            end,
            win = {
                input = { keys = input_keys },
                list = { keys = nav_keys },
                preview = { footer_keys = { "gq", "q", "<Esc>" }, keys = nav_keys },
            },
        })
    end)
end
-- 레벨별 색 + ×N/접힘 뱃지 + 경로. lsp_symbol 본뜸.
-- root는 방향 표시(caller ↑ / callee ↓)만 guide 없이 맨 위에 둔다.
local function call_tree_format(incoming)
    return function(item, picker)
        local fmt = require("snacks.picker.format")
        local ret = {}
        if item.tree and not item._call_root then vim.list_extend(ret, fmt.tree(item, picker)) end
        local hl = "CallTreeL" .. math.min(item._call_depth or 1, 5)
        if item._site_row then
            ret[#ret + 1] = { item.name, hl }
            return ret
        end
        if item._call_root then
            ret[#ret + 1] = { incoming and " " or " ", "CallTreeDirection" }
        end
        local kind = item.lsp_kind or item.kind or "Unknown"
        if item._ctor_class then kind = "Class" end
        kind = picker.opts.icons.kinds[kind] and kind or "Unknown"
        ret[#ret + 1] = { picker.opts.icons.kinds[kind], "SnacksPickerIcon" .. kind }
        ret[#ret + 1] = { " " }
        local display = item._ctor_class or item.name
        local name = vim.trim(display:gsub("\r?\n", " "))
        name = name == "" and item.detail or name
        ret[#ret + 1] = { name, hl }
        if (item._ncalls or 1) > 1 then ret[#ret + 1] = { "  ×" .. item._ncalls, "CallTreeDup" } end
        if item._collapsed then ret[#ret + 1] = { " …+" .. item._collapsed, "CallTreePath" } end
        -- 표시 경로는 정의 위치. 점프는 호출 지점(item.loc)으로 간다.
        if item._def_file then
            local line = item._def_line or 0
            ret[#ret + 1] = { "    " .. vim.fn.fnamemodify(item._def_file, ":~:.") .. ":" .. line, "CallTreePath" }
        end
        return ret
    end
end
local picker_item_to_root = function(picker_item)
    if not picker_item then return nil end
    local raw = picker_item.item or {}
    local uri = raw.uri or (picker_item.file and vim.uri_from_fname(picker_item.file))
    local range = raw.range or raw.selectionRange
    if not uri or not range then return nil end
    return {
        name = raw.name or picker_item.name,
        kind = raw.kind,
        detail = raw.detail,
        uri = uri,
        range = range,
        selectionRange = raw.selectionRange or range,
        _ctor_class = raw._ctor_class or picker_item._ctor_class,
    }
end
local call_tree_finder = function(incoming)
    return function(finder_opts, ctx)
        local picker = ctx and ctx.picker
        local depth = finder_opts.depth or 5
        -- 캐시된 full items에서 접기(max_depth)/다중 호출 지점 펼치기만 다시 계산.
        -- LSP 재조회는 첫 열림 때 한 번만 한다.
        local function display(full)
            local maxd = picker and picker.opts._call_tree_max_depth or nil
            local expanded = picker and picker._call_tree_expanded or {}
            local out = {}
            -- 표시 순서 보존용: matcher keep_parents가 순서를 깨면 on_done에서
            -- 이 번호로 다시 정렬한다 (합성 site 행도 포함).
            local seq = 0
            local function push(it)
                seq = seq + 1
                it._call_tree_pos = seq
                table.insert(out, it)
            end
            for _, it in ipairs(full) do
                it._collapsed = nil
                local d = it._call_depth or 1
                if (not maxd) or d <= maxd then
                    if maxd and d == maxd and (it._desc or 0) > 0 then it._collapsed = it._desc end
                    push(it)
                    if expanded[it] and it._sites and #it._sites > 1 then
                        -- 첫 사이트는 부모 행이 대표하므로 제외하고 #2..#N만 자식으로.
                        for i = 2, #it._sites do
                            local site = it._sites[i]
                            local line = site.range.start.line + 1
                            local col = site.range.start.character + 1
                            push({
                                text = "site " .. (site.fname or "") .. ":" .. line,
                                name = string.format("#%d  %d:%d", i, line, col),
                                file = site.fname,
                                pos = { line, site.range.start.character },
                                loc = { uri = site.uri, range = site.range, encoding = site.encoding },
                                tree = true,
                                parent = it,
                                last = (i == #it._sites) or nil,
                                _call_depth = d + 1,
                                _site_row = true,
                                _ncalls = 1,
                            })
                        end
                    end
                end
            end
            return out
        end
        if picker and picker._call_tree_full then
            return display(picker._call_tree_full)
        end
        local buf = ctx.filter.current_buf
        local win = ctx.filter.current_win
        if picker then
            picker.matcher.opts.keep_parents = true
            picker.matcher.opts.sort = false
        end
        local clients = vim.tbl_filter(function(c)
            return c:supports_method("textDocument/prepareCallHierarchy", buf)
        end, vim.lsp.get_clients({ bufnr = buf }))
        if #clients == 0 then
            vim.notify("call tree: 지원하는 LSP 없음", vim.log.levels.WARN)
            return {}
        end
        local client = clients[1]
        local starter
        if finder_opts.root then
            starter = { finder_opts.root }
        else
            local params = vim.lsp.util.make_position_params(win, client.offset_encoding)
            local prep = client.request_sync("textDocument/prepareCallHierarchy", params, 5000, buf)
            if not (prep and prep.result and #prep.result > 0) then return {} end
            starter = prep.result
        end
        local method = incoming and "callHierarchy/incomingCalls" or "callHierarchy/outgoingCalls"
        local visited = {}
        local line_cache = {}
        local function line_at(uri, line_idx)
            if not uri then return nil end
            local lines = line_cache[uri]
            if lines == nil then
                local fname = vim.uri_to_fname(uri)
                local ok, res = pcall(vim.fn.readfile, fname)
                lines = (ok and res) or false
                line_cache[uri] = lines
            end
            if not lines then return nil end
            return lines[line_idx + 1]
        end
        -- __init__/__new__ 호출지 텍스트에서 생성 클래스 토큰을 얻는다.
        -- 대문자 클래스명만 인정, cls/super/__init__ 등은 nil (폴백).
        local function ctor_class_from_site(uri, range)
            if not range or not range.start then return nil end
            local line = line_at(uri, range.start.line)
            if not line or line == "" then return nil end
            local function isword(ch) return ch ~= "" and ch:match("[%w_]") ~= nil end
            local pos = math.max(1, math.min(#line, (range.start.character or 0) + 1))
            if not isword(line:sub(pos, pos)) then
                while pos >= 1 and not isword(line:sub(pos, pos)) do
                    pos = pos - 1
                end
            end
            if pos < 1 then return nil end
            local s, e = pos, pos
            while s > 1 and isword(line:sub(s - 1, s - 1)) do
                s = s - 1
            end
            while e < #line and isword(line:sub(e + 1, e + 1)) do
                e = e + 1
            end
            local tok = line:sub(s, e)
            if not tok or not tok:match("^[A-Z]") then return nil end
            return tok
        end
        local function key_of(it)
            local r = it.range and it.range.start or { line = 0, character = 0 }
            return (it.uri or "") .. ":" .. r.line .. ":" .. r.character .. ":" .. (it.name or "")
        end
        -- 노드 children 목록, 그 레벨의 key 시그니처를 반환한다.
        -- 자식 확장 결과의 시그니처가 현재 레벨과 같으면 그 확장은 부모의
        -- callee 목록을 되풀이하는 합성 항목(pyrefly의 `cls` 등)이므로 버린다.
        local function children_of(item, d)
            if d <= 0 then return nil end
            local k = key_of(item)
            if visited[k] then return nil end
            visited[k] = true
            -- 같은 심볼은 하나로 합침 (outgoing getenv ×4, 같은 호출자 등).
            -- 서버에는 받은 그대로(clean) 보냄. selectionRange를 호출지로
            -- 덮으면 서버가 엉뚱한 심볼로 매칭함. 점프용 지점은 _sites에 따로.
            local res = client.request_sync(method, {
                item = {
                    name = item.name,
                    kind = item.kind,
                    detail = item.detail,
                    uri = item.uri,
                    range = item.range,
                    selectionRange = item.selectionRange,
                    tags = item.tags,
                    data = item.data,
                },
            }, 5000, buf)
            if not (res and res.result) then return nil end
            local groups, order = {}, {}
            -- 병합된 생성자(__new__+__init__)는 같은 호출지를 두 번 넣지 않는다.
            local function add_site(g, site)
                for _, ex in ipairs(g.sites) do
                    local a, b = ex.range, site.range
                    if ex.uri == site.uri and a.start.line == b.start.line and a.start.character == b.start.character
                        and a["end"].line == b["end"].line and a["end"].character == b["end"].character then
                        return
                    end
                end
                table.insert(g.sites, site)
            end
            for _, call in ipairs(res.result) do
                local raw = incoming and call.from or call.to
                if raw then
                    local r = raw.range and raw.range.start or { line = 0, character = 0 }
                    local gk = (raw.uri or "") .. ":" .. r.line .. ":" .. r.character .. ":" .. (raw.name or "")
                    local ctor_class
                    if not incoming and (raw.name == "__init__" or raw.name == "__new__") then
                        local fr = call.fromRanges and call.fromRanges[1]
                        ctor_class = ctor_class_from_site(item.uri, fr)
                        if ctor_class then
                            -- 같은 생성 클래스의 __new__/__init__를 한 행으로 병합.
                            gk = "ctor:" .. ctor_class .. ":" .. (raw.uri or "")
                        end
                    end
                    local g = groups[gk]
                    if not g then
                        g = { node = vim.deepcopy(raw), sites = {}, key = gk }
                        if ctor_class then g.node._ctor_class = ctor_class end
                        groups[gk] = g
                        table.insert(order, g)
                    elseif ctor_class then
                        -- 대표는 __init__ 우선 (__new__만 있으면 그대로).
                        if raw.name == "__init__" and g.node.name ~= "__init__" then
                            local keep = g.sites
                            g.node = vim.deepcopy(raw)
                            g.node._ctor_class = ctor_class
                            g.sites = keep
                        end
                    end
                    local site_uri = incoming and raw.uri or item.uri
                    if site_uri then
                        for _, fr in ipairs(call.fromRanges or {}) do
                            add_site(g, { uri = site_uri, range = fr })
                        end
                    end
                end
            end
            -- callee(outgoing)는 호출 위치(source) 순서, caller(incoming)는 경로 순서.
            for i, g in ipairs(order) do g.idx = i end
            if incoming then
                local fnames = {}
                for _, g in ipairs(order) do
                    fnames[g] = g.node.uri and vim.uri_to_fname(g.node.uri) or ""
                end
                table.sort(order, function(a, b)
                    if fnames[a] == fnames[b] then return a.idx < b.idx end
                    return fnames[a] < fnames[b]
                end)
            else
                local pos = {}
                for _, g in ipairs(order) do
                    local s = g.sites[1]
                    pos[g] = s and s.range.start or { line = math.huge, character = 0 }
                end
                -- 같은 호출 위치에서 __new__가 __init__보다 먼저 실행된다.
                local function order_rank(name)
                    if name == "__new__" then return 0 end
                    if name == "__init__" then return 1 end
                    return 2
                end
                table.sort(order, function(a, b)
                    local pa, pb = pos[a], pos[b]
                    if pa.line ~= pb.line then return pa.line < pb.line end
                    if pa.character ~= pb.character then return pa.character < pb.character end
                    local ra, rb = order_rank(a.node.name), order_rank(b.node.name)
                    if ra ~= rb then return ra < rb end
                    return a.idx < b.idx
                end)
            end
            local keys = {}
            for _, g in ipairs(order) do
                table.insert(keys, g.key)
            end
            table.sort(keys)
            local level_sig = table.concat(keys, "\n")
            local out = {}
            for _, g in ipairs(order) do
                if #g.sites > 0 then
                    g.node._site = { uri = g.sites[1].uri, range = g.sites[1].range }
                    g.node._sites = {}
                    for _, s in ipairs(g.sites) do
                        table.insert(g.node._sites, {
                            uri = s.uri,
                            range = s.range,
                            fname = vim.uri_to_fname(s.uri),
                            encoding = client.offset_encoding,
                        })
                    end
                end
                g.node._ncalls = math.max(#g.sites, 1)
                local children, child_sig = children_of(g.node, d - 1)
                if children and child_sig == level_sig then children = nil end
                g.node.children = children
                table.insert(out, g.node)
            end
            return (#out > 0 and out or nil), level_sig
        end
        -- depth는 root 포함 레벨 수. depth 2 = root + 1단계.
        local roots = {}
        for _, root in ipairs(starter) do
            local node = vim.deepcopy(root)
            node._is_root = true
            node.children = children_of(node, depth - 1)
            table.insert(roots, node)
        end
        -- 접힘 표시용 숨은 자손 수.
        local function count_desc(node)
            local total = 0
            for _, c in ipairs(node.children or {}) do
                total = total + 1 + count_desc(c)
            end
            node._desc = total
            return total
        end
        for _, root in ipairs(roots) do
            count_desc(root)
        end
        -- DFS 순서 = 변환 후 items 순서와 1:1. 깊이/뱃지 정보를 옮김.
        local flat = {}
        local function walk(nodes, d)
            for _, n in ipairs(nodes or {}) do
                n._depth = d
                table.insert(flat, n)
                walk(n.children, d + 1)
            end
        end
        walk(roots, 1)
        local items =
            require("snacks.picker.source.lsp").results_to_items(client, roots, { default_uri = starter[1].uri })
        for i, item in ipairs(items) do
            item.tree = true
            local n = flat[i]
            if n then
                item._call_depth = n._depth
                item._ncalls = n._ncalls
                item._call_root = n._is_root
                item._desc = n._desc
                item._sites = n._sites
                item._ctor_class = n._ctor_class
                -- 점프는 호출 지점(_site). 정의(range)는 peek용으로 유지.
                if n._site and n._site.range then
                    local r = n._site.range
                    item.loc = { uri = n._site.uri, range = r, encoding = client.offset_encoding }
                    item.pos = { r.start.line + 1, r.start.character }
                    item.end_pos = { r["end"].line + 1, r["end"].character }
                    item.file = vim.uri_to_fname(n._site.uri)
                end
            end
            -- 정의 경로: 행 표시 + fuzzy 필터용. 호출지는 item.file/loc.
            local raw = item.item or {}
            local def_uri = raw.uri or (item.loc and item.loc.uri)
            local def_range = raw.selectionRange or raw.range or (item.loc and item.loc.range)
            if def_uri then item._def_file = vim.uri_to_fname(def_uri) end
            if def_range then item._def_line = def_range.start.line + 1 end
            if item._def_file then
                item.text = (item.text or item.name or "") .. " " .. item._def_file
                if item.file and item.file ~= item._def_file then item.text = item.text .. " " .. item.file end
            end
        end
        if picker then
            -- keep_parents는 매칭 항목 뒤에 부모를 덧붙여 순서를 깨뜨린다.
            -- matcher 완료 후 display()가 매긴 표시 순서로 되돌린다.
            picker.matcher.opts.on_done = function()
                if picker.closed or not picker.list then return end
                table.sort(picker.list.items, function(a, b)
                    return (a._call_tree_pos or 1e9) < (b._call_tree_pos or 1e9)
                end)
                picker.list.dirty = true
                picker.list:update({ force = true })
            end
            picker._call_tree_full = items
            picker._call_tree_root = items[1] and picker_item_to_root(items[1]) or nil
        end
        return display(items)
    end
end
local call_tree_pick = function(incoming, opts)
    opts = opts or {}
    -- count는 키맵 실행 시점에 전달 (모듈 안에서 vim.v.count를 직접 읽으면
    -- headless 등 비인터랙티브 호출에서 엉뚱한 값이 잡힘). 없으면 5.
    local depth = opts.depth or 5
    local reopen = function(root, maxd)
        local o = { depth = depth, root = root, max_depth = maxd }
        if incoming then
            M.incoming_tree(o)
        else
            M.outgoing_tree(o)
        end
    end
    local base_title = (incoming and "Callers" or "Callees") .. " Tree"
    local function set_title(picker)
        local cur = picker.opts._call_tree_max_depth or depth
        picker.title = base_title .. " · lv." .. math.min(cur, depth)
        picker:update_titles()
    end
    -- 다시 찾은 뒤 같은 item을 찾아 커서를 되돌린다 (같은 항목 위에 유지).
    local function refind(picker, item)
        item = item or picker:current()
        picker:find({
            on_done = function()
                -- matcher의 keep_parents on_done이 커서를 앞으로 돌리므로 그 뒤에
                -- 실행되도록 schedule을 한 번 더 둔다.
                vim.schedule(function()
                    if not item or picker.closed or not picker.list then return end
                    for i = 1, picker.list:count() do
                        if picker.list:get(i) == item then
                            picker.list:view(i)
                            return
                        end
                    end
                end)
            end,
        })
    end
    local actions = {
        tree_reroot = function(picker)
            local root = picker_item_to_root(picker:current())
            if not root then
                vim.notify("리루트할 항목 없음", vim.log.levels.WARN)
                return
            end
            picker:close()
            vim.schedule(function() reopen(root, picker.opts._call_tree_max_depth) end)
        end,
        tree_peek_def = function(picker) call_tree_peek(picker) end,
        tree_switch = function(picker)
            local root = picker._call_tree_root
            if not root then
                vim.notify("전환할 root 없음", vim.log.levels.WARN)
                return
            end
            local nxt_incoming = not incoming
            local maxd = picker.opts._call_tree_max_depth
            picker:close()
            vim.schedule(function()
                local o = { depth = depth, root = root, max_depth = maxd }
                if nxt_incoming then
                    M.incoming_tree(o)
                else
                    M.outgoing_tree(o)
                end
            end)
        end,
        tree_toggle_sites = function(picker)
            local cur = picker:current()
            if not cur or not cur._sites or #cur._sites <= 1 then
                vim.notify("다중 호출 지점 없음", vim.log.levels.INFO)
                return
            end
            picker._call_tree_expanded = picker._call_tree_expanded or {}
            picker._call_tree_expanded[cur] = not picker._call_tree_expanded[cur] or nil
            refind(picker, cur)
        end,
        tree_depth_reset = function(picker)
            picker.opts._call_tree_max_depth = nil
            set_title(picker)
            refind(picker)
        end,
        tree_depth_less = function(picker)
            local cur = picker.opts._call_tree_max_depth or depth
            local nxt = math.max(1, cur - 1)
            picker.opts._call_tree_max_depth = nxt < depth and nxt or nil
            set_title(picker)
            refind(picker)
        end,
        tree_depth_more = function(picker)
            local cur = picker.opts._call_tree_max_depth or depth
            local nxt = math.min(depth, cur + 1)
            if nxt >= depth then
                picker.opts._call_tree_max_depth = nil
            else
                picker.opts._call_tree_max_depth = nxt
            end
            set_title(picker)
            refind(picker)
        end,
    }
    local keys = {
        ["r"] = { "tree_reroot", desc = "이 항목을 root로" },
        ["d"] = { "tree_peek_def", desc = "정의 peek" },
        ["e"] = { "tree_toggle_sites", desc = "호출 지점 펼치기/접기" },
        ["<A-t>"] = { "tree_switch", desc = "callers/callees 전환" },
        ["<A-0>"] = { "tree_depth_reset", desc = "접기 해제" },
        ["<A-h>"] = { "tree_depth_less", desc = "깊이 한 단계 줄이기" },
        ["<A-l>"] = { "tree_depth_more", desc = "깊이 한 단계 늘리기" },
    }
    local input_keys = {
        ["<C-d>"] = { "tree_peek_def", mode = { "i", "n" }, desc = "정의 peek" },
        ["<A-t>"] = { "tree_switch", mode = { "i", "n" }, desc = "callers/callees 전환" },
        ["<A-0>"] = { "tree_depth_reset", mode = { "i", "n" }, desc = "접기 해제" },
        ["<A-h>"] = { "tree_depth_less", mode = { "i", "n" }, desc = "깊이 한 단계 줄이기" },
        ["<A-l>"] = { "tree_depth_more", mode = { "i", "n" }, desc = "깊이 한 단계 늘리기" },
    }
    -- preview 창에서도 같은 동작을 쓰고 footer에 힌트를 띄운다.
    local preview_keys = {
        ["r"] = { "tree_reroot", desc = "리루트" },
        ["d"] = { "tree_peek_def", desc = "정의부" },
        ["<C-d>"] = { "tree_peek_def", desc = "정의부" },
        ["e"] = { "tree_toggle_sites", desc = "펼치기" },
        ["<A-t>"] = { "tree_switch", desc = "전환" },
        ["<A-h>"] = { "tree_depth_less", desc = "깊이-" },
        ["<A-l>"] = { "tree_depth_more", desc = "깊이+" },
    }
    for n = 1, 9 do
        local name = "tree_depth_" .. n
        actions[name] = function(picker)
            picker.opts._call_tree_max_depth = n
            set_title(picker)
            refind(picker)
        end
        keys["<A-" .. n .. ">"] = { name, desc = n .. "단계까지만" }
        input_keys["<A-" .. n .. ">"] = { name, mode = { "i", "n" }, desc = n .. "단계까지만" }
    end
    snp.pick({
        source = incoming and "lsp_incoming_tree" or "lsp_outgoing_tree",
        finder = call_tree_finder(incoming),
        format = call_tree_format(incoming),
        -- git log처럼 자식 picker를 열 때 부모가 닫히지 않게.
        auto_close = false,
        title = base_title .. " · lv." .. math.min(opts.max_depth or depth, depth),
        depth = depth,
        root = opts.root,
        _call_tree_max_depth = opts.max_depth,
        actions = actions,
        win = {
            input = { keys = input_keys },
            list = { keys = keys },
            preview = {
                keys = preview_keys,
                footer_keys = { "r", "d", "<C-d>", "e", "<A-h>", "<A-l>", "<A-t>" },
            },
        },
    })
end
M.incoming_tree = function(opts) call_tree_pick(true, opts) end
M.outgoing_tree = function(opts) call_tree_pick(false, opts)
end
M.incoming_calls = function(opts)
    snp.pick(vim.tbl_extend("force", {
        source = "lsp_incoming",
        finder = call_hierarchy_finder(true),
        format = "lsp_symbol",
        title = "Incoming Calls",
    }, opts or {}))
end
M.outgoing_calls = function(opts)
    snp.pick(vim.tbl_extend("force", {
        source = "lsp_outgoing",
        finder = call_hierarchy_finder(false),
        format = "lsp_symbol",
        title = "Outgoing Calls",
    }, opts or {}))
end

return M
