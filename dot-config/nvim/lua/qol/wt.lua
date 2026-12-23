-- 현재 버퍼를 /tmp에 임시 파일로 저장한다.
-- 버퍼 이름과 수정 상태는 그대로 두고, BufWritePre 자동화도 실행하지 않는다.
local M = {}

function M.save()
    local buf = vim.api.nvim_get_current_buf()
    local src = vim.api.nvim_buf_get_name(buf)
    local base = vim.fn.fnamemodify(src, ":t")
    if base == "" then
        base = "untitled"
    end

    local path = vim.fn.tempname() .. "-" .. base

    local ok, err = pcall(function()
        vim.api.nvim_buf_call(buf, function()
            vim.cmd("keepalt keepjumps noautocmd write! " .. vim.fn.fnameescape(path))
        end)
    end)
    if not ok then
        vim.notify("임시 저장 실패: " .. tostring(err), vim.log.levels.ERROR)
        return
    end

    vim.notify("임시 파일로 저장됨: " .. path, vim.log.levels.INFO)
end

vim.api.nvim_create_user_command("Wt", M.save, { desc = "현재 버퍼를 /tmp에 임시 파일로 저장한다." })

-- nvim은 사용자 명령을 대문자로만 허용하므로 :wt 입력을 :Wt로 펼친다.
-- cmdline이 정확히 wt일 때만 펼쳐서 :e wt 같은 인자에는 영향이 없다.
vim.cmd([[
cnoreabbrev <expr> wt (getcmdtype() == ":" && getcmdline() == "wt") ? "Wt" : "wt"
]])

return M
