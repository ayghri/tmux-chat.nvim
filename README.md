# tmux-chat.nvim

Send selected code, with instructions, to a chatbot running in a tmux pane

1. Select some code and call the plugin.
2. Choose the tmux pane in Telescope (if not already set).
3. Write instructions next to the snippet, in a normal Vim buffer.
4. Press `<leader>as` in normal mode to send, or `q` in normal mode to close the
   window without sending.

The chatbot receives the instructions, then the location and the snippet:

    Why is this slow?

    src/calc.py:12-20
    ```python
    ...
    ```

The path is relative to the chatbot's working directory, or to Neovim's when the
file is not in there. For files outside both, only the file name is sent. Set
`path = "absolute"` to always send the full path.

## Requirements

- Neovim 0.10+
- tmux (Neovim itself can run inside or outside it)
- [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim)

## Install

With lazy.nvim:

```lua
{
  "ayghri/tmux-chat.nvim",
  dev = true, -- use the local checkout from `dev.path`
  dependencies = { "nvim-telescope/telescope.nvim" },
  cmd = { "TmuxChat", "TmuxChatTarget" },
  keys = {
    { "<leader>aa", function() require("tmux-chat").open() end, mode = { "n", "x" }, desc = "Send to chatbot" },
    { "<leader>at", "<cmd>TmuxChatTarget<CR>", desc = "Choose chatbot pane" },
  },
  opts = {
    -- target = "agy", -- skip the picker
  },
}
```

## Commands

| Command                    | Action                                                     |
| -------------------------- | ---------------------------------------------------------- |
| `:[range]TmuxChat`         | Compose for the range, the selection, or the current line. |
| `:TmuxChatTarget`          | Choose the tmux pane in Telescope.                         |
| `:TmuxChatTarget {target}` | Set it directly: `agy`, `work:1.0`, `%3`. Completes names. |

`:TmuxChatTarget` also works while the compose window is open.

## Compose window

| Key (normal mode) | Action                                  |
| ----------------- | --------------------------------------- |
| `<leader>as`      | Send                                    |
| `Tab`             | Switch between instructions and snippet |
| `q`               | Close and discard the instructions      |

These are the defaults. Change them with `keys`, for example
`keys = { send = "<C-CR>", close = "<Esc>" }`. Inside tmux, `<C-CR>` only works
with `set -s extended-keys on` in `tmux.conf`.

If sending fails, the window stays open with your instructions.

## Options

See [`lua/tmux-chat/config.lua`](lua/tmux-chat/config.lua) for every option and
its default.

## Tests

`tests/run.sh` runs the plugin against a stand-in chatbot on a private tmux
server.

## License

[MIT](LICENSE)
