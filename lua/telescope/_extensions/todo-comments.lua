local has_telescope, telescope = pcall(require, "telescope")
if not has_telescope then
  return {}
end

local Config = require("todo-comments.config")
local Search = require("todo-comments.search")
local make_entry = require("telescope.make_entry")
local pickers = require("telescope.builtin")

local width = vim.api.nvim_strwidth

local function shorten(text, available)
  if available <= 0 then
    return ""
  end
  if width(text) <= available then
    return text
  end
  local length = math.min(vim.fn.strchars(text), available - 1)
  local part = vim.fn.strcharpart(text, 0, length)
  while width(part) >= available do
    length = length - 1
    part = vim.fn.strcharpart(text, 0, length)
  end
  return part .. "…"
end

local function display(entry, picker)
  local item = entry.todo
  local win = picker and picker.results_win or 0
  local available = vim.api.nvim_win_get_width(win) - width(picker and picker.selection_caret or "> ")
  local icon = (Config.options.keywords[item.tag].icon or "") .. " "
  local coords = (":%d:%d "):format(entry.lnum, entry.col)
  local label = item.label .. " "
  local progress = item.progress and " " .. item.progress or ""
  local context = item.context and " " .. item.context or ""
  if width(progress .. context) > available then
    context = ""
  end
  local space = available - width(progress .. context)
  if width(icon .. coords .. label) > space then
    icon, coords = "", ""
    label = shorten(label, space)
  end
  local room = space - width(icon .. coords .. label)
  local filename = entry.filename
  local path_room = math.max(math.floor(room / 2), room - width(item.message))
  if width(filename) > path_room then
    filename = vim.fn.pathshorten(filename)
  end
  filename = shorten(filename, path_room)
  local message = shorten(item.message:gsub("\t", " "), room - width(filename))
  local text, highlights = "", {}
  local function append(str, group)
    if str ~= "" then
      if group then
        table.insert(highlights, { { #text, #text + #str }, group })
      end
      text = text .. str
    end
  end
  append(icon, "TodoFg" .. item.tag)
  append(filename .. coords)
  append(label, "TodoBg" .. item.tag)
  append(message, "TodoFg" .. item.tag)
  if progress ~= "" or context ~= "" then
    append(string.rep(" ", math.max(0, space - width(text))))
    append(shorten(progress, available), "TodoProgressRatio")
    append(context, "TodoContextInfo")
  end
  return text, highlights
end

local function todo(opts)
  opts = opts or {}
  opts.vimgrep_arguments = { Config.options.search.command }
  vim.list_extend(opts.vimgrep_arguments, Config.options.search.args)
  opts.search = Config.search_regex(Search.keywords_filter(opts.keywords))
  opts.prompt_title = "Find Todo"
  opts.use_regex = true
  local entry_maker = make_entry.gen_from_vimgrep(opts)
  local read = Search.reader()
  opts.entry_maker = function(line)
    local entry = entry_maker(line)
    if entry and entry.filename and entry.text then
      entry.todo = read(entry.path, entry.lnum, entry.text)
      if entry.todo then
        entry.display = display
        return entry
      end
    end
  end
  pickers.grep_string(opts)
end

return telescope.register_extension({ exports = { ["todo-comments"] = todo, todo = todo } })
