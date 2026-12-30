local M = {}

local api = vim.api

---Window configs for the snippet and instruction floats.
---@return vim.api.keyset.win_config snippet
---@return vim.api.keyset.win_config input
function M.geometry(layout, columns, lines)
  -- Sizes include borders until the end.
  local width = math.floor(columns * layout.width)
  local height = math.floor(lines * layout.height)
  local col = math.floor((columns - width) / 2)
  local row = math.floor((lines - height) / 2)

  local position = layout.position
  if position == "auto" then
    position = columns >= layout.min_columns and "right" or "top"
  end

  local snippet, input
  if position == "right" then
    local w = math.floor(width * layout.input_ratio)
    snippet = { row = row, col = col, width = width - w, height = height }
    input = { row = row, col = col + width - w, width = w, height = height }
  else
    local h = math.floor(height * layout.input_ratio)
    input = { row = row, col = col, width = width, height = h }
    snippet = { row = row + h, col = col, width = width, height = height - h }
  end
  for _, win in ipairs({ snippet, input }) do
    win.relative = "editor"
    win.width = math.max(win.width - 2, 1)
    win.height = math.max(win.height - 2, 1)
  end
  return snippet, input
end

local function highlight(kind)
  return ("NormalFloat:TelescopeNormal,FloatBorder:Telescope%sBorder,FloatTitle:Telescope%sTitle"):format(kind, kind)
end

local function scratch(lines)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  return buf
end

---@class tmux-chat.UiOpts
---@field lines string[] Snippet text
---@field first integer Line number of the first snippet line
---@field filetype string
---@field ref string file:start-end
---@field target string Label of the destination
---@field on_send fun(instructions: string, done: fun(ok: boolean))
---@field on_close fun()

---@param opts tmux-chat.UiOpts
---@return fun(ref: string, target: string) update Show another destination
function M.open(opts)
  local config = require("tmux-chat.config").options
  -- Telescope defines the highlight groups used here.
  pcall(require, "telescope")

  local snippet_buf, input_buf = scratch(opts.lines), scratch({})
  local snippet_cfg, input_cfg = M.geometry(config.layout, vim.o.columns, vim.o.lines)
  local style = { style = "minimal", border = config.border, title_pos = "center" }

  local function title(ref)
    return " " .. ref .. " "
  end
  local function footer(target)
    return (" → %s · %s send · %s close "):format(target, config.keys.send[1] or "?", config.keys.close[1] or "?")
  end

  local snippet_win = api.nvim_open_win(snippet_buf, false, vim.tbl_extend("error", snippet_cfg, style, {
    title = title(opts.ref),
  }))
  local input_win = api.nvim_open_win(input_buf, true, vim.tbl_extend("error", input_cfg, style, {
    title = " Instructions ",
    footer = footer(opts.target),
    footer_pos = "center",
  }))

  vim.bo[snippet_buf].modifiable = false
  -- Highlight without setting 'filetype', which would attach language servers.
  local lang = vim.treesitter.language.get_lang(opts.filetype)
  if not (lang and pcall(vim.treesitter.start, snippet_buf, lang)) then
    vim.bo[snippet_buf].syntax = opts.filetype
  end
  vim.wo[snippet_win].winhighlight = highlight("Preview")
  vim.wo[snippet_win].wrap = false
  vim.wo[snippet_win].number = true
  vim.wo[snippet_win].statuscolumn = ("%%=%%{v:virtnum == 0 ? v:lnum + %d : ''} "):format(opts.first - 1)

  vim.bo[input_buf].filetype = "tmux-chat"
  pcall(vim.treesitter.start, input_buf, "markdown")
  vim.wo[input_win].winhighlight = highlight("Prompt")
  vim.wo[input_win].wrap = true
  vim.wo[input_win].linebreak = true

  local group = api.nvim_create_augroup("tmux-chat-" .. input_buf, {})
  local closed = false
  local function close()
    if closed then
      return
    end
    closed = true
    api.nvim_del_augroup_by_id(group)
    opts.on_close()
    for _, win in ipairs({ input_win, snippet_win }) do
      if api.nvim_win_is_valid(win) then
        api.nvim_win_close(win, true)
      end
    end
  end

  local sending = false
  local function send()
    if sending then
      return
    end
    sending = true
    local text = table.concat(api.nvim_buf_get_lines(input_buf, 0, -1, false), "\n")
    opts.on_send(vim.trim(text), function(ok)
      sending = false
      -- Keep the draft on screen when sending failed.
      if ok then
        close()
      end
    end)
  end

  local function switch()
    api.nvim_set_current_win(api.nvim_get_current_win() == input_win and snippet_win or input_win)
  end

  for _, buf in ipairs({ input_buf, snippet_buf }) do
    for name, fn in pairs({ send = send, close = close, switch = switch }) do
      for _, key in ipairs(config.keys[name]) do
        vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, desc = "tmux-chat: " .. name })
      end
    end
  end

  api.nvim_create_autocmd("WinClosed", {
    group = group,
    pattern = { tostring(input_win), tostring(snippet_win) },
    callback = vim.schedule_wrap(close),
  })
  api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      local s, i = M.geometry(config.layout, vim.o.columns, vim.o.lines)
      api.nvim_win_set_config(snippet_win, s)
      api.nvim_win_set_config(input_win, i)
    end,
  })

  vim.cmd.startinsert()

  return function(ref, target)
    api.nvim_win_set_config(snippet_win, { title = title(ref), title_pos = "center" })
    api.nvim_win_set_config(input_win, { footer = footer(target), footer_pos = "center" })
  end
end

return M
