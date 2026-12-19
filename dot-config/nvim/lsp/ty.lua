---@brief
---
--- https://github.com/astral-sh/ty
---
--- A Language Server Protocol implementation for ty, an extremely fast Python type checker and language server, written in Rust.
---
--- For installation instructions, please refer to the [ty documentation](https://github.com/astral-sh/ty/blob/main/README.md#getting-started).

---@type vim.lsp.Config
return {
  cmd = { 'ty', 'server' },
  filetypes = { 'python' },
  root_markers = { 'ty.toml', 'pyproject.toml', 'setup.py', 'setup.cfg', 'requirements.txt', '.git' },
  settings = {
    ty = {
      -- 중복 진단 단일 소유자 정책: Ruff가 lint 소유, ty는 타입 진단 소유.
      -- ruff F821과 겹치는 unresolved-reference만 에디터에서 숨긴다.
      -- 프로젝트 ty.toml/pyproject.toml과 CLI(ty check)는 영향 없음.
      configuration = {
        rules = {
          ['unresolved-reference'] = 'ignore',
        },
      },
      -- syntax 진단은 ty가 소유한다 (lsp/ruff.lua의 showSyntaxErrors = false와 짝).
    },
  },
}
