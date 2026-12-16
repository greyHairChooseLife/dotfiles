return {
    "folke/flash.nvim",
    event = "VeryLazy",
    opts = {
        modes = { char = { enabled = false } },
        -- Picker-only use: no dimming, no match boxes, labels only.
        highlight = { backdrop = false, matches = false },
        -- 54 base + 26 uppercase (auto-appended) = 80 single-key labels.
        -- NOTE: `]`, `\`, `-`, `^` are banned: flash builds a `[...]` regex
        -- from these and those chars break it (all labels silently skipped).
        labels = "asdfghjklqwertyuiopzxcvbnm1234567890;',./=[`!@#$%:&*()",
        label = {
            uppercase = true,
            current = false,
            after = false,
            -- NOTE: inline style adds +1 col to `before`, so `true`
            -- ({0,-1} -> {0,0}) lands exactly at line start.
            before = true,
            style = "inline",
            reuse = "lowercase",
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
        prompt = { enabled = false },
    },
}
