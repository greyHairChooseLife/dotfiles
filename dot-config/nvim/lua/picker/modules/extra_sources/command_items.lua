-- 명령 팔레트(`,.c`) 항목 등록부. 요소 추가/수정/제거는 이 파일에서만.
--
-- 형식:
--   { desc = "설명", cat = "분류", cmd = "sort" }
--     ex 명령 문자열. 실행 시 cmd history 기록 후 `:cmd`로 실행.
--   { desc = "설명", cat = "분류", mode = { "n", "v" }, fn = function(ctx) ... end }
--     Lua 함수. mode 생략 시 항상 표시.
--     ctx = { bufnr, mode = "n"|"v", visual = { srow, scol, erow, ecol } | nil }
--
-- 옵션:
--   range = true  -- visual 호출 시 선택 행에만 적용 (:{s},{e} 접두).
--                 -- 행 단위 ex 명령에만 지정. % 포함·토글·Lua 항목 제외.
--   eg = { before = "...", after = "..." }  -- preview에 표시할 전후 예시. 구체적으로 쓸 것.
local M = {}

---@class CommandItem
---@field desc string
---@field cat string
---@field cmd? string ex 명령 문자열
---@field fn? fun(ctx: table) Lua 함수
---@field mode? string[] 표시할 모드. 생략 시 항상
---@field range? boolean visual 호출 시 선택 행에만 적용
---@field eg? { before: string, after: string } 전후 예시

local function generate_password()
    local result = vim.system(
        { "sh", "-c", "LC_ALL=C tr -dc 'A-Za-z0-9!@#$%^&*()' < /dev/urandom | head -c 20; echo" },
        { text = true }
    ):wait()
    if result.code ~= 0 then
        vim.notify("Password generation failed: " .. (result.stderr or ""), vim.log.levels.ERROR)
        return
    end
    local password = vim.trim(result.stdout or "")
    if password == "" then
        vim.notify("Password generation failed: empty output", vim.log.levels.ERROR)
        return
    end
    local line = vim.fn.line(".")
    vim.api.nvim_buf_set_lines(0, line, line, false, { password })
end

---@type CommandItem[]
M.items = {
    -- config
    { desc = "Edit command source", cat = "config", cmd = "edit ~/Systems/dotfiles/dot-config/nvim/lua/picker/modules/extra_sources/command_items.lua" },

    -- edit (Lua 함수)
    {
        desc = "Format JSON with jq",
        cat = "edit",
        mode = { "v" },
        fn = function(_) Format_json_with_jq() end,
        eg = { before = '{"name":"a","n":1}', after = '{\n  "name": "a",\n  "n": 1\n}' },
    },
    {
        desc = "Browse JSON block paths with jq",
        cat = "view",
        mode = { "n" },
        fn = function(_)
            vim.schedule(function() require("picker.modules.extra_sources.json")() end)
        end,
        eg = {
            before = '"State": { "Status": "running", "Pid": 38005 }',
            after = "jq paths 목록 picker 표시. Enter 시 항목 값의 원본 위치로 이동",
        },
    },
    {
        desc = "Toggle format-on-save",
        cat = "format",
        mode = { "n", "v" },
        fn = function(_) vim.cmd("FormatOnSaveToggle") end,
    },

    -- editor (ex 명령)
    {
        desc = "Remove linebreaks",
        cat = "editor",
        cmd = "g/^---$/d",
        range = true,
        eg = { before = "title\n---\nbody", after = "title\nbody" },
    },
    {
        desc = "Remove empty lines",
        cat = "editor",
        cmd = "g/^\\s*$/d",
        range = true,
        eg = { before = "foo\n\nbar\n  \nbaz", after = "foo\nbar\nbaz" },
    },
    {
        desc = "Remove trailing whitespace",
        cat = "editor",
        cmd = "%s/\\s\\+$//e",
        eg = { before = "foo··\nbar", after = "foo\nbar" },
    },
    {
        desc = "Convert tabs to spaces",
        cat = "editor",
        cmd = "%s/\\t/  /g",
        eg = { before = "\\tfoo\n\\t\\tbar", after = "  foo\n    bar" },
    },
    {
        desc = "Replace first match per line",
        cat = "editor",
        cmd = "%s/foo/bar/",
        range = true,
        eg = { before = "foo foo\nfoo", after = "bar foo\nbar" },
    },
    {
        desc = "Replace all matches",
        cat = "editor",
        cmd = "%s/foo/bar/g",
        range = true,
        eg = { before = "foo foo\nfoo", after = "bar bar\nbar" },
    },
    {
        desc = "Keep only lines containing pattern",
        cat = "editor",
        cmd = "v/pattern/d",
        range = true,
        eg = { before = "error: a\ninfo: ok\nerror: b", after = "error: a\nerror: b" },
    },
    {
        desc = "Delete lines containing pattern",
        cat = "editor",
        cmd = "g/pattern/d",
        range = true,
        eg = { before = "error: a\ninfo: ok\nerror: b", after = "info: ok" },
    },
    {
        desc = "Keep only non-commented lines",
        cat = "editor",
        cmd = "v/^\\s*#/p",
        eg = { before = "# note\ncode()", after = "메시지 영역에 `# note` 출력 (버퍼 변경 없음)" },
    },
    {
        desc = "Sort lines",
        cat = "editor",
        cmd = "sort",
        range = true,
        eg = { before = "banana\napple\ncherry", after = "apple\nbanana\ncherry" },
    },
    {
        desc = "Sort lines (unique)",
        cat = "editor",
        cmd = "sort u",
        range = true,
        eg = { before = "banana\napple\nbanana", after = "apple\nbanana" },
    },
    {
        desc = "Sort lines (numeric)",
        cat = "editor",
        cmd = "sort n",
        range = true,
        eg = { before = "10\n2\n30", after = "2\n10\n30" },
    },
    {
        desc = "Reverse line order",
        cat = "editor",
        cmd = "g/^/m0",
        eg = { before = "one\ntwo\nthree", after = "three\ntwo\none" },
    },
    {
        desc = "Delete line range",
        cat = "editor",
        cmd = "10,20d",
        eg = { before = "1..30행 중 10~20행", after = "10~20행 삭제, 나머지 유지" },
    },
    {
        desc = "Print 2nd column (filter)",
        cat = "awk",
        cmd = "%!awk '{print $2}'",
        range = true,
        eg = { before = "apple 1\nbanana 22", after = "1\n22" },
    },
    {
        desc = "Sum 1st column",
        cat = "awk",
        cmd = "%!awk '{s+=$1} END {print s}'",
        range = true,
        eg = { before = "10\n20\n30", after = "60" },
    },
    {
        desc = "Extract numbers only",
        cat = "grep",
        cmd = "%!grep -o '[0-9]\\+'",
        range = true,
        eg = { before = "a12b\ncd34", after = "12\n34" },
    },

    -- etc
    {
        desc = "Generate password",
        cat = "etc",
        fn = function(_) generate_password() end,
    },
}

return M
