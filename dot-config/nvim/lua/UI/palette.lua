-- Single source of truth for every color used by the UI highlight overrides.
--
-- UI/highlights.lua references these as `$token` placeholders. `get()` returns
-- the palette that matches the current 'background', so switching day/night is
-- a palette swap, not a second copy of the highlight file.
--
-- night = current TokyoNight storm tuning.
-- day   = white background with the same accent vocabulary, darkened where a
--         bright accent would lose contrast on white.
local M = {}

---@type table<string, string>
local dark = {
    -- surfaces
    bg = "#24283b",
    bg_panel = "#000000",
    bg_note = "#242024",
    bg_tree = "#333342",
    bg_tree_cursor = "#242024",
    bg_code = "#181818",
    bg_fold = "#24283b", -- folded line
    bg_fold_deco = "#2e3a4a", -- markdown fold decorations
    bg_oil = "#1a1601",
    bg_term = "#1a1b26",
    term_accent = "#b5e8a0",
    term_line_nr = "#7fae6a",
    bg_qf = "#201010",
    bg_outline = "#1f2335",
    bg_diffcur = "#14283b",
    bg_float2 = "#2e2e2e",
    bg_cursorline = "#1d202f",
    cursor = "#ffffff", -- terminal cursor block, sent as OSC 12 (see UI/highlights.lua)
    bg_select = "#000080",
    bg_visual = "#4d6652",
    bg_tab = "#4e4451",
    bg_bar = "#24283b",
    bg_chip_pale = "#ffffff",
    bg_result = "#3a0ff9",

    -- diffs
    -- Tints stay low-luminance so syntax colors, including Comment, keep their
    -- contrast on top of them (DiffText used to be #605d08: 1.1:1 for a comment).
    -- The inline_* tints mark changed characters inside gitsigns previews, so
    -- they sit one step brighter than the line tints without drowning the code.
    diff_add = "#21402c",
    diff_change = "#37331d",
    diff_text = "#4d4a1a",
    diff_delete = "#3f2430",
    inline_add = "#2e5638",
    inline_change = "#5c561f",
    inline_delete = "#6d2c38",
    -- Snacks fancy preview only: unchanged lines inside a hunk. Kept neutral
    -- and near bg so it never reads as a yellow "changed" line.
    diff_context = "#282c42",

    -- text
    fg_body = "#c0caf5",
    fg = "#c8ccd4",
    fg_soft = "#e0e0e0",
    fg_soft2 = "#abb2bf",
    fg_note = "#a9b1d6",
    fg_muted = "#8b8378",
    comment = "#8b95bb", -- replaces TokyoNight #565f89: 2.35:1 was too dim
    fg_slate = "#708090",
    fg_dim = "#5f5f5f",
    fg_markup = "#ffffff",
    heading_text = "#ffffff",
    fg_on_chip = "#24283b",
    fg_on_pale = "#24283b",
    fg_on_code = "#ffffff",
    icon_dim = "#ffffff",
    line_nr = "#4e4451",
    black = "#000000",
    on_accent = "#ffffff",
    bar_fg = "#a9b1d6",
    bar_fg_nc = "#3b4261",
    bar_accent = "#ff8c00",
    folded_fg = "NONE",
    border = "#1d202f",
    faint = "#545c7e",
    faint_soft = "#3b4261",

    -- accents
    match = "#ff4500",
    warp = "#f1502f",
    git_add = "#40cd52",
    git_add2 = "#50cd5a",
    git_change = "#ffcc00",
    green = "#98c379",
    green_bright = "#32cd32",
    green_dark = "#1e6e40",
    green_flag = "#00ff00",
    markdown_todo = "#ca4500",
    markdown_done = "#004f4f",
    markdown_h1 = "#af4500",
    teal = "#007f7f",
    purple = "#c678dd",
    purple_bright = "#a020f0",
    blue = "#1e90ff",
    link = "#4169e1",
    tree_blue = "#569cd6",
    git_untracked = "#7f52ff",
    float_blue = "#5f52ff",
    search_bg = "#ffff00",
    search_fg = "#1d202f",
    yellow = "#ffff00",
    yellow_hi = "#ffff0a",
    oil_tag = "#bdb80b",
    orange = "#ff8c00",
    orange_light = "#ffbf00",
    orange_deep = "#cd853f",
    orange2 = "#d19a66",
    beige = "#dcdcaa",
    beige2 = "#e5c07b",
    tan = "#e0af68",
    cream = "#fffacd",
    pinkish = "#f08080",
    violet = "#bb9af7",
    violet2 = "#9932cc",
    sage = "#a1c98a",
    blue2 = "#67b3ff",
    blue3 = "#61afef",
    cyan = "#00ffff",
    cyan2 = "#56b6c2",
    tag_info = "#bdb76b",
    lavender = "#b0c4de",
    lightblue = "#87cefa",
    blue_flag = "#0000ff",
    red_hot = "#ff3000",
    red_pure = "#ff0000",
    red_active = "#db4b4b",
    red_crimson = "#dc143c",
    dv_modified = "#6183bb",
    dv_added = "#449dab",
    dv_broken = "#914c54",
    dv_insert = "#117e40",
    dv_delete = "#aa3000",
}

--- day overrides: white editor, restrained surfaces, darker accents
---@type table<string, string>
local light_overrides = {
    -- surfaces
    bg = "#f7f7f5",
    bg_panel = "#e1e4ea",
    bg_note = "#e1e4ea",
    bg_tree = "#e1e4ea",
    bg_tree_cursor = "#c3ccdb",
    bg_code = "#edeef1",
    bg_fold = "#f7f7f5", -- folded line (same as bg: no band)
    bg_fold_deco = "#f7f7f5", -- markdown fold decorations
    bg_oil = "#f5f4ed",
    bg_term = "#eff0f3",
    term_accent = "#5f8a3e",
    term_line_nr = "#4a6b36",
    bg_qf = "#f8efef",
    bg_outline = "#edf0f4",
    bg_diffcur = "#e9edf4",
    bg_float2 = "#e7eaee",
    bg_cursorline = "#dfe5ee",
    cursor = "#000000", -- a white block vanishes on the white day background
    bg_select = "#d6dff0",
    bg_visual = "#d4ddeb",
    bg_tab = "#dde1e8",
    bg_bar = "#e9edf2",
    bg_chip_pale = "#e1e4ea",
    bg_result = "#5b46f5",

    -- diffs
    diff_add = "#d8efe0",
    diff_change = "#f1eabd",
    diff_text = "#e8dc96",
    diff_delete = "#f8d5df",
    inline_add = "#d2f0da",
    inline_change = "#f6e69c",
    inline_delete = "#f7cdd3",
    diff_context = "#eff1ef",

    -- text
    fg_body = "#33383f",
    fg = "#33383f",
    fg_soft = "#4a5058",
    fg_soft2 = "#5a6270",
    fg_note = "#3c4350",
    fg_muted = "#7b8397",
    comment = "#7b8397", -- same as fg_muted, the light look is unchanged
    fg_slate = "#6b7280",
    fg_dim = "#9aa1ac",
    fg_markup = "#33383f",
    heading_text = "#33383f",
    fg_on_chip = "#ffffff",
    fg_on_pale = "#33383f",
    fg_on_code = "#33383f",
    icon_dim = "#b8bfc9",
    line_nr = "#b0b6c4",
    bar_fg = "#33383f",
    bar_fg_nc = "#8a91a0",
    bar_accent = "#0b63ce",
    folded_fg = "#7b3fa0",
    border = "#c6cdd9",
    faint = "#9aa1ac",
    faint_soft = "#c4cad4",

    -- accents
    match = "#d63a00",
    warp = "#d63b1c",
    git_add = "#1f8a33",
    git_add2 = "#278f3c",
    git_change = "#8a6d00",
    green = "#4e6e2f",
    green_bright = "#1f7a1f",
    green_dark = "#1a6b3a",
    green_flag = "#158a15",
    markdown_todo = "#a83a00",
    markdown_done = "#00565a",
    markdown_h1 = "#9c3d00",
    teal = "#00706f",
    purple = "#7b3fa0",
    purple_bright = "#8a1fd6",
    blue = "#0b63ce",
    link = "#2f56c8",
    tree_blue = "#2b6ca3",
    git_untracked = "#6b3fe0",
    float_blue = "#2f56c8",
    search_bg = "#fff3b0",
    search_fg = "#2f3542",
    yellow = "#8a7a00",
    yellow_hi = "#8a7a00",
    oil_tag = "#7a7600",
    orange = "#b15c00",
    orange_light = "#8a6200",
    orange_deep = "#a06a2a",
    orange2 = "#8a5533",
    beige = "#6b6212",
    beige2 = "#8a6a1f",
    tan = "#8a6a1f",
    cream = "#8a7a20",
    pinkish = "#b03030",
    violet = "#6a35c0",
    violet2 = "#8a2fb8",
    sage = "#4c7a34",
    blue2 = "#1f6fb8",
    blue3 = "#2477b8",
    cyan = "#007a8a",
    cyan2 = "#1b7f8a",
    tag_info = "#7a6a1f",
    lavender = "#44566e",
    lightblue = "#1f7fb8",
    blue_flag = "#1a35e8",
    red_hot = "#c62a00",
    red_pure = "#d21b1b",
    red_active = "#c0392b",
    red_crimson = "#dc143c",
    dv_modified = "#44628f",
    dv_added = "#19707d",
    dv_broken = "#8d4550",
    dv_insert = "#0f6b37",
    dv_delete = "#a02b00",
}

local light = vim.tbl_extend("force", dark, light_overrides)

---@return table<string, string>
function M.get() return vim.deepcopy(vim.o.background == "light" and light or dark) end

return M
