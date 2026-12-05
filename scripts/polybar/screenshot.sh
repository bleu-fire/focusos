#!/usr/bin/env bash
# Polybar Screenshot Action — Launches Flameshot with a short delay so Polybar releases mouse grab

set -euo pipefail

DIR="$HOME/Pictures/Screenshots"
mkdir -p "$DIR"

if ! command -v flameshot >/dev/null 2>&1; then
  command -v notify-send >/dev/null 2>&1 && notify-send "FocusOS Screenshot" "flameshot is not installed." 2>/dev/null || true
  exit 1
fi

case "${1:-area}" in
  full)
    nohup flameshot full -c -d 200 -p "$DIR" >/dev/null 2>&1 &
    ;;
  *)
    nohup flameshot gui -d 200 -p "$DIR" >/dev/null 2>&1 &
    ;;
esac
