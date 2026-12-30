# Files the mainline kernel needs in the root filesystem mounted at $S. Only adds
# things and never edits the installed system's own files, so it still boots 4.19.
mkdir -p $S/usr/lib/modules
rm -rf $S/usr/lib/modules/*-angelican	# ours only, the 4.19 ones have another name
cp -r /lib/modules/* $S/usr/lib/modules/
[ ! -d /lib/firmware/powervr ] || cp -r /lib/firmware/powervr $S/usr/lib/firmware/

[ ! -d /ucm2 ] || cp -r /ucm2/. $S/usr/share/alsa/ucm2/

cp /bt-public-addr $S/usr/sbin/
chmod 755 $S/usr/sbin/bt-public-addr

cat > $S/etc/init.d/mtk-connectivity <<'EOF'
#!/sbin/openrc-run
description="MT6765 CONSYS (Wi-Fi, Bluetooth) for the mainline kernel"
depend() { need localmount; before networkmanager wpa_supplicant bluetooth; }
start() {
	# The 4.19 kernel brings Wi-Fi up with wmt-pyloader
	case $(uname -r) in *-angelican) ;; *) return 0 ;; esac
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

# Enabled the first time only, so that rc-update del lasts
[ -e $S/etc/init.d/angelican-autosleep ] || ln -sf /etc/init.d/angelican-autosleep $S/etc/runlevels/default/
install -m755 /autosleep $S/usr/sbin/angelican-autosleep
cat > $S/etc/init.d/angelican-autosleep <<'EOF'
#!/sbin/openrc-run
description="Deep sleep on battery with the panel off"
command=/usr/sbin/angelican-autosleep
command_background=yes
pidfile=/run/angelican-autosleep.pid
depend() { after networkmanager; }
start() {
	# The 4.19 kernel has other sysfs names and was never meant to suspend
	[ -e /sys/class/power_supply/bq256xx-charger/online ] || return 0
	export AUTOSLEEP_DELAY AUTOSLEEP_RETRY
	default_start
}
EOF
chmod 755 $S/etc/init.d/angelican-autosleep

# Tell the eMMC about free blocks once a week, it slows down without. The 4.19
# kernel cannot do it, it runs the system from a loop device.
mkdir -p $S/etc/periodic/weekly
cat > $S/etc/periodic/weekly/angelican-fstrim <<'EOF'
#!/bin/sh
case $(uname -r) in *-angelican) fstrim -v / 2>&1 | logger -t fstrim ;; esac
EOF
chmod 755 $S/etc/periodic/weekly/angelican-fstrim

# Read everything once a week and compare the checksums. Damaged files are named in the kernel log.
cat > $S/etc/periodic/weekly/angelican-scrub <<'EOF'
#!/bin/sh
grep -q ' / btrfs ' /proc/mounts || exit 0
btrfs scrub start -B / 2>&1 | logger -t scrub
btrfs device stats -c / > /dev/null || logger -p daemon.err -t scrub "btrfs has found errors, see btrfs device stats /"
EOF
chmod 755 $S/etc/periodic/weekly/angelican-scrub
