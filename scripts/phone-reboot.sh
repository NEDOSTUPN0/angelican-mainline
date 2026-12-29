#!/usr/bin/env bash
# Reboot the running pmOS phone into a given mode: bootloader | recovery
set -euo pipefail
m="${1:?bootloader|recovery}"
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName=172.16.42.1 redmi-root \
	"sync; (sleep 1; python3 -c 'import ctypes,os; os.sync(); ctypes.CDLL(None).syscall(142, 0xfee1dead, 672274793, 0xA1B2C3D4, b\"$m\")') >/dev/null 2>&1 &"
