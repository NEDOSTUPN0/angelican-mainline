#!/usr/bin/env bash
# Back up, check, format and restore the root filesystem while it is not in use.
#   scripts/build.sh rescue && cp out/recovery-mainline.img out/rescue.img
#   scripts/rescue.sh boot             flash the rescue image to *boot* and start it (recovery is not touched)
#   scripts/rescue.sh tools            start ssh in a rescue system that is already running
#   scripts/rescue.sh backup <dir>     copy the ext4 root filesystem to <dir>/root.tar.zst
#   scripts/rescue.sh verify <dir>     compare that copy, file by file, with the phone
#   scripts/rescue.sh format <dir>     DESTROYS the root filesystem: btrfs, then the copy back
#   scripts/rescue.sh check <dir>      compare the restored files with the copy, write the new fstab
# Afterwards: scripts/phone-reboot.sh bootloader, and flash an "installed" image to boot.
# The phone is reachable over USB only: a root shell without a password on port 2323, and ssh.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IP=172.16.42.1
SSH=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5
	-o ServerAliveInterval=15 -o "HostName=$IP" redmi-root)
IMG="$ROOT/out/rescue.img"
TOOLS="$ROOT/out/rescue-tools.tar.gz"
TAR="tar --format=posix --xattrs --xattrs-include='*' --numeric-owner"
# Another device for a test run, for example a loop device
DEV="${DEV:-/dev/mapper/pmos-root}"

in_rescue() {
	"${SSH[@]}" test -e /root/manifest.py < /dev/null || { echo "the phone is not in the rescue system" >&2; exit 1; }
}

# On the phone: mount the ext4 root on /old, read-only
OLD='mountpoint -q /old || mount -t ext4 -o ro /dev/mapper/pmos-root /old; grep " /old ext4 ro" /proc/mounts > /dev/null'

case "${1:-}" in
boot)
	[[ -f "$IMG" && -f "$TOOLS" ]] || { echo "run scripts/build.sh rescue first" >&2; exit 1; }
	fastboot devices | grep -q fastboot || "$ROOT/scripts/phone-reboot.sh" bootloader
	for _ in $(seq 40); do fastboot devices | grep -q fastboot && break; sleep 1; done
	[[ "$(fastboot getvar product 2>&1)" == *angelican* ]] || { echo "no angelican in fastboot" >&2; exit 1; }
	fastboot flash boot "$IMG"
	fastboot reboot
	sleep 8
	exec "$0" tools
	;;
tools)
	python3 -I "$ROOT/scripts/rescue-tools.py" "$IP" "$TOOLS"
	in_rescue
	"${SSH[@]}" 'uname -rv; free -m | sed -n 2p; ls -l /dev/mapper/'
	;;
backup)
	D="${2:?directory}"; mkdir -p "$D"; in_rescue
	[[ ! -e "$D/root.tar.zst" ]] || { echo "$D/root.tar.zst exists" >&2; exit 1; }
	"${SSH[@]}" "set -eo pipefail; $OLD; cd /old; $TAR --exclude=./lost+found -cf - . | zstd -q -T0 -3" > "$D/root.tar.zst.part"
	sync "$D/root.tar.zst.part"
	mv "$D/root.tar.zst.part" "$D/root.tar.zst"
	ls -l "$D/root.tar.zst"
	;;
verify)
	D="${2:?directory}"; in_rescue
	rm -f "$D/verified"
	# Read both from the disks again, not from the caches
	dd if="$D/root.tar.zst" of=/dev/null iflag=nocache count=0 status=none
	"${SSH[@]}" "set -e; $OLD; echo 3 > /proc/sys/vm/drop_caches; python3 -I /root/manifest.py fs /old" > "$D/phone.manifest" & phone=$!
	zstd -dcq "$D/root.tar.zst" | python3 -I "$ROOT/boot/manifest.py" tar > "$D/copy.manifest"
	wait $phone
	[[ -s "$D/copy.manifest" ]]
	cmp "$D/phone.manifest" "$D/copy.manifest" || {
		echo "THE COPY DIFFERS, see: diff $D/phone.manifest $D/copy.manifest" >&2; exit 1; }
	(cd "$D" && sha256sum root.tar.zst > verified)
	echo "the copy is identical: $(wc -l < "$D/copy.manifest") entries"
	;;
format)
	D="${2:?directory}"; in_rescue
	(cd "$D" && sha256sum -c verified) || { echo "run scripts/rescue.sh verify first" >&2; exit 1; }
	read -rp "Format $DEV on the phone? Type yes: " answer
	[[ "$answer" == yes ]] || { echo "nothing changed" >&2; exit 1; }
	"${SSH[@]}" "DEV=$DEV sh -s" <<'EOF'
set -e
grep -oE ' /(old|new)[^ ]*' /proc/mounts | sort -r | while read -r d; do umount "$d"; done
# Same UUID as before, so that everything which refers to it stays right
U=$(blkid "$DEV" | sed -n 's/.* UUID="\([^"]*\)".*/\1/p'); [ -n "$U" ]
mkfs.btrfs -q -f -U "$U" -L pmOS_root -m dup -d single "$DEV"
mount -t btrfs -o noatime,nodiscard "$DEV" /new
for v in @ @home @log @cache @postgresql @snapshots; do btrfs -q subvolume create /new/$v; done
umount /new
O=noatime,compress=lzo,nodiscard
mount -t btrfs -o $O,subvol=@ "$DEV" /new
m() { mkdir -p /new/$2; mount -t btrfs -o $O,subvol=$1 "$DEV" /new/$2; }
m @home home; m @log var/log; m @cache var/cache; m @postgresql var/lib/postgresql; m @snapshots .snapshots
chmod 700 /new/.snapshots
# No copy-on-write for the database, it is slow and PostgreSQL has checksums of its own
chattr +C /new/var/lib/postgresql
EOF
	"${SSH[@]}" "set -eo pipefail; zstd -dcq | $TAR -xpf - -C /new; sync" < "$D/root.tar.zst"
	"${SSH[@]}" 'btrfs filesystem usage /new | head -20'
	;;
check)
	D="${2:?directory}"; in_rescue
	"${SSH[@]}" 'set -e; sync; echo 3 > /proc/sys/vm/drop_caches; python3 -I /root/manifest.py fs /new' > "$D/restored.manifest"
	cmp "$D/copy.manifest" "$D/restored.manifest" || {
		echo "THE RESTORED FILES DIFFER, see: diff $D/copy.manifest $D/restored.manifest" >&2; exit 1; }
	echo "all $(wc -l < "$D/restored.manifest") entries are identical"
	# Only now, so that the comparison above has no exceptions
	"${SSH[@]}" sh -s <<'EOF'
set -e
cd /new/etc; [ -e fstab.ext4 ] || cp -p fstab fstab.ext4
U=$(sed -n 's/^UUID=\([^ ]*\) \/ ext4 .*/\1/p' fstab.ext4); [ -n "$U" ]
O=noatime,compress=lzo,nodiscard
{
	sed "s|^UUID=$U / ext4 .*|UUID=$U / btrfs $O,subvol=@ 0 0|" fstab.ext4
	for v in @home:/home @log:/var/log @cache:/var/cache @postgresql:/var/lib/postgresql @snapshots:/.snapshots; do
		echo "UUID=$U ${v#*:} btrfs $O,subvol=${v%%:*} 0 0"
	done
} > fstab
cat fstab
cd /; sync
grep -oE ' /new[^ ]*' /proc/mounts | sort -r | while read -r d; do umount "$d"; done
EOF
	;;
*) sed -n '2,12s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
