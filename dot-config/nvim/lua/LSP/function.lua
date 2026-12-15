local current_line_enabled = false

---@class Opts
---@field force "on" | "off" toggle 대신 무조건 켜기
---@param opts Opts? 옵션 지정
function ToggleVirtualText(opts)
    opts = opts or {}
    local force = opts.force or false

    if force == "on" then
        current_line_enabled = true
        return vim.diagnostic.config({ virtual_lines = { current_line = true } })
    elseif force == "off" then
        current_line_enabled = false
        return vim.diagnostic.config({ virtual_lines = false })
    end

    current_line_enabled = not current_line_enabled
    vim.diagnostic.config({
        virtual_lines = current_line_enabled == true and { current_line = true } or false,
    })
end

---@param names string[] 재시작할 LSP 클라이언트 이름 목록
local function do_restart(names)
    -- A stopped client is not revived by `vim.lsp.enable`. Detach it first,
    -- then re-enable and re-attach so a fresh client is spawned.
    vim.schedule(function()
        vim.cmd("silent! edit!")
        for _, name in ipairs(names) do
            vim.lsp.enable(name, true)
        end
        vim.cmd("silent! edit!")
    end)
    print("Restarted: " .. table.concat(names, ", "))
end

function RestartLsp()
    local bufnr = vim.api.nvim_get_current_buf()
    local clients = vim.lsp.get_clients({ bufnr = bufnr })
    if #clients == 0 then
        print("No LSP client attached to this buffer")
        return
    end
    local names = {}
    for _, client in ipairs(clients) do
        names[#names + 1] = client.name
        client:stop()
        vim.lsp.enable(client.name, false)
    end

    if vim.bo[bufnr].modified then
        vim.ui.select({ "Save and restart", "Discard and restart", "Cancel" }, { prompt = "Unsaved changes:" }, function(choice)
            if choice == "Save and restart" then
                local ok, err = pcall(vim.cmd, "silent write")
                if not ok then
                    vim.notify("Save failed, restart cancelled: " .. tostring(err), vim.log.levels.ERROR)
                    return
                end
                do_restart(names)
            elseif choice == "Discard and restart" then
                do_restart(names)
            end
        end)
        return
    end

    do_restart(names)
end

local severity_label = {
    [vim.diagnostic.severity.ERROR] = "ERROR",
    [vim.diagnostic.severity.WARN] = "WARN",
    [vim.diagnostic.severity.INFO] = "INFO",
    [vim.diagnostic.severity.HINT] = "HINT",
}

function CopyDiagnosticsInRange()
    local mode = vim.fn.mode()
    local start_line, end_line

    if mode:match("[vV\22]") then
        -- 매핑 실행 중에는 아직 visual 상태이고 '< '> 마크는 비어 있다.
        -- 실시간 선택은 getpos("v")와 getpos(".")에 있다.
        local s = vim.fn.getpos("v")[2]
        local e = vim.fn.getpos(".")[2]
        start_line, end_line = math.min(s, e), math.max(s, e)
        vim.cmd("normal! \27")
    else
        start_line = vim.fn.line(".")
        end_line = start_line
    end

    local diagnostics = {}
    for _, diag in ipairs(vim.diagnostic.get(0)) do
        local lnum = diag.lnum + 1
        if lnum >= start_line and lnum <= end_line then
            diagnostics[#diagnostics + 1] = diag
        end
    end

    if #diagnostics == 0 then
        vim.notify(string.format("No diagnostics in lines %d-%d", start_line, end_line), vim.log.levels.INFO)
        return nil
    end

    -- 진단 정보를 lnum, col, severity 순서로 정렬
    table.sort(diagnostics, function(a, b)
        if a.lnum ~= b.lnum then return a.lnum < b.lnum end
        if a.col ~= b.col then return a.col < b.col end
        return a.severity < b.severity
    end)

    -- 모든 메시지를 한 줄씩 연결
    local messages = {}
    for _, diag in ipairs(diagnostics) do
        messages[#messages + 1] = string.format(
            "[%d:%d] %s: %s",
            diag.lnum + 1,
            diag.col + 1,
            severity_label[diag.severity] or tostring(diag.severity),
            diag.message
        )
    end
    local all_messages = table.concat(messages, "\n")

    -- 클립보드에 복사
    vim.fn.setreg("+", all_messages)
    vim.notify(
        string.format("Copied %d diagnostics (lines %d-%d)", #diagnostics, start_line, end_line),
        vim.log.levels.INFO
    )
    return all_messages
end

-- LSP capability tweaks: hover goes to the type checker, not the linter.
vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("lsp_attach_disable_hover", { clear = true }),
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if client == nil then return end
        if client.name == "ruff" then client.server_capabilities.hoverProvider = false end
        if client.name == "cssmodules_ls" then client.server_capabilities.hoverProvider = false end
    end,
    desc = "LSP: prefer type checker hover over linter hover",
})
