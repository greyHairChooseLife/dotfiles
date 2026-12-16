local utils = require("utils")
local diag_signs = utils.icons.diagnostics

-- Diagnostic settings
vim.diagnostic.config({
    virtual_text = false,
    -- virtual_text = {
    -- 	prefix = " ",
    -- },
    virtual_lines = false,
    underline = false,
    update_in_insert = true, -- 입력 모드 중 업데이트 비활성화
    severity_sort = true, -- 심각도에 따라 정렬
    float = {
        -- border = "single",
        -- TODO:: 레딧에 물어봄
        -- https://www.reddit.com/r/neovim/comments/1jqhq3p/custom_diagnostic_border_using_table_type_throws/
        border = utils.borders.diagnostics,
        max_width = 120, -- 최대 너비 제한
    },
    signs = {
        priority = 1,
        text = {
            [vim.diagnostic.severity.ERROR] = diag_signs.Error,
            [vim.diagnostic.severity.WARN] = diag_signs.Warn,
            [vim.diagnostic.severity.HINT] = diag_signs.Hint,
            [vim.diagnostic.severity.INFO] = diag_signs.Info,
        },
    },
})

-- vim.lsp.handlers["textDocument/signatureHelp"] = vim.lsp.with(vim.lsp.handlers.signature_help, { border = "none" }) -- blink.cmp에서 정의

-- 중복 진단 단일 소유자 정책: Ruff가 lint 소유, pyrefly 겹치는 kind는 여기서 숨김.
-- 새 중복 발견 시 PYREFLY_SUPPRESSED에 kind 한 줄 추가. ruff 대응 코드도 함께 적을 것.
-- 프로젝트 pyrefly.toml에서 error로 올려도 에디터에선 숨김. CLI(pyrefly check)는 영향 없음.
local PYREFLY_SUPPRESSED = {
    ["unused-variable"] = true, -- ruff F841
    ["unknown-name"] = true, -- ruff F821
    ["unused-import"] = true, -- ruff F401
}

local publish_diagnostics = vim.lsp.handlers["textDocument/publishDiagnostics"]
vim.lsp.handlers["textDocument/publishDiagnostics"] = function(err, result, ctx, config)
    local client = vim.lsp.get_client_by_id(ctx.client_id)
    if client and client.name == "pyrefly" and result and result.diagnostics then
        result.diagnostics = vim.tbl_filter(function(d)
            local code = type(d.code) == "table" and d.code.value or d.code
            return PYREFLY_SUPPRESSED[code] ~= true
        end, result.diagnostics)
    end
    return publish_diagnostics(err, result, ctx, config)
end
