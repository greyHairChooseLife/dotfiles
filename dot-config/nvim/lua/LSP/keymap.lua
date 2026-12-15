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
map("n", "gi", function()
    local config = { auto_confirm = false }
    snp.lsp_incoming_calls(config)
end, opt)
map("n", "go", function()
    local config = { auto_confirm = false }
    snp.lsp_outgoing_calls(config)
end, opt)

local wk_map = require("utils").wk_map
wk_map({
    ["<Space>l"] = {
        group = "LSP",
        order = { "c", "v", "t", "T", "c", "C" },
        ["y"] = { CopyDiagnosticsInRange, desc = "copy diagnostics in range", mode = { "n", "x" } },
        ["a"] = { vim.lsp.buf.code_action, desc = "code action", mode = { "n", "v" } },
        -- ["v"] = { ToggleVirtualText, desc = "virtual text toggle", mode = { "n" } },
        ["t"] = { "<Cmd>MeowYarn type super<CR>", desc = "hierarchy Super Type", mode = { "n" } },
        ["T"] = { "<Cmd>MeowYarn type sub<CR>", desc = "hierarchy Sub Type", mode = { "n" } },
        ["c"] = { "<Cmd>MeowYarn call callers<CR>", desc = "hierarchy Callers", mode = { "n" } },
        ["C"] = { "<Cmd>MeowYarn call callees<CR>", desc = "hierarchy Calleeees", mode = { "n" } },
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
