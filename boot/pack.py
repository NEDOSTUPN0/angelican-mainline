#!/usr/bin/env python3
"""Pack a payload into an Android header v2 image LK accepts.

Load addresses, page size and the DTB/recovery DTBO are taken from the stock
recovery image, because LK parses and patches them before jumping.
Usage: pack.py payload.gz stock-recovery.img out.img
"""
import hashlib
import struct
import sys

payload, stock, out = sys.argv[1:]
d = open(stock, "rb").read()
assert d[:8] == b"ANDROID!"
ks, ka, rs, ra, ss, sa, ta, ps, hv, osv = struct.unpack("<10I", d[8:48])
rdo, _, hs, ds, da = struct.unpack("<IQIIQ", d[1632:1660])
assert (ka, ra, ta, ps, hv, ss) == (0x40080000, 0x51B00000, 0x47880000, 2048, 2, 0)
pg = lambda n: (n + ps - 1) // ps * ps
o = ps + pg(ks) + pg(rs)
dtbo = d[o:o + rdo]
dtb = d[o + pg(rdo):o + pg(rdo) + ds]
assert dtb[:4] == b"\xd0\x0d\xfe\xed"
kernel = open(payload, "rb").read()
assert kernel[:3] == b"\x1f\x8b\x08"
ramdisk = b"\0" * 2048  # unused: the real initramfs is inside the payload

h = hashlib.sha1()
for part in (kernel, ramdisk, b"", dtbo, dtb):
    h.update(part + struct.pack("<I", len(part)))
hdr = b"ANDROID!" + struct.pack("<10I", len(kernel), ka, len(ramdisk), ra, 0, sa, ta, ps, hv, osv)
hdr += b"\0" * 16 + b"bootopt=64S3,32N2,64N2".ljust(512, b"\0") + h.digest().ljust(32, b"\0") + b"\0" * 1024
dtbo_off = ps + pg(len(kernel)) + pg(len(ramdisk))
hdr += struct.pack("<IQIIQ", len(dtbo), dtbo_off if dtbo else 0, hs, len(dtb), da)
assert len(hdr) == 1660
img = b"".join(p.ljust(pg(len(p)), b"\0") for p in (hdr, kernel, ramdisk, dtbo, dtb))
assert len(img) < 64 << 20
open(out, "wb").write(img)
