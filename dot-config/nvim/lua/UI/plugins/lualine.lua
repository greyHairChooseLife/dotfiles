return {
    "nvim-lualine/lualine.nvim",
    -- enabled = false,
    lazy = false,
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
        local utils = require("utils")

        -- Import lualine components
        local lualine_components = require("UI.modules.lualine_components")
        local colors = lualine_components.colors
        local my_theme = lualine_components.theme

        local lualine = require("lualine")
        lualine.setup({
            options = {
                icons_enabled = true,
                theme = my_theme,
                -- component_separators = { left = '', right = '' },
                -- section_separators = { left = '', right = '' },
                -- component_separators = { left = ' 󰪍󰪍 ', right = '' },
                -- section_separators = { left = '', right = '' },󰪍󰪍
                component_separators = { left = "", right = "" },
                section_separators = { left = "", right = "" },
                disabled_filetypes = {
                    statusline = {
                        "packer",
                        "alpha",
                        "vimwiki",
                        "aerial",
                        "noice",
                        "DiffviewFiles",
                        "DiffviewFileHistory",
                        -- "snacks_picker_input", -- 의미없네
                        -- "snacks_picker_list",  -- 의미없네
                        -- "snacks_picker_preview", -- 의미없네
                    },
                    -- winbar = {},
                },
                ignore_focus = {},
                always_divide_middle = false,
                globalstatus = false,
                -- refresh = {
                --     statusline = 50,
                --     tabline = 1000,
                --     winbar = 1000,
                -- },
            },
            sections = {
                lualine_a = {
                    {
                        function() return lualine_components.filename(45) end,
                        color = function()
                            local bufnr = vim.fn.bufnr("%")
                            local warpItem = require("warp").get_item_by_buf(bufnr)
                            if warpItem then
                                return {
                                    fg = colors.white,
                                    bg = colors.warp,
                                    gui = "bold",
                                }
                            else
                                return {
                                    fg = colors.bg,
                                    gui = "bold",
                                }
                            end
                        end,
                        separator = { right = "" },
                        padding = { left = 4, right = 2 },
                    },
                    {
                        function()
                            if vim.bo.modified then
                                return "󰈸󰈸󰈸"
                            elseif vim.bo.readonly or vim.bo.buftype == "nowrite" or vim.bo.buftype == "nofile" then
                                return "  "
                            else
                                return "   "
                            end
                        end,
                        padding = { left = 0, right = 1 },
                        color = function()
                            if vim.bo.modified then
                                local bufnr = vim.fn.bufnr("%")
                                local warpItem = require("warp").get_item_by_buf(bufnr)
                                if warpItem then return { bg = colors.warp, fg = colors.real_blue } end
                                -- no bg on purpose: the mark keeps the accent chip background
                                return { fg = colors.red2 }
                            elseif vim.bo.readonly or vim.bo.buftype == "nowrite" or vim.bo.buftype == "nofile" then
                                return { fg = colors.bg }
                            else
                                local bufnr = vim.fn.bufnr("%")
                                local warpItem = require("warp").get_item_by_buf(bufnr)
                                if warpItem then return { bg = colors.warp } end
                                return {}
                            end
                        end,
                    },
                },
                lualine_b = {
                    {
                        "diff",
                        diff_color = {
                            added = { fg = colors.git_add },
                            modified = { fg = colors.git_change },
                            removed = { fg = colors.git_delete },
                        },
                        symbols = {
                            added = utils.icons.git.Add,
                            modified = utils.icons.git.Change,
                            removed = utils.icons.git.Delete,
                        },
                    },
                    {
                        "diagnostics",
                        diagnostics_color = {
                            error = "DiagnosticError",
                            warn = "DiagnosticWarn",
                            info = "DiagnosticInfo",
                            hint = "DiagnosticHint",
                        },
                        symbols = {
                            error = utils.icons.diagnostics.Error .. " ",
                            warn = utils.icons.diagnostics.Warn .. " ",
                            hint = utils.icons.diagnostics.Hint .. " ",
                            info = utils.icons.diagnostics.Info .. " ",
                        },
                    },
                },
                lualine_c = {
                    {
                        lualine_components.register_recording,
                        padding = { left = 1, right = 1 },
                        color = {
                            bg = colors.real_blue,
                            fg = colors.search,
                        },
                    },
                    {
                        lualine_components.jump_pending,
                        padding = { left = 1, right = 1 },
                        color = {
                            bg = colors.real_blue,
                            fg = colors.orange,
                        },
                    },
                },
                lualine_x = {
                    {
                        lualine_components.winfix_status,
                        padding = { left = 1, right = 1 },
                        color = {
                            bg = colors.bg,
                            fg = colors.orange,
                        },
                    },
                    {
                        "lsp_status",
                        icon = "", -- "󰌚",
                        symbols = {
                            done = " ",
                            -- Delimiter inserted between LSP names:
                            separator = " & ",
                        },
                        -- List of LSP names to ignore (e.g., `null-ls`):
                        ignore_lsp = { "copilot" },
                        color = {
                            bg = colors.bg,
                            fg = colors.git_add,
                        },
                    },
                    {
                        lualine_components.search_counter,
                        padding = { left = 2, right = 1 },
                        color = {
                            bg = colors.search,
                            fg = colors.black,
                        },
                    },
                },
                lualine_y = {
                    {
                        -- "harpoon2",
                        -- icon = "", -- 󰀱 󰃀 󰃃  󰆡  
                        -- indicators = { "", "", "", "", "", "" },
                        -- active_indicators = { "", "", "", "", "", "" },
                        -- color_active = { fg = colors.orange, bg = colors.bg, gui = "bold" },
                        -- _separator = "", --  󱋰 󰇜 󰇼 󱗘 󰑅 󱒖 󰩮 󰦟 󰓡    
                        -- no_harpoon = "Harpoon not loaded",
                        -- padding = { left = 1, right = 1 },
                    },
                },
                lualine_z = {
                    {
                        "selectioncount",
                        padding = { left = 1, right = 1 },
                        color = { bg = colors.purple, fg = colors.fg_on_chip, gui = "bold" },
                    },
                    {
                        "location",
                        padding = { left = 1, right = 1 },
                        color = function()
                            local bufnr = vim.fn.bufnr("%")
                            local warpItem = require("warp").get_item_by_buf(bufnr)
                            if warpItem then return { bg = colors.warp, fg = colors.white } end
                        end,
                    },
                    {
                        "progress",
                        padding = { left = 0, right = 1 },

                        color = function()
                            local bufnr = vim.fn.bufnr("%")
                            local warpItem = require("warp").get_item_by_buf(bufnr)
                            if warpItem then return { bg = colors.warp, fg = colors.white } end
                        end,
                    },
                    {
                        function()
                            local bufnr = vim.fn.bufnr("%")
                            local warpItem = require("warp").get_item_by_buf(bufnr)
                            local count = require("warp").count()
                            if warpItem then return "󰀱 " .. warpItem.index .. "/" .. count end
                            return ""
                        end,
                        padding = { left = 1, right = 1 },
                        color = function()
                            local bufnr = vim.fn.bufnr("%")
                            local warpItem = require("warp").get_item_by_buf(bufnr)
                            if warpItem then return { bg = colors.warp, fg = colors.white, gui = "bold" } end
                        end,
                    },
                },
            },
            inactive_sections = {
                lualine_a = vim.list_extend(
                    lualine_components.warp_variants({
                        function() return lualine_components.filename(35) end,
                        padding = { left = 4, right = 2 },
                        separator = { right = "" },
                    }, { bg = colors.bg, fg = colors.warp, gui = "bold,italic" },
                        { bg = colors.bg, fg = colors.wwhite, gui = "italic" }),
                    {
                        {
                            function()
                                if vim.bo.modified then
                                    return "󰈸󰈸󰈸"
                                elseif vim.bo.readonly or vim.bo.buftype == "nowrite" or vim.bo.buftype == "nofile" then
                                    return "  "
                                else
                                    return "   "
                                end
                            end,
                            padding = { left = 0, right = 1 },
                            color = function()
                                if vim.bo.modified then
                                    return { fg = colors.red2, bg = colors.bg }
                                elseif vim.bo.readonly or vim.bo.buftype == "nowrite" or vim.bo.buftype == "nofile" then
                                    return { fg = colors.wwhite, bg = colors.bg }
                                else
                                    return { fg = colors.orange, bg = colors.bg }
                                end
                            end,
                        },
                    }
                ),
                lualine_b = {
                    {
                        "diff",
                        diff_color = {
                            added = { fg = colors.git_add },
                            modified = { fg = colors.git_change },
                            removed = { fg = colors.git_delete },
                        },
                        symbols = {
                            added = utils.icons.git.Add,
                            modified = utils.icons.git.Change,
                            removed = utils.icons.git.Delete,
                        },
                    },
                    {
                        "diagnostics",
                        diagnostics_color = {
                            error = "DiagnosticError",
                            warn = "DiagnosticWarn",
                            info = "DiagnosticInfo",
                            hint = "DiagnosticHint",
                        },
                        symbols = {
                            error = utils.icons.diagnostics.Error .. " ",
                            warn = utils.icons.diagnostics.Warn .. " ",
                            hint = utils.icons.diagnostics.Hint .. " ",
                            info = utils.icons.diagnostics.Info .. " ",
                        },
                    },
                },

                -- lualine_c = lualine_components.fill_color2("#242024", "#242024", lualine_components.get_git_branch, function() return "- fugitive -" end, 13),
                -- lualine_c = lualine_components.fill_color2(colors.orange, colors.bg, lualine_components.get_git_branch, function() return "" end, 50),
                lualine_c = {}, -- Remove line numbers from right
                lualine_x = {}, -- Remove line numbers from right
                lualine_y = {
                    {
                        lualine_components.winfix_status,
                        padding = { left = 1, right = 1 },
                        color = {
                            bg = colors.bg,
                            fg = colors.orange,
                        },
                    },
                    {
                        lualine_components.search_counter,
                        padding = { left = 2, right = 1 },
                        color = {
                            bg = colors.search,
                            fg = colors.black,
                        },
                    },
                },
                lualine_z = {
                    {
                        -- plain on purpose: a warp buffer must not paint line:col / percent
                        -- with a warp background while it is inactive
                        "location",
                        padding = { left = 1, right = 1 },
                        color = { bg = colors.bg, fg = colors.wwhite },
                    },
                    {
                        "progress",
                        padding = { left = 0, right = 1 },
                        color = { bg = colors.bg, fg = colors.wwhite },
                    },
                    {
                        function()
                            local bufnr = vim.fn.bufnr()
                            local warpItem = require("warp").get_item_by_buf(bufnr)
                            local count = require("warp").count()
                            if warpItem then return "󰀱 " .. warpItem.index .. "/" .. count end
                            return ""
                        end,
                        padding = { left = 1, right = 1 },
                        -- warp count is only drawn for warp buffers, so a static color is enough
                        color = { bg = colors.bg, fg = colors.warp, gui = "bold" },
                    },
                },
            },
            tabline = {},
            winbar = {},
            inactive_winbar = {},
            extensions = {
                lualine_components.my_terminal,
                lualine_components.my_quickfix,
                lualine_components.my_nvimTree,
                lualine_components.my_fugitive,
                lualine_components.my_oil,
                lualine_components.my_copilot_chat,
                lualine_components.my_codecompanion,
                lualine_components.my_sidekick,
            },
        })

        -- Picker preview windows are floating panels; lualine's statusline
        -- would add an extra row inside the preview. Skip them entirely.
        if not lualine._picker_preview_statusline_guard then
            local original_statusline = lualine.statusline
            lualine.statusline = function(focused)
                local win = vim.api.nvim_get_current_win()
                if win and vim.w[win].snacks_picker_preview then
                    return nil
                end
                return original_statusline(focused)
            end
            lualine._picker_preview_statusline_guard = true
        end
    end,
}
