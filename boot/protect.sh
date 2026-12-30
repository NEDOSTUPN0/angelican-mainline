# protect <partition>...: mark every eMMC partition except these read-only, so that
# nothing opens the bootloader, calibration or modem partitions for writing.
protect() {
	for p in /sys/block/mmcblk0/mmcblk0p* /sys/block/mmcblk0boot?; do
		n=${p##*/}
		case " $* " in *" $n "*) continue ;; esac
		blockdev --setro /dev/$n
	done
}
