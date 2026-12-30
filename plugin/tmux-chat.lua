vim.api.nvim_create_user_command("TmuxChat", function(cmd)
  require("tmux-chat").open(cmd.range > 0 and { cmd.line1, cmd.line2 } or nil)
end, { range = true, desc = "Send the selection with instructions to a tmux chatbot" })

vim.api.nvim_create_user_command("TmuxChatTarget", function(cmd)
  if cmd.args == "" then
    require("tmux-chat").select_target()
  else
    require("tmux-chat").set_target(cmd.args)
  end
end, {
  nargs = "?",
  complete = function(lead)
    return vim.tbl_filter(function(name)
      return vim.startswith(name, lead)
    end, require("tmux-chat.tmux").names())
  end,
  desc = "Set or choose the tmux pane that receives messages",
})
