local map = vim.keymap.set
local opt = { noremap = true, silent = true }

local snp = require("snacks").picker
-- local telescope = require("telescope.builtin")
local utils = require("utils")

map("n", "K", function()
    vim.lsp.buf.hover({

        border = utils.borders.documentation_left,
        -- title = "Hover",
        focusable = true,
        max_width = 120, -- 최대 너비 제한
        max_height = 200, -- 최대 높이 제한
    })
end, opt)

local function jump_float(count)
    vim.diagnostic.jump({
        count = count,
        on_jump = function(_, bufnr)
            vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false })
        end,
    })
end

map("n", "dn", function()
    jump_float(1)
    -- ToggleVirtualText({ force = "on" })
end, opt)
map("n", "dp", function()
    jump_float(-1)
    -- ToggleVirtualText({ force = "on" })
end, opt)
map("n", "dK", function()
    vim.diagnostic.open_float()
    -- ToggleVirtualText({ force = "off" })
end, opt)

-- MEMO:: `<C-l>`: show autocompletion menu to prefilter (i.e. `:warning:`)

map("n", "gD", function()
    -- vim.lsp.buf.declaration()
    local config = { auto_confirm = false }
    snp.lsp_declarations(config)
end, opt)
map("n", "gd", function()
    local config = { auto_confirm = false }
    snp.lsp_definitions(config)
end, opt)
map("n", "gy", function()
    local config = { auto_confirm = false }
    snp.lsp_type_definitions(config)
end, opt)
map("n", "gI", function()
    local config = { auto_confirm = false }
    snp.lsp_implementations(config)
end, opt)
map("n", "gR", function()
    local config = { include_declaration = false, auto_confirm = false }
    snp.lsp_references(config)
end, opt)
-- D5N9: snacks 내장 incoming/outgoing은 버그로 무한 스피너. 직접 만든 finder 사용.
map("n", "gi", function() require("picker.modules.picker_sources").incoming_calls({ auto_confirm = false }) end, opt)
map("n", "go", function() require("picker.modules.picker_sources").outgoing_calls({ auto_confirm = false }) end, opt)

local wk_map = require("utils").wk_map
wk_map({
    ["<Space>l"] = {
        group = "LSP",
        order = { "T", "t", "C", "c" },
        ["y"] = { CopyDiagnosticsInRange, desc = "copy diagnostics in range", mode = { "n", "x" } },
        ["a"] = { vim.lsp.buf.code_action, desc = "code action", mode = { "n", "v" } },
        -- ["v"] = { ToggleVirtualText, desc = "virtual text toggle", mode = { "n" } },
        ["T"] = {
            function()
                local depth = vim.v.count > 0 and vim.v.count or nil
                require("picker.modules.picker_sources").supertypes_tree({ depth = depth })
            end,
            desc = "supertypes Tree",
            mode = { "n" },
        },
        ["t"] = {
            function()
                local depth = vim.v.count > 0 and vim.v.count or nil
                require("picker.modules.picker_sources").subtypes_tree({ depth = depth })
            end,
            desc = "subtypes Tree",
            mode = { "n" },
        },
        -- D5N9 W1 trial: meow 대신 snacks 트리 피커. meow는 t/T만 남김.
        -- 카운트로 깊이 조절 (2<Space>lc = 2단계). 트리 안에서 r = 리루트, d = 정의 peek, <C-o> = 호출 지점 펼치기.
        ["C"] = {
            function()
                local depth = vim.v.count > 0 and vim.v.count or nil
                require("picker.modules.picker_sources").incoming_tree({ depth = depth })
            end,
            desc = "callers Tree",
            mode = { "n" },
        },
        ["c"] = {
            function()
                local depth = vim.v.count > 0 and vim.v.count or nil
                require("picker.modules.picker_sources").outgoing_tree({ depth = depth })
            end,
            desc = "callees Tree",
            mode = { "n" },
        },
    },
})
wk_map({
    ["<Space>lr"] = {
        group = "expand",
        order = { "n", "s" },
        ["n"] = { vim.lsp.buf.rename, desc = "reName ", mode = "n" },
        ["s"] = { RestartLsp, desc = "reStart", mode = "n" },
    },
})
