#!/usr/bin/env bash
# Build out/recovery-mainline.img, a boot image for the *recovery* partition.
#   scripts/build.sh [pmos|bringup|installed|rescue]
# pmos: boot the installed system read-only under a RAM overlay; bringup: shell only.
# installed: the same system writable, for scripts/install.sh. writetest: pmos with eMMC writes
# allowed to the cache partition only. rescue: shell and file system tools in RAM, no root mounted.
# Builds inside the pmbootstrap native chroot (clang/lld) from the tree in linux/.
# Needs out/recovery-stock.img (dump of the phone's recovery partition): its
# header, DTB and DTBO are reused because LK parses them before jumping.
set -euo pipefail
MODE="${1:-pmos}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NATIVE="${PMB_WORK:-$HOME/.local/var/pmbootstrap}/chroot_native"
OUT="$ROOT/out"
mkdir -p "$OUT"
rm -f "$OUT/mode" "$OUT/recovery-mainline.img"	# never leave a stale image for try.sh
[[ -d "$NATIVE/home/pmos" ]] || pmbootstrap chroot -- true >/dev/null 2>&1
sudo mkdir -p "$NATIVE/mnt/linux" "$NATIVE/mnt/mainline"
mountpoint -q "$NATIVE/mnt/linux" || sudo mount --bind "$ROOT/linux" "$NATIVE/mnt/linux"
mountpoint -q "$NATIVE/mnt/mainline" || sudo mount --bind "$OUT" "$NATIVE/mnt/mainline"
mkdir -p "$ROOT/firmware" "$OUT/firmware"
cp -r "$ROOT"/firmware/* "$OUT/firmware/" 2>/dev/null || true
trap 'sudo umount "$NATIVE/mnt/linux" "$NATIVE/mnt/mainline"' EXIT
cp "$ROOT"/boot/{head.S,shim.c,shim.lds,init,setup-overlay.sh,setup-root.sh,map-root.sh,setup-files.sh,protect.sh,bt-public-addr,autosleep,dmlinear.c,btrfs-preload.c,manifest.py,chroot-build.sh} "$OUT/"
pmbootstrap chroot -- sh /mnt/mainline/chroot-build.sh "$MODE" > "$OUT/build.log" 2>&1 || {
	grep -nE 'error:|No rule|undefined (symbol|reference)|FAILED|No such file|Error:' "$OUT/build.log" | cut -c1-300 | head -30
	echo "BUILD FAILED, end of out/build.log:"; tail -n 8 "$OUT/build.log" | cut -c1-200
	exit 1
}
echo "$MODE" > "$OUT/mode"
python3 -I "$ROOT/boot/pack.py" "$OUT/payload.gz" "$OUT/recovery-stock.img" "$OUT/recovery-mainline.img"
ls -l "$OUT"/{Image,payload.gz,initramfs.gz,angelican.dtb,recovery-mainline.img}
