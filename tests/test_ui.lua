local uv = vim.uv
local write, read, stderr = uv.new_pipe(), uv.new_pipe(), uv.new_pipe()
local child = assert(uv.spawn(vim.v.progpath, {
  args = { "--embed", "-u", "NONE", "-i", "NONE", "-n" },
  stdio = { write, read, stderr },
}, function() end))
local encode, decode = vim.mpack.encode, vim.mpack.Unpacker()
local grid, label_attrs, replies = {}, {}, {}
local generation, next_id = 0, 0
local cursor_row, cursor_col
local label_updated, label_flushed, redraw_finished
local failure

local events = {
  hl_attr_define = function(id, rgb)
    label_attrs[id] = rgb.foreground == 0xab1234
  end,
  grid_clear = function()
    grid = {}
  end,
  grid_line = function(_, row, col, cells)
    grid[row] = grid[row] or {}
    local attr = 0
    for _, cell in ipairs(cells) do
      attr = cell[2] or attr
      label_updated = label_updated or label_attrs[attr]
      for _ = 1, cell[3] or 1 do
        grid[row][col] = { cell[1], attr }
        col = col + 1
      end
    end
  end,
  grid_scroll = function(_, top, bottom, left, right, rows, cols)
    local shifted = {}
    for row = top, bottom - 1 do
      shifted[row] = {}
      for col = left, right - 1 do
        local source = grid[row + rows]
        if source and row + rows >= top and row + rows < bottom and col + cols >= left and col + cols < right then
          shifted[row][col] = source[col + cols]
        end
      end
    end
    for row = top, bottom - 1 do
      grid[row] = grid[row] or {}
      for col = left, right - 1 do
        grid[row][col] = shifted[row][col]
      end
    end
  end,
  grid_cursor_goto = function(_, row, col)
    cursor_row, cursor_col = row + 1, col + 1
  end,
  flush = function()
    generation = generation + 1
    if label_updated then
      label_flushed = label_flushed or uv.hrtime()
      label_updated = false
    end
  end,
}

read:read_start(function(err, data)
  if err or not data then
    failure = err or "child exited"
    return
  end
  local pos = 1
  while pos <= #data do
    local msg
    msg, pos = decode(data, pos)
    if not msg then
      break
    end
    if msg[1] == 1 then
      replies[msg[2]] = msg
    elseif msg[1] == 2 and msg[2] == "patto_test_redraw_finished" then
      redraw_finished = msg[3][1]
    elseif msg[1] == 2 and msg[2] == "redraw" then
      for _, event in ipairs(msg[3]) do
        local fn = events[event[1]]
        if fn then
          for i = 2, #event do
            fn(unpack(event[i]))
          end
        end
      end
    end
  end
end)
stderr:read_start(function(_, data)
  if data then
    io.stderr:write(data)
  end
end)

local function wait_for(predicate, what)
  assert(
    vim.wait(1800, function()
      return failure or predicate()
    end, 1),
    "timed out: " .. what
  )
  assert(not failure, failure)
end

local function rpc(method, ...)
  next_id = next_id + 1
  local id = next_id
  write:write(encode({ 0, id, method, { ... } }))
  wait_for(function()
    return replies[id]
  end, method)
  local reply = replies[id]
  replies[id] = nil
  assert(reply[3] == vim.NIL, vim.inspect(reply[3]))
  return reply[4]
end

local function lua(code, ...)
  return rpc("nvim_exec_lua", code, { ... })
end

local function input(keys)
  rpc("nvim_input", keys)
end

local function label_at(row, col)
  local cell = (grid[row - 1] or {})[col - 1]
  if cell and label_attrs[cell[2]] then
    return cell[1]
  end
end

local function label_cells()
  local count = 0
  for _, line in pairs(grid) do
    for _, cell in pairs(line) do
      if label_attrs[cell[2]] then
        count = count + 1
      end
    end
  end
  return count
end

local function labels_after(keys)
  label_flushed = nil
  input(keys)
  wait_for(function()
    return label_flushed and label_cells() > 0
  end, "labels flushed after " .. keys)
end

local function clear_after(keys)
  local previous = generation
  input(keys)
  wait_for(function()
    return generation > previous and label_cells() == 0
  end, "labels cleared after " .. keys)
end

local function expect(actual, expected)
  assert(vim.deep_equal(actual, expected), ("expected %s, got %s"):format(vim.inspect(expected), vim.inspect(actual)))
end

local function cursor()
  return lua("return vim.api.nvim_win_get_cursor(0)")
end

local function screen(lnum, col, win)
  local pos = lua("local w, l, c = ...; return vim.fn.screenpos(w, l, c)", win or 0, lnum, col)
  assert(pos.row > 0 and pos.col > 0, "fixture target is not visible")
  return pos
end

local function fixture(lines)
  lua(
    [[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, ...)
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd("normal! zt")
    vim.cmd("redraw!")
  ]],
    lines
  )
end

local function run()
  rpc("nvim_ui_attach", 80, 16, { ext_linegrid = true, rgb = true })
  lua(
    [[
    vim.g.mapleader = " "
    vim.opt.runtimepath:prepend(...)
    require("patto").setup()
    vim.api.nvim_set_hl(0, "PattoLabel", { fg = 0xab1234, bg = 0xffffff })
  ]],
    uv.cwd()
  )

  expect(lua([[return vim.fn.maparg("s", "x")]]), "")
  lua([[require("patto").setup({ visual_mode = false, jump = "gs" })]])
  expect(lua([[return vim.fn.maparg("gs", "x")]]), "")
  lua([[require("patto").setup({ visual_mode = true, jump = "gs", jump_char = "gz" })]])
  expect(lua([[return vim.fn.maparg("<leader>s", "x")]]), "")

  for _, case in ipairs({ { "v", "gs" }, { "V", "gzb" } }) do
    fixture({ "origin", "", "bravo" })
    local destination = screen(3, 1)
    labels_after(case[1] .. case[2])
    clear_after(assert(label_at(destination.row, destination.col)))
    expect(cursor(), { 3, 0 })
    expect(lua([[return vim.fn.mode()]]), case[1])
    expect(lua([[local p = vim.fn.getpos("v"); return { p[2], p[3] }]]), { 1, 1 })
    input("<Esc>")
    expect(lua([[return vim.fn.mode()]]), "n")
  end

  fixture({ "origin alpha bravo" })
  local alpha, bravo = screen(1, 8), screen(1, 14)
  for _, case in ipairs({ { "v", "gs", "v" }, { "V", "gs", "V" }, { "<C-V>", "gza", "\22" } }) do
    labels_after(case[1] .. "$" .. case[2])
    clear_after(assert(label_at(alpha.row, alpha.col), "label missing inside the Visual selection"))
    expect(cursor(), { 1, 7 })
    expect(lua([[return vim.fn.mode()]]), case[3])
    expect(lua([[local p = vim.fn.getpos("v"); return { p[2], p[3] }]]), { 1, 1 })
    input("<Esc>0")
    expect(cursor(), { 1, 0 })
  end
  labels_after("s")
  expect(label_at(alpha.row, alpha.col), "a")
  expect(label_at(bravo.row, bravo.col), "s")
  clear_after("<Esc>")
  expect(cursor(), { 1, 0 })
  labels_after("s")
  clear_after("a")
  expect(cursor(), { 1, 7 })
  local after_interrupt = screen(1, 9)
  labels_after("s")
  clear_after("<C-C>")
  input("l")
  wait_for(function()
    return cursor_row == after_interrupt.row and cursor_col == after_interrupt.col
  end, "normal motion after Ctrl-C cancellation")
  expect(cursor(), { 1, 8 })

  fixture({ "origin x.x.X", "日本語と本" })
  local dot = screen(1, 9)
  labels_after("S.")
  expect(label_at(dot.row, dot.col), "a")
  clear_after("a")
  expect(cursor(), { 1, 8 })
  local kanji = screen(2, 13)
  labels_after("S本")
  local kanji_key = assert(label_at(kanji.row, kanji.col))
  clear_after(kanji_key)
  expect(cursor(), { 2, 12 })
  input("S<Esc>Sz")
  expect(cursor(), { 2, 12 })
  expect(label_cells(), 0)

  fixture({ "origin foo-bar baz" })
  local bar = screen(1, 12)
  lua([[vim.opt_local.iskeyword:append("-")]])
  labels_after("s")
  expect(label_cells(), 2)
  expect(label_at(bar.row, bar.col), nil)
  clear_after("<Esc>")
  lua([[vim.opt_local.iskeyword:remove("-")]])

  fixture({ "origin", "alpha", "buried", "deeper", "omega" })
  lua([[vim.wo.foldmethod = "manual"; vim.cmd("3,4fold"); vim.cmd("redraw!")]])
  labels_after("s")
  expect(label_cells(), 2)
  clear_after("<Esc>")
  lua([[vim.cmd("normal! zE"); vim.wo.wrap = false]])
  fixture({ "AAAAAAAAAAAAAAA middle visible last " .. string.rep("tail ", 30), "              cursor" })
  lua([[vim.fn.winrestview({ lnum = 2, col = 14, leftcol = 8 }); vim.cmd("redraw!")]])
  local middle = screen(1, 17)
  labels_after("s")
  expect(label_at(middle.row, 1), nil)
  assert(label_at(middle.row, middle.col))
  clear_after("<Esc>")

  lua([[vim.wo.wrap = true]])
  fixture({ "origin", string.rep("word ", 40) .. "late" })
  local late = screen(2, 201)
  labels_after("s")
  local first, second = assert(label_at(late.row, late.col)), assert(label_at(late.row, late.col + 1))
  input(first)
  expect(label_at(late.row, late.col), first)
  expect(label_at(late.row, late.col + 1), second)
  clear_after(second)
  expect(cursor(), { 2, 200 })

  local lines = {}
  for i = 1, 100 do
    lines[i] = ("ROW%03d word"):format(i)
  end
  fixture(lines)
  local wins = lua([[
    local a = vim.api
    local left = a.nvim_get_current_win()
    vim.cmd("rightbelow vsplit")
    local right = a.nvim_get_current_win()
    a.nvim_win_set_cursor(right, { 60, 0 })
    vim.cmd("normal! zt")
    a.nvim_set_current_win(left)
    local buf = a.nvim_create_buf(false, true)
    a.nvim_buf_set_lines(buf, 0, -1, false, { "FLOAT FLOAT" })
    a.nvim_open_win(buf, false, { relative = "editor", width = 11, height = 1, row = 12, col = 63, style = "minimal" })
    vim.cmd("redraw!")
    return { left, right }
  ]])
  local left, right = screen(1, 8, wins[1]), screen(60, 1, wins[2])
  labels_after("s")
  assert(label_at(left.row, left.col))
  expect(label_at(right.row, right.col), nil)
  clear_after("<Esc>")
  labels_after(" s")
  local right_key = assert(label_at(right.row, right.col))
  assert(label_at(left.row, left.col))
  expect(label_at(13, 64), nil)
  clear_after("<Esc>")
  expect(lua("return vim.api.nvim_get_current_win()"), wins[1])
  expect(cursor(), { 1, 0 })
  labels_after(" s")
  clear_after(right_key)
  expect(lua("return vim.api.nvim_get_current_win()"), wins[2])
  expect(cursor(), { 60, 0 })

  lua([[vim.cmd("only!")]])
  local sample = {}
  for i = 1, 14 do
    sample[i] = string.rep("word ", 15)
  end
  fixture(sample)
  lua([[
    local jump = require("patto").jump
    local redraw = vim.api.nvim__redraw
    local started
    vim.api.nvim__redraw = function(opts)
      redraw(opts)
      if started and opts.flush then
        vim.rpcnotify(1, "patto_test_redraw_finished", vim.uv.hrtime() - started)
        started = nil
      end
    end
    vim.keymap.set("n", "s", function()
      started = vim.uv.hrtime()
      jump()
    end, { nowait = true })
  ]])
  local timings, jump_timings = {}, {}
  for i = 1, 20 do
    redraw_finished = nil
    local start = uv.hrtime()
    labels_after("s")
    wait_for(function()
      return redraw_finished
    end, "editor-side redraw timing")
    timings[i] = (label_flushed - start) / 1e6
    jump_timings[i] = redraw_finished / 1e6
    clear_after("<Esc>")
  end
  table.sort(timings)
  table.sort(jump_timings)
  print(
    ("UI integration passed; input-to-label-flush p95 %.2f ms, editor-side jump/redraw p95 %.2f ms (80x16, 20 samples)"):format(
      timings[19],
      jump_timings[19]
    )
  )
end

local ok, err = xpcall(run, debug.traceback)
child:kill("sigterm")
if not ok then
  io.stderr:write(err .. "\n")
  vim.cmd("cquit")
end
