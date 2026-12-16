local g_util = require("utils")

local layout = {
    backdrop = true,
    --- Use the default layout or vertical if the window is too narrow
    preset = function() return vim.o.columns >= 120 and "default" or "full_dropdown" end,
}
local layouts = {
    -- Override 'default' layout
    default = {
        layout = {
            box = "horizontal",
            width = 0.8,
            min_width = 120,
            height = 0.8,
            {
                box = "vertical",
                border = "rounded",
                title = "{title} {live} {flags}",
                { win = "input", height = 1, border = "bottom" },
                { win = "list", border = "none" },
            },
            {
                win = "preview",
                title = "{preview}",
                border = "bold",
                width = 0.80,
                wo = {
                    winhighlight = {
                        NormalFloat = "SnacksPickerPreview",
                        FloatBorder = "SnacksPickerPreviewBorder",
                    },
                },
            },
        },
    },
    full = {
        layout = {
            box = "horizontal",
            row = 0.5,
            width = 1000,
            min_width = 80,
            height = 100,
            border = "none",
            {
                box = "vertical",
                border = "rounded",
                title = "{title} {live} {flags}",
                { win = "input", height = 1, border = "bottom" },
                { win = "list", border = "none" },
            },
            {
                win = "preview",
                title = "{preview}",
                border = "bold",
                width = 0.7,
                wo = {
                    winhighlight = {
                        NormalFloat = "SnacksPickerPreview",
                        FloatBorder = "SnacksPickerPreviewBorder",
                    },
                },
            },
        },
    },
    dropdown = {
        layout = {
            backdrop = false,
            row = 0.2,
            width = 0.4,
            min_width = 80,
            height = 0.5,
            border = "none",
            box = "vertical",
            { win = "preview", title = "{preview}", height = 0.5, border = "single" },
            {
                box = "vertical",
                border = "rounded",
                title = "{title} {live} {flags}",
                title_pos = "center",
                { win = "input", height = 1, border = "bottom" },
                { win = "list", border = "none" },
            },
        },
    },
    full_dropdown = {
        layout = {
            backdrop = true,
            row = 0.5,
            width = 1000,
            min_width = 80,
            height = 100,
            border = "none",
            box = "vertical",
            { win = "preview", title = "{preview}", height = 0.6, border = "single" },
            {
                box = "vertical",
                border = "none",
                title = "{title} {live} {flags}",
                title_pos = "center",
                { win = "input", height = 1, border = "bottom" },
                { win = "list", border = "none" },
            },
        },
    },
    right_dropdown = {
        layout = {
            backdrop = true,
            row = 0.5,
            width = 0.7,
            min_width = 80,
            col = 0.3,
            height = 100,
            border = "none",
            box = "vertical",
            { win = "preview", title = "{preview}", height = 0.8, border = "single" },
            {
                box = "vertical",
                border = "none",
                title = "{title} {live} {flags}",
                title_pos = "center",
                { win = "input", height = 1, border = "bottom" },
                { win = "list", border = "none" },
            },
        },
    },
    my_telescope_top = {
        layout = {
            box = "horizontal",
            backdrop = true,
            width = 0.8,
            height = 0.9,
            border = "none",
            {
                box = "vertical",
                {
                    win = "input",
                    height = 1,
                    border = "none",
                    title = "{title} {live} {flags}",
                    title_pos = "center",
                },
                { win = "list", title = " Results ", title_pos = "center", border = "none" },
            },
            {
                win = "preview",
                title = "{preview:Preview}",
                width = 0.45,
                border = "none",
                title_pos = "center",
            },
        },
    },
    lsp_select = {
        preview = false,
        layout = {
            backdrop = false,
            -- position = "bottom",
            width = 0.4,
            row = 0.02,
            col = 0.55,
            min_width = 55,
            height = 0.95,
            min_height = 3,
            box = "vertical",
            border = "rounded",
            title = "{title}",
            title_pos = "center",
            { win = "input", height = 2, border = "none" },
            { win = "list", border = "none" },
            {
                win = "preview",
                title = "",
                height = 0.5,
                border = "none",
                wo = {
                    winhighlight = {
                        NormalFloat = "SnacksPickerPreview",
                        FloatBorder = "SnacksPickerDropdownPreview",
                    },
                },
            },
        },
    },
}

---@class snacks.picker.matcher.Config
local matcher = {
    fuzzy = true, -- use fuzzy matching
    smartcase = true, -- use smartcase
    ignorecase = true, -- use ignorecase
    sort_empty = false, -- sort results when the search string is empty
    filename_bonus = true, -- give bonus for matching file names (last part of the path)
    file_pos = true, -- support patterns like `file:line:col` and `file:line`
    -- the bonusses below, possibly require string concatenation and path normalization,
    -- so this can have a performance impact for large lists and increase memory usage
    cwd_bonus = true, -- give bonus for matching files in the cwd
    frecency = true, -- frecency bonus
    history_bonus = false, -- give more weight to chronological order
}

---@class snacks.picker.formatters.Config
local formatters = {
    text = {
        ft = nil, ---@type string? filetype for highlighting
    },
    file = {
        filename_first = true, -- display filename before the file path
        truncate = 40, -- truncate the file path to (roughly) this length
        filename_only = false, -- only show the filename
        icon_width = 2, -- width of the icon (in characters)
        git_status_hl = true, -- use the git status highlight group for the filename
    },
    selected = {
        show_always = false, -- only show the selected column when there are multiple selections
        unselected = true, -- use the unselected icon for unselected items
    },
    severity = {
        icons = true, -- show severity icons
        level = false, -- show severity level
        ---@type "left"|"right"
        pos = "left", -- position of the diagnostics
    },
}

---@class snacks.picker.previewers.Config
local previewers = {
    diff = {
        builtin = true, -- use Neovim for previewing diffs (true) or use an external tool (false)
        cmd = { "delta" }, -- example to show a diff with delta
    },
    git = {
        builtin = true, -- use Neovim for previewing git output (true) or use git (false)
        -- native = true, uncomment this to use delta as I use it native diff tool for git
        args = {}, -- additional arguments passed to the git command. Useful to set pager options usin `-c ...`
    },
    file = {
        max_size = 1024 * 1024, -- 1MB
        max_line_length = 500, -- max line length
        ft = nil, ---@type string? filetype for highlighting. Use `nil` for auto detect
    },
    man_pager = nil, ---@type string? MANPAGER env to use for `man` preview
}

---@class snacks.picker.keymaps
local keymaps = {
    input = {
        -- to close the picker on ESC instead of going to normal mode,
        -- add the following keymap to your config
        -- ["<Esc>"] = { "close", mode = { "n", "i" } },
        ["/"] = "toggle_focus",
        ["<C-w>"] = { "<c-s-w>", mode = { "i" }, expr = true, desc = "delete word" },
        ["<CR>"] = { "confirm", mode = { "n", "i" } },
        -- ["<Down>"] = { "list_down", mode = { "i", "n" } },
        -- ["<Esc>"] = "cancel",
        ["<S-CR>"] = { { "pick_win", "jump" }, mode = { "n", "i" } },
        ["<S-Tab>"] = { "select_and_prev", mode = { "i", "n" } },
        ["<Tab>"] = { "select_and_next", mode = { "i", "n" } },
        ["<Up>"] = { "list_up", mode = { "i", "n" } },
        -- ["<a-d>"] = { "inspect", mode = { "n", "i" } },
        -- ["<a-f>"] = { "toggle_follow", mode = { "i", "n" } },
        ["<a-g>"] = { "toggle_live", mode = { "i", "n" } },
        -- ["<c-g>"] = { "toggle_live", mode = { "i", "n" } },
        ["<a-h>"] = { "toggle_hidden", mode = { "i", "n" } },
        ["<a-.>"] = { "toggle_ignored", mode = { "i", "n" } },
        ["<a-m>"] = { "toggle_maximize", mode = { "i", "n" } },
        ["<a-p>"] = { "toggle_preview", mode = { "i", "n" } },
        ["<a-l>"] = { "cycle_layout", mode = { "i", "n" } },
        ["<a-L>"] = { "cycle_layout_prev", mode = { "i", "n" } },
        ["<a-Space>"] = { "focus_preview", mode = { "i", "n" } },
        ["<c-a>"] = { "select_all", mode = { "n", "i" } },
        ["<a-k>"] = { "preview_scroll_up", mode = { "i", "n" } },
        ["<a-j>"] = { "preview_scroll_down", mode = { "i", "n" } },
        ["<c-j>"] = { "list_down", mode = { "i", "n" } },
        ["<c-k>"] = { "list_up", mode = { "i", "n" } },
        ["<c-n>"] = { "win_next", mode = { "i", "n" } },
        ["<c-p>"] = { "win_prev", mode = { "i", "n" } },
        ["<c-f>"] = { "list_scroll_down", mode = { "i", "n" } },
        ["<c-b>"] = { "list_scroll_up", mode = { "i", "n" } },
        ["<c-u>"] = "",
        ["<c-d>"] = "",
        ["<c-q>"] = { "qflist_all", mode = { "i", "n" } },
        ["<a-q>"] = { "qflist", mode = { "i", "n" } },
        ["<c-x>"] = { "split_multi", mode = { "i", "n" } },
        ["<c-s>"] = { "flash", mode = { "i", "n" } },
        ["<c-t>"] = { "tab_split_multi", mode = { "n", "i" } },
        ["<c-a-t>"] = { "select_to_tab_multi", mode = { "n", "i" } },
        ["<c-v>"] = { "vsplit_multi", mode = { "i", "n" } },
        ["<c-r>#"] = { "insert_alt", mode = "i" },
        ["<c-r>%"] = { "insert_filename", mode = "i" },
        ["<c-r><c-a>"] = { "insert_cWORD", mode = "i" },
        ["<c-r><c-f>"] = { "insert_file", mode = "i" },
        ["<c-r><c-l>"] = { "insert_line", mode = "i" },
        ["<c-r><c-p>"] = { "insert_file_full", mode = "i" },
        ["<c-r><c-w>"] = { "insert_cword", mode = "i" },
        ["<c-r><c-r>"] = {
            function() vim.cmd("norm! cc") end,
            mode = "i",
        },
        ["<c-Left>"] = { { "layout_left", "focus_input" }, mode = { "i", "n" } },
        -- ["<c-Down>"] = { { "layout_bottom", "focus_input" }, mode = { "i", "n" } }, -- this keymap is taken by tmux
        -- ["<c-Up>"] = { { "layout_top", "focus_input" }, mode = { "i", "n" } }, -- this keymap is taken by tmux
        ["<c-Right>"] = { { "resume_picker_ui", "focus_input" }, mode = { "i", "n" } },
        ["<c-e>"] = { "copy_and_close", mode = { "i", "n" }, desc = "Copy entry and close" },
        ["<a-e>"] = { "copy_keep_open", mode = { "i", "n" }, desc = "Copy entry" },
        ["<c-w>H"] = "",
        ["<c-w>J"] = "",
        ["<c-w>K"] = "",
        ["<c-w>L"] = "",
        ["?"] = "toggle_help_input",
        ["G"] = "list_bottom",
        ["gg"] = "list_top",
        ["j"] = "list_down",
        ["k"] = "list_up",
        -- ["gq"] = "close",
        ["gq"] = { "cancel", mode = { "i", "n" } },
        ["gQ"] = { "cancel", mode = { "i", "n" } },
        ["zb"] = "list_scroll_bottom",
        ["zt"] = "list_scroll_top",
        ["zz"] = "list_scroll_center",
    },
    list = {
        ["/"] = "toggle_focus",
        ["<2-LeftMouse>"] = "confirm",
        ["<CR>"] = "confirm",
        ["<Down>"] = "list_down",
        ["<Esc>"] = "cancel",
        ["<S-CR>"] = { { "pick_win", "jump" } },
        ["<S-Tab>"] = { "select_and_prev", mode = { "n", "x" } },
        ["<Tab>"] = { "select_and_next", mode = { "n", "x" } },
        ["<Up>"] = "list_up",
        -- ["<a-d>"] = "inspect",
        -- ["<a-f>"] = "toggle_follow",
        ["<a-g>"] = "toggle_live",
        ["<a-h>"] = "toggle_hidden",
        ["<a-.>"] = "toggle_ignored",
        ["<a-m>"] = "toggle_maximize",
        ["<a-p>"] = "toggle_preview",
        ["<a-l>"] = "cycle_layout",
        ["<a-L>"] = "cycle_layout_prev",
        ["<a-Space>"] = { "focus_preview" },
        ["<c-a>"] = "select_all",
        ["<c-u>"] = "",
        ["<c-d>"] = "",
        ["<c-f>"] = "list_scroll_down",
        ["<c-b>"] = "list_scroll_up",
        ["<a-k>"] = "preview_scroll_up",
        ["<a-j>"] = "preview_scroll_down",
        ["<c-j>"] = "list_down",
        ["<c-k>"] = "list_up",
        ["<c-n>"] = "win_next",
        ["<c-p>"] = "win_prev",
        ["<c-q>"] = "qflist",
        ["<c-x>"] = "split_multi",
        ["<c-s>"] = "flash",
        ["<c-v>"] = "vsplit_multi",
        ["<c-t>"] = "tab_split_multi",
        ["<c-a-t>"] = "select_to_tab_multi",
        ["<c-w>H"] = "layout_left",
        ["<c-w>J"] = "layout_bottom",
        ["<c-w>K"] = "layout_top",
        ["<c-w>L"] = "layout_right",
        ["?"] = "toggle_help_list",
        ["G"] = "list_bottom",
        ["gg"] = "list_top",
        ["i"] = "focus_input",
        ["j"] = "list_down",
        ["k"] = "list_up",
        ["gq"] = "close",
        ["zb"] = "list_scroll_bottom",
        ["zt"] = "list_scroll_top",
        ["zz"] = "list_scroll_center",
    },
    preview = {
        ["<c-n>"] = "win_next",
        ["<c-p>"] = "win_prev",
        ["gq"] = "focus_input",
        ["gQ"] = "focus_input",
        ["<Esc>"] = "focus_input",
        ["i"] = "focus_input",
        ["<a-h>"] = "focus_input",
        ["<a-Space>"] = "cycle_win",
    },
}

-- Reapply foldmethod to fix folds broken by opening buffers in new windows.
local fix_folds = require("utils.fold").fix

-- Render of an item as it appears in the picker list, with the leading icon/padding gutter stripped.
-- Falls back to item.text when the item is not currently rendered in the list.
local item_to_text = function(picker, item)
    if not item then return nil end
    local list = picker.list
    local buf = list and list.win and list.win.buf
    if buf and list.visible then
        for row, visible in pairs(list.visible) do
            if visible and visible.idx == item.idx then
                local line = vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1]
                if line then
                    -- strip the icon/selection gutter, which precedes the rendered entry
                    local anchor = item.file and vim.fn.fnamemodify(item.file, ":t") or nil
                    if anchor and anchor ~= "" then
                        local s = line:find(anchor, 1, true)
                        if s and s > 1 then line = line:sub(s) end
                    end
                    return vim.trim(line)
                end
            end
        end
    end
    return item.text
end

local copy_entries = function(picker)
    local texts = {}
    for _, item in ipairs(picker:selected({ fallback = true })) do
        local text = item_to_text(picker, item)
        if text and text ~= "" then texts[#texts + 1] = text end
    end
    if #texts == 0 then
        Snacks.notify.warn("Nothing to copy", { title = "Snacks Picker" })
        return
    end
    local payload = table.concat(texts, "\n")
    vim.fn.setreg("+", payload)
    Snacks.notify.info(
        (#texts == 1 and "Copied: " .. payload) or ("Copied " .. #texts .. " entries"),
        { title = "Snacks Picker" }
    )
end

local setPostIfPossible = function(item)
    vim.cmd("normal! zz")
    if item.pos then
        local win = vim.api.nvim_get_current_win()
        vim.api.nvim_win_set_cursor(win, item.pos)
        vim.cmd("normal! zz")
        BlinkCursorLine()
    end
    fix_folds()
end

-- Cycle picker windows: input -> list -> preview -> input (wraps).
-- Skips preview when it is hidden/off. dir = 1 (forward) or -1 (backward).
local function cycle_picker_win(picker, dir)
    local avail = {}
    for _, name in ipairs({ "input", "list", "preview" }) do
        if not picker.layout:is_hidden(name) then
            local w = picker.layout.wins[name]
            if w and w:valid() then avail[#avail + 1] = name end
        end
    end
    if #avail == 0 then return end
    local cur = picker:current_win()
    local idx = 0
    for i, name in ipairs(avail) do
        if name == cur then
            idx = i
            break
        end
    end
    picker:focus(avail[((idx - 1 + dir) % #avail) + 1])
end

-- Help entries carry a tag, not an editable path. Open the doc file in its own
-- split window (preserving multi-select order, one window per entry -- :help
-- would reuse a single help window) and turn it into a read-only help view
-- instead of leaving it editable.
local function is_help_item(item) return item ~= nil and item.tag ~= nil end

-- Turn the current window into a read-only help view jumped to the entry's tag.
-- Uses the same :0 + item.search jump the picker preview uses.
local function make_help_view(item)
    if item.search then pcall(vim.cmd, ":0;" .. item.search) end
    vim.cmd("normal! zz")
    vim.bo.buftype = "help"
    vim.bo.readonly = true
    vim.bo.modifiable = false
    fix_folds()
end

local function open_help_in_split(split_cmd, item)
    local path = Snacks.picker.util.path(item)
    vim.cmd(split_cmd .. " " .. vim.fn.fnameescape(path))
    make_help_view(item)
end

--- Window the split actions must start from.
--- snacks closes its layout with `vim.schedule`, so the split command can run
--- while picker windows still exist. `picker.main` is the window the picker was
--- opened from; falling back to "whatever is current" can put the split inside a
--- picker window that the deferred close then removes.
---@param picker table
---@return integer|nil window handle, nil when there is no layout window to split
local function picker_layout_win(picker)
    local candidates = { picker.main, vim.api.nvim_get_current_win() }
    for _, win in ipairs(candidates) do
        if win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == "" then return win end
    end
    return nil
end

--- Items from non-file sources (registers, quickfix, command history) carry no
--- `_path`; opening them via :split used to create a buffer literally named nil.
---@param count integer
local function notify_skipped(count)
    if count > 0 then
        vim.notify("Skipped " .. count .. " item(s) without a file path or buffer", vim.log.levels.WARN, { render = "minimal" })
    end
end

--- Terminal buffer items also carry `_path` (the terminal buffer name is
--- turned into a path by snacks), so they must use the buffer itself.
---@param item table
---@return boolean
local function is_term_item(item)
    return item.buf ~= nil and vim.api.nvim_buf_is_valid(item.buf) and vim.bo[item.buf].buftype == "terminal"
end

--- Open one picker item in a split or tab. Terminal items and buffer-only
--- sources use `item.buf`; other items use their file path.
---@param split_cmd "split"|"vsplit"|"tabnew"
---@return boolean opened
local function open_item(split_cmd, item)
    if is_term_item(item) or (not item._path and item.buf) then
        if split_cmd == "split" then
            vim.cmd("sbuffer " .. item.buf)
        elseif split_cmd == "vsplit" then
            vim.cmd("vsplit | buffer " .. item.buf)
        else
            vim.cmd("tabnew | buffer " .. item.buf)
        end
        return true
    end
    if item._path then
        vim.cmd(split_cmd .. " " .. item._path)
        setPostIfPossible(item)
        return true
    end
    return false
end

-- Layouts to cycle with <a-l>, in order. Names resolve against the `layouts`
-- table below through Snacks' own preset resolution.
local layout_order = { "default", "dropdown", "full_dropdown", "right_dropdown", "my_telescope_top" }
local layout_idx = 0

local function apply_layout_step(picker, dir)
    layout_idx = (layout_idx - 1 + dir) % #layout_order + 1
    picker:set_layout(Snacks.picker.config.layout(layout_order[layout_idx]))
end

local actions = {
    win_next = function(picker) cycle_picker_win(picker, 1) end,
    win_prev = function(picker) cycle_picker_win(picker, -1) end,
    cycle_layout = function(picker) apply_layout_step(picker, 1) end,
    cycle_layout_prev = function(picker) apply_layout_step(picker, -1) end,
    flash = function(picker)
        require("flash").jump({
            -- "." excludes padding empty lines below the last item
            pattern = "^.",
            labels = "asdfghjklqwertyuiopzxcvbnm1234567890;',./=[`!@#$%:&*()",
            label = {
                -- uppercase=true: flash appends A-Z -> 54 + 26 = 80 labels.
                uppercase = true,
                current = false,
                -- NOTE: inline style adds +1 col to `before`, so `true`
                -- ({0,-1} -> {0,0}) lands exactly at line start.
                -- {0,0} would land AFTER the icon (the gap bug).
                before = true,
                after = false,
                style = "inline",
                -- Exactly 1-column gap: rows already start with a gutter
                -- space, so only add ours when the first char isn't blank.
                format = function(o)
                    local ok, lines = pcall(
                        vim.api.nvim_buf_get_lines,
                        vim.api.nvim_win_get_buf(o.match.win),
                        o.match.pos[1] - 1,
                        o.match.pos[1],
                        false
                    )
                    local first = ok and lines[1] and lines[1]:sub(1, 1) or ""
                    local gap = (first == " " or first == "\t") and "" or " "
                    return { { o.match.label .. gap, o.hl_group } }
                end,
            },
            highlight = { backdrop = false, matches = false },
            -- <c-s> again while labels are shown = toggle off (no jump).
            actions = {
                ["<c-s>"] = function() return false end,
            },
            search = {
                mode = "search",
                exclude = {
                    function(win) return vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= "snacks_picker_list" end,
                },
            },
            action = function(match)
                local idx = picker.list:row2idx(match.pos[1])
                picker.list:_move(idx, true, true)
            end,
        })
    end,
    split_multi = function(picker)
        local items = picker:selected({ fallback = true })
        local target = picker_layout_win(picker)
        picker:close()
        if #items == 0 then
            return
        elseif not target then
            return vim.notify("No layout window to split", vim.log.levels.WARN, { render = "minimal" })
        end

        pcall(vim.api.nvim_set_current_win, target)
        local cursor, skipped = nil, 0
        for _, item in ipairs(items) do
            if is_help_item(item) then
                open_help_in_split("split", item)
            elseif not open_item("split", item) then
                skipped = skipped + 1
            end
            cursor = cursor or g_util.save_cursor_position()
        end
        notify_skipped(skipped)
        if cursor then g_util.restore_cursor_position(cursor) end
    end,
    vsplit_multi = function(picker)
        local items = picker:selected({ fallback = true })
        local target = picker_layout_win(picker)
        picker:close()
        if #items == 0 then
            return
        elseif not target then
            return vim.notify("No layout window to split", vim.log.levels.WARN, { render = "minimal" })
        end

        pcall(vim.api.nvim_set_current_win, target)
        local cursor, skipped = nil, 0
        for _, item in ipairs(items) do
            if is_help_item(item) then
                open_help_in_split("vsplit", item)
            elseif not open_item("vsplit", item) then
                skipped = skipped + 1
            end
            cursor = cursor or g_util.save_cursor_position()
        end
        notify_skipped(skipped)
        if cursor then g_util.restore_cursor_position(cursor) end
    end,
    tab_split_multi = function(picker)
        local items = picker:selected({ fallback = true })
        local target = picker_layout_win(picker)
        picker:close()
        if #items == 0 then
            return
        elseif not target then
            return vim.notify("No layout window to split", vim.log.levels.WARN, { render = "minimal" })
        end

        pcall(vim.api.nvim_set_current_win, target)
        local cursor, skipped = nil, 0
        for _, item in ipairs(items) do
            if is_help_item(item) then
                if not cursor then
                    open_help_in_split("tabnew", item)
                    cursor = g_util.save_cursor_position()
                else
                    open_help_in_split("vsplit", item)
                end
            elseif not cursor then
                if open_item("tabnew", item) then
                    cursor = g_util.save_cursor_position()
                else
                    skipped = skipped + 1
                end
            elseif not open_item("vsplit", item) then
                skipped = skipped + 1
            end
        end
        notify_skipped(skipped)
        if cursor then g_util.restore_cursor_position(cursor) end
    end,
    select_to_tab_multi = function(picker)
        local items = picker:selected({ fallback = true })
        if #items == 0 then return end

        local cursor, skipped = nil, 0
        local function process_item(idx)
            local item = items[idx]
            if not item then
                if cursor then g_util.restore_cursor_position(cursor) end
                notify_skipped(skipped)
                vim.cmd.stopinsert()
                return
            end
            if is_help_item(item) then
                if not cursor then
                    require("buf_win_tab.modules.select_tab").selectTabAndOpen({
                        source_file_path = Snacks.picker.util.path(item),
                        on_complete = function()
                            picker:close()
                            make_help_view(item)
                            cursor = g_util.save_cursor_position()
                            process_item(idx + 1)
                        end,
                    })
                else
                    open_help_in_split("vsplit", item)
                    process_item(idx + 1)
                end
                return
            end
            local path = item._path
            local use_buf = is_term_item(item) or not path
            local bufnr = use_buf and item.buf or nil
            local file_path = (not use_buf) and path or nil
            if not file_path and not bufnr then
                skipped = skipped + 1
                return process_item(idx + 1)
            end
            if not cursor then
                require("buf_win_tab.modules.select_tab").selectTabAndOpen({
                    source_file_path = file_path,
                    source_bufnr = bufnr,
                    on_complete = function()
                        picker:close()
                        if file_path then setPostIfPossible(item) end
                        cursor = g_util.save_cursor_position()
                        process_item(idx + 1)
                    end,
                })
            else
                if not open_item("vsplit", item) then skipped = skipped + 1 end
                process_item(idx + 1)
            end
        end

        process_item(1)
    end,
    resume_picker_ui = function(picker)
        picker:close()
        Snacks.picker.resume("files")
    end,
    copy_and_close = function(picker)
        copy_entries(picker)
        picker:close()
    end,
    copy_keep_open = function(picker)
        copy_entries(picker)
    end,
    -- Default "cmd" action calls setcmdline() right after input(":"), but that
    -- runs before the cmdline is active (custom cmdline UIs like noice need
    -- extra loop iterations), so setcmdline() returns 1 and nothing is filled.
    -- Feeding ":<cmd>" as keys removes the race: cmdline opens with the text.
    cmd = function(picker, item)
        picker:close()
        if item and item.cmd then
            vim.schedule(function() vim.api.nvim_feedkeys(":" .. item.cmd, "n", false) end)
        end
    end,
    -- command_history용: 선택 항목을 커맨드라인에 올리지 않고 즉시 실행
    cmd_execute = function(picker, item)
        picker:close()
        if item and item.cmd then
            vim.schedule(function()
                local ok, err = pcall(vim.cmd, item.cmd)
                if not ok then Snacks.notify.error(tostring(err), { title = "Snacks Picker" }) end
            end)
        end
    end,
}

local sources = {
    pull_requests = require("picker.modules.extra_sources.pull_requests"),
    lsp_symbols = {
        -- preview = "floating",
        filter = {
            default = {
                "Class",
                "Constructor",
                "Enum",
                "Field",
                "Function",
                "Interface",
                "Method",
                "Module",
                "Namespace",
                "Package",
                "Property",
                "Struct",
                "Trait",
            },
            -- set to `true` to include all symbols
            markdown = true,
            help = true,
            -- you can specify a different filter for each filetype
            lua = {
                "Class",
                "Constructor",
                "Enum",
                "Field",
                "Function",
                "Interface",
                "Method",
                "Module",
                "Namespace",
                -- "Package", -- remove package since luals uses it for control flow structures
                "Property",
                "Struct",
                "Trait",
            },
        },
    },
    gh_issue = {
        -- your gh_issue picker configuration comes here
        -- or leave it empty to use the default settings
    },
    gh_pr = {
        -- your gh_pr picker configuration comes here
        -- or leave it empty to use the default settings
    },
}

local config = {
    enabled = true,
    prompt = "󰭎  ",
    sources = sources,
    focus = "input",
    layout = layout,
    layouts = layouts,
    matcher = matcher,
    sort = { fields = { "score:desc", "#text", "idx" } },
    ui_select = true, -- replace `vim.ui.select` with the snacks picker
    formatters = formatters,
    previewers = previewers,
    preview = function(ctx)
        local ok, ex = pcall(require, "excalidraw")
        if ok then
            local path = _G.Snacks and _G.Snacks.picker.util.path(ctx.item)
            if path and ex.is_excalidraw(path) then
                return ex.snacks_preview(ctx)
            end
        end
        local ret = _G.Snacks.picker.preview.file(ctx)
        local item = ctx.item
        if item and item.buf and vim.api.nvim_buf_is_valid(item.buf) and vim.bo[item.buf].buftype == "terminal" then
            local win = ctx.win
            if win and vim.api.nvim_win_is_valid(win) and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == "terminal" then
                local last = vim.api.nvim_buf_line_count(item.buf)
                if last > 0 then pcall(vim.api.nvim_win_set_cursor, win, { last, 0 }) end
            end
        end
        return ret
    end,
    ---@class snacks.picker.jump.Config
    jump = {
        jumplist = true, -- save the current position in the jumplist
        tagstack = false, -- save the current position in the tagstack
        reuse_win = true, -- reuse an existing window if the buffer is already open
        close = true, -- close the picker when jumping/editing to a location (defaults to true)
        match = false, -- jump to the first match position. (useful for `lines`)
    },
    toggles = {
        follow = "f",
        hidden = "h",
        ignored = "i",
        modified = "m",
        regex = { icon = "R", value = false },
    },
    win = {
        input = {
            keys = keymaps.input,
            b = {
                minipairs_disable = true,
            },
        },
        list = {
            keys = keymaps.list,
            wo = {
                conceallevel = 2,
                concealcursor = "nvc",
            },
        },
        -- preview window
        preview = {
            keys = keymaps.preview,
            wo = {
                number = false,
                relativenumber = false,
                -- signcolumn = "no"
            },
        },
    },
    actions = actions,
    ---@class snacks.picker.icons
    icons = {
        files = {
            enabled = true, -- show file icons
            dir = "󰉋 ",
            dir_open = "󰝰 ",
            file = "󰈔 ",
        },
        keymaps = {
            nowait = "󰓅 ",
        },
        tree = {
            vertical = "│ ",
            middle = "├╴",
            last = "└╴",
        },
        undo = {
            saved = " ",
        },
        ui = {
            live = "󰐰 ",
            hidden = "h",
            ignored = "i",
            follow = "f",
            selected = "󰸞 ",
            unselected = "○ ",
        },
        git = {
            enabled = true, -- show git icons
            commit = "󰜘 ", -- used by git log
            staged = g_util.icons.nvimtree_git.staged, -- staged changes. always overrides the type icons
            added = g_util.icons.git.Add,
            deleted = g_util.icons.git.Delete,
            ignored = g_util.icons.nvimtree_git.ignored,
            modified = g_util.icons.etc.modified,
            renamed = g_util.icons.nvimtree_git.renamed,
            unmerged = g_util.icons.nvimtree_git.unmerged,
            untracked = g_util.icons.nvimtree_git.untracked,
        },
        diagnostics = g_util.icons.diagnostics,
        lsp = {
            unavailable = "",
            enabled = " ",
            disabled = " ",
            attached = "󰖩 ",
        },
        kinds = {
            Array = " ",
            Boolean = "󰨙 ",
            Class = " ",
            Color = " ",
            Control = " ",
            Collapsed = " ",
            Constant = "󰏿 ",
            Constructor = " ",
            Copilot = " ",
            Enum = " ",
            EnumMember = " ",
            Event = " ",
            Field = " ",
            File = " ",
            Folder = " ",
            Function = "󰊕 ",
            Interface = " ",
            Key = " ",
            Keyword = " ",
            Method = "󰊕 ",
            Module = " ",
            Namespace = "󰦮 ",
            Null = " ",
            Number = "󰎠 ",
            Object = " ",
            Operator = " ",
            Package = " ",
            Property = " ",
            Reference = " ",
            Snippet = "󱄽 ",
            String = " ",
            Struct = "󰆼 ",
            Text = " ",
            TypeParameter = " ",
            Unit = " ",
            Unknown = " ",
            Value = " ",
            Variable = "󰀫 ",
        },
    },
    ---@class snacks.picker.db.Config
    db = {
        -- path to the sqlite3 library
        -- If not set, it will try to load the library by name.
        -- On Windows it will download the library from the internet.
        sqlite3_path = nil, ---@type string?
    },
    ---@class snacks.picker.debug
    debug = {
        scores = false, -- show scores in the list
        leaks = false, -- show when pickers don't get garbage collected
        explorer = false, -- show explorer debug info
        files = false, -- show file debug info
        grep = false, -- show file debug info
        proc = false, -- show proc debug info
        extmarks = false, -- show extmarks errors
    },
}

return config
