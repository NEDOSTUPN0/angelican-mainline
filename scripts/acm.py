#!/usr/bin/env python3
"""Run a shell command on the mainline initramfs over the ACM console."""
import os, re, select, sys, termios, time, tty
fd = os.open("/dev/ttyACM0", os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
tty.setraw(fd)
termios.tcflush(fd, termios.TCIOFLUSH)
cmd = sys.argv[1]
os.write(fd, ("stty -echo 2>/dev/null\n").encode())
time.sleep(0.4)
os.write(fd, (f"echo BE''GIN; {cmd}; echo E''ND\n").encode())
buf, end = b"", time.time() + float(sys.argv[2] if len(sys.argv) > 2 else 20)
while time.time() < end and not re.search(rb"\nEND\r?\n", buf):
    if select.select([fd], [], [], 0.5)[0]:
        try:
            buf += os.read(fd, 65536)
        except BlockingIOError:
            pass
t = buf.decode(errors="replace").replace("\r", "")
print(t.split("BEGIN\n", 1)[-1].rsplit("\nEND", 1)[0])
