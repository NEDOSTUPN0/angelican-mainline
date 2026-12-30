#!/usr/bin/env bash
# Flash a new build to the phone that already runs the installed mainline.
#   scripts/build.sh installed && scripts/update.sh
# recovery (the 4.19 kernel) is not touched.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SSH=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=3 -o HostName=172.16.42.1 redmi-root)
[[ "$(cat "$ROOT/out/mode")" == installed ]] || { echo "run scripts/build.sh installed first" >&2; exit 1; }
fastboot devices | grep -q fastboot || "$ROOT/scripts/phone-reboot.sh" bootloader
for _ in $(seq 40); do fastboot devices | grep -q fastboot && break; sleep 1; done
[[ "$(fastboot getvar product 2>&1)" == *angelican* ]] || { echo "no angelican in fastboot" >&2; exit 1; }
fastboot flash boot "$ROOT/out/recovery-mainline.img"
fastboot reboot
sleep 10
for _ in $(seq 60); do "${SSH[@]}" 'uname -r; uptime' 2>/dev/null && exit 0; sleep 1; done
echo "no ssh after 70 s; Vol+ and Power boots the 4.19 kernel from recovery" >&2
exit 1
