-- tests/test_search.lua
vim.cmd([[set runtimepath=$VIMRUNTIME]])
vim.opt.runtimepath:append(vim.fn.getcwd())
vim.opt.swapfile = false
vim.opt.termguicolors = true

local todo = require("todo-comments")
todo.setup()

local Search = require("todo-comments.search")

local python = vim.fn.tempname() .. ".py"
local c = vim.fn.tempname() .. ".c"
local py_line = "b = 1 # TODO: [-] python inline task"
local c_line = "int c = 2; // TODO: [x] c inline task"
vim.fn.writefile({ py_line }, python)
vim.fn.writefile({ c_line }, c)

local fake_rg_lines = {
  "tests/sample.lua:5:4:-- FIX: Fix memory leak in websocket connection handler",
  "tests/sample.lua:6:4:-- HACK: Temporary workaround for upstream dependency regression",
  "tests/sample.lua:9:4:-- WARN: Critical security deprecation notice",
  "tests/sample.lua:14:4:-- NOTE: Architecture and Design Decision",
  "tests/sample.lua:19:4:-- TODO: Implement two-factor authentication (2FA)",
  "tests/sample.lua:26:4:-- TODO: Database and Query Optimization",
  "tests/sample.lua:32:4:-- TODO: Migrate UI components to Tailwind v4",
  "tests/sample.lua:39:4:-- TODO: [ ] Create seed script for mock test data",
  "tests/sample.lua:43:6:  -- TODO: Payment processing and validation pipeline",
  "tests/sample.lua:50:8:    -- WARN: Invalid transaction attempt detected",
  "tests/sample.lua:57:6:  -- TODO: Single line todo without any continuation comments",
  "tests/sample.lua:61:6:  -- TODO: TypeScript refactor",
  "tests/sample.lua:74:16:local a = 1 -- TODO: [ ] lua inline task",
  python .. ":1:9:" .. py_line,
  c .. ":1:15:" .. c_line,
  "tests/sample.lua:80:4:-- TODO: Plain header without checkbox",
}

local results = Search.process(fake_rg_lines)
local quoted = Search.process({
  [=[test.lua:1:8:print("TODO: [ ] example")]=],
  [=[test.lua:2:8:print('TODO: [ ] example')]=],
  [=[test.js:3:8:print(`TODO: [ ] example`)]=],
  [=[test.lua:4:12:print("a\" TODO: [ ] example")]=],
})
assert(#quoted == 0, "quoted examples must be ignored")
vim.fn.delete(python)
vim.fn.delete(c)

print("\n==================== SEARCH RESULTS & SUBTASK BADGES ====================")
for _, item in ipairs(results) do
  print(string.format("[%s] Line %2d -> %s", item.tag, item.lnum, item.text))
  if item.tasks and item.tasks.total > 0 then
    print(
      string.format(
        "      Tasks: %d/%d done (doing: %d) | Context: +%d lines",
        item.tasks.done,
        item.tasks.total,
        item.tasks.doing,
        item.context_lines or 0
      )
    )
  elseif item.context_lines and item.context_lines > 0 then
    print(string.format("      Context info: +%d lines", item.context_lines))
  end
end
print("=========================================================================\n")

-- Assertions
local todo_2fa = results[5]
assert(todo_2fa.tasks.total == 4 and todo_2fa.tasks.done == 2, "2FA must have 2/4 tasks")

local todo_db = results[6]
assert(todo_db.tasks.total == 3 and todo_db.tasks.done == 3, "DB must be 100% completed (3/3)")

local todo_tailwind = results[7]
assert(todo_tailwind.tasks.total == 4 and todo_tailwind.tasks.done == 1, "Tailwind must have 1/4 tasks")

local todo_seed = results[8]
assert(todo_seed.tasks.total == 1 and todo_seed.tasks.done == 0, "Seed must have 0/1 tasks")

local todo_single_line = results[11]
assert(
  todo_single_line.context_lines == 0,
  "Single-line TODO followed by code must have 0 context lines, found " .. tostring(todo_single_line.context_lines)
)
assert(todo_single_line.tasks.total == 0, "Single-line TODO must have 0 tasks")

local todo_ts_refactor = results[12]
assert(
  todo_ts_refactor.tasks.total == 2 and todo_ts_refactor.tasks.done == 1,
  "TypeScript refactor must only detect the 2 valid subtasks (1 done), ignoring any[] and T[ ] in middle of sentence. Found total: "
    .. tostring(todo_ts_refactor.tasks.total)
)

local todo_lua_inline = results[13]
assert(todo_lua_inline.tasks.total == 1 and todo_lua_inline.tasks.done == 0, "Lua inline task must have 0/1 tasks")
assert(todo_lua_inline.text:find("%[0/1 %(0%%%)]"), "Lua inline task must render [0/1 (0%)] badge")

local todo_py_inline = results[14]
assert(
  todo_py_inline.tasks.total == 1 and todo_py_inline.tasks.done == 0 and todo_py_inline.tasks.doing == 1,
  "Python inline task must have 0/1 tasks (1 doing)"
)
assert(todo_py_inline.text:find("%[0/1 %(0%%%)]"), "Python inline task must render [0/1 (0%)] badge")

local todo_c_inline = results[15]
assert(todo_c_inline.tasks.total == 1 and todo_c_inline.tasks.done == 1, "C inline task must have 1/1 tasks")
assert(todo_c_inline.text:find("%[1/1 %(100%%%)]"), "C inline task must render [1/1 (100%)] badge")

local todo_plain_header = results[16]
assert(todo_plain_header.tasks.total == 0, "Plain header without checkbox must have 0 tasks")
assert(not todo_plain_header.text:find("%[0/"), "Plain header must not render task badge")

local path = vim.fn.tempname() .. ".lua"
local lines = { "-- TODO: large" }
for i = 1, 50 do
  lines[#lines + 1] = i <= 40 and "-- [x] done" or "-- [-] doing"
end
lines[#lines + 1] = "-- [/] unsupported"
lines[#lines + 1] = "-- TODO: [ ] next"
vim.fn.writefile(lines, path)
local hits = { path .. ":1:4:" .. lines[1], path .. ":53:4:" .. lines[53] }
local readfile = vim.fn.readfile
local reads = 0
vim.fn.readfile = function(...)
  reads = reads + 1
  return readfile(...)
end
local items = Search.process(hits)
assert(items[1].text:find("[40/50 (80%)]", 1, true), items[1].text)
assert(items[1].tasks.doing == 10 and items[1].context_lines == 51)
assert(items[2].tasks.total == 1 and reads == 1, "expected a single file read")
local buf = vim.fn.bufadd(path)
vim.fn.bufload(buf)
vim.api.nvim_buf_set_lines(buf, 1, 2, false, { "-- [-] unsaved" })
assert(Search.process(hits)[1].tasks.done == 39 and reads == 1, "expected unsaved task state")
vim.api.nvim_buf_delete(buf, { force = true })
local config = require("todo-comments.config").options
config.highlight.multiline = false
assert(Search.process(hits)[1].tasks.total == 0)
config.search.badges = false
reads = 0
assert(Search.process(hits)[1].text == "TODO: large" and reads == 0)
vim.fn.readfile = readfile
vim.fn.delete(path)

print("✨ ALL SEARCH & TASK BADGE TESTS PASSED SUCCESSFULLY ✨\n")
