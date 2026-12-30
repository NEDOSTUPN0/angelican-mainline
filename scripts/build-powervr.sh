#!/usr/bin/env bash
# Build only the GPU module (powervr.ko) for the running kernel of the phone.
#   scripts/build-powervr.sh [build-dir]
# Needs podman on an arm64 host and <build-dir>/phone.config (/proc/config.gz of
# the phone). Works because the kernel has no MODVERSIONS and no module signing.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
B="${1:-$HOME/Projects/angelican-build/kernel}"
mkdir -p "$B/out"
podman image exists angelican-kernel || podman build -q -t angelican-kernel - < "$ROOT/scripts/powervr.Containerfile"
podman run --rm -v "$ROOT/linux:/src:ro" -v "$B:/b" angelican-kernel sh -ec '
	M="make -C /src O=/b/out ARCH=arm64 LLVM=1 -j4"
	if [ ! -e /b/out/.prepared ]; then
		cp /b/phone.config /b/out/.config
		$M olddefconfig
		$M modules_prepare
		touch /b/out/.prepared
	fi
	# Out of tree, the sources are mounted read-only.
	mkdir -p /b/pvr
	cp -u /src/drivers/gpu/drm/imagination/*.[ch] /src/drivers/gpu/drm/imagination/Makefile /b/pvr/
	$M KBUILD_MODPOST_WARN=1 M=/b/pvr modules
' > "$B/build.log" 2>&1 || { grep -n "error\|Error" "$B/build.log" | head -20; tail -5 "$B/build.log"; exit 1; }
KO="$B/pvr/powervr.ko"
diff <(sort "$B/phone.config") <(sort "$B/out/.config") | grep '^[<>] CONFIG' | head -20 || true
ls -l "$KO"
