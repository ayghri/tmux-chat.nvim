local M = {}

-- Must be printable: tmux escapes control characters in its output.
local SEP = "|~|"
local FORMAT = table.concat({
  "#{pane_id}",
  "#{session_name}:#{window_index}.#{pane_index}",
  "#{pane_current_command}",
  "#{pane_current_path}",
  "#{pane_title}",
}, SEP)

---@class tmux-chat.Pane
---@field id string
---@field name string session:window.pane
---@field command string
---@field cwd string
---@field title string

---@param args string[]
---@return string? stdout
---@return string? err
local function run(args)
  local ok, proc = pcall(vim.system, vim.list_extend({ "tmux" }, args), { text = true })
  if not ok then
    return nil, "tmux is not executable"
  end
  local res = proc:wait()
  if res.code ~= 0 then
    return nil, vim.trim(res.stderr or "")
  end
  return res.stdout
end

---@param line string
---@return tmux-chat.Pane?
local function parse(line)
  local f = vim.split(line, SEP, { plain = true })
  if #f < 5 or f[1] == "" then
    return nil
  end
  return {
    id = f[1],
    name = f[2],
    command = f[3],
    cwd = f[4],
    title = table.concat(f, SEP, 5),
  }
end

---All panes on the server except the one Neovim runs in.
---@return tmux-chat.Pane[]?
---@return string? err
function M.panes()
  local out, err = run({ "list-panes", "-a", "-F", FORMAT })
  if not out then
    return nil, err
  end
  local panes = {}
  for line in out:gmatch("[^\n]+") do
    local pane = parse(line)
    if pane and pane.id ~= vim.env.TMUX_PANE then
      panes[#panes + 1] = pane
    end
  end
  return panes
end

---Look up a tmux target; nil when it does not exist.
---@param target string
---@return tmux-chat.Pane?
function M.resolve(target)
  -- Bare names would also match by prefix, so "agy" could hit "agy-old".
  if not target:find("[:.%%$@=]") then
    target = "=" .. target .. ":"
  end
  local out = run({ "display-message", "-p", "-t", target, FORMAT })
  return out and parse(vim.trim(out)) or nil
end

---Names accepted by `resolve`: sessions first, then single panes.
---@return string[]
function M.names()
  local sessions, panes, seen = {}, {}, {}
  for _, pane in ipairs(M.panes() or {}) do
    local session = pane.name:match("^(.*):")
    if not seen[session] then
      seen[session] = true
      sessions[#sessions + 1] = session
    end
    panes[#panes + 1] = pane.name
  end
  return vim.list_extend(sessions, panes)
end

---Visible text of a pane, without trailing blank lines.
---@param id string
---@return string[]
function M.capture(id)
  local out, err = run({ "capture-pane", "-p", "-t", id })
  return vim.split(((out or err or ""):gsub("%s+$", "")), "\n", { plain = true })
end

---Paste text into a pane and optionally submit it.
---@param id string
---@param text string
---@param opts { submit: boolean, submit_delay_ms: integer }
---@param done fun(err: string?)
function M.send(id, text, opts, done)
  -- Control characters could end the bracketed paste early and run as keys.
  text = text:gsub("[^\t\n%C]", "")

  local buffer = "tmux-chat-" .. vim.fn.getpid()
  local args = {
    "tmux",
    -- In copy mode, Enter would go to tmux instead of the chatbot.
    "if-shell", "-F", "-t", id, "#{pane_in_mode}", "send-keys -t " .. id .. " -X cancel", ";",
    "load-buffer", "-b", buffer, "-", ";",
    "paste-buffer", "-p", "-d", "-b", buffer, "-t", id,
  }
  if opts.submit then
    vim.list_extend(args, {
      ";", "run-shell", ("sleep %.3f"):format(opts.submit_delay_ms / 1000),
      ";", "send-keys", "-t", id, "Enter",
    })
  end
  vim.system(args, { stdin = text, text = true }, vim.schedule_wrap(function(res)
    done(res.code ~= 0 and vim.trim(res.stderr or "tmux failed") or nil)
  end))
end

return M
