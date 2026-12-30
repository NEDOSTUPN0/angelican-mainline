#!/usr/bin/env bash
# Install the mainline kernel into the boot partition, for good. The installed
# postmarketOS keeps running on it, writable; the 4.19 kernel goes to recovery
# (boot it with scripts/phone-reboot.sh recovery, or Vol+ and Power).
#   scripts/install.sh <boot-4.19.img>    the image as flashed, not a 64 MB partition dump
# The phone must be in fastboot. Back up the root filesystem first.
# Undo: fastboot flash boot <boot-4.19.img>
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OLD="${1:?copy of the installed 4.19 boot partition}"
IMG="$ROOT/out/recovery-mainline.img"
[[ "$(cat "$ROOT/out/mode")" == installed ]] || { echo "run scripts/build.sh installed first" >&2; exit 1; }
[[ "$(head -c 8 "$OLD")" == 'ANDROID!' ]] || { echo "$OLD is not a boot image" >&2; exit 1; }
[[ "$(fastboot getvar product 2>&1)" == *angelican* ]] || { echo "no angelican in fastboot" >&2; exit 1; }
# LK needs the AVB footer at the end of the partition even though it ignores what the
# footer says: without one it asserts on hdr_loaded. Stock first, then the shorter image.
[[ $(stat -c %s "$OLD") -lt 60000000 ]] || { echo "$OLD would overwrite the AVB footer" >&2; exit 1; }
fastboot flash recovery "$ROOT/out/recovery-stock.img"
fastboot flash recovery "$OLD"
fastboot flash boot "$IMG"
fastboot reboot
