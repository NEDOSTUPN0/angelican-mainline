# Mount the installed pmOS for real on /sysroot (mode "installed").
set -e
USERDATA=mmcblk0p41
# Services made for the 4.19 vendor kernel. Hidden behind an empty script at boot,
# the runlevels on disk stay as they are.
OFF="wmt-pyloader powerlog touchboost splash-watchdog splash-quit
	mtk-wifi-ip6sync usb-signaller"
S=/sysroot
i=0; while [ ! -b /dev/$USERDATA ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
[ "$(cat /sys/module/mmcblk/parameters/force_read_only)" = N ]
. /protect.sh; protect $USERDATA
mkdir -p $S /mask

# pmOS keeps its own partition table inside userdata. Read it with a loop device, but
# do not run from one: that costs half of the small reads and caches everything twice.
losetup -r -P /dev/loop0 /dev/$USERDATA
i=0; while [ ! -b /dev/loop0p2 ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
for n in 1 2; do
	eval "start$n=$(cat /sys/block/loop0/loop0p$n/start) size$n=$(cat /sys/block/loop0/loop0p$n/size)"
done
losetup -d /dev/loop0
mkdir -p /dev/mapper; [ -c /dev/mapper/control ] || mknod /dev/mapper/control c 10 236
boot=$(dmlinear pmos-boot /dev/$USERDATA $start1 $size1)
root=$(dmlinear pmos-root /dev/$USERDATA $start2 $size2)
i=0; while [ ! -b /dev/dm-$root ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
ln -sf /dev/dm-$boot /dev/mapper/pmos-boot; ln -sf /dev/dm-$root /dev/mapper/pmos-root
mount -t ext4 -o noatime /dev/dm-$root $S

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
