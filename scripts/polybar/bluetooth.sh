#!/usr/bin/env bash
# Polybar Bluetooth Module (BlueZ) — Hides gracefully if no Bluetooth adapter

set -euo pipefail

if [[ ! -d /sys/class/bluetooth ]] || ! compgen -G "/sys/class/bluetooth/hci*" >/dev/null 2>&1; then
  exit 0
fi

if ! command -v bluetoothctl >/dev/null 2>&1; then
  exit 0
fi

if bluetoothctl show 2>/dev/null | grep -q "Powered: yes"; then
  connected="$(bluetoothctl devices Connected 2>/dev/null | wc -l | tr -d ' ')"
  if [[ "${connected:-0}" -gt 0 ]]; then
    printf '  %s\n' "$connected"
  else
    printf '\n'
  fi
else
  printf '󰂲\n'
fi
