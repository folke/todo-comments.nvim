-- tests/test_tasks.lua
vim.cmd([[set runtimepath=$VIMRUNTIME]])
vim.opt.runtimepath:append(vim.fn.getcwd())
vim.opt.swapfile = false
vim.opt.termguicolors = true
vim.cmd([[syntax on]])

local todo = require("todo-comments")
todo.setup()

local buf = vim.api.nvim_create_buf(true, false)
vim.bo[buf].filetype = "lua"
vim.api.nvim_set_current_buf(buf)

local Tasks = require("todo-comments.tasks")
vim.cmd("runtime plugin/todo.vim")

local function set_case(lines, row, col)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { row or #lines, col or 0 })
  vim.cmd("redraw") -- Invalidate Vim syntax from the previous case.
end

local function check_cycle(lines, row, col)
  set_case(lines, row, col)
  local original = lines[row]
  for _, state in ipairs({ "[-]", "[x]", "[ ]" }) do
    vim.cmd("TodoToggle")
    lines[row] = original:gsub("%[ %]", state, 1)
    assert(vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, -1, false), lines), "Expected " .. lines[row])
  end
end

local function check_toggle(lines, expected)
  set_case(lines)
  vim.cmd("TodoToggle")
  local actual = vim.api.nvim_get_current_line()
  assert(actual == (expected or lines[#lines]), "Unexpected result for " .. lines[#lines] .. " -> " .. actual)
end

check_cycle({ "-- TODO: Sample task block", "-- [ ] Step 1", "-- [-] Step 2", "-- [x] Step 3" }, 2, 3)
local block = Tasks.get_block_at(buf, 0)
assert(block and block.header_lnum == 0 and block.end_lnum == 3, "Expected a four-line TODO block")

check_cycle({ "local a = 1 -- TODO: [ ] inline task" }, 1, 0)
set_case({
  "local a = 1 -- TODO: Inline header with long prefix",
  "-- [ ] subtask 1",
  "-- [x] subtask 2",
})
local inline_block = Tasks.get_block_at(buf, 0)
assert(inline_block and inline_block.header_lnum == 0 and inline_block.end_lnum == 2, "Expected both continuations")

check_toggle({ "-- TODO: foo" }, "-- TODO: [ ] foo")
check_toggle({ "-- TODO:foo" }, "-- TODO: [ ] foo")
check_toggle({ 'print("TODO: [ ] revisar")' })
check_toggle({ 'print("TODO: revisar")' })
check_toggle({ "-- TODO: revisar", 'local x = "--"' })
check_toggle({ "-- TODO: revisar", "local x = 2 -- comentario" })
check_toggle({ "-- NOTE: [ ] ejemplo" })
check_toggle({ "-- [ ] suelta" })
check_toggle({ "-- TODO: [/] texto" })
check_toggle({ "-- TODO : texto" }, "-- TODO : [ ] texto")
check_toggle({ "-- TODO: lista", "  -- - paso" }, "  -- - [ ] paso")
check_toggle({ "-- TODO: lista", "  -- - [-] paso" }, "  -- - [x] paso")
check_toggle({ "-- TODO: lista", "-- texto - [ ] ejemplo" }, "-- [ ] texto - [ ] ejemplo")
for ft, line in pairs({
  python = "x = 1 # TODO: [ ] tarea",
  c = "int x = 1; // TODO: [ ] tarea",
  javascript = "let x = 1; // TODO: [ ] tarea",
}) do
  vim.bo[buf].filetype = ft
  check_toggle({ line }, (line:gsub("%[ %]", "[-]")))
end

vim.bo[buf].filetype = "c"
check_toggle({ "// TODO: first", "/**/ int y = 2;" })
vim.bo[buf].filetype = "lua"
check_toggle({ "-- TODO: first", "--[[ comment ]] local x = 1" })
check_toggle({ "-- TODO: [X] done" }, "-- TODO: [ ] done")
check_toggle({ 'local x = "TODO: [ ]" -- TODO: [-] task' }, 'local x = "TODO: [ ]" -- TODO: [x] task')
vim.bo[buf].readonly = true
check_toggle({ "-- TODO: [ ] locked" })
vim.bo[buf].readonly = false
check_toggle({ "- [ ] outside Markdown" })

vim.bo[buf].filetype = "markdown"
check_cycle({ "### B. Tablero", "- [ ] Verificar `onlyToday=true`" }, 2, 0)
check_cycle({ "+ [ ] Revisar información" }, 1, 12)
check_toggle({ "- [ ] tarea <!-- TODO: [ ] nota -->" }, "- [-] tarea <!-- TODO: [ ] nota -->")
check_toggle({ "- grupo", "  * [X] tarea" }, "  * [ ] tarea")
check_toggle({ "1. [ ] tarea" }, "1. [-] tarea")
check_toggle({ "- lista sin casilla" })
check_toggle({ "- [/] tarea" })
check_toggle({ "- [x](url)" })
check_toggle({ "Ejemplo - [ ] tarea" })
check_toggle({ "<!--", "- [ ] comentario -->" })
check_toggle({ "```markdown", "- [ ] ejemplo" })

print("Task cycles, block boundaries and safe editing passed")
