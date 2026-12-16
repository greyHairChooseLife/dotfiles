local wk_map = require("utils").wk_map
local map = vim.keymap.set
local opt = { noremap = true, silent = true }

-- MEMO:: context provider
map("n", ",y", Save_entire_buffer_to_register_for_AI_prompt, opt)
map("v", ",y", Save_visual_selection_to_register_for_AI_prompt, opt)
map("v", ",r", Save_buf_ref_of_visual_selection_to_register_for_AI_prompt, opt)
map("n", ",r", Save_buf_ref_of_current_buffer_to_register_for_AI_prompt, opt)

-- MEMO:: copilot.lua
map("i", "<A-l>", function()
    require("copilot.suggestion").accept_word() -- virtual text가 자꾸 사라져서 짜증난다
    require("copilot.suggestion").next()
end, opt)

-- MEMO:: TTS
map("v", ",v", "<cmd>TTS<CR>", opt)

-- MEMO:: pi agent in internal terminal
wk_map({
    ["<leader>a"] = {
        group = "  Agent",
        order = { "t", "f", "a", "A", "T", "r" },
        ["t"] = {
            function()
                if vim.fn.mode() == "n" then
                    AgentToggle()
                else
                    AgentAdd({ selected = true })
                    AgentToggle()
                end
            end,
            desc = "toggle",
            mode = { "n", "v" },
        },
        ["f"] = {
            function()
                if vim.fn.mode() == "n" then
                    AgentFocus()
                else
                    AgentAdd({ selected = true })
                    AgentFocus()
                end
            end,
            desc = "focus",
            mode = { "n", "v" },
        },
        ["a"] = {
            function()
                if vim.fn.mode() == "n" then
                    AgentAdd()
                else
                    AgentAdd({ selected = true })
                end
            end,
            desc = "add buffer reference",
            mode = { "n", "v" },
        },
        ["A"] = { function() AgentAddTab() end, desc = "add tab buffers reference", mode = "n" },
        ["T"] = {
            function()
                require("buf_win_tab.modules.select_tab").selectTab(function(idx)
                    if not idx then return end
                    local pages = vim.api.nvim_list_tabpages()
                    if pages[idx] then AgentAddTab(pages[idx]) end
                end)
            end,
            desc = "add picked tab buffers reference",
            mode = "n",
        },
        ["r"] = { function() AgentRun() end, desc = "run with registered prompt", mode = "v" },
    },
})

