local Config = require("todo-comments.config")
local Util = require("todo-comments.util")

local M = {}

---@return number? start, number? finish, string? kw
function M.match(str, patterns)
  local max_line_len = Config.options.highlight.max_line_len

  if max_line_len and #str > max_line_len then
    return
  end

  patterns = patterns or Config.hl_regex
  if type(patterns) ~= "table" then
    patterns = { patterns }
  end

  for _, pattern in pairs(patterns) do
    local m = vim.fn.matchlist(str, [[\v\C]] .. pattern)
    if #m > 1 and m[2] then
      local match = m[2]
      local kw = m[3] ~= "" and m[3] or m[2]
      local offset = m[1]:match(".*()" .. vim.pesc(match) .. "%s*:$") or m[1]:find(match, 1, true)
      if offset then
        local start = str:find(m[1], 1, true) + offset - 1
        return start, start + #match, kw
      end
    end
  end
end

-- Both Tree-sitter and our callers use byte offsets. synstack uses one-based columns.
function M.is_comment(buf, row, col)
  if vim.treesitter.highlighter.active[buf] then
    for _, capture in ipairs(vim.treesitter.get_captures_at_pos(buf, row, col)) do
      if capture.capture == "comment" or capture.capture:match("^comment%.") then
        return true
      end
    end
    return false
  end
  local win = vim.fn.bufwinid(buf)
  if win ~= -1 and vim.bo[buf].syntax ~= "" then
    return vim.api.nvim_win_call(win, function()
      for _, id in ipairs(vim.fn.synstack(row + 1, col + 1)) do
        if vim.fn.synIDattr(vim.fn.synIDtrans(id), "name") == "Comment" then
          return true
        end
      end
      return false
    end)
  end
end

local function leader(line)
  return line:match("^%s*(%-%-+)")
    or line:match("^%s*(//+)")
    or line:match("^%s*(/%*+)")
    or line:match("^%s*(<!%-%-)")
    or line:match('^%s*([#;%%"*]+)')
end

-- Without syntax information only accept an explicit comment delimiter for edits.
local function comment_header(line, start, buf, row)
  local comment = M.is_comment(buf, row, start - 1)
  if comment ~= nil then
    return comment
  end
  local prefix = line:sub(1, start - 1)
  local marker, closing = vim.bo[buf].commentstring:match("^%s*(%S-)%s*%%s%s*(.-)%s*$")
  if not marker or marker == "" or (marker == '"' and not prefix:match('^%s*"')) then
    return false
  end
  local pos = prefix:find(marker, 1, true)
  if closing ~= "" and prefix:find(closing, 1, true) then
    return false
  end
  return pos
    and not Util.is_inside_string(prefix:sub(1, pos - 1))
    and not Util.is_inside_string(prefix:sub(pos + #marker))
end

local function list_content(line, pos)
  return line:match("^[%-%*+]%s+()", pos) or line:match("^%d+%.%s+()", pos)
end

local function checkbox(line, pos)
  for state, option in pairs(Config.options.tasks.checkboxes) do
    if option.pattern then
      local start, finish = line:find(option.pattern, pos)
      if start == pos then
        return state, finish
      end
    end
  end
end

local function continuation(line, buf, row, header)
  if not line or not Config.options.highlight.multiline then
    return
  end
  local marker = leader(line)
  if not marker or line:match("^%s*%*/") or line:match("^%s*%-%-%[=*%[") or line:match("^%s*/%*+/") then
    return
  end
  local first = line:find("%S")
  if header then
    local same = header:sub(-#marker) == marker
    if not same and not (marker == "*" and header:match("/%*+$")) then
      return
    end
  end
  if buf and M.is_comment(buf, row, first - 1) == false then
    return
  end
  return first + #marker
end

local function buffer_line(buf, row)
  return vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
end

-- Read a single block from a buffer or a search snapshot. Rows are zero-based.
function M.block(buf, row, lines, editing)
  local function get(i)
    if lines then
      return lines[i + 1]
    end
    return buffer_line(buf, i)
  end
  local line = get(row)
  if not line then
    return
  end
  local start, finish, kw = M.match(line)
  if not start then
    return
  end
  local hl = Config.options.highlight
  local quickfix = buf and vim.bo[buf].buftype == "quickfix"
  if buf and not quickfix and (hl.comments_only or editing) and not comment_header(line, start, buf, row) then
    return
  end
  kw = Config.keywords[kw] or kw
  local block = { header_lnum = row, end_lnum = row, kw = kw, lines = 0, total = 0, done = 0, doing = 0, entries = {} }
  local from = line:match("^%s*:()", finish) or finish
  local header = vim.trim(line:sub(1, start - 1))
  local col = start
  while line do
    local entry = { line = line, start = col, finish = finish }
    if kw == "TODO" and Config.options.tasks.enabled then
      local pos = line:match("^%s*()", from)
      entry.pos = list_content(line, pos) or pos
      entry.state, entry.last = checkbox(line, entry.pos)
      if entry.state then
        block.total = block.total + 1
        if entry.state == "done" or entry.state == "doing" then
          block[entry.state] = block[entry.state] + 1
        end
      end
    end
    if buf then
      block.entries[row] = entry
    end
    block.end_lnum = row
    if quickfix or not hl.multiline then
      break
    end
    row = row + 1
    line = get(row)
    from = continuation(line, buf, row, header)
    if not from or M.match(line) then
      break
    end
    col = line:find(hl.multiline_pattern, start) or line:find(hl.multiline_pattern)
    if not col then
      break
    end
    finish = col
  end
  block.lines = block.end_lnum - block.header_lnum
  return block
end

function M.get_block_at(buf, row, editing)
  for i = row, 0, -1 do
    local line = buffer_line(buf, i)
    if not line then
      return
    end
    if M.match(line) then
      local block = M.block(buf, i, nil, editing)
      if block and block.end_lnum >= row then
        return block
      end
      return
    end
    if not continuation(line, buf, i) then
      return
    end
  end
end

function M.progress(block)
  local opts = Config.options.tasks.progress
  if not opts.enabled or block.total == 0 then
    return
  end
  local parts = {}
  if opts.show_count then
    table.insert(parts, opts.count_format:format(block.done, block.total))
  end
  if opts.show_percent then
    table.insert(parts, opts.percent_format:format(math.floor(block.done * 100 / block.total)))
  end
  if #parts > 0 then
    return table.concat(parts, " ")
  end
end

local function refresh(buf, block)
  require("todo-comments.highlight").highlight(buf, block.header_lnum, block.end_lnum)
end

local next_state = { todo = "[-]", doing = "[x]", done = "[ ]" }

local function markdown_task(buf, row)
  local line = buffer_line(buf, row)
  local first = line:match("^%s*()")
  local pos = list_content(line, first)
  if not pos then
    return
  end
  local state, last = checkbox(line, pos)
  if not state or line:find("^%S", last + 1) then
    return
  end

  -- Check the list marker because Markdown parsers treat [-] as ordinary text.
  local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
  if ok and parser then
    local tree = parser:parse()[1]
    local marker = tree and tree:root():named_descendant_for_range(row, first - 1, row, first)
    if not marker or not marker:type():match("^list_marker_") then
      return
    end
  elseif not vim.fn.synIDattr(vim.fn.synID(row + 1, first, 1), "name"):match("ListMarker$") then
    return
  end
  return { pos = pos, state = state, last = last }
end

function M.toggle()
  if not Config.options.tasks.enabled then
    return Util.warn("Task checkboxes are disabled")
  end
  local buf = vim.api.nvim_get_current_buf()
  if not vim.bo[buf].modifiable or vim.bo[buf].readonly or vim.bo[buf].buftype ~= "" then
    return
  end
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local block
  local entry = vim.bo[buf].filetype == "markdown" and markdown_task(buf, row)
  if not entry then
    block = M.get_block_at(buf, row, true)
    if not block or block.kw ~= "TODO" then
      return
    end
    entry = block.entries[row]
  end
  local pos = entry.pos
  local replacement = next_state[entry.state]
  if not replacement then
    -- Leave unknown checkbox syntax intact.
    if entry.state or entry.line:find("^%[.%]", pos) then
      return
    end
    local space = pos > 1 and not entry.line:sub(pos - 1, pos - 1):match("%s")
    replacement = (space and " " or "") .. "[ ]" .. (pos <= #entry.line and " " or "")
  end
  vim.api.nvim_buf_set_text(buf, row, pos - 1, row, entry.last or pos - 1, { replacement })
  if block then
    refresh(buf, block)
  end
end

function M.toggle_fold()
  if not Config.options.highlight.folding.enabled then
    return Util.warn("Multiline folding is disabled")
  end
  if vim.wo.foldmethod ~= "manual" or not vim.wo.foldenable then
    return Util.warn("TodoToggleFold requires foldenable and foldmethod=manual")
  end

  local buf = vim.api.nvim_get_current_buf()
  local block = M.get_block_at(buf, vim.fn.line(".") - 1, true)
  if not block or block.lines == 0 then
    return Util.warn("No multiline context lines to fold")
  end
  if block.lines <= vim.wo.foldminlines then
    return Util.warn("This block is too short for foldminlines. Use :setlocal foldminlines=0 for single lines")
  end

  local first, last = block.header_lnum + 2, block.end_lnum + 1
  local level = vim.fn.foldlevel(first)
  for i = first, last do
    if vim.fn.foldlevel(i) ~= level or level > 1 then
      return Util.warn("The block overlaps an existing fold")
    end
  end
  if level == 0 then
    vim.cmd(("%d,%dfold"):format(first, last))
  elseif vim.fn.foldclosed(first) == first and vim.fn.foldclosedend(first) == last then
    vim.cmd(first .. "foldopen")
  elseif vim.fn.foldlevel(first - 1) > 0 or vim.fn.foldlevel(last + 1) > 0 then
    return Util.warn("The block overlaps an existing fold")
  else
    vim.cmd(first .. "foldclose")
  end
  refresh(buf, block)
end

return M
