local Util = require("todo-comments.util")

--- @class TodoConfig
local M = {}

M.keywords = {}
--- @type TodoOptions
M.options = {}
M.loaded = false

M.ns = vim.api.nvim_create_namespace("todo-comments")

--- @class TodoOptions
-- markdown todos supported via options.tasks
local defaults = {
  signs = true, -- show icons in the signs column
  sign_priority = 8, -- sign priority
  -- keywords recognized as todo comments
  keywords = {
    FIX = {
      icon = " ", -- icon used for the sign, and in search results
      color = "error", -- can be a hex color, or a named color (see below)
      alt = { "FIXME", "BUG", "FIXIT", "ISSUE" }, -- a set of other keywords that all map to this FIX keywords
      -- signs = false, -- configure signs for some keywords individually
    },
    TODO = { icon = " ", color = "info" },
    HACK = { icon = " ", color = "warning" },
    WARN = { icon = " ", color = "warning", alt = { "WARNING", "XXX" } },
    PERF = { icon = " ", alt = { "OPTIM", "PERFORMANCE", "OPTIMIZE" } },
    NOTE = { icon = " ", color = "hint", alt = { "INFO" } },
    TEST = { icon = "⏲ ", color = "test", alt = { "TESTING", "PASSED", "FAILED" } },
  },
  gui_style = {
    fg = "NONE", -- The gui style to use for the fg highlight group.
    bg = "BOLD", -- The gui style to use for the bg highlight group.
  },
  merge_keywords = true, -- when true, custom keywords will be merged with the defaults
  -- highlighting of the line containing the todo comment
  -- * before: highlights before the keyword (typically comment characters)
  -- * keyword: highlights of the keyword
  -- * after: highlights after the keyword (todo text)
  highlight = {
    multiline = true, -- enable multiline todo comments
    multiline_pattern = "^.", -- lua pattern to match the next multiline from the start of the matched keyword
    multiline_context = 10, -- extra lines that will be re-evaluated when changing a line
    context = {
      enabled = true, -- show context lines indicator
      show_lines = "folded", -- "folded" (only when lines are hidden/folded), true (always) or false
      lines_format = " (+%d lines)", -- format for context lines count
    },
    folding = {
      enabled = true,
      open_icon = "▼ ",
      closed_icon = "▶ ",
    },
    before = "", -- "fg" or "bg" or empty
    keyword = "wide", -- "fg", "bg", "wide" or empty. (wide is the same as bg, but will also highlight surrounding characters)
    after = "fg", -- "fg" or "bg" or empty
    -- pattern can be a string, or a table of regexes that will be checked
    pattern = [[.*<(KEYWORDS)\s*:]], -- pattern or table of patterns, used for highlighting (vim regex)
    -- pattern = { [[.*<(KEYWORDS)\s*:]], [[.*\@(KEYWORDS)\s*]] }, -- pattern used for highlighting (vim regex)
    comments_only = true, -- uses treesitter to match keywords in comments only
    max_line_len = 400, -- ignore lines longer than this
    exclude = {}, -- list of file types to exclude highlighting
    throttle = 200,
  },
  -- list of named colors where we try to extract the guifg from the
  -- list of hilight groups or use the hex color if hl not found as a fallback
  colors = {
    error = { "DiagnosticError", "ErrorMsg", "#DC2626" },
    warning = { "DiagnosticWarn", "WarningMsg", "#FBBF24" },
    info = { "DiagnosticInfo", "#2563EB" },
    hint = { "DiagnosticHint", "#10B981" },
    default = { "Identifier", "#7C3AED" },
    test = { "Identifier", "#FF00FF" },
  },
  search = {
    command = "rg",
    args = {
      "--color=never",
      "--no-heading",
      "--with-filename",
      "--line-number",
      "--column",
    },
    -- regex that will be used to match keywords.
    -- don't replace the (KEYWORDS) placeholder
    pattern = [[\b(KEYWORDS):]], -- ripgrep regex
    -- pattern = [[\b(KEYWORDS)\b]], -- match without the extra colon. You'll likely get false positives
    badges = true, -- show task progress and context line badges in search pickers (Telescope, Trouble, Quickfix)
  },
  tasks = {
    enabled = true, -- enable markdown checkbox detection in TODO blocks
    signs = true, -- show checkbox icons in the sign column
    checkboxes = {
      todo = { icon = "󰄱 ", color = "info", pattern = "%[ %]" }, -- [ ]
      doing = { icon = "󰡖 ", color = "warning", pattern = "%[%-%]" }, -- [-]
      done = { icon = "󰄵 ", color = "hint", pattern = "%[[xX]%]" }, -- [x] or [X]
    },
    progress = {
      enabled = true, -- show progress ratio in virtual text
      show_count = true, -- shows "1/3" (enabled by default)
      show_percent = true, -- shows "(33%)" (enabled by default)
      icon = " ", -- progress icon
      count_format = "%d/%d", -- format for count (e.g. 1/3)
      percent_format = "(%d%%)", -- format for percentage (e.g. (33%))
    },
  },
}

function M.setup(options)
  if vim.fn.has("nvim-0.8.0") == 0 then
    error("todo-comments needs Neovim >= 0.8.0. Use the 'neovim-pre-0.8.0' branch for older versions")
  end
  M._options = options
  if vim.api.nvim_get_vvar("vim_did_enter") == 0 then
    vim.defer_fn(function()
      M._setup()
    end, 0)
  else
    M._setup()
  end
end

function M._setup()
  M.options = vim.tbl_deep_extend("force", {}, defaults, M.options or {}, M._options or {})

  -- Explicit replacement skips the default keywords.
  if M._options and M._options.keywords and M._options.merge_keywords == false then
    M.options.keywords = M._options.keywords
  end

  M.keywords = {}
  for kw, opts in pairs(M.options.keywords) do
    M.keywords[kw] = kw
    for _, alt in pairs(opts.alt or {}) do
      M.keywords[alt] = kw
    end
  end

  local function tags(keywords)
    local kws = keywords or vim.tbl_keys(M.keywords)
    table.sort(kws, function(a, b)
      return #b < #a
    end)
    return table.concat(kws, "|")
  end

  function M.search_regex(keywords)
    return M.options.search.pattern:gsub("KEYWORDS", tags(keywords))
  end

  M.hl_regex = {}
  local patterns = M.options.highlight.pattern
  patterns = type(patterns) == "table" and patterns or { patterns }
  for _, p in pairs(patterns) do
    p = p:gsub("KEYWORDS", tags())
    table.insert(M.hl_regex, p)
  end
  M.colors()
  M.signs()
  require("todo-comments.highlight").start()
  if Snacks and pcall(require, "snacks.picker") then
    Snacks.picker.sources.todo_comments = require("todo-comments.snacks").source
  end
  M.loaded = true
end

function M.checkbox_group(state)
  return "TodoCheckbox" .. state:sub(1, 1):upper() .. state:sub(2)
end

function M.signs()
  for kw, opts in pairs(M.options.keywords) do
    vim.fn.sign_define("todo-sign-" .. kw, {
      text = opts.icon,
      texthl = "TodoSign" .. kw,
    })
  end

  if M.options.tasks and M.options.tasks.enabled and M.options.tasks.signs then
    for state, opts in pairs(M.options.tasks.checkboxes) do
      vim.fn.sign_define("todo-sign-task-" .. state, {
        text = opts.icon,
        texthl = M.checkbox_group(state),
      })
    end
  end
end

function M.colors()
  local normal = Util.get_hl("Normal")
  local normal_fg = normal.foreground
  local normal_bg = normal.background
  local default_dark = "#000000"
  local default_light = "#FFFFFF"
  if not normal_fg and not normal_bg then
    normal_fg = default_light
    normal_bg = default_dark
  elseif not normal_fg then
    normal_fg = Util.maximize_contrast(normal_bg, default_dark, default_light)
  elseif not normal_bg then
    normal_bg = Util.maximize_contrast(normal_fg, default_dark, default_light)
  end
  local fg_gui = M.options.gui_style.fg
  local bg_gui = M.options.gui_style.bg

  local sign_hl = Util.get_hl("SignColumn")
  local sign_bg = (sign_hl and sign_hl.background) and sign_hl.background or "NONE"

  local function resolve_hex(color_spec)
    if not color_spec then
      return nil
    end
    if color_spec:sub(1, 1) == "#" then
      return color_spec
    end
    local colors = M.options.colors[color_spec] or color_spec
    colors = type(colors) == "string" and { colors } or colors
    for _, color in pairs(colors) do
      if color:sub(1, 1) == "#" then
        return color
      end
      local c = Util.get_hl(color)
      if c and c.foreground then
        return c.foreground
      end
    end
    return nil
  end

  for kw, opts in pairs(M.options.keywords) do
    local kw_color = opts.color or "default"
    local hex = resolve_hex(kw_color)
    if not hex then
      error("Todo: no color for " .. kw)
    end
    local fg = Util.maximize_contrast(hex, normal_fg, normal_bg)

    vim.cmd("hi def TodoBg" .. kw .. " guibg=" .. hex .. " guifg=" .. fg .. " gui=" .. bg_gui)
    vim.cmd("hi def TodoFg" .. kw .. " guibg=NONE guifg=" .. hex .. " gui=" .. fg_gui)
    vim.cmd("hi def TodoSign" .. kw .. " guibg=" .. sign_bg .. " guifg=" .. hex .. " gui=NONE")
  end

  -- Highlight groups for markdown checkboxes
  if M.options.tasks and M.options.tasks.enabled then
    for state, opts in pairs(M.options.tasks.checkboxes) do
      local hex = resolve_hex(opts.color) or "#7C3AED"
      vim.cmd("hi def " .. M.checkbox_group(state) .. " guibg=NONE guifg=" .. hex .. " gui=BOLD")
    end
  end

  -- Highlight groups for multiline context info and task progress virtual text
  local comment_hl = Util.get_hl("Comment")
  local comment_fg = comment_hl and comment_hl.foreground or "#6B7280"
  vim.cmd("hi def TodoContextInfo guibg=NONE guifg=" .. comment_fg .. " gui=italic")
  vim.cmd("hi def TodoProgressRatio guibg=NONE guifg=" .. (resolve_hex("hint") or "#10B981") .. " gui=BOLD")
end

return M
