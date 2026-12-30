#!/usr/bin/env python3
"""Unpack ssh, Python and the file system tools into the RAM of the rescue system and start sshd.

rescue-tools.py <address> <rescue-tools.tar.gz>
"""
import socket, sys, time

ip, tools = sys.argv[1:]
SCRIPT = rb"""
set -e; [ "$(cat /mode)" = rescue ]
mkdir -p /tools; mount -t tmpfs -o size=600m,mode=0755 tools /tools
echo LISTEN; nc -l -p 2324 | tar xz -C /tools
cd /tools; mkdir -p old new root/.ssh var/empty tmp run dev proc sys; chmod 700 root/.ssh; chmod 1777 tmp
for d in dev proc sys; do mount --rbind /$d $d; done
D=$(readlink /dev/mapper/pmos-root)
mount -t ext4 -o ro $D old 2>/dev/null || mount -t btrfs -o ro,subvol=@ $D old
cp old/root/.ssh/authorized_keys root/.ssh/; umount old
chown -R 0:0 root; chmod 600 root/.ssh/authorized_keys
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin prohibit-password\n' > etc/ssh/sshd_config
chroot . /bin/busybox --install -s
chroot . /usr/bin/ssh-keygen -A >/dev/null; chroot . /usr/sbin/sshd
echo READY
"""

for _ in range(60):
    try:
        shell = socket.create_connection((ip, 2323), 2)
        break
    except OSError:
        time.sleep(1)
else:
    sys.exit("no rescue shell on port 2323 after a minute")
shell.settimeout(90)


def until(word):
    buf = b""
    while word not in buf:
        d = shell.recv(4096)
        if not d:
            sys.exit("the rescue shell stopped: " + buf.decode(errors="replace"))
        buf += d


# One command, so that nc and tar cannot swallow the rest of the script
shell.sendall(b"exec 2>&1; cat > /tmp/tools.sh <<'EOF'\n" + SCRIPT + b"EOF\nsh /tmp/tools.sh </dev/null; exit\n")
until(b"LISTEN")
time.sleep(1)
with socket.create_connection((ip, 2324), 5) as t, open(tools, "rb") as f:
    t.sendfile(f)
    t.shutdown(socket.SHUT_WR)
until(b"READY")
