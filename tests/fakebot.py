"""Stand-in chatbot: enables bracketed paste and logs every read."""
import os
import sys
import tty

tty.setraw(0)
# More than one line, so the picker preview has to scroll.
sys.stdout.write("\x1b[?2004h" + "history\r\n" * 35 + "BOT READY\r\n")
sys.stdout.flush()
while True:
    data = os.read(0, 65536)
    if not data:
        break
    with open(sys.argv[1], "ab") as log:
        log.write(repr(data).encode() + b"\n")
