# ✅ Todo Comments

**todo-comments** is a lua plugin for Neovim >= 0.8.0 to highlight and search for todo comments like
`TODO`, `HACK`, `BUG` in your code base.

![image](https://user-images.githubusercontent.com/292349/118135272-ad21e980-b3b7-11eb-881c-e45a4a3d6192.png)

## ✨ Features

- **highlight** your todo comments in different styles
- optionally only highlights todos in comments using **TreeSitter**
- configurable **signs**
- **markdown task lists** inside `TODO` comments (`[ ]`, `[-]`, `[x]`) with live progress ratio (` 1/3 (33%)`) and full support for inline comments after code
- **multiline context line indicators** (`+3 lines`) and simple **folding** (`:TodoToggleFold`)
- interactive **checkbox toggling** (`:TodoToggle`)
- open todos in a **quickfix** list
- open todos in [Trouble](https://github.com/folke/trouble.nvim)
- search todos with [Telescope](https://github.com/nvim-telescope/telescope.nvim) & [FzfLua](https://github.com/ibhagwan/fzf-lua)
- see progress and context in Telescope, Quickfix, location lists and Trouble

## ⚡️ Requirements

- Neovim >= 0.8.0 (use the `neovim-pre-0.8.0` branch for older versions)
- a [patched font](https://www.nerdfonts.com/) for the icons, or change them to simple ASCII characters
- optional:
  - [ripgrep](https://github.com/BurntSushi/ripgrep) and [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) are used for searching.
  - [Trouble](https://github.com/folke/trouble.nvim)
  - [Telescope](https://github.com/nvim-telescope/telescope.nvim)
  - [FzfLua](https://github.com/ibhagwan/fzf-lua)

## 📦 Installation

Install the plugin with your preferred package manager:

### [lazy.nvim](https://github.com/folke/lazy.nvim)

```lua
{
  "folke/todo-comments.nvim",
  dependencies = { "nvim-lua/plenary.nvim" },
  opts = {
    -- your configuration comes here
    -- or leave it empty to use the default settings
    -- refer to the configuration section below
  }
}
```

## ⚙️ Configuration

Calling `require("todo-comments").setup()` enables checkboxes, task signs, progress,
multiline context, folding commands and search badges. Folds stay open until you
close them. Key mappings are optional.

### Turning features off

Keep only the settings you want to disable. For example, use
`require("todo-comments").setup({ tasks = { enabled = false } })` to turn off
checkboxes, task signs, progress and `:TodoToggle` while keeping context and folding.

To disable all of these additions and keep keyword highlighting and search, use

```lua
require("todo-comments").setup({
  tasks = { enabled = false },
  highlight = {
    context = { enabled = false },
    folding = { enabled = false },
  },
  search = { badges = false },
})
```

| Setting | Effect |
| --- | --- |
| `tasks.signs = false` | Use the normal keyword sign on the header and omit subtask signs. |
| `tasks.progress.enabled = false` | Keep checkboxes and hide progress in buffers and search. |
| `highlight.context.enabled = false` | Hide context line counts in buffers and search. |
| `highlight.context.show_lines = false` | Hide the line count in buffers only. |
| `highlight.folding.enabled = false` | Hide arrows and disable `:TodoToggleFold`. |
| `search.badges = false` | Skip progress and context calculations for search results. |

Run `:checkhealth todo-comments` to inspect dependencies and settings.
The Lua functions `require("todo-comments").disable()` and `.enable()` suspend
and resume buffer highlighting. They leave the editing and search commands available.

### Default settings

```lua
{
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
    keyword = "wide", -- "fg", "bg", "wide", "wide_bg", "wide_fg" or empty. (wide and wide_bg is the same as bg, but will also highlight surrounding characters, wide_fg acts accordingly but with fg)
    after = "fg", -- "fg" or "bg" or empty
    pattern = [[.*<(KEYWORDS)\s*:]], -- pattern or table of patterns, used for highlighting (vim regex)
    comments_only = true, -- uses treesitter to match keywords in comments only
    max_line_len = 400, -- ignore lines longer than this
    exclude = {}, -- list of file types to exclude highlighting
    throttle = 200, -- redraw delay in milliseconds
  },
  -- list of named colors where we try to extract the guifg from the
  -- list of highlight groups or use the hex color if hl not found as a fallback
  colors = {
    error = { "DiagnosticError", "ErrorMsg", "#DC2626" },
    warning = { "DiagnosticWarn", "WarningMsg", "#FBBF24" },
    info = { "DiagnosticInfo", "#2563EB" },
    hint = { "DiagnosticHint", "#10B981" },
    default = { "Identifier", "#7C3AED" },
    test = { "Identifier", "#FF00FF" }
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
```

### Interactive Commands & Mappings

You can toggle checkbox task states (`[ ]` ➔ `[-]` ➔ `[x]` ➔ `[ ]`) on standalone or inline comments, and fold/unfold multiline comments with:

```lua
-- Toggle checkbox status under cursor
vim.keymap.set("n", "<leader>tt", "<cmd>TodoToggle<CR>", { desc = "Toggle TODO task status" })

-- Toggle folding for multiline context comments
vim.keymap.set("n", "<leader>tf", "<cmd>TodoToggleFold<CR>", { desc = "Toggle TODO multiline fold" })
```

### Jumping

Two methods are available to jump to the next/previous todo comment.

```lua
vim.keymap.set("n", "]t", function()
  require("todo-comments").jump_next()
end, { desc = "Next todo comment" })

vim.keymap.set("n", "[t", function()
  require("todo-comments").jump_prev()
end, { desc = "Previous todo comment" })

-- You can also specify a list of valid jump keywords

vim.keymap.set("n", "]t", function()
  require("todo-comments").jump_next({keywords = { "ERROR", "WARNING" }})
end, { desc = "Next error/warning todo comment" })

```

## 🚀 Usage

**Todo** matches on any text that starts with one of your defined keywords (or alt) followed by a colon:

- TODO: do something
- FIX: this should be fixed
- HACK: weird code warning

Todos are highlighted in all regular files.

The search commands `:TodoQuickFix`, `:TodoLocList` and `:TodoTelescope` accept these arguments.

- `cwd` - Specify the directory to search for comments, like:

```vim
:TodoTelescope cwd=~/projects/foobar
```

- `keywords` - Comma separated list of keywords to filter results by. Keywords are case-sensitive.

```vim
:TodoTelescope keywords=TODO,FIX
```

### 🔄 `:TodoToggle`

Use `:TodoToggle` on a `TODO` header or a following comment line to insert `[ ]` or cycle
`[ ]` → `[-]` → `[x]` → `[ ]`. Only completed tasks (`[x]` or `[X]`) count toward progress.
Replace the old slash marker with `[-]` manually to include those tasks in the count.

```lua
local token = issue() -- TODO: Validate tokens
-- - [x] Check signature
-- - [-] Verify expiry
-- - [ ] Handle revocation
```

The example shows `1/3 (33%)`. Each continuation must start with a compatible
comment marker. A blank line, executable code or a new keyword ends the block.
For `TODO` blocks, the command checks for a comment even when `comments_only = false`. Without
Tree-sitter or Vim syntax, it uses the buffer's `commentstring` as a fallback.
`highlight.multiline_context` controls redraws and does not limit the task count.

In Markdown files, place the cursor anywhere on a list item such as `- [ ] Check expiry`
and run `:TodoToggle` to cycle its checkbox without a `TODO` header. Tree-sitter or
Vim syntax must recognize the list marker. Plain list items stay unchanged.
Progress counts still apply only to `TODO` blocks.

![Todo Toggle](assets/todo_toggle_inline.gif)

### 📁 `:TodoToggleFold`

Toggle folding for multiline context lines under the current comment block, dynamically rotating between open (`▼`) and closed (`▶ (+N lines)`).

The command requires `foldmethod=manual` and `foldenable`. It respects existing folds and
`foldminlines`. To fold a single context line, use `:setlocal foldminlines=0`.

![Todo Toggle and Fold](assets/todo_toggle_and_fold.gif)

### 🔎 `:TodoQuickFix`

This uses the quickfix list to show all todos in your project.

![image](https://user-images.githubusercontent.com/292349/118135332-bf9c2300-b3b7-11eb-9a40-1307feb27c44.png)

### 🔎 `:TodoLocList`

This uses the location list to show all todos in your project.

![image](https://user-images.githubusercontent.com/292349/118135332-bf9c2300-b3b7-11eb-9a40-1307feb27c44.png)

### 🚦 `:Trouble todo`

List all project todos in [trouble](https://github.com/folke/trouble.nvim)

Use Trouble's filtering: `Trouble todo filter = {tag = {TODO,FIX,FIXME}}`

> See screenshot at the top

### 🔭 `:TodoTelescope`

Search project todos with Telescope. Set `search.badges = false` to skip statistics and
the extra file reads. Each search takes a snapshot of matching files, preferring loaded
buffers. Ripgrep finds headers on disk, so save new or moved headers before searching.
Search uses quote and comment marker heuristics. Multiline strings and unusual
comment syntax can give different results from the buffer.

![Todo Telescope](assets/todo_telescope_info.gif)

> [!Note]
> `:TodoFzfLua` searches the same keywords. Task and context badges are currently unavailable in FzfLua and Snacks.

<!-- markdownlint-disable-file MD033 -->
<!-- markdownlint-configure-file { "MD013": { "line_length": 120 } } -->
<!-- markdownlint-configure-file { "MD004": { "style": "sublist" } } -->
