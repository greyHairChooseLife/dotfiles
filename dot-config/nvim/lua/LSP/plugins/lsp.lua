-- Neovim 0.11+ native LSP. Per-server config lives in `lsp/<server>.lua`
-- (config-only format, no nvim-lspconfig needed).
return {
    {
        name = "user-lsp",
        dir = vim.fn.stdpath("config"),
        lazy = false,
        dependencies = {
            "saghen/blink.cmp",
            {
                "folke/lazydev.nvim",
                opts = {
                    library = {
                        { path = "${3rd}/luv/library", words = { "vim%.uv" } },
                    },
                },
            },
        },
        config = function()
            vim.lsp.config("*", {
                capabilities = require("blink.cmp").get_lsp_capabilities(),
            })
            vim.lsp.enable({
                "asm_lsp",
                "awk_ls",
                "bashls",
                "biome",
                "clangd",
                "css_variables",
                "cssls",
                "cssmodules_ls",
                "docker_compose_language_service",
                "dockerls",
                "html",
                "lemminx",
                "lua_ls",
                "pyrefly",
                "ruff",
                "superhtml",
                "taplo",
                "terraformls",
                "tsc",
                "yamlls",
                "zk",
            })
        end,
    },
}
