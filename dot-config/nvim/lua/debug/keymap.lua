local wk_map = require("utils").wk_map

wk_map({
    ["<Space>d"] = {
        group = "Debug",
        order = { "b", "B", "c", "l", "h", "H", "i", "O", "j", "f", "q", "t", "v" },
        ["b"] = {
            function() require("dap").toggle_breakpoint() end,
            desc = "Toggle breakpoint",
            mode = "n",
        },
        ["B"] = {
            function() require("dap").clear_breakpoints() end,
            desc = "clear Breakpoint",
            mode = "n",
        },
        ["c"] = {
            function() require("dap").continue() end,
            desc = "Continue/Start",
            mode = "n",
        },
        ["l"] = {
            function() require("dap").step_over() end,
            desc = "Step over",
            mode = "n",
        },
        ["h"] = {
            function() require("dap").step_back() end,
            desc = "Step back",
            mode = "n",
        },
        ["H"] = {
            function() require("dap").reverse_continue() end,
            desc = "Reverse continue",
            mode = "n",
        },
        ["i"] = {
            function() require("dap").step_into() end,
            desc = "Step into",
            mode = "n",
        },
        ["O"] = {
            function() require("dap").step_out() end,
            desc = "Step out",
            mode = "n",
        },
        ["j"] = {
            function() require("dap").run_to_cursor() end,
            desc = "Jump to Cursor",
            mode = "n",
        },
        ["f"] = {
            function() require("dap").focus_frame() end,
            desc = "Focus Frame",
            mode = "n",
        },
        ["q"] = {
            function() require("dap").terminate() end,
            desc = "Quite (Terminate session)",
            mode = "n",
        },
        ["t"] = {
            function()
                require("dapui").toggle()
                vim.bo.readonly = false
                vim.bo.modifiable = true
            end,
            desc = "Toggle DAP UI",
            mode = "n",
        },
        ["v"] = {
            function()
                local widgets = require("dap.ui.widgets")
                widgets.centered_float(widgets.scopes, { border = "rounded" })
            end,
            desc = "local variable",
            mode = "n",
        },
    },
})

-- vim.keymap.set('n', '<Space>dl', dap.run_last)
vim.keymap.set("n", "<C-p>", function() require("dap").up() end)
vim.keymap.set("n", "<C-n>", function() require("dap").down() end)
vim.keymap.set("n", "<Space>dV", "<cmd>DapVirtualTextToggle<cr>")

-- vim.keymap.set('n', ',br', function()
--   if vim.bo.readonly then
--     vim.bo.readonly = false
--     vim.notify("Read-only OFF")
--   else
--     vim.bo.readonly = true
--     vim.notify("Read-only ON")
--   end
-- end, { desc = "Toggle read-only for current buffer" })

vim.keymap.set("n", ",b", function()
    if vim.bo.modifiable then
        vim.bo.modifiable = false
        vim.notify("Modifiable OFF")
    else
        vim.bo.modifiable = true
        vim.notify("Modifiable ON")
    end
end, { desc = "Toggle modifiable for current buffer" })
