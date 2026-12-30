"""Stand-in chatbot: enables bracketed paste and logs every read."""
import os
import sys
import tty

tty.setraw(0)
sys.stdout.write("\x1b[?2004hBOT READY\r\n")
sys.stdout.flush()
while True:
    data = os.read(0, 65536)
    if not data:
        break
    with open(sys.argv[1], "ab") as log:
        log.write(repr(data).encode() + b"\n")
