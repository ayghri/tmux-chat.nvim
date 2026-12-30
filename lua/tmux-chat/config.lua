local M = {}

M.defaults = {
  -- Any tmux target ("agy", "work:1.0", "%3"). nil asks on first use.
  target = nil,
  -- "relative": to the chatbot's directory, else to Neovim's, else the file
  -- name alone. "absolute": always the full path.
  path = "relative",
  -- Press Enter in the target pane after pasting.
  submit = true,
  -- Pause between pasting and Enter, so the chatbot does not read Enter as
  -- part of the paste.
  submit_delay_ms = 200,
  layout = {
    -- "right": instructions right of the snippet, "top": above it,
    -- "auto": "right" when the editor has at least `min_columns` columns.
    position = "auto",
    min_columns = 120,
    width = 0.8,
    height = 0.8,
    -- Share of the space given to the instructions.
    input_ratio = 0.5,
  },
  border = "rounded",
  -- Normal-mode keys in the compose window.
  keys = {
    send = { "<leader>as" },
    close = { "q" },
    switch = { "<Tab>" },
  },
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", M.defaults, opts)
  -- Lists of keys are replaced as a whole, never merged.
  for name, keys in pairs(opts.keys or {}) do
    M.options.keys[name] = type(keys) == "table" and keys or { keys }
  end
end

return M
