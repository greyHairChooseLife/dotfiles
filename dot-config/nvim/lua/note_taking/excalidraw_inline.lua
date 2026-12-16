-- markdown `![alt](*.excalidraw)` 링크를 snacks.image 렌더 파이프라인에 연결.
-- snacks.image.config.resolve 훅에서 호출됨. excalidraw가 아니면 nil 반환.
-- 저장(:w/gw)이나 열기 시 doc 파이프라인이 resolve를 호출하고,
-- 캐시된 PNG가 있으면 그 경로를, 없으면 비동기 렌더 후 버퍼를 갱신.
local M = {}

local scale_cache = {}

local function render_scale(Render, abs)
    local mtime = vim.fn.getftime(abs)
    local e = scale_cache[abs]
    if e and e.mtime == mtime then return e.scale end
    local s = Render.effective_scale(abs)
    scale_cache[abs] = { mtime = mtime, scale = s }
    return s
end

local function refresh_buffers(file)
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(b) and vim.fs.normalize(vim.api.nvim_buf_get_name(b)) == file then
            pcall(Snacks.image.inline.new, b)
        end
    end
end

---@param file string 정규화된 버퍼 경로 (doc가 넘김)
---@param src string 링크 원문
---@return string|nil 렌더된 PNG 경로. excalidraw가 아니면 nil
function M.resolve(file, src)
    if not src:match("%.excalidraw$") then return nil end
    if not pcall(require, "excalidraw") then return nil end
    local Render = require("excalidraw.render")
    if not Render.is_available() then return nil end
    local dir = vim.fs.dirname(file)
    local abs
    for _, c in ipairs({ src, dir .. "/" .. src, vim.fn.getcwd() .. "/" .. src }) do
        if vim.fn.filereadable(c) == 1 then
            abs = vim.uv.fs_realpath(c) or c
            break
        end
    end
    if not abs then return nil end
    local cached = Render.cache_path_for(abs, render_scale(Render, abs))
    if cached and vim.fn.filereadable(cached) == 1 then return cached end
    Render.render(abs, {}, function(res)
        if not res or res.code ~= 0 then return end
        vim.schedule(function() refresh_buffers(file) end)
    end)
    return nil
end

return M
