return {
    "kelvinauta/focushere.nvim",
    cmd = { "FocusHere", "FocusClear", "FocusToggle" },
    config = function()
        require("focushere").setup()
        -- setup() hijacks normal `u` to undoFocus. Drop it to keep native undo.
        pcall(vim.keymap.del, "n", "u")

        -- C16: dim with FocusHereDim, not Comment.
        -- setup() creates :FocusHere bound to the ORIGINAL function value,
        -- so overriding fh.focusHere alone never takes effect.
        -- Re-create the commands after the override (root cause of
        -- the three previous no-op attempts).
        local fh = require("focushere")
        fh._last_range = fh._last_range or {}

        local function apply_focus(bufnr, start_line, end_line)
            if bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end
            local line_count = vim.api.nvim_buf_line_count(bufnr)
            local ns_id = fh.genereteNameSpace().namespace
            vim.api.nvim_buf_clear_namespace(bufnr, ns_id, 0, -1)
            if start_line > 1 then
                vim.api.nvim_buf_set_extmark(bufnr, ns_id, 0, 0, {
                    end_line = start_line - 1,
                    hl_group = "FocusHereDim",
                    hl_eol = true,
                })
            end
            if end_line < line_count then
                vim.api.nvim_buf_set_extmark(bufnr, ns_id, end_line, 0, {
                    end_line = line_count,
                    hl_group = "FocusHereDim",
                    hl_eol = true,
                })
            end
            fh._last_range[bufnr] = { start_line, end_line }
        end

        fh.focusHere = function()
            local start_line = vim.fn.getpos("'<")[2]
            local end_line = vim.fn.getpos("'>")[2]
            apply_focus(0, start_line, end_line)
        end

        -- normal ,<Space>: toggle. Remembers last range per buffer.
        fh.toggleHere = function()
            local bufnr = vim.api.nvim_get_current_buf()
            if fh.bufs_focused[bufnr] then
                fh.focusClear()
            else
                local r = fh._last_range[bufnr]
                if r then
                    apply_focus(bufnr, r[1], r[2])
                else
                    vim.notify("FocusHere: no previous focus", vim.log.levels.INFO)
                end
            end
        end

        pcall(vim.api.nvim_del_user_command, "FocusHere")
        pcall(vim.api.nvim_del_user_command, "FocusClear")
        pcall(vim.api.nvim_del_user_command, "FocusToggle")
        vim.api.nvim_create_user_command("FocusHere", function() fh.focusHere() end, { range = true })
        vim.api.nvim_create_user_command("FocusClear", function() fh.focusClear() end, {})
        vim.api.nvim_create_user_command("FocusToggle", function() fh.toggleHere() end, {})
    end,
}
