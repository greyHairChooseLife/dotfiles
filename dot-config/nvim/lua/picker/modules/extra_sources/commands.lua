-- `,.c` 명령 팔레트. 항목은 command_items.lua에서만 관리.
local command_items = require("picker.modules.extra_sources.command_items")

local M = {}

local separator = "  "

local function bare_cmd(cmd_str)
    -- gsub returns (string, count); keep only the string
    local bare = cmd_str:gsub("^<[Cc][Mm][Dd]>", ""):gsub("<[Cc][Rr]>$", ""):gsub("^:", "")
    return bare
end

local function visible_items(mode)
    local out = {}
    for _, item in ipairs(command_items.items) do
        if not item.mode or vim.tbl_contains(item.mode, mode) then out[#out + 1] = item end
    end
    return out
end

---@class CommandPickerCtx
---@field bufnr integer
---@field mode "n"|"v"
---@field visual? table

local function find_upward(start, names)
    local dir = start
    for _ = 1, 5 do
        for _, name in ipairs(names) do
            if vim.fn.filereadable(dir .. "/" .. name) == 1 then return dir, name end
        end
        local parent = vim.fn.fnamemodify(dir, ":h")
        if parent == dir then return nil, nil end
        dir = parent
    end
    return nil, nil
end

---@param path string
---@return table[] { name = string, desc = string? }
function M._parse_makefile(path)
    local out, seen = {}, {}
    local f = io.open(path, "r")
    if not f then return out end
    for line in f:lines() do
        local name, rest = line:match("^([A-Za-z0-9_][A-Za-z0-9_.%-]*)%s*:(.*)$")
        if name and not name:match("^%.") and not rest:match("^%s*[:=]") and not seen[name] then
            seen[name] = true
            local desc = rest:match("##%s*(.-)%s*$")
            out[#out + 1] = { name = name, desc = desc }
        end
    end
    f:close()
    return out
end

---@param root string
---@return table[] { name = string, description = string? }
function M._mise_tasks(root)
    if vim.fn.executable("mise") ~= 1 then return {} end
    local result = vim.system({ "mise", "tasks", "ls", "--json" }, { cwd = root, text = true }):wait(15000)
    if result.code ~= 0 then return {} end
    local ok, tasks = pcall(vim.json.decode, result.stdout)
    if not ok or type(tasks) ~= "table" then return {} end
    local out = {}
    for _, t in ipairs(tasks) do
        if type(t) == "table" and t.name and not t.hide then out[#out + 1] = t end
    end
    return out
end

local function dynamic_items()
    local out = {}
    local cwd = vim.fn.getcwd()
    local mise_root = find_upward(cwd, { "mise.toml", ".mise.toml" })
    if mise_root then
        for _, t in ipairs(M._mise_tasks(mise_root)) do
            local cmdline = "cd " .. vim.fn.shellescape(mise_root) .. " && mise run " .. t.name
            local desc = t.description and t.description ~= "" and (t.name .. " — " .. t.description) or t.name
            out[#out + 1] = {
                desc = desc,
                cat = "mise",
                preview_cmd = "$ " .. cmdline .. "\n# dir: " .. mise_root,
                fn = function(_) RunBufferToTerminalRight({ cmd = cmdline }) end,
            }
        end
    end
    local make_root, make_file = find_upward(cwd, { "GNUmakefile", "makefile", "Makefile" })
    if make_root then
        for _, t in ipairs(M._parse_makefile(make_root .. "/" .. make_file)) do
            local cmdline = "cd " .. vim.fn.shellescape(make_root) .. " && make " .. t.name
            local desc = t.desc and t.desc ~= "" and (t.name .. " — " .. t.desc) or t.name
            out[#out + 1] = {
                desc = desc,
                cat = "make",
                preview_cmd = "$ " .. cmdline .. "\n# dir: " .. make_root,
                fn = function(_) RunBufferToTerminalRight({ cmd = cmdline }) end,
            }
        end
    end
    return out
end

---@param ctx CommandPickerCtx
---@param opts? snacks.picker.Config
function M.show(ctx, opts)
    local commands = visible_items(ctx.mode)
    vim.list_extend(commands, dynamic_items())
    if #commands == 0 then
        vim.notify("No commands for this mode", vim.log.levels.INFO)
        return
    end

    local list_width = { cat = 0, desc = 0 }
    for _, command in ipairs(commands) do
        list_width.cat = math.max(list_width.cat, vim.fn.strdisplaywidth(command.cat or ""))
        list_width.desc = math.max(list_width.desc, vim.fn.strdisplaywidth(command.desc or ""))
    end

    local items = {}
    for _, command in ipairs(commands) do
        local parts = {}
        for i, component in ipairs({ "cat", "desc" }) do
            local s = command[component] or ""
            s = s .. string.rep(" ", list_width[component] - vim.fn.strdisplaywidth(s))
            if i > 1 then s = separator .. s end
            table.insert(parts, s)
        end
        local preview_text = command.preview_cmd
            or (command.cmd and ("$ :" .. bare_cmd(command.cmd)) or ("(Lua) " .. command.desc))
        if command.eg then
            preview_text = preview_text
                .. "\n\n[실행 전]\n"
                .. command.eg.before
                .. "\n\n[실행 후]\n"
                .. command.eg.after
        end
        table.insert(items, {
            text = table.concat(parts),
            command = command,
            preview = { text = preview_text, ft = "bash" },
        })
    end

    Snacks.picker.pick(vim.tbl_deep_extend("force", {
        title = "Commands",
        layout = {
            layout = {
                backdrop = false,
                width = 0.4,
                min_width = 80,
                height = 0.6,
                border = "none",
                box = "vertical",
                { win = "preview", title = "{preview}", height = 25, border = true },
                {
                    box = "vertical",
                    border = true,
                    title = "{title} {live} {flags}",
                    title_pos = "center",
                    { win = "input", height = 1, border = "bottom" },
                    { win = "list", border = "none" },
                },
            },
        },
        finder = function() return items end,
        format = function(item)
            local cat = item.command.cat or ""
            local desc = item.command.desc or ""
            local cat_col = cat .. string.rep(" ", list_width.cat - vim.fn.strdisplaywidth(cat))
            return {
                { cat_col .. separator, "Comment" },
                { desc, "WarningMsg" },
            }
        end,
        preview = "preview",
        confirm = function(picker, item)
            picker:close()
            if not item then return end
            local command = item.command
            if command.fn then
                command.fn(ctx)
                return
            end
            local bare = bare_cmd(command.cmd)
            if ctx.mode == "v" and command.range and ctx.visual then
                bare = string.format("%d,%d%s", ctx.visual.srow, ctx.visual.erow, bare)
            end
            vim.fn.histadd("cmd", bare)
            local ok, err = pcall(vim.cmd, bare)
            if not ok then vim.notify("Command failed: " .. tostring(err), vim.log.levels.ERROR) end
        end,
        actions = {
            copy_cmd = function(picker)
                local item = picker:current()
                if not item then return end
                local text = item.command.cmd and bare_cmd(item.command.cmd) or item.command.desc
                vim.fn.setreg("+", text)
                vim.notify("Copied: " .. text)
            end,
            prefill_cmd = function(picker)
                local item = picker:current()
                if not item or not item.command.cmd then
                    vim.notify("Lua function items cannot prefill", vim.log.levels.INFO)
                    return
                end
                local bare = bare_cmd(item.command.cmd)
                picker:close()
                vim.fn.histadd("cmd", bare)
                vim.schedule(function() vim.api.nvim_feedkeys(":" .. bare, "n", false) end)
            end,
        },
        win = {
            input = {
                keys = {
                    ["<M-e>"] = { "copy_cmd", mode = { "n", "i" }, desc = "Copy command to clipboard" },
                    ["<C-e>"] = { "prefill_cmd", mode = { "n", "i" }, desc = "Prefill command line" },
                },
            },
        },
    }, opts or {}))
end

return M
