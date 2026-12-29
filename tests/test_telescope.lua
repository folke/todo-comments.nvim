-- Run with nvim -l tests/test_telescope.lua and local Telescope + Plenary checkouts.
vim.opt.runtimepath:append(vim.fn.getcwd())
local plugins = vim.env.NVIM_TEST_PLUGINS or (vim.fn.stdpath("data") .. "/lazy")
for _, name in ipairs({ "plenary.nvim", "telescope.nvim" }) do
  vim.opt.runtimepath:append(plugins .. "/" .. name)
end
vim.o.columns = 172
vim.o.lines = 32
local telescope = require("telescope")
telescope.setup({})
require("todo-comments").setup()
telescope.load_extension("todo-comments")
local root = vim.fn.tempname()
vim.fn.mkdir(root)
local file = root .. "/authentication_with_a_long_name.lua"
vim.fn.writefile({
  'print("TODO: ignore this string")',
  "-- TODO: " .. string.rep("試", 60),
  "-- [x] first",
  "-- [-] second",
  "-- NOTE: next",
}, file)

local function pick()
  vim.api.nvim_set_current_line("search")
  telescope.extensions["todo-comments"].todo({ cwd = root, keywords = "TODO" })
  local prompt = vim.api.nvim_get_current_buf()
  local picker = require("telescope.actions.state").get_current_picker(prompt)
  assert(
    vim.wait(3000, function()
      return picker.manager and picker.manager:num_results() == 1 and picker:get_selection() ~= nil
    end),
    "expected one selected result"
  )
  local entry = picker:get_selection()
  assert(entry.path == file and entry.lnum == 2 and entry.col == 4, vim.inspect(entry))
  assert(
    vim.wait(3000, function()
      local preview = picker.previewer.state
      return preview and preview.bufnr and vim.api.nvim_buf_get_lines(preview.bufnr, 2, 3, false)[1] == "-- [x] first"
    end),
    "expected the selected file in the preview"
  )
  local line = entry:display(picker)
  assert(vim.api.nvim_strwidth(line) <= vim.api.nvim_win_get_width(picker.results_win) - 2, line)
  return prompt, line
end

local prompt, line = pick()
assert(line:find("[1/2 (50%)] [+2 lines]", 1, true) and line:find("試", 1, true), line)
require("telescope.actions").close(prompt)
require("todo-comments.config").options.search.badges = false
prompt, line = pick()
assert(not line:find("50%", 1, true), line)
require("telescope.actions").select_default(prompt)
assert(vim.api.nvim_buf_get_name(0) == file and vim.fn.line(".") == 2)
vim.fn.delete(root, "rf")
print("Telescope search, preview, width and navigation passed")
