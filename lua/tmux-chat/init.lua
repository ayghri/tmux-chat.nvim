local config = require("tmux-chat.config")
local tmux = require("tmux-chat.tmux")

local M = {}

---@type string? Target chosen in this Neovim session; wins over `config.target`.
local chosen

---@type fun(pane: tmux-chat.Pane)? Redirects the open compose window, if any.
local retarget

M.setup = config.setup

---@class tmux-chat.Selection
---@field path string Absolute path, "" for unnamed buffers
---@field filetype string
---@field first integer
---@field last integer
---@field lines string[]

---Read the visual selection, the command range, or the current line.
---@param range? { [1]: integer, [2]: integer }
---@return tmux-chat.Selection
local function capture(range)
  local mode = vim.fn.mode()
  local from, to, kind
  if mode:find("^[vV\22]") then
    from, to, kind = vim.fn.getpos("v"), vim.fn.getpos("."), mode
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  elseif range and range[1] == vim.fn.line("'<") and range[2] == vim.fn.line("'>") then
    from, to, kind = vim.fn.getpos("'<"), vim.fn.getpos("'>"), vim.fn.visualmode()
  end

  local first, last, lines
  if from then
    first, last = math.min(from[2], to[2]), math.max(from[2], to[2])
    lines = vim.fn.getregion(from, to, { type = kind })
  else
    local row = vim.api.nvim_win_get_cursor(0)[1]
    first, last = range and range[1] or row, range and range[2] or row
    lines = vim.api.nvim_buf_get_lines(0, first - 1, last, false)
  end
  return {
    path = vim.api.nvim_buf_get_name(0),
    filetype = vim.bo.filetype,
    first = first,
    last = last,
    lines = lines,
  }
end

---file:start-end, with the path shortened as set by `config.path`.
---@param sel tmux-chat.Selection
---@param cwd string Directory of the chatbot
---@return string
function M.reference(sel, cwd)
  local path = sel.path == "" and "[No Name]" or (vim.uv.fs_realpath(sel.path) or sel.path)
  if sel.path ~= "" and config.options.path ~= "absolute" then
    local short
    for _, dir in ipairs({ cwd, vim.fn.getcwd() }) do
      local root = (vim.uv.fs_realpath(dir) or dir) .. "/"
      if not short and vim.startswith(path, root) then
        short = path:sub(#root + 1)
      end
    end
    path = short or vim.fs.basename(path)
  end
  local lines = sel.first == sel.last and sel.first or (sel.first .. "-" .. sel.last)
  return path .. ":" .. lines
end

---Instructions, then the reference, then the fenced snippet.
---@return string
function M.message(instructions, ref, filetype, lines)
  local code = table.concat(lines, "\n")
  local fence = "```"
  while code:find(fence, 1, true) do
    fence = fence .. "`"
  end
  local snippet = ("%s\n%s%s\n%s\n%s"):format(ref, fence, filetype, code, fence)
  return instructions == "" and snippet or (instructions .. "\n\n" .. snippet)
end

---@param target string
---@param pane tmux-chat.Pane
local function use(target, pane)
  chosen = target
  if retarget then
    retarget(pane)
  end
end

---Choose the target pane in Telescope, replacing any earlier choice.
---@param on_choice? fun(pane: tmux-chat.Pane)
function M.select_target(on_choice)
  require("tmux-chat.picker").pick(function(pane)
    use(pane.id, pane)
    if on_choice then
      on_choice(pane)
    else
      vim.notify("tmux-chat: sending to " .. pane.name)
    end
  end)
end

---Set the target by name. An unknown target leaves the current one in place.
---@param target string Any tmux target ("agy", "work:1.0", "%3")
---@return boolean ok
function M.set_target(target)
  local pane = tmux.resolve(target)
  if not pane then
    vim.notify(("tmux-chat: target %s not found"):format(target), vim.log.levels.ERROR)
    return false
  end
  use(target, pane)
  vim.notify("tmux-chat: sending to " .. pane.name)
  return true
end

---@param callback fun(pane: tmux-chat.Pane)
local function with_target(callback)
  local wanted = chosen or config.options.target
  local pane = wanted and tmux.resolve(wanted)
  if pane then
    return callback(pane)
  end
  if wanted then
    vim.notify(("tmux-chat: target %s not found, pick another"):format(wanted), vim.log.levels.WARN)
  end
  M.select_target(callback)
end

---Compose instructions for the selection and send both to the chatbot.
---@param range? { [1]: integer, [2]: integer }
function M.open(range)
  local sel = capture(range)
  with_target(function(pane)
    local ref, label
    local function aim(new)
      pane = new
      ref = M.reference(sel, pane.cwd)
      label = ("%s (%s)"):format(pane.name, pane.command)
    end
    aim(pane)

    local update = require("tmux-chat.ui").open({
      lines = sel.lines,
      first = sel.first,
      filetype = sel.filetype,
      ref = ref,
      target = label,
      on_close = function()
        retarget = nil
      end,
      on_send = function(instructions, done)
        local name = pane.name
        local text = M.message(instructions, ref, sel.filetype, sel.lines)
        tmux.send(pane.id, text, config.options, function(err)
          if err then
            vim.notify("tmux-chat: " .. err, vim.log.levels.ERROR)
          else
            vim.notify("tmux-chat: sent to " .. name)
          end
          done(err == nil)
        end)
      end,
    })
    retarget = function(new)
      aim(new)
      update(ref, label)
    end
  end)
end

return M
