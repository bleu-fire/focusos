#!/usr/bin/env bash
# Polybar Clipboard History Launcher

set -euo pipefail

if command -v greenclip >/dev/null 2>&1 && command -v rofi >/dev/null 2>&1; then
  rofi -modi "clipboard:greenclip print" -show clipboard -run-command '{cmd}'
elif command -v copyq >/dev/null 2>&1; then
  copyq show
elif command -v parcellite >/dev/null 2>&1; then
  parcellite &
elif command -v notify-send >/dev/null 2>&1; then
  notify-send "Clipboard" "Install greenclip, parcellite, or copyq for clipboard history."
fi
