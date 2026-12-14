local utils = require("utils")
local setOpt = utils.setOpt

-- Treat .s as generic assembly (builtin content detection may return vmasm/masm)
vim.filetype.add({ extension = { s = "asm" } })

vim.api.nvim_create_autocmd("FileType", {
    pattern = "qf",
    callback = function()
        -- position
        vim.api.nvim_command("wincmd L")

        -- size
        vim.api.nvim_win_set_width(0, 100)

        -- options
        setOpt("winhighlight", "Normal:QFBufferBG,EndOfBuffer:QFBufferEOB")
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = "markdown",
    callback = function()
        -- etc
        -- vim.cmd('IBLEnable')

        -- options
        -- setOpt("winhighlight", "FoldColumn:MDFoldColumn")
        setOpt("winhighlight", "Normal:NoteBackground,FloatBorder:NoteBorder,FloatTitle:NoteTitle,EndOfBuffer:NoteEOB,FoldColumn:NoteFoldColumn")
        setOpt("number", false)
        setOpt("relativenumber", false)
        setOpt("signcolumn", "yes") -- 접기 열 1 + 사인 열 2 = 3칸, ftplugin BufWinEnter와 동일
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = "aerial",
    callback = function()
        -- options
        setOpt("winhighlight", "Normal:AerialNormal,EndOfBuffer:AerialEOB,FoldColumn:AerialFoldColumn")
        setOpt("signcolumn", "no")
        setOpt("foldcolumn", "2")
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = { "gitcommit", "fugitive" },
    callback = function()
        -- options
        setOpt("winhighlight", "Normal:FugitiveNormal,EndOfBuffer:FugitiveEOB,FoldColumn:FugitiveFoldColumn")
        setOpt("number", false)
        setOpt("relativenumber", false)
        setOpt("signcolumn", "no")
        setOpt("foldcolumn", "2")
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = { "DiffviewFiles", "DiffviewFileHistory" },
    callback = function()
        -- options
        vim.defer_fn(
            function()
                setOpt(
                    "winhighlight",
                    "Normal:FugitiveNormal,EndOfBuffer:FugitiveEOB,FoldColumn:FugitiveFoldColumn,SignColumn:FugitiveFoldColumn,CursorLine:DiffviewCursorLine"
                )
            end,
            1
        )
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = "oil",
    callback = function()
        -- options
        setOpt("winhighlight", "Normal:OilNormal,EndOfBuffer:OilEOB,SignColumn:OilSignColumn")
        -- setOpt("signcolumn", "yes")
        -- setOpt("foldcolumn", "2")
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = "NvimTree",
    callback = function()
        -- options
        setOpt("winhighlight", "EndOfBuffer:NvimTreeEOB")
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = "codecompanion",
    callback = function()
        setOpt(
            "winhighlight",
            "Normal:CodeCompanionNormal," .. "SignColumn:CodeCompanionSignColumn," .. "EndOfBuffer:CodeCompanionEOB," .. "Folded:CodeCompanionFolded"
        )
    end,
})

vim.api.nvim_create_autocmd("FileType", {
    pattern = "terminal",
    callback = function()
        -- options
        setOpt("winhighlight", "Normal:TerminalNormal,FoldColumn:TerminalSignColumn,SignColumn:TerminalSignColumn,EndOfBuffer:TerminalEOB")
    end,
})
