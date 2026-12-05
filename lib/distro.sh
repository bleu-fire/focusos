#!/usr/bin/env bash
# FocusOS OS, hardware, init system, desktop, and display server detection

if [[ -n "${_FOCUSOS_DISTRO_LOADED:-}" ]]; then
  return 0
fi
readonly _FOCUSOS_DISTRO_LOADED=1

DISTRO_ID="unknown"
DISTRO_NAME="Unknown Linux"
DISTRO_VERSION=""
DISTRO_ID_LIKE=""
DISTRO_FAMILY="unsupported"
PKG_MANAGER="unknown"
ARCH=""
INIT_SYSTEM="unknown"
DESKTOP_SESSION_NAME="unknown"
DISPLAY_SERVER="unknown"
AUDIO_SERVER="unknown"
RAM_TOTAL_MB="0"
CPU_MODEL="unknown"
HAS_BATTERY="0"
HAS_BACKLIGHT="0"
HAS_BLUETOOTH="0"
HAS_WIFI="0"

detect_distro() {
  local os_release="${FOCUSOS_OS_RELEASE:-/etc/os-release}"
  if [[ ! -r "$os_release" ]]; then
    DISTRO_ID="unknown"
    DISTRO_FAMILY="unsupported"
    PKG_MANAGER="unknown"
    return 1
  fi

  # Parse key=value safely without executing arbitrary shell code
  local line key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    key="${line%%=*}"
    val="${line#*=}"
    val="${val%\"}"
    val="${val#\"}"
    val="${val%\'}"
    val="${val#\'}"
    case "$key" in
      ID) DISTRO_ID="${val,,}" ;;
      PRETTY_NAME) DISTRO_NAME="$val" ;;
      VERSION_ID) DISTRO_VERSION="$val" ;;
      ID_LIKE) DISTRO_ID_LIKE="${val,,}" ;;
    esac
  done < "$os_release"

  case "$DISTRO_ID" in
    debian|ubuntu|linuxmint|pop|raspbian|kali|elementary|zorin)
      DISTRO_FAMILY="debian"
      PKG_MANAGER="apt"
      ;;
    arch|manjaro|endeavouros|garuda|cachyos|arcolinux)
      DISTRO_FAMILY="arch"
      PKG_MANAGER="pacman"
      ;;
    fedora|rhel|centos|rocky|almalinux|nobara)
      DISTRO_FAMILY="fedora"
      PKG_MANAGER="dnf"
      ;;
    *)
      if [[ "$DISTRO_ID_LIKE" == *debian* || "$DISTRO_ID_LIKE" == *ubuntu* ]]; then
        DISTRO_FAMILY="debian"
        PKG_MANAGER="apt"
      elif [[ "$DISTRO_ID_LIKE" == *arch* ]]; then
        DISTRO_FAMILY="arch"
        PKG_MANAGER="pacman"
      elif [[ "$DISTRO_ID_LIKE" == *fedora* || "$DISTRO_ID_LIKE" == *rhel* ]]; then
        DISTRO_FAMILY="fedora"
        PKG_MANAGER="dnf"
      else
        DISTRO_FAMILY="unsupported"
        PKG_MANAGER="unknown"
      fi
      ;;
  esac
}

detect_system() {
  detect_distro || true

  ARCH="$(uname -m 2>/dev/null || echo unknown)"

  if [[ -d /run/systemd/system ]]; then
    INIT_SYSTEM="systemd"
  elif command -v rc-service >/dev/null 2>&1; then
    INIT_SYSTEM="openrc"
  elif command -v sv >/dev/null 2>&1; then
    INIT_SYSTEM="runit"
  else
    INIT_SYSTEM="unknown"
  fi

  DESKTOP_SESSION_NAME="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-tty}}"

  if [[ -n "${XDG_SESSION_TYPE:-}" ]]; then
    DISPLAY_SERVER="${XDG_SESSION_TYPE,,}"
  elif [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    DISPLAY_SERVER="wayland"
  elif [[ -n "${DISPLAY:-}" ]]; then
    DISPLAY_SERVER="x11"
  else
    DISPLAY_SERVER="tty"
  fi

  if command -v wpctl >/dev/null 2>&1 || pgrep -x pipewire >/dev/null 2>&1; then
    AUDIO_SERVER="pipewire"
  elif command -v pactl >/dev/null 2>&1 || pgrep -x pulseaudio >/dev/null 2>&1; then
    AUDIO_SERVER="pulseaudio"
  else
    AUDIO_SERVER="alsa"
  fi

  if [[ -r /proc/meminfo ]]; then
    RAM_TOTAL_MB="$(awk '/^MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo)"
  fi

  if [[ -r /proc/cpuinfo ]]; then
    CPU_MODEL="$(awk -F': ' '/^model name/ {print $2; exit}' /proc/cpuinfo)"
  fi

  # Hardware capability detection (for graceful Polybar module hiding)
  if compgen -G "/sys/class/power_supply/BAT*" >/dev/null 2>&1; then
    HAS_BATTERY="1"
  fi
  if compgen -G "/sys/class/backlight/*" >/dev/null 2>&1; then
    HAS_BACKLIGHT="1"
  fi
  if [[ -d /sys/class/bluetooth ]] && compgen -G "/sys/class/bluetooth/hci*" >/dev/null 2>&1; then
    HAS_BLUETOOTH="1"
  fi
  if compgen -G "/sys/class/net/wl*" >/dev/null 2>&1; then
    HAS_WIFI="1"
  fi
}

print_system_summary() {
  local disk_mb
  disk_mb="$(available_disk_mb "$FOCUSOS_HOME")"
  printf '\n%b=== FocusOS System Detection ===%b\n' "${C_BOLD}${C_YELLOW}" "$C_RESET"
  printf '  Distribution    : %s (%s, family: %s)\n' "$DISTRO_NAME" "$DISTRO_ID" "$DISTRO_FAMILY"
  printf '  Package Manager : %s\n' "$PKG_MANAGER"
  printf '  Architecture    : %s\n' "$ARCH"
  printf '  Init System     : %s\n' "$INIT_SYSTEM"
  printf '  Desktop Session : %s\n' "$DESKTOP_SESSION_NAME"
  printf '  Display Server  : %s\n' "$DISPLAY_SERVER"
  printf '  Audio Server    : %s\n' "$AUDIO_SERVER"
  printf '  CPU             : %s\n' "$CPU_MODEL"
  printf '  RAM             : %s MiB\n' "$RAM_TOTAL_MB"
  printf '  Free Disk (HOME): %s MiB\n' "${disk_mb:-unknown}"
  printf '  Hardware Caps   : battery=%s backlight=%s wifi=%s bluetooth=%s\n' \
    "$HAS_BATTERY" "$HAS_BACKLIGHT" "$HAS_WIFI" "$HAS_BLUETOOTH"
}
