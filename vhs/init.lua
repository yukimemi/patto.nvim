local api = vim.api
local source = vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(source)))
vim.g.mapleader = " "
vim.o.termguicolors = true
vim.o.laststatus = 3
vim.o.showmode = false
vim.o.showcmd = false
vim.o.statusline = " %t %= s: words   Space+s: splits   S: character   %l:%c "
vim.cmd.colorscheme("habamax")
require("patto").setup()
api.nvim_set_hl(0, "PattoLabel", { bg = "#f9e2af", fg = "#181825", bold = true })

local function fill(name, lines)
  api.nvim_buf_set_name(0, name)
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.modified = false
  vim.wo.winbar = " %t"
  api.nvim_win_set_cursor(0, { 3, 0 })
end

local trail = api.nvim_get_current_win()
fill("trail.md", {
  "# Trail",
  "",
  "Camp",
  "River",
  "Lookout",
  "",
  "Waterfall and footbridge",
})
vim.cmd("rightbelow vnew")
local bearings = api.nvim_get_current_win()
fill("bearings.md", {
  "# Bearings",
  "",
  "North",
  "East",
  "South",
  "",
  "Compass and map",
})
api.nvim_set_current_win(trail)

api.nvim_create_user_command("DemoFinish", function()
  assert(api.nvim_get_current_win() == bearings, "demo did not jump to the right split")
  assert(vim.deep_equal(api.nvim_win_get_cursor(bearings), { 3, 1 }), "demo did not land on the o in North")
  assert(vim.deep_equal(api.nvim_win_get_cursor(trail), { 4, 0 }), "demo did not leave the left cursor on River")
  vim.fn.writefile({ "demo complete" }, assert(vim.env.PATTO_DEMO_MARKER))
end, {})
