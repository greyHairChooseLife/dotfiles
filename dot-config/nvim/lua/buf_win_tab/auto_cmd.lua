-- 새 탭은 항상 기본 이름을 가짐. :tabnew 직접 입력, 플러그인 분할 등 모든 경로.
-- 세션 복원으로 열리는 탭도 일단 기본값이 찍히고, 복원 후크가 저장된 이름으로 덮음.
vim.api.nvim_create_autocmd("TabNew", {
    group = vim.api.nvim_create_augroup("BufWinTabTabname", { clear = true }),
    callback = function()
        local ok, name = pcall(vim.api.nvim_tabpage_get_var, 0, "tabname")
        if not ok or name == "" then
            local tabnr = vim.fn.tabpagenr()
            vim.fn.settabvar(tabnr, "tabname", "Tab " .. tabnr)
        end
    end,
})
