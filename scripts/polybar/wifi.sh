#!/usr/bin/env bash
# Polybar Wi-Fi Module (NetworkManager nmcli) — Hides gracefully if no Wi-Fi hardware

set -euo pipefail

if ! compgen -G "/sys/class/net/wl*" >/dev/null 2>&1; then
  exit 0
fi

if ! command -v nmcli >/dev/null 2>&1; then
  exit 0
fi

ssid="$(nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | awk -F: '$1=="yes"{print $2; exit}')"
if [[ -n "$ssid" ]]; then
  printf '  %s\n' "${ssid:0:14}"
else
  printf '󰖪\n'
fi
