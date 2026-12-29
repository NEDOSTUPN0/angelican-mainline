# Runs inside the pmbootstrap native chroot, see scripts/build.sh.
set -e
command -v ld.lld >/dev/null && command -v fdtput >/dev/null || apk add -q clang lld llvm make bison flex \
	openssl-dev elfutils-dev bc perl linux-headers build-base python3 dtc bash findutils diffutils cpio
O=/home/pmos/build-mainline
W=/mnt/mainline
DTB=mediatek/mt6765-xiaomi-angelican.dtb
mkdir -p $O
cd /mnt/linux
M="make O=$O ARCH=arm64 LLVM=1 -j$(nproc)"
if ! cmp -s arch/arm64/configs/angelican_defconfig $O/.angelican_defconfig; then
	$M angelican_defconfig
	cp arch/arm64/configs/angelican_defconfig $O/.angelican_defconfig
fi
$M -k Image $DTB
cp $O/arch/arm64/boot/Image $O/.config $W/

if [ ! -e $W/busybox ]; then
	rm -rf /tmp/bb && mkdir /tmp/bb && cd /tmp/bb
	apk fetch -q --arch aarch64 --allow-untrusted busybox-static
	tar xzf busybox-static*.apk 2>/dev/null
	cp bin/busybox.static $W/busybox
fi
rm -rf /tmp/ird && mkdir -p /tmp/ird/bin /tmp/ird/dev && cd /tmp/ird
install -m755 $W/busybox bin/busybox
install -m755 $W/init init
mknod dev/console c 5 1; mknod dev/null c 1 3
find . | cpio -o -H newc 2>/dev/null | gzip -9n > $W/initramfs.gz

# Payload layout: shim, DTB, initramfs, kernel (2 MB aligned, entered in place).
cd $W
BASE=$((0x40080000)); FDT=$((0x40090000)); IRD=$((0x400c0000)); KERNEL=$((0x40400000))
IE=$((IRD + $(stat -c %s initramfs.gz)))
[ $IE -lt $KERNEL ]
cp $O/arch/arm64/boot/dts/$DTB angelican.dtb
fdtput -t u angelican.dtb /chosen linux,initrd-start $IRD
fdtput -t u angelican.dtb /chosen linux,initrd-end $IE
[ $(stat -c %s angelican.dtb) -lt $((IRD - FDT)) ]
SIZE=$((KERNEL - BASE + $(stat -c %s Image)))
clang --target=aarch64-linux-gnu -c -DDTB_ADDR=$FDT -DKERNEL_ADDR=$KERNEL -DIMAGE_SIZE=$SIZE shim.S -o /tmp/shim.o
llvm-objcopy -O binary -j .text /tmp/shim.o /tmp/shim.bin
rm -f payload
put() { dd if=$1 of=payload bs=64k seek=$((($2 - BASE) / 65536)) conv=notrunc status=none; }
put /tmp/shim.bin $BASE; put angelican.dtb $FDT; put initramfs.gz $IRD; put Image $KERNEL
gzip -9nc payload > payload.gz
rm -f payload
chmod a+r $W/* $W/.config
