#!/usr/bin/env bash
# End-to-end test on a private tmux server; your own sessions are not touched.
# Usage: tests/run.sh   (set LAZY to the folder holding telescope and plenary)
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
lazy=${LAZY:-$HOME/.local/share/nvim/lazy}
tmp=$(mktemp -d)
sock=tmux-chat-test-$$
t() { tmux -L "$sock" -f /dev/null "$@"; }
trap 't kill-server 2>/dev/null; rm -rf "$tmp"' EXIT
fail=0
check() { # name, expected substring, actual
  if [[ $3 == *"$2"* ]]; then echo "ok   $1"; else echo "FAIL $1"; echo "  want: $2"; echo "  got:  $3"; fail=1; fi
}
equals() { # name, expected, actual
  if [[ $3 == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1"; echo "  want: $2"; echo "  got:  $3"; fail=1; fi
}
nv() { t send-keys -t nv "$@"; }
screen() { t capture-pane -p -t nv; }

mkdir "$tmp/proj"
printf 'def add(a, b):\n    total = a + b\n    return total\n\nprint(add(1, 2))\n' > "$tmp/proj/calc.py"
cat > "$tmp/init.lua" <<L
vim.o.swapfile = false
vim.g.mapleader = " "
for _, p in ipairs({ "$root", "$lazy/plenary.nvim", "$lazy/telescope.nvim" }) do vim.opt.rtp:append(p) end
vim.keymap.set("x", "<Space>a", function() require("tmux-chat").open() end)
L
t new-session -d -s bot -x 160 -y 40 -c "$tmp/proj" "python3 $root/tests/fakebot.py $tmp/log"
t new-session -d -s bot-old -x 160 -y 40 "sleep 1000"
t new-session -d -s nv -x 160 -y 40 "nvim --clean -u $tmp/init.lua $tmp/proj/calc.py"
sleep 1.5

nv j V j Space a; sleep 1
s=$(screen); [[ ${SHOW:-} ]] && echo "$s"
check "picker lists panes" "bot:0.0" "$s"
equals "picker hides Neovim's own pane" 0 "$(grep -c 'nv:0.0' <<<"$s")"
nv -l "bot:0.0"; sleep 0.5
s=$(screen)
check "picker previews the end of the pane" "BOT READY" "$s"
equals "picker shows no errors" 0 "$(grep -cE 'Invalid|traceback|Press ENTER' <<<"$s")"
nv Enter; sleep 1
nv -l "Explain this"; nv Enter; nv -l "second line"; sleep 0.5
s=$(screen); [[ ${SHOW:-} ]] && echo "$s"
check "title has relative file:start-end" "calc.py:2-3" "$s"
check "snippet has real line numbers" "3     return total" "$s"
equals "nothing sent while typing" "" "$(cat "$tmp/log" 2>/dev/null)"
nv Escape; sleep 0.3; nv Enter; sleep 0.6
equals "plain Enter does not send" "" "$(cat "$tmp/log" 2>/dev/null)"
nv Space a s; sleep 1.2
log=$(cat "$tmp/log" 2>/dev/null)
check "instructions, reference, snippet in one paste" \
  'x1b[200~Explain this\rsecond line\r\rcalc.py:2-3\r```python\r    total = a + b\r    return total\r```\x1b[201~' "$log"
check "Enter arrives separately" "b'\\r'" "$(tail -1 <<<"$log")"
check "compose window closed" "sent to bot:0.0" "$(screen)"

: > "$tmp/log"
nv g g w v e Space a; sleep 0.8
s=$(screen)
check "target is remembered" "Instructions" "$s"
nv Escape; sleep 0.3; nv Space a s; sleep 1.2
check "charwise selection, no instructions" '200~calc.py:1\r```python\radd\r```' "$(cat "$tmp/log")"

: > "$tmp/log"
t copy-mode -t bot
nv -l ":4,5TmuxChat"; nv Enter; sleep 0.8; nv Escape; sleep 0.3; nv Space a s; sleep 1.2
check "command range, target in copy mode" 'calc.py:4-5\r```python\r\rprint(add(1, 2))\r```' "$(cat "$tmp/log")"
check "Enter reaches a pane that was in copy mode" "b'\\r'" "$(tail -1 "$tmp/log")"

: > "$tmp/log"
nv -l ":TmuxChatTarget nope"; nv Enter; sleep 0.4
check "unknown target is refused" "target nope not found" "$(screen)"
nv -l ":TmuxChatTarget bot-old"; nv Enter; sleep 0.4
check "command sets the target" "sending to bot-old:0.0" "$(screen)"
nv g g V Space a; sleep 0.8
check "compose uses the new target" "→ bot-old:0.0" "$(screen)"
nv Escape; sleep 0.3; nv -l ":TmuxChatTarget bot"; nv Enter; sleep 0.4
check "target changes while composing" "→ bot:0.0" "$(screen)"
nv Space a s; sleep 1.2
check "message goes to the changed target" "calc.py:1" "$(cat "$tmp/log")"
nv g g V Space a; sleep 0.8; nv Escape; sleep 0.3
nv -l ":TmuxChatTarget"; nv Enter; sleep 0.8; nv -l "bot-old:"; sleep 0.4; nv Enter; sleep 0.6
check "picker changes the target while composing" "→ bot-old:0.0" "$(screen)"
nv Escape; nv -l ":TmuxChatTarget bot"; nv Enter; sleep 0.3; nv q; sleep 0.3

nv g g V Space a; sleep 0.8; nv -l "keep me"; nv Escape; sleep 0.3
t kill-session -t =bot; sleep 0.3; nv Space a s; sleep 1
check "draft survives a failed send" "keep me" "$(screen)"
nv q; sleep 0.3
equals "q closes both windows" 0 "$(screen | grep -c '╭')"

cat > "$tmp/unit.lua" <<L
vim.opt.rtp:append("$root")
local c = require("tmux-chat")
local tmux = require("tmux-chat.tmux")
assert(tmux.resolve("bot") == nil, "prefix must not match bot-old")
assert(tmux.resolve("bot-old").name == "bot-old:0.0")
assert(tmux.resolve("%999") == nil)
assert(c.message("", "a:1", "md", { "\`\`\`" }):find("\`\`\`\`md", 1, true))
local sel = { path = "/x/sub/y.lua", first = 3, last = 3 }
assert(c.reference(sel, "/x") == "sub/y.lua:3", "inside the chatbot's directory")
assert(c.reference(sel, "/other") == "y.lua:3", "outside both directories")
local here = vim.uv.fs_realpath(vim.fn.getcwd())
assert(c.reference({ path = here .. "/a/b.lua", first = 1, last = 2 }, "/other") == "a/b.lua:1-2", "inside Neovim's directory")
c.setup({ path = "absolute" })
assert(c.reference(sel, "/x") == "/x/sub/y.lua:3")
vim.cmd.source("$root/plugin/tmux-chat.lua")
assert(vim.deep_equal(vim.fn.getcompletion("TmuxChatTarget bot-", "cmdline"), { "bot-old", "bot-old:0.0" }))
local ui, l = require("tmux-chat.ui"), require("tmux-chat.config").defaults.layout
local s, i = ui.geometry(l, 200, 50); assert(i.col > s.col and i.row == s.row, "wide: right")
s, i = ui.geometry(l, 80, 50); assert(i.row < s.row and i.col == s.col, "narrow: top")
print("unit-ok")
L
sockpath=$(t display-message -p '#{socket_path}')
check "unit checks" "unit-ok" "$(TMUX="$sockpath,0,0" nvim --clean --headless -l "$tmp/unit.lua" 2>&1)"
exit $fail
