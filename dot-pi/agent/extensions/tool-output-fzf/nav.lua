-- Pair navigation for buffers opened by open-nvim.sh.
-- Expects vim.g.pi_tool_leaf_dir and vim.g.pi_tool_seq to be set.
local leaf_dir = vim.g.pi_tool_leaf_dir
local start_seq = vim.g.pi_tool_seq
if not leaf_dir or not start_seq then
  return
end

local pair_map = {} -- seq -> { input = path, output = path }
local order = {}
local names = vim.fn.readdir(leaf_dir)
table.sort(names)
for _, name in ipairs(names) do
  local seq = name:match("^(%d+)_")
  if seq and name:find("_in%.") then
    pair_map[seq] = pair_map[seq] or {}
    pair_map[seq].input = leaf_dir .. "/" .. name
  elseif seq and name:find("_out%.") then
    pair_map[seq] = pair_map[seq] or {}
    pair_map[seq].output = leaf_dir .. "/" .. name
  end
end
for seq in next, pair_map do
  table.insert(order, seq)
end
table.sort(order)

local function index_of(seq)
  for i, s in ipairs(order) do
    if s == seq then
      return i
    end
  end
  return nil
end

local left_win = nil
local right_win = nil

local function set_buf(win, path)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  vim.bo[buf].readonly = true
  vim.bo[buf].modifiable = false
  vim.bo[buf].buflisted = true
  if path:find("_in%.sh$") then
    vim.bo[buf].filetype = "sh"
  end
  vim.api.nvim_win_set_buf(win, buf)
  return buf
end

local function current_seq()
  return (vim.api.nvim_buf_get_name(0):match("(%d+)_"))
end

local function apply_maps(buf)
  local map = vim.keymap.set
  local function nav(delta)
    return function()
      local seq = current_seq()
      local idx = seq and index_of(seq)
      local target = idx and order[idx + delta]
      if target then
        open_pair(target) -- luacheck: ignore (forward declaration below)
      end
    end
  end
  local function counterpart(which)
    return function()
      local seq = current_seq()
      local pair = seq and pair_map[seq]
      if pair and pair[which] then
        local buf = set_buf(vim.api.nvim_get_current_win(), pair[which])
        apply_maps(buf)
      end
    end
  end
  map("n", "]t", nav(1), { buffer = buf, silent = true, desc = "Next tool output" })
  map("n", "[t", nav(-1), { buffer = buf, silent = true, desc = "Previous tool output" })
  map("n", ",.i", counterpart("input"), { buffer = buf, silent = true, desc = "Show tool input" })
  map("n", ",.o", counterpart("output"), { buffer = buf, silent = true, desc = "Show tool output" })
end

function open_pair(target) -- luacheck: ignore
  local pair = pair_map[target]
  if not pair then
    return
  end
  if left_win and vim.api.nvim_win_is_valid(left_win) and right_win and vim.api.nvim_win_is_valid(right_win) then
    local in_buf = set_buf(left_win, pair.input)
    local out_buf = set_buf(right_win, pair.output)
    vim.api.nvim_set_current_win(right_win)
    apply_maps(in_buf)
    apply_maps(out_buf)
    return
  end
  local cur_win = vim.api.nvim_get_current_win()
  local out_buf = set_buf(cur_win, pair.output)
  vim.cmd("leftabove vsplit")
  left_win = vim.api.nvim_get_current_win()
  right_win = cur_win
  local width = math.max(20, math.floor(vim.o.columns * 0.4))
  vim.api.nvim_win_set_width(left_win, width)
  local in_buf = set_buf(left_win, pair.input)
  vim.api.nvim_set_current_win(right_win)
  apply_maps(in_buf)
  apply_maps(out_buf)
end

if pair_map[start_seq] then
  open_pair(start_seq)
end
