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

function CopyDiagnosticsAtLine()
    local pos = vim.api.nvim_win_get_cursor(0) -- 현재 커서 위치 가져오기
    local line = pos[1] - 1 -- 0-based 인덱스

    -- 현재 라인의 모든 diagnostics 가져오기
    local diagnostics = vim.diagnostic.get(0, { lnum = line })

    if #diagnostics == 0 then
        print("No diagnostics on current line")
        return nil
    end

    -- 진단 정보를 lnum, col 순서로 정렬
    table.sort(diagnostics, function(a, b)
        if a.lnum == b.lnum then return a.col < b.col end
        return a.lnum < b.lnum
    end)

    -- 모든 메시지를 한 줄씩 연결
    local messages = {}
    for _, diag in ipairs(diagnostics) do
        table.insert(messages, string.format("[%d:%d] %s", diag.lnum + 1, diag.col, diag.message))
    end
    local all_messages = table.concat(messages, "\n")

    -- 클립보드에 복사
    vim.fn.setreg("+", all_messages)
    print("Copied diagnostics for line " .. (line + 1) .. ":\n" .. all_messages)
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
