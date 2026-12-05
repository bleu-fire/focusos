#!/usr/bin/env bash
# Polybar Calendar Popup (lightweight, no daemon)

set -euo pipefail

cal_out="$(cal 2>/dev/null || date)"
if command -v notify-send >/dev/null 2>&1; then
  notify-send -u low "Calendar" "<tt>${cal_out}</tt>"
else
  printf '%s\n' "$cal_out"
fi
