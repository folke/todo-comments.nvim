local Config = require("todo-comments.config")
local Highlight = require("todo-comments.highlight")
local Tasks = require("todo-comments.tasks")
local Util = require("todo-comments.util")

local M = {}

function M.keywords_filter(opts_keywords)
  assert(not opts_keywords or type(opts_keywords) == "string", "'keywords' must be a comma separated string or nil")
  local all_keywords = vim.tbl_keys(Config.keywords)
  if not opts_keywords then
    return all_keywords
  end
  local filters = vim.split(opts_keywords, ",")
  return vim.tbl_filter(function(kw)
    return vim.tbl_contains(filters, kw)
  end, all_keywords)
end

-- Each invocation owns its snapshots. Telescope can redraw entries without reading files again.
function M.reader()
  local files = {}
  local opts = Config.options
  return function(file, row, text)
    local start, finish, kw = Tasks.match(text)
    if not start or (opts.highlight.comments_only and Util.is_inside_string(text:sub(1, start - 1))) then
      return
    end
    local item = {
      tag = Config.keywords[kw] or kw,
      label = text:sub(start, finish),
      text = vim.trim(text:sub(start)),
      message = vim.trim(text:sub(finish + 1)),
      tasks = { total = 0, done = 0, doing = 0 },
      context_lines = 0,
    }
    if not opts.search.badges then
      return item
    end
    local progress = item.tag == "TODO" and opts.tasks.enabled and opts.tasks.progress.enabled
    local context = opts.highlight.multiline and opts.highlight.context.enabled
    if not progress and not context then
      return item
    end
    if not files[file] then
      local buf = vim.fn.bufnr(file)
      if buf ~= -1 and vim.api.nvim_buf_is_loaded(buf) then
        files[file] = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      else
        local ok, lines = pcall(vim.fn.readfile, file)
        files[file] = ok and lines or {}
      end
    end
    local block = Tasks.block(nil, row - 1, files[file])
    if block and block.kw == item.tag then
      item.tasks = { total = block.total, done = block.done, doing = block.doing }
      item.context_lines = block.lines
      local ratio = Tasks.progress(block)
      if ratio then
        item.progress = "[" .. ratio .. "]"
      end
      if context and block.lines > 0 then
        item.context = ("[+%d lines]"):format(block.lines)
      end
    end
    return item
  end
end

function M.process(lines)
  local results = {}
  local read = M.reader()
  for _, line in ipairs(lines) do
    local file, row, col, text = line:match("^(.-):(%d+):(%d+):(.*)$")
    if file then
      local item = read(file, tonumber(row), text)
      if item then
        item.filename, item.lnum, item.col, item.line = file, tonumber(row), tonumber(col), text
        local badges = vim.trim((item.progress or "") .. " " .. (item.context or ""))
        if badges ~= "" then
          item.text = item.text .. "  " .. badges
          item.message = item.message .. "  " .. badges
        end
        table.insert(results, item)
      end
    end
  end
  return results
end

--- Asynchronously searches for todo comments using ripgrep
---@param cb fun(results: table[])
---@param opts? {cwd?: string, keywords?: string, disable_not_found_warnings?: boolean}
function M.search(cb, opts)
  opts = opts or {}
  opts.cwd = opts.cwd or "."
  opts.cwd = vim.fn.fnamemodify(opts.cwd, ":p")
  opts.disable_not_found_warnings = opts.disable_not_found_warnings or false
  if not Config.loaded then
    Util.error("todo-comments isn't loaded. Did you run setup()?")
    return
  end

  local command = Config.options.search.command

  if vim.fn.executable(command) ~= 1 then
    Util.error(command .. " was not found on your path")
    return
  end

  local ok, Job = pcall(require, "plenary.job")
  if not ok then
    Util.error("search requires https://github.com/nvim-lua/plenary.nvim")
    return
  end

  local args = {}
  vim.list_extend(args, Config.options.search.args)
  vim.list_extend(args, { Config.search_regex(M.keywords_filter(opts.keywords)), opts.cwd })

  Job:new({
    command = command,
    args = args,
    on_exit = vim.schedule_wrap(function(j, code)
      if code == 2 then
        local error = table.concat(j:stderr_result(), "\n")
        Util.error(command .. " failed with code " .. code .. "\n" .. error)
      end
      if code == 1 and opts.disable_not_found_warnings ~= true then
        Util.warn("no todos found")
      end
      local lines = j:result()
      cb(M.process(lines))
    end),
  }):start()
end

local function parse_opts(opts)
  if not opts or type(opts) ~= "string" then
    return opts
  end
  return {
    keywords = opts:match("keywords=(%S*)"),
    cwd = opts:match("cwd=(%S*)"),
  }
end

--- Populates the quickfix list with project todo comments
---@param opts? string|table
function M.setqflist(opts)
  M.setlist(opts)
end

--- Populates the location list with project todo comments
---@param opts? string|table
function M.setloclist(opts)
  M.setlist(opts, true)
end

--- Populates and opens quickfix or location list
---@param opts? string|table
---@param use_loclist? boolean
function M.setlist(opts, use_loclist)
  opts = parse_opts(opts) or {}
  M.search(function(results)
    if use_loclist then
      vim.fn.setloclist(0, {}, " ", { title = "Todo", id = "$", items = results })
    else
      vim.fn.setqflist({}, " ", { title = "Todo", id = "$", items = results })
    end
    if opts.open ~= false then
      vim.cmd(use_loclist and "lopen" or "copen")
    end
    local win = use_loclist and vim.fn.getloclist(0, { winid = true }) or vim.fn.getqflist({ winid = true })
    if win.winid ~= 0 then
      Highlight.attach(win.winid, true)
    end
  end, opts)
end

return M
