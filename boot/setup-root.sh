# Mount the installed pmOS for real on /sysroot (mode "installed").
set -e
# Services made for the 4.19 vendor kernel. Hidden behind an empty script at boot,
# the runlevels on disk stay as they are.
OFF="wmt-pyloader powerlog touchboost splash-watchdog splash-quit
	mtk-wifi-ip6sync usb-signaller"
S=/sysroot
mkdir -p $S /mask
. /map-root.sh
# btrfs keeps the system in the subvolume @, the others come from its fstab
if [ "$(dd if=/dev/dm-$root bs=1 skip=65600 count=8 2>/dev/null)" = _BHRfS_M ]; then
	mount -t btrfs -o noatime,compress=lzo,nodiscard,subvol=@ /dev/dm-$root $S
	# btrfs reads 4 MB ahead by default, much more than starting a program needs
	for r in /sys/class/bdi/btrfs-*/read_ahead_kb; do echo 128 > $r; done
	# All checksums, 0.4 s in the background. The file extents (tree 0) take 9 s and gain little.
	btrfs-preload $S 7 &
else
	mount -t ext4 -o noatime /dev/dm-$root $S
fi

# Refresh our files only when this image differs from the one that wrote them
STAMP=$S/usr/lib/angelican-mainline.stamp
if [ "$(cat $STAMP 2>/dev/null)" != "$(cat /build-id)" ]; then
	. /setup-files.sh
	sync
	cp /build-id $STAMP
fi

mount -t tmpfs -o mode=0755 mask /mask
cat > /mask/noop <<'EOF'
#!/sbin/openrc-run
description="Only for the 4.19 vendor kernel, does nothing on mainline"
start() { return 0; }
stop() { return 0; }
EOF
chmod 755 /mask/noop
# The same service on mainline: the charger driver keeps the thresholds itself.
# CHARGE_LIMIT_LOW and CHARGE_LIMIT_HIGH still come from /etc/conf.d/charge-limit.
cat > /mask/charge-limit <<'EOF'
#!/sbin/openrc-run
description="Keep the battery between two charge levels"
P=/sys/class/power_supply/bq256xx-charger
set_limits() {
	# In this order: the driver lowers the start with the end
	echo "$2" > $P/charge_control_end_threshold &&
		echo "$1" > $P/charge_control_start_threshold
}
start() {
	ebegin "Charging between ${CHARGE_LIMIT_LOW:-70}% and ${CHARGE_LIMIT_HIGH:-80}%"
	set_limits "${CHARGE_LIMIT_LOW:-70}" "${CHARGE_LIMIT_HIGH:-80}"
	eend $?
}
stop() {
	ebegin "Charging to the full"
	set_limits 0 100
	eend $?
}
EOF
chmod 755 /mask/charge-limit
[ ! -f $S/etc/init.d/charge-limit ] || mount --bind /mask/charge-limit $S/etc/init.d/charge-limit
for s in $OFF; do
	[ ! -f $S/etc/init.d/$s ] || mount --bind /mask/noop $S/etc/init.d/$s
done
