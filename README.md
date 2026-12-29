# Mainline Linux on the Xiaomi Redmi 9C NFC (`angelican`)

Boot tooling, notes and (later) postmarketOS packages for running a mainline
based kernel on the Redmi 9C NFC (MediaTek MT6765G / Helio G35, 3 GB RAM).
Kernel tree: [linux-mt6765-angelican](https://github.com/NEDOSTUPN0/linux-mt6765-angelican).

> [!WARNING]
> **This project is heavily vibe-coded.** Most of the code and documentation is
> written by an AI (Claude) and tested on exactly one phone. Read it before you
> run it. Flashing can brick your device or destroy your data; back up every
> partition first. No warranty.

## Status

| Feature | Status | Notes |
|---|---|---|
| Boot from stock LK | works | from the `recovery` partition, `boot` stays untouched |
| 8x Cortex-A53 | works | fixed LK frequency, no cpufreq yet |
| RAM | partial | 2.1 of 3 GB, only the surely free banks are listed |
| Display | partial | simpledrm on the framebuffer LK set up, no panel driver |
| USB gadget | works | serial console (ACM), Ethernet (ECM) enumerates |
| PMIC MT6357 | partial | regulators probe; keys and RTC untested |
| eMMC | partial | HS200, 171 MB/s, forced read-only for now |
| Thermal sensors | works | calibrated from LK's eFuse copy |
| cpufreq, SD | not yet | |
| Wi-Fi, Bluetooth, GPS | not yet | |
| Touch (Himax) | not yet | |
| GPU (PowerVR GE8320) | not yet | |
| Audio, battery, sensors, camera, modem | not yet | |

## How it boots

LK decompresses the `recovery` image and passes its own downstream device tree,
which a mainline kernel cannot use. `boot/shim.c` copies the eFuse words out of it
and enters the embedded kernel with our DTB. The current initramfs (`boot/init`) lives in RAM
only, mounts nothing, opens a shell on USB serial and on the screen, and reboots
to the installed system after 10 minutes unless `/tmp/stay` exists.

`fastboot boot` does not work: this LK panics with "boot image decapsulate fail".

## Building

Needs `pmbootstrap` (its native chroot provides clang/lld), `fastboot`, passwordless
`sudo`, and an unlocked phone that already runs postmarketOS from `boot`.

```sh
git clone https://github.com/NEDOSTUPN0/linux-mt6765-angelican linux
# dump of your own recovery partition (mmcblk0p2) -> out/recovery-stock.img
scripts/build.sh           # -> out/recovery-mainline.img
scripts/try.sh             # flash to recovery and boot it
scripts/try.sh --noflash   # boot it again
sudo python3 -I scripts/acm.py 'dmesg | tail'
```

Restore: `fastboot flash recovery out/recovery-stock.img`.

No proprietary firmware is stored here; it has to come from your own phone.

## Credits

- [haretic/android-kernel-mt6765-rabbitr1](https://github.com/haretic/android-kernel-mt6765-rabbitr1): MT6765 kernel base (rabbit r1)
- [meowchik69/linux-dandelion-mainline](https://github.com/meowchik69/linux-dandelion-mainline): Redmi 9A port
- evilMyQueen, fenolftalein-mamir, adomerle, SachaTending: earlier MT6765 mainline work
- [Alpican](https://github.com/99-blossom/alpican): Alpine Linux for blossom

Licensed under GPL-2.0-only.
