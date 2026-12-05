#!/usr/bin/env bash
# Polybar Battery Module — Hides gracefully on desktops without a battery

set -euo pipefail

BAT_DIR=""
for d in /sys/class/power_supply/BAT*; do
  if [[ -d "$d" ]]; then
    BAT_DIR="$d"
    break
  fi
done

if [[ -z "$BAT_DIR" ]]; then
  exit 0
fi

if [[ "${1:-}" == "details" ]]; then
  info="$(upower -i "$(upower -e 2>/dev/null | grep -i bat | head -n1)" 2>/dev/null || acpi -V 2>/dev/null || echo "Battery info unavailable")"
  command -v notify-send >/dev/null 2>&1 && notify-send "Battery Status" "$info" 2>/dev/null || true
  exit 0
fi

cap="$(cat "$BAT_DIR/capacity" 2>/dev/null || echo "")"
status="$(cat "$BAT_DIR/status" 2>/dev/null || echo "")"
[[ -z "$cap" ]] && exit 0

case "$status" in
  Charging) prefix="" ;;
  Full)     prefix="" ;;
  *)
    if [[ "$cap" -ge 90 ]]; then
      prefix=""
    elif [[ "$cap" -ge 65 ]]; then
      prefix=""
    elif [[ "$cap" -ge 40 ]]; then
      prefix=""
    elif [[ "$cap" -ge 15 ]]; then
      prefix=""
    else
      prefix=""
    fi
    ;;
esac

printf '%s  %s%%\n' "$prefix" "$cap"
