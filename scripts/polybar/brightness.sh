#!/usr/bin/env bash
# Polybar Brightness Module — Fast sysfs reader, hides gracefully if no backlight exists

set -euo pipefail

BL_DIR=""
for d in /sys/class/backlight/*; do
  if [[ -d "$d" && -r "$d/brightness" && -r "$d/max_brightness" ]]; then
    BL_DIR="$d"
    break
  fi
done

if [[ -n "$BL_DIR" ]]; then
  cur="$(<"$BL_DIR/brightness")"
  max="$(<"$BL_DIR/max_brightness")"
  if [[ "$max" -gt 0 ]]; then
    pct=$(( (cur * 100 + max / 2) / max ))
    printf '  %s%%\n' "$pct"
    exit 0
  fi
fi

if command -v brightnessctl >/dev/null 2>&1; then
  pct="$(brightnessctl -m 2>/dev/null | awk -F, '{print $4}' | head -n1)"
  [[ -n "$pct" ]] && printf '  %s\n' "$pct"
fi
