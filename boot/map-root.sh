# Map the installed system's partitions: /dev/mapper/pmos-boot and pmos-root
set -e
USERDATA=mmcblk0p41
i=0; while [ ! -b /dev/$USERDATA ]; do i=$((i + 1)); [ $i -lt 50 ]; sleep 0.1; done
[ "$(cat /sys/module/mmcblk/parameters/force_read_only)" = N ]
. /protect.sh; protect $USERDATA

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
