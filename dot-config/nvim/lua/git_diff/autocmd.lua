vim.api.nvim_create_autocmd("BufUnload", {

    pattern = "COMMIT_EDITMSG",
    group = vim.api.nvim_create_augroup("GitCommitCursorPosition", { clear = true }),
    callback = function()
        vim.defer_fn(function() require("utils").restore_cursor_position(true) end, 1)
    end,
})

-- Successful commits update a ref (HEAD.lock etc.) and staging updates the
-- index. git/fugitive print the commit
-- summary afterwards, which opens a hit-enter prompt. Neovim postpones screen
-- redraws until that prompt is dismissed, so the refreshed tree stays invisible
-- until the next key press. Reload the tree and dismiss that prompt so the git
-- signs appear immediately.
local uv = vim.uv
local watchers = {}

local function resolve_git_dir(root)
    local dotgit = root .. "/.git"
    local stat = uv.fs_stat(dotgit)
    if not stat then return nil end
    if stat.type == "directory" then return dotgit end
    if stat.type ~= "file" then return nil end

    local file = io.open(dotgit, "r")
    if not file then return nil end
    local line = file:read("*l") or ""
    file:close()
    local dir = line:match("^gitdir:%s*(.+)$")
    if not dir then return nil end
    if not dir:match("^/") then dir = root .. "/" .. dir end
    return vim.fs.normalize(dir)
end

local function reload_nvim_tree()
    if package.loaded["nvim-tree"] then
        pcall(function() require("nvim-tree.api").tree.reload_git() end)
    end
    if vim.api.nvim_get_mode().mode == "r" then
        vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "n", false)
    end
end

local function watch_git_dir(root)
    local git_dir = resolve_git_dir(root)
    if not git_dir or watchers[git_dir] then return end

    local event = uv.new_fs_event()
    local timer = uv.new_timer()
    if not event or not timer then return end
    watchers[git_dir] = true

    local watched_files = {
        ["HEAD"] = true,
        ["HEAD.lock"] = true,
        ["packed-refs"] = true,
        ["packed-refs.lock"] = true,
        -- staging/unstaging은 index를 갱신한다 (fugitive :Git add 등 포함)
        ["index"] = true,
        ["index.lock"] = true,
    }
    event:start(git_dir, {}, vim.schedule_wrap(function(err, filename)
        if err or not filename or not watched_files[filename] then return end
        timer:stop()
        timer:start(100, 0, vim.schedule_wrap(reload_nvim_tree))
    end))
end

local function watch_current_repos()
    local name = vim.api.nvim_buf_get_name(0)
    for _, path in ipairs({ name, vim.fn.getcwd() }) do
        if path ~= "" then
            local ok, root = pcall(vim.fs.root, path, ".git")
            if ok and root then watch_git_dir(root) end
        end
    end
end

vim.api.nvim_create_autocmd({ "BufEnter", "DirChanged", "VimEnter" }, {
    group = vim.api.nvim_create_augroup("GitCommitTreeReload", { clear = true }),
    callback = function() vim.schedule(watch_current_repos) end,
})
