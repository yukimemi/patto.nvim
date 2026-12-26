local api, fn = vim.api, vim.fn
local viewport = require("patto.viewport")
local ns = api.nvim_create_namespace("patto")
local singles, prefixes = "asdfghjkl;", "qwertyuiopzxcvbnm"
local suffixes = singles .. prefixes
local mark = {
  ephemeral = true,
  priority = 1000,
  virt_text = { { "", "PattoLabel" } },
  virt_text_pos = "overlay",
}
local active

api.nvim_set_hl(0, "PattoLabel", { default = true, link = "IncSearch" })
api.nvim_set_decoration_provider(ns, {
  on_start = function()
    return active ~= nil
  end,
  on_win = function(_, win, buf)
    local labels = active[win]
    if labels then
      for _, target in ipairs(labels) do
        if target.buf == buf then
          mark.virt_text[1][1] = target.label
          api.nvim_buf_set_extmark(buf, ns, target.row - 1, target.col, mark)
        end
      end
    end
    return false
  end,
})

local function label_targets(targets, all)
  local by_win, by_key, occupied = {}, {}, {}
  local columns = vim.o.columns
  local next_single = 1

  local function place(target, label)
    local cell = target.y * columns + target.x
    if target.room < #label or occupied[cell] or (#label == 2 and occupied[cell + 1]) then
      return false
    end
    occupied[cell] = true
    if #label == 2 then
      occupied[cell + 1] = true
    end
    target.label = label
    by_key[label] = target
    local labels = by_win[target.win]
    if not labels then
      labels = {}
      by_win[target.win] = labels
    end
    labels[#labels + 1] = target
    return true
  end

  local function single(target)
    if place(target, singles:sub(next_single, next_single)) then
      next_single = next_single + 1
    end
  end

  if all then
    for _, target in ipairs(targets) do
      if next_single > #singles then
        break
      end
      if not by_win[target.win] then
        single(target)
      end
    end
  end

  for _, target in ipairs(targets) do
    if next_single > #singles then
      break
    end
    if not target.label then
      single(target)
    end
  end

  local prefix, suffix = 1, 1
  for _, target in ipairs(targets) do
    if prefix > #prefixes then
      break
    end
    if not target.label and place(target, prefixes:sub(prefix, prefix) .. suffixes:sub(suffix, suffix)) then
      suffix = suffix + 1
      if suffix > #suffixes then
        prefix, suffix = prefix + 1, 1
      end
    end
  end
  return by_win, by_key
end

local function redraw(windows)
  for win in pairs(windows) do
    if api.nvim_win_is_valid(win) then
      api.nvim__redraw({ win = win, valid = false, flush = false })
    end
  end
  api.nvim__redraw({ flush = true })
end

local function key()
  return fn.getcharstr(-1, { cursor = "keep" })
end

local function select_target(by_key)
  local first = key()
  local target = by_key[first]
  if not target and #first == 1 and prefixes:find(first, 1, true) then
    for label in pairs(by_key) do
      if label:sub(1, 1) == first then
        return by_key[first .. key()]
      end
    end
  end
  return target
end

local function jump(all, char)
  local targets = viewport.targets(all, char)
  if #targets == 0 then
    return
  end

  local windows, by_key = label_targets(targets, all)
  local mode = api.nvim_get_mode().mode
  mark.virt_text_hide = mode ~= "v" and mode ~= "V" and mode ~= "\22"
  active = windows
  redraw(windows)
  local ok, target = pcall(select_target, by_key)
  active = nil
  if ok and target and api.nvim_win_is_valid(target.win) and api.nvim_win_get_buf(target.win) == target.buf then
    if target.win ~= api.nvim_get_current_win() then
      api.nvim_set_current_win(target.win)
    end
    api.nvim_win_set_cursor(target.win, { target.row, target.col })
  end
  redraw(windows)
  if not ok and not (type(target) == "string" and target:find("Vim:Interrupt", 1, true)) then
    error(target, 0)
  end
end

local M = {}

function M.jump()
  jump(false)
end

function M.jump_all()
  jump(true)
end

function M.jump_char()
  local char = key()
  local first = char:byte()
  if first and first >= 32 and first ~= 127 and first ~= 128 then
    jump(false, char)
  end
end

function M.setup(opts)
  opts = opts or {}
  local function map(name, default, action, desc, visual)
    local lhs = opts[name]
    if lhs ~= false then
      local modes = visual and opts.visual_mode == true and { "n", "x" } or "n"
      vim.keymap.set(modes, lhs or default, action, { desc = desc, nowait = true })
    end
  end
  map("jump", "s", M.jump, "Patto: Jump to word", true)
  map("jump_all", "<leader>s", M.jump_all, "Patto: Jump across splits")
  map("jump_char", "S", M.jump_char, "Patto: Jump to character", true)
end

return M
