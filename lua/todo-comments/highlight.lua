local Config = require("todo-comments.config")
local Tasks = require("todo-comments.tasks")

local M = {}
M.enabled = false
M.bufs = {} ---@type table<number, boolean>

---@type table<number, {valid: table<number, boolean>, split_blocks?: table}>
M.state = {}
---@type uv.uv_timer_t?
M.timer = assert((vim.uv or vim.loop).new_timer())

M.match = Tasks.match
M.is_comment = Tasks.is_comment

local function add_highlight(buf, row, group, from, to)
  if not group or to <= from then
    return
  end
  pcall(vim.api.nvim_buf_set_extmark, buf, Config.ns, row, from, {
    end_col = to,
    hl_group = group,
    priority = 500,
  })
end

function M.get_state(buf)
  if not M.state[buf] then
    M.state[buf] = { valid = {} }
  end
  return M.state[buf]
end

---@param buf number
function M.invalidate(buf, first, last)
  local state = M.state[buf]
  if not state then
    return
  end
  if first == 0 and last == -1 then
    state.valid = {}
  else
    first = math.max(first - Config.options.highlight.multiline_context, 0)
    last = math.min(last + Config.options.highlight.multiline_context, vim.api.nvim_buf_line_count(buf))
    for i = first, last do
      state.valid[i] = nil
    end
  end
  M.update()
end

function M.update()
  if not M.timer:is_active() then
    M.timer:start(Config.options.highlight.throttle, 0, vim.schedule_wrap(M._update))
  end
end

function M._update()
  for buf, state in pairs(M.state) do
    if vim.api.nvim_buf_is_valid(buf) then
      local line_count = vim.api.nvim_buf_line_count(buf)
      local todo = {} ---@type table<number, boolean>
      local wins = vim.fn.win_findbuf(buf)
      if (#wins > 1) ~= (state.split_blocks ~= nil) then
        state.split_blocks = #wins > 1 and {} or nil
        state.valid = {}
      end
      for _, win in pairs(wins) do
        local first = math.max(0, vim.fn.line("w0", win) - 1)
        local last = math.min(vim.fn.line("w$", win) - 1, line_count - 1)
        for i = first, last do
          if not state.valid[i] then
            todo[i] = true
          end
        end
      end

      local dirty = vim.tbl_keys(todo)
      table.sort(dirty)
      if #dirty > 0 then
        local i = 1
        while i <= #dirty do
          local first = dirty[i]
          local last = dirty[i]
          while dirty[i + 1] == dirty[i] + 1 do
            i = i + 1
            last = dirty[i]
          end
          local h_first, h_last = M.highlight(buf, first, last)
          local mark_first = h_first or first
          local mark_last = h_last or last
          for j = mark_first, mark_last do
            state.valid[j] = true
          end
          i = i + 1
          while dirty[i] and dirty[i] <= mark_last do
            i = i + 1
          end
        end
      end
    else
      M.state[buf] = nil
    end
  end
end

local function decorate_block(buf, block, win)
  if M.is_quickfix(buf) then
    return
  end
  local hl = Config.options.highlight
  local chunks = {}
  local folded = false
  if block.lines > 0 then
    local target = win or vim.fn.bufwinid(buf)
    folded = target ~= -1
      and vim.api.nvim_win_call(target, function()
        return vim.fn.foldclosed(block.header_lnum + 2) ~= -1
      end)
    if hl.folding.enabled then
      local icon = folded and hl.folding.closed_icon or hl.folding.open_icon
      table.insert(chunks, { icon, "TodoFg" .. block.kw })
    end
  end
  local progress = Tasks.progress(block)
  if progress then
    table.insert(chunks, { " " .. Config.options.tasks.progress.icon .. progress, "TodoProgressRatio" })
  end
  local show = hl.context.show_lines
  if block.lines > 0 and hl.context.enabled and (show == true or (show == "folded" and folded)) then
    table.insert(chunks, { hl.context.lines_format:format(block.lines), "TodoContextInfo" })
  end
  if #chunks > 0 then
    vim.api.nvim_buf_set_extmark(buf, Config.ns, block.header_lnum, 0, {
      ephemeral = win ~= nil,
      virt_text = chunks,
      virt_text_pos = "eol",
      priority = 500,
      right_gravity = false,
    })
  end
end

local function highlight_line(buf, lnum, block)
  local kw = block.kw
  local opts = Config.options.keywords[kw]
  local entry = block.entries[lnum]
  local line = entry.line
  local start, finish = entry.start - 1, entry.finish - 1
  local is_multiline = lnum ~= block.header_lnum
  local groups = { fg = "TodoFg" .. kw, bg = "TodoBg" .. kw }

  local hl = Config.options.highlight

  if not is_multiline then
    add_highlight(buf, lnum, groups[hl.before], 0, start)
    local style = hl.keyword
    if style == "wide" or style == "wide_bg" or style == "wide_fg" then
      local group = style == "wide_fg" and groups.fg or groups.bg
      add_highlight(buf, lnum, group, math.max(start - 1, 0), math.min(finish + 1, #line))
    else
      add_highlight(buf, lnum, groups[style], start, finish)
    end
  end
  add_highlight(buf, lnum, groups[hl.after], finish, #line)

  local show_sign = opts.signs
  if show_sign == nil then
    show_sign = Config.options.signs
  end
  local sign = not is_multiline and kw
  if entry.state then
    add_highlight(buf, lnum, Config.checkbox_group(entry.state), entry.pos - 1, entry.last)
    if Config.options.tasks.signs then
      sign = "task-" .. entry.state
    end
  end
  if show_sign and sign then
    vim.fn.sign_place(0, "todo-signs", "todo-sign-" .. sign, buf, {
      lnum = lnum + 1,
      priority = Config.options.sign_priority,
    })
  end
end

function M.highlight(buf, first, last)
  if not M.enabled or not vim.api.nvim_buf_is_loaded(buf) then
    return
  end
  first = math.max(0, first)
  last = math.min(vim.api.nvim_buf_line_count(buf) - 1, last)
  if first > last then
    return
  end
  local block = Tasks.get_block_at(buf, first)
  first = block and block.header_lnum or first
  local blocks = {}
  local row = first
  while row <= last do
    if block then
      table.insert(blocks, block)
      last = math.max(last, block.end_lnum)
      row = block.end_lnum + 1
    else
      row = row + 1
    end
    if row <= last then
      block = Tasks.block(buf, row)
    end
  end

  vim.api.nvim_buf_clear_namespace(buf, Config.ns, first, last + 1)
  for _, sign in pairs(vim.fn.sign_getplaced(buf, { group = "todo-signs" })[1].signs) do
    if sign.lnum - 1 >= first and sign.lnum - 1 <= last then
      vim.fn.sign_unplace("todo-signs", { buffer = buf, id = sign.id })
    end
  end
  local split = M.get_state(buf).split_blocks
  if split then
    for i = first, last do
      split[i] = nil
    end
  end
  for _, current in ipairs(blocks) do
    for i = current.header_lnum, current.end_lnum do
      highlight_line(buf, i, current)
    end
    if split and current.lines > 0 then
      current.entries = nil
      split[current.header_lnum] = current
    else
      decorate_block(buf, current)
    end
  end
  return first, last
end

function M.is_float(win)
  local opts = vim.api.nvim_win_get_config(win)
  return opts and opts.relative and opts.relative ~= ""
end

function M.is_valid_win(win)
  if not vim.api.nvim_win_is_valid(win) then
    return false
  end
  -- avoid E5108 after pressing q:
  if vim.fn.getcmdwintype() ~= "" then
    return false
  end
  -- dont do anything for floating windows
  if M.is_float(win) then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(win)
  return M.is_valid_buf(buf)
end

function M.is_quickfix(buf)
  return vim.bo[buf].buftype == "quickfix"
end

function M.is_valid_buf(buf)
  -- Skip special buffers
  local buftype = vim.bo[buf].buftype
  if buftype ~= "" and buftype ~= "quickfix" then
    return false
  end
  local filetype = vim.bo[buf].filetype
  if vim.tbl_contains(Config.options.highlight.exclude, filetype) then
    return false
  end
  return true
end

-- will attach to the buf in the window and highlight the active buf if needed
---@param win? number
---@param force? boolean
function M.attach(win, force)
  win = win or vim.api.nvim_get_current_win()
  if not M.enabled or not vim.api.nvim_win_is_valid(win) then
    return
  end
  if not force and not M.is_valid_win(win) then
    return
  end

  local buf = vim.api.nvim_win_get_buf(win)
  M.get_state(buf)

  if not M.bufs[buf] then
    vim.api.nvim_buf_attach(buf, false, {
      on_reload = function()
        if M.enabled and M.is_valid_buf(buf) then
          M.invalidate(buf, 0, -1)
        end
      end,
      on_lines = function(_event, _buf, _tick, first, _last, last_new)
        if M.enabled and M.is_valid_buf(buf) then
          M.invalidate(buf, first, last_new)
        end
      end,
      on_detach = function()
        M.state[buf] = nil
        M.bufs[buf] = nil
      end,
    })

    local highlighter = require("vim.treesitter.highlighter")
    local hl = highlighter.active[buf]
    if hl then
      -- also listen to TS changes so we can properly update the buffer based on is_comment
      hl.tree:register_cbs({
        on_bytes = function(_, _, row)
          M.invalidate(buf, row, row + 1)
        end,
        on_changedtree = function(changes)
          for _, ch in ipairs(changes or {}) do
            M.invalidate(buf, ch[1], ch[3] + 1)
          end
        end,
      })
    end
    M.bufs[buf] = true
  end

  M.update()
end

function M.stop()
  M.enabled = false
  vim.api.nvim_set_decoration_provider(Config.ns, {})
  M.timer:stop()
  pcall(vim.api.nvim_del_augroup_by_name, "Todo")

  ---@diagnostic disable-next-line: missing-parameter
  vim.fn.sign_unplace("todo-signs")
  for buf in pairs(M.state) do
    if vim.api.nvim_buf_is_valid(buf) then
      pcall(vim.api.nvim_buf_clear_namespace, buf, Config.ns, 0, -1)
    end
  end
  -- Buffer callbacks stay attached until on_detach. Reuse them after enable().
  M.state = {}
end

function M.start()
  if M.enabled then
    M.stop()
  end
  M.enabled = true
  -- Fold state belongs to a window, so a shared buffer needs window-local text.
  vim.api.nvim_set_decoration_provider(Config.ns, {
    on_win = function(_, _, buf)
      return M.state[buf] ~= nil and M.state[buf].split_blocks ~= nil
    end,
    on_line = function(_, win, buf, row)
      local block = M.state[buf].split_blocks[row]
      if block then
        decorate_block(buf, block, win)
      end
    end,
  })
  -- setup autocmds
  local group = vim.api.nvim_create_augroup("Todo", { clear = true })
  vim.api.nvim_create_autocmd({ "BufWinEnter", "WinNew" }, {
    group = group,
    callback = function()
      M.attach()
    end,
  })
  vim.api.nvim_create_autocmd({ "WinScrolled", "WinClosed", "BufWinLeave" }, {
    group = group,
    callback = M.update,
  })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      vim.defer_fn(Config.colors, 10)
    end,
  })

  -- attach to all bufs in visible windows
  for _, win in pairs(vim.api.nvim_list_wins()) do
    M.attach(win)
  end
end

return M
