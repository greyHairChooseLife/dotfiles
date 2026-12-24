-- 커서가 속한 {} / [] 블록을 jq로 파싱하고, jq paths를 picker 항목으로 보여준다.
-- preview는 선택한 path에 대한 jq 결과, Enter는 원본 위치로 이동, <a-y>는 jq 결과 복사.

local function path_key(parts)
    local out = {}
    for i, p in ipairs(parts) do
        out[i] = tostring(p)
    end
    return table.concat(out, "\1")
end

local function display_path(parts)
    if #parts == 0 then return "." end
    -- jq 쿼리로 그대로 쓸 수 있게 만든다. 루트 배열의 첫 원소는 .[0] 여야 한다 ([0]는 배열 리터럴로 파싱됨).
    local out = "."
    for i, p in ipairs(parts) do
        if type(p) == "number" then
            out = out .. "[" .. math.floor(p) .. "]"
        elseif type(p) == "string" and p:match("^[%a_][%w_]*$") then
            out = out .. (i == 1 and "" or ".") .. p
        else
            out = out .. "[" .. vim.json.encode(tostring(p)) .. "]"
        end
    end
    return out
end

-- treesitter로 커서가 속한 object/array 노드와 path -> 범위 맵을 구한다. 실패하면 nil.
local function ts_block(bufnr)
    local ok, ret = pcall(function()
        local ts = vim.treesitter
        local lang = ts.language.get_lang(vim.bo[bufnr].filetype)
        if not lang then return nil end
        local parser = ts.get_parser(bufnr, lang, { error = false })
        if not parser then return nil end

        local cur = vim.api.nvim_win_get_cursor(0)
        local crow, ccol = cur[1] - 1, cur[2]
        local function contains(n)
            local sr, sc, er, ec = n:range()
            if crow < sr or crow > er then return false end
            if crow == sr and ccol < sc then return false end
            if crow == er and ccol >= ec then return false end
            return true
        end
        local function smallest(n)
            for _, ch in ipairs(n:named_children()) do
                if contains(ch) then return smallest(ch) end
            end
            return n
        end
        local node = smallest(parser:parse()[1]:root())
        while node and node:type() ~= "object" and node:type() ~= "array" do
            node = node:parent()
        end
        if not node then return nil end

        local map = {}
        local function walk(n, parts)
            local sr, sc, er, ec = n:range()
            map[path_key(parts)] = { sr + 1, sc, er + 1, ec }
            if n:type() == "object" then
                for _, pair in ipairs(n:named_children()) do
                    local key_node = pair:field("key")[1]
                    local val = pair:field("value")[1]
                    if key_node and val then
                        local okk, key = pcall(vim.json.decode, ts.get_node_text(key_node, bufnr))
                        if okk and type(key) == "string" then
                            local child = vim.list_slice(parts)
                            child[#child + 1] = key
                            walk(val, child)
                        end
                    end
                end
            elseif n:type() == "array" then
                for i, child_node in ipairs(n:named_children()) do
                    local child = vim.list_slice(parts)
                    child[#child + 1] = i - 1
                    walk(child_node, child)
                end
            end
        end
        walk(node, {})

        local sr, sc, er, ec = node:range()
        return {
            text = ts.get_node_text(node, bufnr),
            map = map,
            range = { sr + 1, sc, er + 1, ec },
        }
    end)
    if ok then return ret end
    return nil
end

-- treesitter가 없을 때용 괄호 매칭 fallback. 문자열 안의 괄호는 무시한다.
local function bracket_block(bufnr, row, col)
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    local text = table.concat(lines, "\n")
    local starts = {}
    local off = 1
    for i, line in ipairs(lines) do
        starts[i] = off
        off = off + #line + 1
    end
    local function to_pos(o)
        local r = 1
        for i = 1, #starts do
            if starts[i] <= o then r = i end
        end
        return { r, o - starts[r] }
    end

    local cursor = starts[row] + col
    local stack, best = {}, nil
    local in_str, esc = false, false
    for i = 1, #text do
        local c = text:sub(i, i)
        if in_str then
            if esc then
                esc = false
            elseif c == "\\" then
                esc = true
            elseif c == '"' then
                in_str = false
            end
        elseif c == '"' then
            in_str = true
        elseif c == "{" or c == "[" then
            stack[#stack + 1] = { c, i }
        elseif c == "}" or c == "]" then
            local open = stack[#stack]
            if open and ((open[1] == "{" and c == "}") or (open[1] == "[" and c == "]")) then
                stack[#stack] = nil
                if open[2] <= cursor and cursor <= i and (not best or (i - open[2]) < (best[2] - best[1])) then
                    best = { open[2], i }
                end
            end
        end
    end
    if not best then return nil end

    local sp, ep = to_pos(best[1]), to_pos(best[2])
    return {
        text = text:sub(best[1], best[2]),
        map = {},
        range = { sp[1], sp[2], ep[1], ep[2] + 1 },
    }
end

local function jq(args, stdin)
    local cmd = vim.list_extend({ "jq" }, args)
    local res = vim.system(cmd, { stdin = stdin, text = true }):wait()
    if res.code ~= 0 then
        return nil, vim.trim(res.stderr or "")
    end
    return res.stdout or ""
end

local function open_json_paths()
    local bufnr = vim.api.nvim_get_current_buf()
    if vim.fn.executable("jq") ~= 1 then
        Snacks.notify.error("jq not found", { title = "jq paths" })
        return
    end

    local cursor = vim.api.nvim_win_get_cursor(0)
    local block = ts_block(bufnr)
    if not block then
        block = bracket_block(bufnr, cursor[1], cursor[2])
    end
    if not block then
        Snacks.notify.warn("커서가 속한 {} / [] 블록이 없습니다", { title = "jq paths" })
        return
    end

    local paths_out, paths_err = jq({ "-c", "paths" }, block.text)
    if not paths_out then
        Snacks.notify.error("jq parse failed: " .. paths_err, { title = "jq paths" })
        return
    end

    local block_range = block.range
    local items = {}
    local function add_item(parts)
        local disp = display_path(parts)
        items[#items + 1] = {
            text = disp,
            query = disp,
            _range = block.map[path_key(parts)] or block_range,
        }
    end
    add_item({})
    for line in paths_out:gmatch("[^\n]+") do
        local ok, parts = pcall(vim.json.decode, line)
        if ok and type(parts) == "table" then add_item(parts) end
    end

    local function jq_lines(item)
        if item._jq_lines then return item._jq_lines end
        local out, err = jq({ item.query }, block.text)
        local lines
        if out then
            lines = vim.split(out:gsub("\n$", ""), "\n", { plain = true })
        else
            lines = { "jq error: " .. err }
        end
        item._jq_lines = lines
        return lines
    end

    local fname = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":t")
    return Snacks.picker.pick({
        title = ("jq paths · %s:%d"):format(fname ~= "" and fname or "[buffer]", block_range[1]),
        items = items,
        format = "text",
        confirm = function(picker, item)
            local main = picker.main
            picker:close()
            if not item or not item._range then return end
            if main and vim.api.nvim_win_is_valid(main) then
                vim.api.nvim_set_current_win(main)
            end
            vim.api.nvim_win_set_cursor(0, { item._range[1], item._range[2] })
            vim.cmd("normal! zz")
        end,
        actions = {
            jq_copy_value = function(picker)
                local item = picker:current()
                if not item then return end
                local payload = table.concat(jq_lines(item), "\n")
                vim.fn.setreg("+", payload)
                Snacks.notify.info("Copied: " .. item.query, { title = "jq paths" })
            end,
        },
        win = {
            input = {
                keys = {
                    ["<a-y>"] = { "jq_copy_value", mode = { "n", "i" }, desc = "jq 값 복사" },
                },
            },
            list = {
                keys = {
                    ["<a-y>"] = { "jq_copy_value", desc = "jq 값 복사" },
                },
            },
        },
        on_show = function(picker)
            local line = cursor[1]
            local best_i, best_span
            for i, it in ipairs(picker.list.items or {}) do
                local r = it._range
                if r and r[1] <= line and line <= r[3] then
                    local span = (r[3] - r[1]) * 100000 + (r[4] - r[2])
                    if not best_i or span < best_span then
                        best_i, best_span = i, span
                    end
                end
            end
            if best_i then
                picker.list:view(best_i)
                picker:show_preview()
            end
        end,
        preview = function(ctx)
            ctx.preview:highlight({ ft = "json" })
            ctx.preview:set_lines(jq_lines(ctx.item))
        end,
    })
end

return open_json_paths
