return {
    "sindrets/diffview.nvim",
    dependencies = {
        "nvim-lua/plenary.nvim",
        "lukas-reineke/indent-blankline.nvim",
    },
    cmd = { "DiffviewFileHistory", "DiffviewOpen" },
    config = function()
        local actions = require("diffview.actions")

        local git_add_patch = function()
            -- fugitive 'I' on panel or view
            actions.goto_file_tab()
            vim.cmd("G add -p " .. vim.fn.expand("%"))
            vim.cmd("only")
        end

        -- Resolve the real file behind the current Diffview entry, mirroring
        -- diffview.actions.prepare_goto_file. Returns the FileEntry and the
        -- cursor in the main diff window when that entry is the open one.
        local function cur_file_and_cursor()
            local view = require("diffview.lib").get_current_view()
            if not view then return nil end

            local ok, file = pcall(function() return view:infer_cur_file() end)
            -- Panel cursor may sit on a header line with no entry under it.
            -- Fall back to the file currently open in the view.
            if (not ok or not file) and view.panel then
                file = (view.panel.cur_item and view.panel.cur_item[2]) or view.panel.cur_file
            end
            if not file or not file.absolute_path then return nil end

            if vim.fn.filereadable(file.absolute_path) == 0 then
                vim.notify("File does not exist on disk: " .. file.absolute_path, vim.log.levels.WARN)
                return nil
            end

            local cursor
            if file == view.cur_entry and view.cur_layout then
                local win = view.cur_layout:get_main_win()
                if win then cursor = vim.api.nvim_win_get_cursor(win.id) end
            end

            return file, cursor
        end

        -- Open the resolved file in a new window created with `cmd`
        -- ("vnew" / "new" / "tabnew"), mirroring diffview.actions.goto_file_*.
        local function open_cur_file_in_split(cmd)
            local file, cursor = cur_file_and_cursor()
            if not file then return end

            vim.cmd(cmd)
            local temp_bufnr = vim.api.nvim_get_current_buf()
            if file.layout then file.layout:restore_winopts() end
            vim.cmd("keepalt edit " .. vim.fn.fnameescape(file.absolute_path))

            if temp_bufnr ~= vim.api.nvim_get_current_buf() then
                vim.api.nvim_buf_delete(temp_bufnr, { force = true })
            end
            if cursor then vim.api.nvim_win_set_cursor(0, cursor) end
        end

        local function goto_file_vsplit() open_cur_file_in_split("vnew") end
        local function goto_file_hsplit() open_cur_file_in_split("new") end
        local function goto_file_new_tab() open_cur_file_in_split("tabnew") end

        local function goto_file_selected_tab()
            local file, cursor = cur_file_and_cursor()
            if not file then return end

            require("buf_win_tab.modules.select_tab").selectTab(function(tab_id)
                if not tab_id then return end
                vim.cmd(tab_id .. "tabnext")
                vim.cmd("vsplit " .. vim.fn.fnameescape(file.absolute_path))
                if cursor then vim.api.nvim_win_set_cursor(0, cursor) end
            end)
        end

        require("diffview").setup({
            diff_binaries = false, -- Show diffs for binaries
            enhanced_diff_hl = false, -- See |diffview-config-enhanced_diff_hl|
            git_cmd = { "git" }, -- The git executable followed by default args.
            hg_cmd = { "hg" }, -- The hg executable followed by default args.
            use_icons = true, -- Requires nvim-web-devicons
            show_help_hints = true, -- Show hints for how to open the help panel
            watch_index = true, -- Update views and index buffers when the git index changes.
            icons = { -- Only applies when use_icons is true.
                folder_closed = "",
                folder_open = "",
            },
            signs = { fold_closed = "", fold_open = "", done = "✓" },
            view = {
                -- Configure the layout and behavior of different types of views.
                -- Available layouts:
                --  'diff1_plain'
                --    |'diff2_horizontal'
                --    |'diff2_vertical'
                --    |'diff3_horizontal'
                --    |'diff3_vertical'
                --    |'diff3_mixed'
                --    |'diff4_mixed'
                -- For more info, see |diffview-config-view.x.layout|.
                default = {
                    -- Config for changed files, and staged files in diff views.
                    layout = "diff2_horizontal",
                    disable_diagnostics = false, -- Temporarily disable diagnostics for diff buffers while in the view.
                    winbar_info = false, -- See |diffview-config-view.x.winbar_info|
                },
                merge_tool = {
                    -- Config for conflicted files in diff views during a merge or rebase.
                    layout = "diff3_horizontal",
                    disable_diagnostics = true, -- Temporarily disable diagnostics for diff buffers while in the view.
                    winbar_info = true, -- See |diffview-config-view.x.winbar_info|
                },
                file_history = {
                    -- Config for changed files in file history views.
                    layout = "diff2_horizontal",
                    disable_diagnostics = false, -- Temporarily disable diagnostics for diff buffers while in the view.
                    winbar_info = false, -- See |diffview-config-view.x.winbar_info|
                },
            },
            file_panel = {
                listing_style = "tree", -- One of 'list' or 'tree'
                tree_options = { -- Only applies when listing_style is 'tree'
                    flatten_dirs = true, -- Flatten dirs that only contain one single dir
                    folder_statuses = "only_folded", -- One of 'never', 'only_folded' or 'always'.
                },
                win_config = { -- See |diffview-config-win_config|
                    position = "left",
                    width = 35,
                    win_opts = {},
                },
            },
            file_history_panel = {
                log_options = { -- See |diffview-config-log_options|
                    git = {
                        single_file = { diff_merges = "combined" },
                        multi_file = { diff_merges = "first-parent" },
                    },
                    hg = { single_file = {}, multi_file = {} },
                },
                win_config = { -- See |diffview-config-win_config|
                    position = "top",
                    height = 20,
                    win_opts = {},
                },
            },
            commit_log_panel = {
                win_config = {
                    win_opts = { winhighlight = "SignColumn:DiffviewMessageSignColumn" },
                }, -- See |diffview-config-win_config|
            },
            default_args = { -- Default args prepended to the arg-list for the listed commands
                DiffviewOpen = {},
                DiffviewFileHistory = {},
            },
            hooks = {}, -- See |diffview-config-hooks|
            keymaps = {
                disable_defaults = false, -- Disable the default keymaps
                view = {
                    -- The `view` bindings are active in the diff buffers, only when the current
                    -- tabpage is a Diffview.
                    { "n", "<tab>", actions.select_next_entry, { desc = "Open the diff for the next file" } },
                    { "n", "<s-tab>", actions.select_prev_entry, { desc = "Open the diff for the previous file" } },
                    -- { "n", "[F", actions.select_first_entry, { desc = "Open the diff for the first file" } },
                    { "n", "[F", false },
                    -- { "n", "]F", actions.select_last_entry, { desc = "Open the diff for the last file" } },
                    { "n", "]F", false },
                    -- Replaced by ,s{v|x|t|T} below. `false` overrides Diffview defaults
                    -- (disable_defaults = false would otherwise resurrect these).
                    { "n", "gf", false },
                    { "n", "<C-w><C-f>", false },
                    { "n", "<C-w>gf", false },
                    { "n", ",sv", goto_file_vsplit, { desc = "Open file in vertical split (Diffview tab)" } },
                    { "n", ",sx", goto_file_hsplit, { desc = "Open file in horizontal split (Diffview tab)" } },
                    { "n", ",st", goto_file_new_tab, { desc = "Open file in new tab" } },
                    { "n", ",sT", goto_file_selected_tab, { desc = "Open file in selected tab" } },
                    -- { "n", "<leader>e", actions.focus_files, { desc = "Bring focus to the file panel" } },
                    { "n", "<leader>e", false },
                    -- { "n", "<leader>b", actions.toggle_files, { desc = "Toggle the file panel." } },
                    { "n", "<leader>b", false },
                    { "n", ",e", actions.focus_files, { desc = "Bring focus to the file panel" } },
                    { "n", ",b", actions.toggle_files, { desc = "Toggle the file panel." } },
                    -- { "n", "I", git_add_patch, { desc = "Git add --patch" } },
                    { "n", "I", false },
                    -- { "n", "g<C-x>", actions.cycle_layout, { desc = "Cycle through available layouts." } },
                    { "n", "g<C-x>", false },
                    { "n", "cp", actions.prev_conflict, { desc = "In the merge-tool: jump to the previous conflict" } },
                    { "n", "cn", actions.next_conflict, { desc = "In the merge-tool: jump to the next conflict" } },
                    -- Conflict navigation is cp/cn only ([x/]x in defaults).
                    -- { "n", "[x", actions.prev_conflict, { desc = "Go to the previous conflict" } },
                    { "n", "[x", false },
                    -- { "n", "]x", actions.next_conflict, { desc = "Go to the next conflict" } },
                    { "n", "]x", false },
                    { "n", "<leader>co", actions.conflict_choose("ours"), { desc = "Choose the OURS version of a conflict" } },
                    { "n", "<leader>ct", actions.conflict_choose("theirs"), { desc = "Choose the THEIRS version of a conflict" } },
                    { "n", "<leader>cb", actions.conflict_choose("base"), { desc = "Choose the BASE version of a conflict" } },
                    { "n", "<leader>ca", actions.conflict_choose("all"), { desc = "Choose all the versions of a conflict" } },
                    { "n", "dx", actions.conflict_choose("none"), { desc = "Delete the conflict region" } },
                    { "n", "<leader>cO", actions.conflict_choose_all("ours"), { desc = "Choose the OURS version of a conflict for the whole file" } },
                    { "n", "<leader>cT", actions.conflict_choose_all("theirs"), { desc = "Choose the THEIRS version of a conflict for the whole file" } },
                    { "n", "<leader>cB", actions.conflict_choose_all("base"), { desc = "Choose the BASE version of a conflict for the whole file" } },
                    { "n", "<leader>cA", actions.conflict_choose_all("all"), { desc = "Choose all the versions of a conflict for the whole file" } },
                    { "n", "dX", actions.conflict_choose_all("none"), { desc = "Delete the conflict region for the whole file" } },
                },
                diff1 = {
                    -- Mappings in single window diff layouts
                    { "n", "g?", actions.help({ "view", "diff1" }), { desc = "Open the help panel" } },
                },
                diff2 = {
                    -- Mappings in 2-way diff layouts
                    { "n", "g?", actions.help({ "view", "diff2" }), { desc = "Open the help panel" } },
                    { "n", "cn", "]c" },
                    { "n", "cp", "[c" },
                },
                diff3 = {
                    -- Mappings in 3-way diff layouts
                    { { "n", "x" }, "2do", actions.diffget("ours"), { desc = "Obtain the diff hunk from the OURS version of the file" } },
                    { { "n", "x" }, "3do", actions.diffget("theirs"), { desc = "Obtain the diff hunk from the THEIRS version of the file" } },
                    { "n", "g?", actions.help({ "view", "diff3" }), { desc = "Open the help panel" } },
                },
                diff4 = {
                    -- Mappings in 4-way diff layouts
                    { { "n", "x" }, "1do", actions.diffget("base"), { desc = "Obtain the diff hunk from the BASE version of the file" } },
                    { { "n", "x" }, "2do", actions.diffget("ours"), { desc = "Obtain the diff hunk from the OURS version of the file" } },
                    { { "n", "x" }, "3do", actions.diffget("theirs"), { desc = "Obtain the diff hunk from the THEIRS version of the file" } },
                    { { "n" }, "g?", actions.help({ "view", "diff4" }), { desc = "Open the help panel" } },
                },
                file_panel = {
                    { "n", "j", actions.next_entry, { desc = "Bring the cursor to the next file entry" } },
                    -- { "n", "<down>", actions.next_entry, { desc = "Bring the cursor to the next file entry" } },
                    { "n", "<down>", false },
                    { "n", "k", actions.prev_entry, { desc = "Bring the cursor to the previous file entry" } },
                    -- { "n", "<up>", actions.prev_entry, { desc = "Bring the cursor to the previous file entry" } },
                    { "n", "<up>", false },
                    -- { "n", "<cr>", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    { "n", "<cr>", false },
                    { "n", "o", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    -- { "n", "l", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    { "n", "l", false },
                    -- { "n", "<2-LeftMouse>", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    { "n", "<2-LeftMouse>", false },
                    -- Git-state-changing mappings disabled. `false` overrides Diffview
                    -- defaults (disable_defaults = false would resurrect s, -, S, U, X).
                    -- { "n", "a", actions.toggle_stage_entry, { desc = "Stage / unstage the selected entry" } },
                    { "n", "a", false },
                    -- { "n", "I", git_add_patch, { desc = "Git add --patch" } },
                    { "n", "I", false },
                    -- { "n", "-", actions.toggle_stage_entry, { desc = "Stage / unstage the selected entry" } },
                    { "n", "-", false },
                    -- { "n", "s", actions.toggle_stage_entry, { desc = "Stage / unstage the selected entry" } },
                    { "n", "s", false },
                    -- { "n", "S", actions.stage_all, { desc = "Stage all entries" } },
                    { "n", "S", false },
                    -- { "n", "U", actions.unstage_all, { desc = "Unstage all entries" } },
                    { "n", "U", false },
                    -- { "n", "X", actions.restore_entry, { desc = "Restore entry to the state on the left side" } },
                    { "n", "X", false },
                    { "n", "L", actions.open_commit_log, { desc = "Open the commit log panel" } },
                    -- Fold/unfold is done with o (select_entry toggles folds on dirs).
                    -- { "n", "zo", actions.open_fold, { desc = "Expand fold" } },
                    { "n", "zo", false },
                    -- { "n", "h", actions.close_fold, { desc = "Collapse fold" } },
                    { "n", "h", false },
                    -- { "n", "zc", actions.close_fold, { desc = "Collapse fold" } },
                    { "n", "zc", false },
                    -- { "n", "za", actions.toggle_fold, { desc = "Toggle fold" } },
                    { "n", "za", false },
                    -- { "n", "zR", actions.open_all_folds, { desc = "Expand all folds" } },
                    { "n", "zR", false },
                    -- { "n", "zM", actions.close_all_folds, { desc = "Collapse all folds" } },
                    { "n", "zM", false },
                    -- { "n", "<c-b>", actions.scroll_view(-0.25), { desc = "Scroll the view up" } },
                    { "n", "<c-b>", false },
                    -- { "n", "<c-f>", actions.scroll_view(0.25), { desc = "Scroll the view down" } },
                    { "n", "<c-f>", false },
                    { "n", "<tab>", actions.select_next_entry, { desc = "Open the diff for the next file" } },
                    { "n", "<s-tab>", actions.select_prev_entry, { desc = "Open the diff for the previous file" } },
                    -- { "n", "[F", actions.select_first_entry, { desc = "Open the diff for the first file" } },
                    { "n", "[F", false },
                    -- { "n", "]F", actions.select_last_entry, { desc = "Open the diff for the last file" } },
                    { "n", "]F", false },
                    -- Replaced by ,s{v|x|t|T} below. `false` overrides Diffview defaults.
                    { "n", "gf", false },
                    { "n", "<C-w><C-f>", false },
                    { "n", "<C-w>gf", false },
                    { "n", ",sv", goto_file_vsplit, { desc = "Open file in vertical split (Diffview tab)" } },
                    { "n", ",sx", goto_file_hsplit, { desc = "Open file in horizontal split (Diffview tab)" } },
                    { "n", ",st", goto_file_new_tab, { desc = "Open file in new tab" } },
                    { "n", ",sT", goto_file_selected_tab, { desc = "Open file in selected tab" } },
                    { "n", "i", actions.listing_style, { desc = "Toggle between 'list' and 'tree' views" } },
                    { "n", "f", actions.toggle_flatten_dirs, { desc = "Flatten empty subdirectories in tree listing style" } },
                    { "n", "R", actions.refresh_files, { desc = "Update stats and entries in the file list" } },
                    -- { "n", "<leader>e", actions.focus_files, { desc = "Bring focus to the file panel" } },
                    { "n", "<leader>e", false },
                    -- { "n", "<leader>b", actions.toggle_files, { desc = "Toggle the file panel" } },
                    { "n", "<leader>b", false },
                    { "n", ",e", actions.focus_files, { desc = "Bring focus to the file panel" } },
                    { "n", ",b", actions.toggle_files, { desc = "Toggle the file panel" } },
                    -- { "n", "g<C-x>", actions.cycle_layout, { desc = "Cycle available layouts" } },
                    { "n", "g<C-x>", false },
                    -- Conflict navigation is cp/cn in the view only.
                    -- { "n", "[x", actions.prev_conflict, { desc = "Go to the previous conflict" } },
                    { "n", "[x", false },
                    -- { "n", "]x", actions.next_conflict, { desc = "Go to the next conflict" } },
                    { "n", "]x", false },
                    { "n", "g?", actions.help("file_panel"), { desc = "Open the help panel" } },
                    { "n", "<leader>cO", actions.conflict_choose_all("ours"), { desc = "Choose the OURS version of a conflict for the whole file" } },
                    { "n", "<leader>cT", actions.conflict_choose_all("theirs"), { desc = "Choose the THEIRS version of a conflict for the whole file" } },
                    { "n", "<leader>cB", actions.conflict_choose_all("base"), { desc = "Choose the BASE version of a conflict for the whole file" } },
                    { "n", "<leader>cA", actions.conflict_choose_all("all"), { desc = "Choose all the versions of a conflict for the whole file" } },
                    { "n", "dX", actions.conflict_choose_all("none"), { desc = "Delete the conflict region for the whole file" } },
                },
                file_history_panel = {
                    { "n", "g!", actions.options, { desc = "Open the option panel" } },
                    -- { "n", "<C-A-d>", actions.open_in_diffview, { desc = "Open the entry under the cursor in a diffview" } },
                    { "n", "<C-A-d>", false },
                    { "n", "y", actions.copy_hash, { desc = "Copy the commit hash of the entry under the cursor" } },
                    { "n", "L", actions.open_commit_log, { desc = "Show commit details" } },
                    -- { "n", "X", actions.restore_entry, { desc = "Restore file to the state from the selected entry" } },
                    { "n", "X", false },
                    -- Fold/unfold is done with o (select_entry toggles entry folds).
                    -- { "n", "zo", actions.open_fold, { desc = "Expand fold" } },
                    { "n", "zo", false },
                    -- { "n", "zc", actions.close_fold, { desc = "Collapse fold" } },
                    { "n", "zc", false },
                    -- { "n", "h", actions.close_fold, { desc = "Collapse fold" } },
                    { "n", "h", false },
                    -- { "n", "za", actions.toggle_fold, { desc = "Toggle fold" } },
                    { "n", "za", false },
                    -- { "n", "zR", actions.open_all_folds, { desc = "Expand all folds" } },
                    { "n", "zR", false },
                    -- { "n", "zM", actions.close_all_folds, { desc = "Collapse all folds" } },
                    { "n", "zM", false },
                    { "n", "df", actions.open_in_diffview, { desc = "Open the entry under the cursor in a diffview" } },
                    { "n", "j", actions.next_entry, { desc = "Bring the cursor to the next file entry" } },
                    -- { "n", "<down>", actions.next_entry, { desc = "Bring the cursor to the next file entry" } },
                    { "n", "<down>", false },
                    { "n", "k", actions.prev_entry, { desc = "Bring the cursor to the previous file entry" } },
                    -- { "n", "<up>", actions.prev_entry, { desc = "Bring the cursor to the previous file entry" } },
                    { "n", "<up>", false },
                    -- { "n", "<cr>", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    { "n", "<cr>", false },
                    { "n", "o", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    -- { "n", "l", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    { "n", "l", false },
                    -- { "n", "<2-LeftMouse>", actions.select_entry, { desc = "Open the diff for the selected entry" } },
                    { "n", "<2-LeftMouse>", false },
                    -- { "n", "<c-b>", actions.scroll_view(-0.25), { desc = "Scroll the view up" } },
                    { "n", "<c-b>", false },
                    -- { "n", "<c-f>", actions.scroll_view(0.25), { desc = "Scroll the view down" } },
                    { "n", "<c-f>", false },
                    { "n", "<tab>", actions.select_next_entry, { desc = "Open the diff for the next file" } },
                    { "n", "<s-tab>", actions.select_prev_entry, { desc = "Open the diff for the previous file" } },
                    -- { "n", "[F", actions.select_first_entry, { desc = "Open the diff for the first file" } },
                    { "n", "[F", false },
                    -- { "n", "]F", actions.select_last_entry, { desc = "Open the diff for the last file" } },
                    { "n", "]F", false },
                    -- Replaced by ,s{v|x|t|T} below. `false` overrides Diffview defaults.
                    { "n", "gf", false },
                    { "n", "<C-w><C-f>", false },
                    { "n", "<C-w>gf", false },
                    { "n", ",sv", goto_file_vsplit, { desc = "Open file in vertical split (Diffview tab)" } },
                    { "n", ",sx", goto_file_hsplit, { desc = "Open file in horizontal split (Diffview tab)" } },
                    { "n", ",st", goto_file_new_tab, { desc = "Open file in new tab" } },
                    { "n", ",sT", goto_file_selected_tab, { desc = "Open file in selected tab" } },
                    -- { "n", "<leader>e", actions.focus_files, { desc = "Bring focus to the file panel" } },
                    { "n", "<leader>e", false },
                    -- { "n", "<leader>b", actions.toggle_files, { desc = "Toggle the file panel" } },
                    { "n", "<leader>b", false },
                    { "n", ",e", actions.focus_files, { desc = "Bring focus to the file panel" } },
                    { "n", ",b", actions.toggle_files, { desc = "Toggle the file panel" } },
                    -- { "n", "g<C-x>", actions.cycle_layout, { desc = "Cycle available layouts" } },
                    { "n", "g<C-x>", false },
                    { "n", "g?", actions.help("file_history_panel"), { desc = "Open the help panel" } },
                },
                option_panel = {
                    { "n", "<tab>", actions.select_entry, { desc = "Change the current option" } },
                    { "n", "q", actions.close, { desc = "Close the panel" } },
                    { "n", "g?", actions.help("option_panel"), { desc = "Open the help panel" } },
                },
                help_panel = {
                    { "n", "q", actions.close, { desc = "Close help menu" } },
                    { "n", "<esc>", actions.close, { desc = "Close help menu" } },
                },
            },
        })
    end,
}
