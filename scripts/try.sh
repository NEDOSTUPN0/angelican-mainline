#!/usr/bin/env bash
# Flash out/recovery-mainline.img to the recovery partition (boot is
# never touched), return to pmOS, then warm-reboot into recovery mode.
#   scripts/try.sh [--noflash]
# Restore stock: fastboot flash recovery out/recovery-stock.img
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SSH=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=3 -o HostName=172.16.42.1 redmi-root)
wait_ssh() { for _ in $(seq 30); do "${SSH[@]}" true 2>/dev/null && return; sleep 1; done; echo "no ssh" >&2; return 1; }
if [[ "${1:-}" != --noflash ]]; then
	wait_ssh
	"$ROOT/scripts/phone-reboot.sh" bootloader
	for _ in $(seq 30); do sleep 1; fastboot devices | grep -q fastboot && break; done
	fastboot flash recovery "$ROOT/out/recovery-mainline.img"
	fastboot reboot
	sleep 12
fi
wait_ssh
"$ROOT/scripts/phone-reboot.sh" recovery
echo "rebooting into recovery (mainline)"
for i in $(seq 45); do
	sleep 1
	p=$(cat /sys/bus/usb/devices/*/product 2>/dev/null | grep -E 'angelican mainline|Xiaomi Redmi 9C' || true)
	[[ $i -gt 6 && -n "$p" ]] && { echo "after ${i}s: $p"; ls /dev/ttyACM* 2>/dev/null; exit 0; }
done
echo "no USB device after 45 s"
