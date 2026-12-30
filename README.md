# Mainline Linux on the Xiaomi Redmi 9C NFC (`angelican`)

Boot tooling, notes and (later) postmarketOS packages for running a mainline
based kernel on the Redmi 9C NFC (MediaTek MT6765G / Helio G35, 3 GB RAM).

| Repository | What it is |
|---|---|
| angelican-mainline | this repository: status, boot image tooling, installation |
| [linux-mt6765-angelican](https://github.com/NEDOSTUPN0/linux-mt6765-angelican) | the kernel |
| [mesa-angelican](https://github.com/NEDOSTUPN0/mesa-angelican) | Mesa for its GPU (PowerVR GE8320): Vulkan, OpenGL ES |

> [!WARNING]
> **This project is heavily vibe-coded.** Most of the code and documentation is
> written by AIs (Claude and GPT-6.3 Astra) and tested on exactly one phone. Read it before you
> run it. Flashing can brick your device or destroy your data; back up every
> partition first. No warranty.

## Status

| Feature | Status | Notes |
|---|---|---|
| Boot from stock LK | works | from the `recovery` partition, `boot` stays untouched |
| 8x Cortex-A53, cpufreq | works | 2.3 + 1.8 GHz, vendor voltages, core power-down in idle (98 mA from the battery with the screen off, 289 mA on) |
| RAM | works | 2.6 of 3 GB usable, the rest is reserved by LK (TEE, modem, SCP); checked with memtest |
| zram swap | works | |
| Display | works | mediatek-drm, HX83102D panel (BOE/Xinli), 61 Hz, blank/unblank, DCS backlight |
| USB gadget | works | serial console (ACM), Ethernet (ECM) enumerates |
| PMIC MT6357 | partial | regulators; keys probe but are untested |
| eMMC | works | HS200; writable when installed (all partitions but userdata stay read-only), forced read-only in the test mode |
| Thermal sensors | works | calibrated from LK's eFuse copy |
| SD card | untested | slot probes like on the vendor kernel, no card at hand; forced read-only too |
| Flashlight | works | fixed-current torch as `white:torch` |
| Suspend | works | deep sleep, RTC wake-up, about 19 mA; only when installed in `boot`, since LK loads the SPM firmware on a normal boot only. Wi-Fi traffic often cancels it; wake by key untested |
| postmarketOS userspace | works | installed for good, or read-only under a RAM overlay for testing |
| Reboot to fastboot / recovery | works | `scripts/phone-reboot.sh` |
| Wi-Fi | works | 2.4 GHz WPA2, about 4 MB/s down, 3 MB/s up; MAC address and calibration read from the phone's `nvdata` |
| Bluetooth | works | scans; address read from `nvdata`; pairing and audio untested |
| GPS | untested | driver built |
| Touch | works | HX83102D over SPI, 10 slots; firmware file from the phone needed |
| GPU (PowerVR GE8320) | works | open `drm/imagination` at 680 MHz (vendor clock and voltage) + [mesa-angelican](https://github.com/NEDOSTUPN0/mesa-angelican): Vulkan 1.3, OpenGL ES 3.1 through Zink, Wayland on screen; glmark2 167 at 720x1600 |
| Audio | partial | speaker and main microphone work; earpiece quiet, headphones untested |
| Battery gauge | works | voltage, current, temperature and a measured OCV table; agrees with the vendor kernel |
| Charging | works | BQ25601 clone at 0x6b, supervised by the driver: 500 mA in, 480 mA charge, stops at 4.208 V (about 90 %); no fast charging, replugging untested |
| Desktop | works | Hyprland + Quickshell from the installed system, GPU accelerated |
| Sensors, camera, modem | not yet | |

## How it boots

LK decompresses the `recovery` image and passes its own downstream device tree,
which a mainline kernel cannot use. `boot/shim.c` copies the eFuse words out of it
and enters the embedded kernel with our DTB. The initramfs
(`boot/init`) sets up USB Ethernet (172.16.42.1) and a serial console, then either
opens a shell (`bringup`) or boots the installed postmarketOS (`pmos`, default):
its partition is mounted read-only under a tmpfs overlay and the MMC driver
refuses writes, so nothing survives a reboot. The phone returns to the installed
kernel after 10 minutes unless `/run/stay` exists. Hold Power for 8 s to reset.

`fastboot boot` does not work: this LK panics with "boot image decapsulate fail".

## Building

Needs `pmbootstrap` (its native chroot provides clang/lld), `fastboot`, passwordless
`sudo`, and an unlocked phone that already runs postmarketOS from `boot`.

```sh
git clone https://github.com/NEDOSTUPN0/linux-mt6765-angelican linux
# dump of your own recovery partition (mmcblk0p2) -> out/recovery-stock.img
scripts/build.sh           # -> out/recovery-mainline.img (scripts/build.sh bringup: shell only)
scripts/try.sh             # flash to recovery and boot it
scripts/try.sh --noflash   # boot it again
sudo python3 -I scripts/acm.py 'dmesg | tail'
```

Restore: `fastboot flash recovery out/recovery-stock.img`.

### Installing

`scripts/build.sh installed`, put the phone into fastboot, then `scripts/install.sh <your 4.19 boot image>`:
mainline goes to `boot`, the old kernel to `recovery` as a fallback. Back up the root filesystem first.
The installed system is only added to (modules, firmware, one OpenRC service) and still boots with 4.19;
services made for the vendor kernel are masked at boot. Later builds: `scripts/update.sh`.

No proprietary firmware is stored here; it has to come from your own phone. Put
`Himax_firmware.bin` (from `/vendor/firmware`) into `firmware/` for touch; Wi-Fi firmware
is read from the installed system.

GPU firmware is public: put `rogue_22.87.104.18_v1.fw` from the `powervr` branch of
[imagination/linux-firmware](https://gitlab.freedesktop.org/imagination/linux-firmware) into
`firmware/powervr/`. Upstream Mesa does not know
the GE8320 yet, use [mesa-angelican](https://github.com/NEDOSTUPN0/mesa-angelican).

## Credits

- [haretic/android-kernel-mt6765-rabbitr1](https://github.com/haretic/android-kernel-mt6765-rabbitr1): MT6765 kernel base (rabbit r1)
- [meowchik69/linux-dandelion-mainline](https://github.com/meowchik69/linux-dandelion-mainline): Redmi 9A port
- evilMyQueen, fenolftalein-mamir, adomerle, SachaTending: earlier MT6765 mainline work
- [Alpican](https://github.com/99-blossom/alpican): Alpine Linux for blossom

Licensed under GPL-2.0-only.
