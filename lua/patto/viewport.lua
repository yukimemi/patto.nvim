local api, fn = vim.api, vim.fn
local keyword = vim.regex([[\k\+]])

local function scan(win, buf, cursor, origin, pattern, targets)
  local info = fn.getwininfo(win)[1]
  local wrap = vim.wo.wrap
  local view = fn.winsaveview()
  local first, last = view.topline, fn.line("w$")
  local partial = wrap and vim.o.display:find("lastline", 1, true)
  if partial then
    last = math.min(last + 1, api.nvim_buf_line_count(buf))
  end

  local left = info.wincol + (wrap and 0 or info.textoff)
  local right = info.wincol + info.width - 1
  local row = first
  while row <= last do
    local fold_end = fn.foldclosedend(row)
    if fold_end ~= -1 then
      row = fold_end + 1
    else
      local hidden = wrap and (row == first and view.skipcol or 0) or view.leftcol
      -- Start one cell before the clip boundary so a word cut in half stays excluded.
      local from = hidden > 0 and math.max(0, fn.virtcol2col(win, row, hidden) - 1) or 0
      local width = wrap and info.width * info.height or info.width - info.textoff
      local limit = fn.virtcol2col(win, row, hidden + width) - 1
      while from <= limit do
        local start, stop = pattern:match_line(buf, row - 1, from)
        if not start or from + start > limit then
          break
        end
        local col = from + start
        from = from + stop
        if not cursor or row ~= cursor[1] or col ~= cursor[2] then
          local pos = fn.screenpos(win, row, col + 1)
          local edge = right
          if partial and row > info.botline and pos.row == info.winrow + info.winbar + info.height - 1 then
            edge = edge - 4 -- Leave room for the truncation marker on 'display=lastline'.
          end
          if pos.row > 0 and pos.col >= left and pos.endcol <= edge then
            targets[#targets + 1] = {
              win = win,
              buf = buf,
              row = row,
              col = col,
              y = pos.row,
              x = pos.col,
              room = edge - pos.col + 1,
              distance = math.abs(pos.row - origin.row) * 2 + math.abs(pos.col - origin.col),
            }
          end
        end
      end
      row = row + 1
    end
  end
end

local M = {}

function M.targets(all, char)
  local current = api.nvim_get_current_win()
  local cursor = api.nvim_win_get_cursor(current)
  local origin = fn.screenpos(current, cursor[1], cursor[2] + 1)
  local pattern = char and vim.regex([[\V\C]] .. char:gsub("\\", "\\\\")) or keyword
  local targets = {}

  if all then
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
      local config = api.nvim_win_get_config(win)
      if config.relative == "" and not config.external then
        if win == current then
          scan(win, api.nvim_get_current_buf(), cursor, origin, pattern, targets)
        else
          api.nvim_win_call(win, function()
            scan(win, api.nvim_get_current_buf(), nil, origin, pattern, targets)
          end)
        end
      end
    end
  else
    scan(current, api.nvim_get_current_buf(), cursor, origin, pattern, targets)
  end

  table.sort(targets, function(a, b)
    if a.distance ~= b.distance then
      return a.distance < b.distance
    elseif a.y ~= b.y then
      return a.y < b.y
    end
    return a.x < b.x
  end)
  return targets
end

return M
