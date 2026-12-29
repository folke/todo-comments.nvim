local config = require("todo-comments.config")
local highlight = require("todo-comments.highlight")
local jump = require("todo-comments.jump")
local tasks = require("todo-comments.tasks")

local M = {}

M.setup = config.setup

function M.reset()
  require("plenary.reload").reload_module("todo")
  require("todo-comments").setup()
end

M.disable = highlight.stop
M.enable = highlight.start
M.jump_prev = jump.prev
M.jump_next = jump.next
M.toggle = tasks.toggle
M.toggle_fold = tasks.toggle_fold

return M
