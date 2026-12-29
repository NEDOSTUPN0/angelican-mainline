# Mount the installed pmOS read-only and prepare a tmpfs overlay on /sysroot.
set -e
USERDATA=/dev/mmcblk0p41
OFF="wmt-pyloader charge-limit powerlog touchboost swapfile splash-watchdog splash-quit
	mtk-wifi-ip6sync crond sleep-inhibitor usb-signaller"
i=0; while [ ! -b $USERDATA ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
[ "$(cat /sys/module/mmcblk/parameters/force_read_only)" = Y ]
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
mkdir -p $S/usr/lib/modules
cp -r /lib/modules/* $S/usr/lib/modules/
[ ! -d /lib/firmware/powervr ] || cp -r /lib/firmware/powervr $S/usr/lib/firmware/

[ ! -d /ucm2 ] || cp -r /ucm2/. $S/usr/share/alsa/ucm2/

cp /bt-public-addr $S/usr/sbin/
chmod 755 $S/usr/sbin/bt-public-addr

# Two DRM devices: the display and the GPU, numbered differently than on 4.19
if [ -e $S/etc/profile.d/50-angelican-gpu.sh ]; then
	for f in $S/etc/profile.d/50-angelican-gpu.sh $S/home/*/.config/hypr/hyprland.lua; do
		[ ! -f $f ] || sed -i 's|/dev/dri/card1|/dev/dri/by-path/platform-mediatek-drm.1.auto-card|; s|720x1600@60|preferred|' $f
	done
fi

cat > $S/etc/init.d/mtk-connectivity <<'EOF'
#!/sbin/openrc-run
description="MT6765 CONSYS (Wi-Fi, Bluetooth) for the mainline kernel"
depend() { need localmount; before networkmanager wpa_supplicant bluetooth; }
start() {
	ebegin "Powering on MT6765 Wi-Fi"
	modprobe mtk_btif_drv && modprobe wmt_drv
	for i in $(seq 15); do [ -e /dev/stpwmt ] && break; sleep 1; done
	modprobe wmt_chrdev_wifi && modprobe wlan_drv_gen4m
	for i in $(seq 10); do [ -e /dev/wmtWifi ] && break; sleep 1; done
	# This phone's own RF calibration and MAC address, one write() as on Android
	mkdir -p /run/nvdata
	if mount -t ext4 -o ro,noload /dev/mmcblk0p12 /run/nvdata; then
		{ printf 'WR-BUF:NVRAM'; cat /run/nvdata/APCFG/APRDEB/WIFI; } > /run/wifi-nvram
		dd if=/run/wifi-nvram of=/dev/wmtWifi bs=16k 2>/dev/null || ewarn "Wi-Fi calibration not loaded"
		rm -f /run/wifi-nvram
		BDADDR=$(od -An -v -tx1 -N6 /run/nvdata/APCFG/APRDEB/BT_Addr | sed 's/^ *//; s/ /:/g')
		umount /run/nvdata
	fi
	printf 1 > /dev/wmtWifi || { eend 1; return 1; }
	# Bluetooth: without its address the controller stays unconfigured
	modprobe btmtk_wmt
	for i in $(seq 10); do [ -e /sys/class/bluetooth/hci0 ] && break; sleep 1; done
	sleep 1
	[ -z "$BDADDR" ] || /usr/sbin/bt-public-addr "$BDADDR" || ewarn "Bluetooth address not set"
	eend 0
}
EOF
chmod 755 $S/etc/init.d/mtk-connectivity
ln -sf /etc/init.d/mtk-connectivity $S/etc/runlevels/default/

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
