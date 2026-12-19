local g_utils = require("utils")

function VDiffSplitOnTab()
    vim.cmd("sp | wincmd T")
    vim.cmd("Gvdiffsplit")
    vim.cmd("wincmd l")

    local tabnr = vim.fn.tabpagenr()
    vim.fn.settabvar(tabnr, "tabname", "Diff")
end

function DiffviewOpenWithVisualHash()
    local hash = require("utils").get_visual_text()
    vim.cmd("DiffviewOpen " .. hash .. "^.." .. hash)
end

function Visual_stage()
    local first_line = vim.fn.line("v")
    local last_line = vim.fn.getpos(".")[2]
    require("gitsigns").stage_hunk({ first_line, last_line })
    -- Switch back to normal mode, there may be a cleaner way to do this
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "t", false)
end

function Visual_undo_stage()
    local first_line = vim.fn.line("v")
    local last_line = vim.fn.getpos(".")[2]
    -- TODO:: undo_stage_hunk는 depreacted라 고하는데, 막상 안내하듯 바꿔보면 안되는데?
    -- https://github.com/lewis6991/gitsigns.nvim/commit/8b74e56
    -- require("gitsigns").stage_hunk({ first_line, last_line })
    require("gitsigns").undo_stage_hunk({ first_line, last_line })

    -- Switch back to normal mode, there may be a cleaner way to do this
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "t", false)
end

function Visual_reset()
    local first_line = vim.fn.line("v")
    local last_line = vim.fn.getpos(".")[2]
    require("gitsigns").reset_hunk({ first_line, last_line })
    -- Switch back to normal mode, there may be a cleaner way to do this
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "t", false)
end

function OpenCommitMsg()
    g_utils.save_cursor_position(true)
    vim.cmd("G commit")
end

function AmendCommitMsg()
    g_utils.save_cursor_position(true)
    vim.cmd("G commit --amend")
end

function OpenFugitiveStatus()
    local wins = vim.api.nvim_list_wins()

    -- Focus an existing fugitive status window instead of creating another split.
    for _, win in ipairs(wins) do
        if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == "" then
            local buf = vim.api.nvim_win_get_buf(win)
            if vim.b[buf].fugitive_type == "index" then
                vim.api.nvim_set_current_win(win)
                return
            end
        end
    end

    local tree_win
    for _, win in ipairs(wins) do
        if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == "" then
            local buf = vim.api.nvim_win_get_buf(win)
            if vim.bo[buf].filetype == "NvimTree" then
                tree_win = win
                break
            end
        end
    end

    local tree_width = tree_win and vim.api.nvim_win_get_width(tree_win) or nil
    vim.cmd("topleft G")
    if not tree_win then
        return
    end

    -- Keep the full-width top split, then move nvim-tree to a full-height left
    -- column: fugitive spans the top of every remaining window to its right.
    local status_win = vim.api.nvim_get_current_win()
    vim.api.nvim_set_current_win(tree_win)
    vim.cmd("wincmd H")
    if tree_width then vim.api.nvim_win_set_width(tree_win, tree_width) end
    vim.api.nvim_set_current_win(status_win)
end
