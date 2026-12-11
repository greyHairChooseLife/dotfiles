---@brief
---
--- https://biomejs.dev
---
--- `biome lsp-proxy`. Starts only when a `biome.json(c)` (or
--- `package.json` with a `biomejs` key) exists upward of the file,
--- mirroring the old nvim-lspconfig behaviour without that dependency.

---@type vim.lsp.Config
return {
    cmd = function(dispatchers, config)
        local cmd = "biome"
        if (config or {}).root_dir then
            local local_cmd = vim.fs.joinpath(config.root_dir, "node_modules/.bin", cmd)
            if vim.fn.executable(local_cmd) == 1 then cmd = local_cmd end
        end
        return vim.lsp.rpc.start({ cmd, "lsp-proxy" }, dispatchers)
    end,
    filetypes = {
        "astro",
        "css",
        "graphql",
        "html",
        "javascript",
        "javascriptreact",
        "json",
        "jsonc",
        "svelte",
        "typescript",
        "typescriptreact",
        "vue",
    },
    workspace_required = true,
    root_dir = function(bufnr, on_dir)
        local lockfiles = {
            "package-lock.json",
            "yarn.lock",
            "pnpm-lock.yaml",
            "bun.lockb",
            "bun.lock",
            "deno.lock",
        }
        local config_files = { "biome.json", "biome.jsonc" }
        local markers = { lockfiles, config_files, { ".git" } }

        local project_root = vim.fs.root(bufnr, markers) or vim.fn.getcwd()

        local filename = vim.api.nvim_buf_get_name(bufnr)
        local found = vim.fs.find(config_files, {
            path = filename,
            type = "file",
            limit = 1,
            upward = true,
            stop = vim.fs.dirname(project_root),
        })[1]
        if not found then return end

        on_dir(project_root)
    end,
}
