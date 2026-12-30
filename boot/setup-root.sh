# Mount the installed pmOS for real on /sysroot (mode "installed").
set -e
USERDATA=mmcblk0p41
# Services made for the 4.19 vendor kernel. Hidden behind an empty script at boot,
# the runlevels on disk stay as they are.
OFF="wmt-pyloader charge-limit powerlog touchboost splash-watchdog splash-quit
	mtk-wifi-ip6sync usb-signaller"
S=/sysroot
i=0; while [ ! -b /dev/$USERDATA ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
[ "$(cat /sys/module/mmcblk/parameters/force_read_only)" = N ]
. /protect.sh; protect $USERDATA
mkdir -p $S /mask
losetup -P /dev/loop0 /dev/$USERDATA
i=0; while [ ! -b /dev/loop0p2 ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
mount -t ext4 -o noatime /dev/loop0p2 $S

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
for s in $OFF; do
	[ ! -f $S/etc/init.d/$s ] || mount --bind /mask/noop $S/etc/init.d/$s
done
