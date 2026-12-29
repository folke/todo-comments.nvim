-- tests/test_folding.lua
vim.cmd([[set runtimepath=$VIMRUNTIME]])
vim.opt.runtimepath:append(vim.fn.getcwd())
vim.opt.swapfile = false
vim.opt.termguicolors = true
vim.cmd([[syntax on]])

local todo = require("todo-comments")
todo.setup()

local buf = vim.fn.bufadd("tests/sample.lua")
vim.fn.bufload(buf)
vim.bo[buf].filetype = "lua"
vim.api.nvim_set_current_buf(buf)

local Highlight = require("todo-comments.highlight")
local Tasks = require("todo-comments.tasks")
local ns = require("todo-comments.config").ns

local function get_mark_text(line_num)
  local marks = vim.api.nvim_buf_get_extmarks(buf, ns, { line_num - 1, 0 }, { line_num - 1, -1 }, { details = true })
  for _, m in ipairs(marks) do
    local vt = m[4].virt_text
    if vt then
      local str = ""
      for _, c in ipairs(vt) do
        str = str .. c[1]
      end
      return str
    end
  end
  return "NONE"
end

Highlight.highlight(buf, 0, vim.api.nvim_buf_line_count(buf))
assert(get_mark_text(19):find("▼ ", 1, true))
vim.api.nvim_win_set_cursor(0, { 19, 0 })
Tasks.toggle_fold()
local closed = get_mark_text(19)
assert(closed:find("▶ ", 1, true) and closed:find("(+4 lines)", 1, true), closed)
Tasks.toggle_fold()
assert(get_mark_text(19):find("▼ ", 1, true))

-- A single context line requires opting into foldminlines=0.
vim.api.nvim_win_set_cursor(0, { 67, 4 })
vim.wo.foldminlines = 1
Tasks.toggle_fold()
assert(vim.fn.foldlevel(68) == 0 and vim.wo.foldminlines == 1)
vim.wo.foldminlines = 0
Tasks.toggle_fold()
local single = get_mark_text(67)
assert(single:find("▶ ", 1, true) and single:find("(+1 lines)", 1, true), single)
Tasks.toggle_fold()
assert(get_mark_text(67):find("▼ ", 1, true))

-- Fold Line 9 (WARN)
vim.api.nvim_win_set_cursor(0, { 9, 0 })
Tasks.toggle_fold()
Highlight._update()

assert(get_mark_text(9):find("%(%+3 lines%)"), "Line 9 must show (+3 lines)")
assert(get_mark_text(19):find("2/4"), "Line 19 must stay 2/4 (not truncated to 2/3)")
assert(get_mark_text(26):find("3/3"), "Line 26 must stay 3/3 (not disappear)")
assert(get_mark_text(32):find("1/4"), "Line 32 must stay 1/4 (not truncated to 1/1)")
assert(get_mark_text(43):find("1/4"), "Line 43 must stay 1/4 (not truncated to 1/1)")

-- Re-open Line 9
Tasks.toggle_fold()
Highlight._update()
assert(get_mark_text(19):find("2/4"), "Line 19 must stay 2/4 after re-opening line 9")
print("Multi-block stability: Line 19 (2/4), Line 26 (3/3), Line 32 (1/4), Line 43 (1/4) all maintained!")

vim.api.nvim_win_set_cursor(0, { 19, 0 })
for _ = 1, 3 do
  Tasks.toggle_fold()
  assert(vim.fn.foldlevel(20) == 1 and vim.fn.foldclosedend(20) == 23)
  Tasks.toggle_fold()
  assert(vim.fn.foldclosed(20) == -1)
end

local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
for _, method in ipairs({ "marker", "expr", "indent" }) do
  vim.wo.foldmethod = method
  vim.wo.foldminlines = 2
  Tasks.toggle_fold()
  assert(vim.wo.foldmethod == method and vim.wo.foldminlines == 2)
  assert(vim.deep_equal(lines, vim.api.nvim_buf_get_lines(buf, 0, -1, false)))
end
vim.wo.foldmethod = "manual"
vim.wo.foldenable = false
Tasks.toggle_fold()
assert(not vim.wo.foldenable)

print("\n✨ ALL FOLDING AND ARROW ROTATION TESTS PASSED SUCCESSFULLY ✨\n")
