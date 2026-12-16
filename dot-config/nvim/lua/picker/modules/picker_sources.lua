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

return M
