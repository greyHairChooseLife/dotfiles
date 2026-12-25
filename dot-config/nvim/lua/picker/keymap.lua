local map = vim.keymap.set

local my_picker_src = require("picker.modules.picker_sources")
local extra = require("picker.modules.extra_sources")
local default = require("snacks").picker

-- lsp_symbols picker를 열 때 커서가 속한 심볼을 초기 선택한다.
local function select_current_symbol(picker)
    local win = picker.main
    if not win or not vim.api.nvim_win_is_valid(win) then return end
    local buf = vim.api.nvim_win_get_buf(win)
    local fname = vim.api.nvim_buf_get_name(buf)
    local cursor = vim.api.nvim_win_get_cursor(win)
    local line, col = cursor[1], cursor[2]
    local best_i, best_sl, best_sc, best_el, best_ec, best_col
    for i, it in ipairs(picker.list.items or {}) do
        local r = it.range or (it.item and it.item.range)
        if r and r.start and r["end"] and (it.buf == buf or it.file == fname) then
            local sl, sc = r.start.line + 1, r.start.character
            local el, ec = r["end"].line + 1, r["end"].character
            if sl <= line and line <= el then
                local col_ok = not ((line == sl and col < sc) or (line == el and col > ec))
                local better = not best_i
                if not better then
                    if sl > best_sl then
                        better = true
                    elseif sl == best_sl then
                        local span = (el - sl) * 100000 + (ec - sc)
                        local best_span = (best_el - best_sl) * 100000 + (best_ec - best_sc)
                        better = (col_ok and not best_col) or (col_ok == best_col and span < best_span)
                    end
                end
                if better then
                    best_i, best_sl, best_sc, best_el, best_ec, best_col = i, sl, sc, el, ec, col_ok
                end
            end
        end
    end
    if best_i then
        picker.list:view(best_i)
        picker:show_preview()
    end
end

local function on_symbol_picker_show(picker)
    local tries = 0
    local function tick()
        if picker.closed then return end
        if picker:is_active() then
            tries = tries + 1
            if tries <= 300 then vim.defer_fn(tick, 20) end
            return
        end
        local filter = picker.input and picker.input.filter
        if filter and (filter.pattern ~= "" or filter.search ~= "") then return end
        if picker.list and #picker.list.items > 0 then select_current_symbol(picker) end
    end
    vim.defer_fn(tick, 0)
end

-- Git
map("n", ",.gl", my_picker_src.git_log)
map("v", ",.gl", my_picker_src.git_log_line)
map("n", ",..gl", my_picker_src.git_log_file)
map("n", ",.gd", my_picker_src.git_diff)
map("n", ",.gss", my_picker_src.git_stash)
map("n", ",.gst", my_picker_src.git_status)
map("n", ",.gbr", my_picker_src.git_branches)

-- Github
map("n", ",.gha", function() default.gh_actions() end)
map("n", ",.ghi", function() default.gh_issue() end)
map("n", ",.ghI", function() default.gh_issue({ state = "all" }) end)
map("n", ",.ghp", function() default.gh_pr({ layout = "right_dropdown" }) end)
map("n", ",.ghP", function() default.gh_pr({ layout = "right_dropdown", state = "all" }) end)

-- Find
map("n", ",.f", my_picker_src.files)
map("v", ",.f", my_picker_src.files_visual)
map("n", ",.b", my_picker_src.buffers)
map("n", ",.t", my_picker_src.buffers_term_only)
map("n", ",.o", my_picker_src.recent)
map("n", ",.O", my_picker_src.recent_global)

-- Grep
map("n", ",.w", my_picker_src.grep)
map("v", ",.w", my_picker_src.grep_visual)
map("n", ",.W", my_picker_src.grep_current_buffers)
map("v", ",.W", my_picker_src.grep_current_buffers_visual)
map({ "n", "v" }, ",.c", function()
    local m = vim.fn.mode()
    local mode = (m == "v" or m == "V" or m == "\22") and "v" or "n"
    local visual = nil
    if mode == "v" then
        local s = vim.fn.getpos("v")
        local e = vim.fn.getpos(".")
        local srow, erow = s[2], e[2]
        if srow > erow then
            srow, erow = erow, srow
        end
        visual = { srow = srow, scol = s[3], erow = erow, ecol = e[3] }
    end
    extra.commands.show({ bufnr = vim.api.nvim_get_current_buf(), mode = mode, visual = visual })
end)
map("n", ",.z", my_picker_src.grep_current_buffer)
map("v", ",.z", my_picker_src.grep_current_buffer_visual)

-- Diagnostics
map("n", ",.d", function() default.diagnostics_buffer({ layout = "ivy_split" }) end)
map("n", ",.D", function() default.diagnostics({ layout = "ivy_split" }) end)
map("n", ",.s", function()
    local opts = { layout = "right", _cycle_layouts = { "left", "right" } }
    if vim.bo.filetype == "markdown" then
        extra.markdown_headings(opts)
    else
        opts._preview_scratch = true
        opts.on_show = on_symbol_picker_show
        my_picker_src.lsp_symbols(opts)
    end
end)
map("n", ",.S", function() default.lsp_workspace_symbols() end)

-- Excalidraw
map("n", ",.E", function() require("excalidraw").pick_files() end)

-- Etc
map("n", ",.,.", function() default.pick({ layout = "select" }) end)
map("n", ",.C", function()
    default.command_history({
        layout = "select",
        win = {
            input = {
                keys = {
                    -- <CR>는 커맨드라인에 올려 수정 후 실행, <S-CR>는 즉시 실행
                    ["<S-CR>"] = { "cmd_execute", mode = { "n", "i" }, desc = "즉시 실행" },
                },
            },
            list = {
                keys = {
                    ["<S-CR>"] = { "cmd_execute", desc = "즉시 실행" },
                },
            },
        },
    })
end)
map("n", ",.r", function()
    default.registers({
        layout = "select",
        win = {
            -- <S-CR>: 선택 항목을 커서 위치에 바로 붙여넣기 (snacks `put` 액션)
            input = { keys = { ["<S-CR>"] = { "put", mode = { "n", "i" } } } },
            list = { keys = { ["<S-CR>"] = "put" } },
        },
    })
end)
map("n", ",.q", function() default.qflist({ layout = "right" }) end)
local marks_filter = function(item) return item.label:match("^[a-zA-Z]$") and item or false end
map("n", ",.m", function() default.marks({ global = false, layout = "right", transform = marks_filter }) end)
map("n", ",.M", function() default.marks({ global = true, ["local"] = false, layout = "dropdown", transform = marks_filter }) end)
map("n", ",.R", default.resume)
map("n", ",.H", function() default.help({ layout = { fullscreen = true } }) end)
map("n", ",.h", function() default.man({ layout = "ivy" }) end)
map("n", ",.N", function() default.pick({ source = "noice", layout = "full_dropdown" }) end)

-- DEPRECATED:: 2025-11-03
-- map("n", ",.P", default.pull_requests)
