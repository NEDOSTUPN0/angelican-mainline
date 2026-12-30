# Runs inside the pmbootstrap native chroot, see scripts/build.sh.
set -e
command -v ld.lld >/dev/null && command -v fdtput >/dev/null || apk add -q clang lld llvm make bison flex \
	openssl-dev elfutils-dev bc perl linux-headers build-base python3 dtc kmod bash findutils diffutils cpio
O=/home/pmos/build-mainline
W=/mnt/mainline
DTB=mediatek/mt6765-xiaomi-angelican.dtb
mkdir -p $O
cd /mnt/linux
M="make O=$O ARCH=arm64 LLVM=1 -j$(nproc)"
# A new kernel version brings new options, so it needs a fresh .config as well
{ make -s kernelversion; cat arch/arm64/configs/angelican_defconfig; } > /tmp/defconfig-stamp
if ! cmp -s /tmp/defconfig-stamp $O/.angelican_defconfig; then
	$M angelican_defconfig
	cp /tmp/defconfig-stamp $O/.angelican_defconfig
fi
$M -k Image $DTB modules
grep -c "" $O/modules.order
cp $O/arch/arm64/boot/Image $O/.config $W/
set -x	# silent checks below must be visible in build.log

if [ ! -e $W/busybox ]; then
	rm -rf /tmp/bb && mkdir /tmp/bb && cd /tmp/bb
	apk fetch -q --arch aarch64 --allow-untrusted busybox-static
	tar xzf busybox-static*.apk 2>/dev/null
	cp bin/busybox.static $W/busybox
fi
rm -rf /tmp/ird && mkdir -p /tmp/ird/bin /tmp/ird/dev && cd /tmp/ird
install -m755 $W/busybox bin/busybox
install -m755 $W/init init
echo "$1" > mode
make -s -C /mnt/linux O=$O ARCH=arm64 LLVM=1 headers
clang --target=aarch64-linux-gnu -Os -Wall -static -nostdlib -fuse-ld=lld -ffreestanding -fno-stack-protector \
	-I$O/usr/include -include /mnt/linux/tools/include/nolibc/nolibc.h $W/dmlinear.c -o bin/dmlinear
cp $W/setup-overlay.sh $W/setup-root.sh $W/setup-files.sh $W/protect.sh $W/bt-public-addr $W/autosleep .
date +%s > build-id
# Firmware needed before the root is mounted (touch), from the user's own phone
mkdir -p lib/firmware
cp -r $W/firmware/* lib/firmware/ 2>/dev/null || echo "no firmware/ files, touch will not work"
[ ! -d /mnt/linux/tools/sound/angelican/ucm2 ] || cp -r /mnt/linux/tools/sound/angelican/ucm2 .
R=$(cat $O/include/config/kernel.release)
MD=lib/modules/$R
mkdir -p $MD/kernel
# Only modules of this build: stale .ko files stay in $O when an option changes
sed 's/\.o$/.ko/' $O/modules.order | while read -r m; do cp $O/$m $MD/kernel/; done
[ $(ls $MD/kernel | wc -l) -ge 6 ]
llvm-strip --strip-debug $MD/kernel/*.ko
cp $O/modules.builtin $O/modules.builtin.modinfo $MD/
(cd $MD && ls kernel/*.ko > modules.order)
command -v depmod >/dev/null || apk add -q kmod
depmod -b . $R
mknod dev/console c 5 1; mknod dev/null c 1 3
find . | cpio -o -H newc 2>/dev/null | gzip -9n > $W/initramfs.gz

# 200 eFuse words plus their count, filled in by the shim
fdt_devinfo() { fdtput -t x angelican.dtb /chosen atag,devinfo $(yes 0 | head -n 201); }

# Payload layout: shim, DTB, initramfs, kernel (2 MB aligned, entered in place).
cd $W
BASE=$((0x40080000)); FDT=$((0x40090000)); IRD=$((0x400c0000)); KERNEL=$((0x40800000))
IE=$((IRD + $(stat -c %s initramfs.gz)))
[ $IE -lt $KERNEL ]
cp $O/arch/arm64/boot/dts/$DTB angelican.dtb
fdtput -t u angelican.dtb /chosen linux,initrd-start $IRD
fdtput -t u angelican.dtb /chosen linux,initrd-end $IE
fdt_devinfo
case $1 in installed | writetest)
	fdtput -t s angelican.dtb /chosen bootargs "$(fdtget -t s angelican.dtb /chosen bootargs |
		sed 's/mmcblk.force_read_only=1/mmcblk.force_read_only=0/')"
	fdtget -t s angelican.dtb /chosen bootargs | grep -q force_read_only=0 ;;
esac
[ $(stat -c %s angelican.dtb) -lt $((IRD - FDT)) ]
SIZE=$((KERNEL - BASE + $(stat -c %s Image)))
CC="clang --target=aarch64-linux-gnu -Os -ffreestanding -fno-stack-protector -fno-pic -mstrict-align -mgeneral-regs-only -Wall -Werror"
$CC -c -DDTB_ADDR=$FDT -DKERNEL_ADDR=$KERNEL -DIMAGE_SIZE=$SIZE -DSTACK_TOP=$((BASE + 0xc000)) head.S -o /tmp/head.o
$CC -c shim.c -o /tmp/shimc.o
ld.lld --defsym=BASE=$BASE -T shim.lds -e _start /tmp/head.o /tmp/shimc.o -o /tmp/shim.elf
llvm-objcopy -O binary /tmp/shim.elf /tmp/shim.bin
[ $(stat -c %s /tmp/shim.bin) -lt 32768 ]
rm -f payload
put() { dd if=$1 of=payload bs=64k seek=$((($2 - BASE) / 65536)) conv=notrunc status=none; }
put /tmp/shim.bin $BASE; put angelican.dtb $FDT; put initramfs.gz $IRD; put Image $KERNEL
gzip -9nc payload > payload.gz
rm -f payload
chmod a+r $W/* $W/.config
