vim.cmd([[set runtimepath=$VIMRUNTIME]])
vim.opt.runtimepath:append(vim.fn.getcwd())
vim.cmd("syntax on")
vim.bo.filetype = "lua"

local config = require("todo-comments.config")
local highlight = require("todo-comments.highlight")
local search = require("todo-comments.search")
local todo = require("todo-comments")
local buf = vim.api.nvim_get_current_buf()
local path = vim.fn.tempname() .. ".lua"
local lines = { "-- TODO: [ ] release", "-- [-] test", "-- [x] build" }
vim.api.nvim_buf_set_name(buf, path)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

local function marks()
  return vim.api.nvim_buf_get_extmarks(buf, config.ns, 0, -1, { details = true })
end

local function signs()
  return vim.fn.sign_getplaced(buf, { group = "todo-signs" })[1].signs
end

local function result()
  return search.process({ path .. ":1:4:" .. lines[1] })[1].text
end

todo.setup()
highlight.highlight(buf, 0, 2)
local initial = vim.inspect(marks())
assert(initial:find("TodoCheckboxDoing") and initial:find("1/3 (33%)", 1, true))
assert(initial:find("▼", 1, true) and #signs() == 3)
assert(result() == "TODO: [ ] release  [1/3 (33%)] [+2 lines]")
todo.toggle_fold()
assert(vim.fn.foldclosed(2) == 2 and vim.inspect(marks()):find("(+2 lines)", 1, true))
todo.toggle_fold()

todo.disable()
todo.toggle()
assert(vim.api.nvim_get_current_line() == "-- TODO: [-] release")
assert(#marks() == 0 and #signs() == 0, "editing should not restart disabled highlighting")
todo.enable()
highlight._update()
assert(#marks() > 0 and #signs() == 3)

todo.setup({ tasks = { signs = false, progress = { enabled = false } } })
highlight.highlight(buf, 0, 2)
assert(vim.inspect(marks()):find("TodoCheckboxDoing") and not vim.inspect(marks()):find("TodoProgressRatio"))
assert(#signs() == 1 and signs()[1].name == "todo-sign-TODO")
assert(result() == "TODO: [ ] release  [+2 lines]")

todo.setup({ tasks = { enabled = false, signs = true, progress = { enabled = true } } })
highlight.highlight(buf, 0, 2)
local before = vim.api.nvim_get_current_line()
todo.toggle()
assert(vim.api.nvim_get_current_line() == before)
assert(not vim.inspect(marks()):find("TodoCheckbox") and #signs() == 1)
assert(signs()[1].name == "todo-sign-TODO")
assert(result():find("[+2 lines]", 1, true) and not result():find("1/3", 1, true))

todo.setup({
  tasks = { enabled = false },
  highlight = { folding = { enabled = false }, context = { enabled = false } },
  search = { badges = false },
})
highlight.highlight(buf, 0, 2)
todo.toggle_fold()
assert(vim.fn.foldclosed(2) == -1 and not vim.inspect(marks()):find("virt_text"))
assert(result() == "TODO: [ ] release")
todo.setup({ merge_keywords = false, keywords = { NOTE = { icon = "!", color = "info" } } })
assert(not highlight.match("-- TODO: old") and not highlight.match("-- FIXME: old alias"))
assert(highlight.match("-- NOTE: retained"))
print("Defaults, independent opt-outs and highlight lifecycle passed")
