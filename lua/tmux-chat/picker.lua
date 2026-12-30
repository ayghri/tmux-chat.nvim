local tmux = require("tmux-chat.tmux")

local M = {}

---Choose a tmux pane with Telescope.
---@param on_choice fun(pane: tmux-chat.Pane)
function M.pick(on_choice)
  local panes, err = tmux.panes()
  if not panes or #panes == 0 then
    local msg = err and err ~= "" and err or "no other tmux panes found"
    vim.notify("tmux-chat: " .. msg, vim.log.levels.ERROR)
    return
  end

  local actions = require("telescope.actions")
  local state = require("telescope.actions.state")
  local conf = require("telescope.config").values

  require("telescope.pickers").new({}, {
    prompt_title = "Send to tmux pane",
    finder = require("telescope.finders").new_table({
      results = panes,
      entry_maker = function(pane)
        local text = ("%-16s %-12s %s"):format(pane.name, pane.command, pane.title)
        return { value = pane, display = text, ordinal = text .. " " .. pane.cwd }
      end,
    }),
    sorter = conf.generic_sorter({}),
    previewer = require("telescope.previewers").new_buffer_previewer({
      title = "Pane",
      define_preview = function(self, entry)
        local buf, win = self.state.bufnr, self.state.winid
        local lines = tmux.capture(entry.value.id)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        -- Telescope shows the buffer in a scheduled callback, after this one.
        vim.schedule(function()
          if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
            vim.api.nvim_win_set_cursor(win, { #lines, 0 })
          end
        end)
      end,
    }),
    attach_mappings = function(prompt_bufnr)
      actions.select_default:replace(function()
        local entry = state.get_selected_entry()
        actions.close(prompt_bufnr)
        if entry then
          vim.schedule(function()
            on_choice(entry.value)
          end)
        end
      end)
      return true
    end,
  }):find()
end

return M
