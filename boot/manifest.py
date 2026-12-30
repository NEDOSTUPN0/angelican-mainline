#!/usr/bin/env python3
"""List every file with its metadata and SHA-256, one JSON line each, sorted.

manifest.py fs <directory>    walk a mounted file system, mount points below it included
manifest.py tar               read a tar archive from stdin

Both print the same for the same files, so diff shows what a copy lost.
"""
import hashlib, json, os, stat, sys, tarfile

SKIP = ("./lost+found", "./.snapshots")


def digest(f):
    h = hashlib.sha256()
    while b := f.read(1 << 20):
        h.update(b)
    return h.hexdigest()


def skipped(p):
    return any(p == s or p.startswith(s + "/") for s in SKIP)


def from_fs(root):
    os.chdir(root)
    todo, out, inodes = ["."], {}, {}
    while todo:
        p = todo.pop()
        if skipped(p):
            continue
        s = os.lstat(p)
        kind = stat.S_IFMT(s.st_mode)
        x = {n: os.getxattr(p, n, follow_symlinks=False).hex() for n in os.listxattr(p, follow_symlinks=False)}
        if any(n.startswith("system.posix_acl") for n in x):
            sys.exit(f"{p}: ACLs are not supported here")
        e = dict(mode=s.st_mode & 0o7777, uid=s.st_uid, gid=s.st_gid, mtime=s.st_mtime_ns // 1000, xattr=x)
        if kind == stat.S_IFDIR:
            e["type"] = "dir"
            todo += [os.path.join(p, n) for n in os.listdir(p)]
        elif kind == stat.S_IFLNK:
            e.update(type="link", to=os.readlink(p))
        elif kind == stat.S_IFREG:
            e.update(type="file", size=s.st_size)
            inodes.setdefault((s.st_dev, s.st_ino), []).append(p)
        elif kind == stat.S_IFSOCK:
            print("skipping socket", p, file=sys.stderr)  # tar does not store them
            continue
        else:
            e.update(type="fifo" if kind == stat.S_IFIFO else "chr" if kind == stat.S_IFCHR else "blk", dev=s.st_rdev)
        out[p] = e
    # Hash in inode order, which is closer to the order on the disk
    for _, names in sorted(inodes.items()):
        with open(names[0], "rb") as f:
            h = digest(f)
        for n in names:
            out[n].update(sha256=h, same=min(names))
    return out


def from_tar():
    out, first = {}, {}
    for m in (t := tarfile.open(fileobj=sys.stdin.buffer, mode="r|", errors="surrogateescape")):
        t.members = []  # the stream is never read again, keep the memory
        p = m.name if m.name == "." or m.name.startswith("./") else "./" + m.name
        if m.islnk():
            to = m.linkname if m.linkname.startswith("./") else "./" + m.linkname
            out[p] = out[to]
            first.setdefault(to, [to]).append(p)
            continue
        mtime = m.pax_headers.get("mtime", str(m.mtime))
        sec, _, frac = mtime.partition(".")
        ns = int(sec) * 10**9 + (-1 if sec[0] == "-" else 1) * int((frac + "0" * 9)[:9])
        pre = "SCHILY.xattr."
        x = {k[len(pre):]: v.encode("utf-8", "surrogateescape").hex() for k, v in m.pax_headers.items() if k.startswith(pre)}
        e = dict(mode=m.mode & 0o7777, uid=m.uid, gid=m.gid, mtime=ns // 1000, xattr=x)
        if m.isdir():
            e["type"] = "dir"
        elif m.issym():
            e.update(type="link", to=m.linkname)
        elif m.isreg():
            e.update(type="file", size=m.size, sha256=digest(t.extractfile(m)))
        else:
            e.update(type="fifo" if m.isfifo() else "chr" if m.ischr() else "blk",
                     dev=0 if m.isfifo() else os.makedev(m.devmajor, m.devminor))
        out[p] = e
        first.setdefault(p, [p])
    res = {}
    for names in first.values():
        for n in names:
            res[n] = dict(out[n])
            if res[n]["type"] == "file":
                res[n]["same"] = min(names)
    return res


files = from_fs(sys.argv[2]) if sys.argv[1] == "fs" else from_tar()
w = sys.stdout.buffer
for p in sorted(files):
    w.write(json.dumps([p, files[p]], sort_keys=True).encode() + b"\n")
size = sum(e.get("size", 0) for p, e in files.items() if e.get("same", p) == p)
print(f"{len(files)} entries, {size / 1e9:.2f} GB in files", file=sys.stderr)
