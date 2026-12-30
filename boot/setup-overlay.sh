# Mount the installed pmOS read-only and prepare a tmpfs overlay on /sysroot.
set -e
USERDATA=/dev/mmcblk0p41
OFF="wmt-pyloader charge-limit powerlog touchboost swapfile splash-watchdog splash-quit
	mtk-wifi-ip6sync crond sleep-inhibitor usb-signaller"
i=0; while [ ! -b $USERDATA ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
if [ "$(cat /mode)" = writetest ]; then	# eMMC writes allowed, but only to cache (p40)
	. /protect.sh; protect mmcblk0p40
else
	[ "$(cat /sys/module/mmcblk/parameters/force_read_only)" = Y ]
fi
mkdir -p /lower /rw /sysroot
losetup -r -P /dev/loop0 $USERDATA
i=0; while [ ! -b /dev/loop0p2 ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
mount -t ext4 -o ro,noload /dev/loop0p2 /lower
mount -t tmpfs -o size=1200m,mode=0755 rw /rw
mkdir /rw/upper /rw/work
mount -t overlay -o lowerdir=/lower,upperdir=/rw/upper,workdir=/rw/work overlay /sysroot
S=/sysroot
echo "overlay / overlay rw 0 0" > $S/etc/fstab
for s in $OFF; do rm -f $S/etc/runlevels/*/$s; done
. /setup-files.sh

# Two DRM devices: the display and the GPU, numbered differently than on 4.19
if [ -e $S/etc/profile.d/50-angelican-gpu.sh ]; then
	for f in $S/etc/profile.d/50-angelican-gpu.sh $S/home/*/.config/hypr/hyprland.lua; do
		[ ! -f $f ] || sed -i 's|/dev/dri/card1|/dev/dri/by-path/platform-mediatek-drm.1.auto-card|; s|720x1600@60|preferred|' $f
	done
fi

# Back to the installed kernel after 10 minutes unless /run/stay exists.
cat > $S/usr/sbin/mainline-safety <<'EOF'
#!/bin/sh
sleep 600
[ -e /run/stay ] || reboot -f
sleep 1000000
EOF
chmod 755 $S/usr/sbin/mainline-safety
cat >> $S/etc/inittab <<'EOF'
::once:/usr/sbin/mainline-safety
ttyGS0::respawn:/bin/sh -l
EOF
