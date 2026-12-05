#!/usr/bin/env bash
# FocusOS — Universal Linux Workstation Installer
# Supports: Debian 13 (Trixie), Ubuntu, Mint, Pop!_OS, Arch, Manjaro, EndeavourOS, Fedora

set -Eeuo pipefail

FOCUSOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export FOCUSOS_ROOT

# shellcheck source=lib/common.sh
source "$FOCUSOS_ROOT/lib/common.sh"
# shellcheck source=lib/distro.sh
source "$FOCUSOS_ROOT/lib/distro.sh"
# shellcheck source=lib/pkg.sh
source "$FOCUSOS_ROOT/lib/pkg.sh"

trap 'log_error "Installer aborted unexpectedly at line $LINENO (exit=$?). See log: $FOCUSOS_LOG_FILE"' ERR

# Module toggles
MOD_CHECK=0
MOD_CORE=0
MOD_DESKTOP=0
MOD_TERMINAL=0
MOD_AUDIO=0
MOD_DEVELOPMENT=0
MOD_PRODUCTIVITY=0
MOD_CREATIVE=0
MOD_THEME=0
MOD_INTERACTIVE=0
MOD_UNINSTALL=0
PACKAGES_ONLY=0
CONFIG_ONLY=0

usage() {
  cat <<'EOF'
FocusOS — Universal Linux Workstation Installer

Usage: ./install.sh [MODULES...] [OPTIONS...]

Modules:
  --check           Inspect system, check dependencies, disk space, and internet
  --core            Core CLI utilities, Roboto & JetBrainsMono Nerd fonts, icons, fontconfig
  --desktop         i3, Polybar (+ i3status fallback), Rofi, Dunst, Picom, feh, xss-lock
  --terminal        Kitty, Zsh (+ plugins & theme), Bash, tmux, fzf, rg, fd, zoxide, btop, Yazi, Caja
  --audio           MPD user service + rmpc music player (PipeWire/PulseAudio)
  --development     Kickstart.nvim + C/C++/Python/JS/TS/Node.js toolchains
  --productivity    Obsidian + FocusVault, Flameshot, focus-timer (Pomodoro), PDF reader
  --creative        Kdenlive (proxy/hw-accel), Glaxnimate, Audacity
  --theme           Dynamic wallpaper & global color engine (focus-theme, focus-wallpaper)
  --packages        Run package installation only across selected modules (or --all if none)
  --all             Run all FocusOS modules (with auto-install & verification)
  --full            One-command unattended full setup (--all --allow-flatpak --yes)

Options:
  --dry-run         Preview every action without modifying the system
  --no-backup       Skip backing up existing configs (not recommended)
  --interactive     Interactively select which modules to install
  --uninstall       Restore the latest backup and remove FocusOS helper symlinks
  --packages-only   Only install system packages (skip user configuration)
  --config-only     Only deploy user configurations (skip system packages)
  --allow-flatpak   Approve Flatpak fallback for apps missing from native repos
  --allow-aur       Approve AUR package installs on Arch-based distros (never auto-installs helper)
  -y, --yes         Skip confirmation prompts
  -h, --help        Show this help message
EOF
}

parse_args() {
  if [[ $# -eq 0 ]]; then
    MOD_INTERACTIVE=1
    return 0
  fi

  local any_module=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --check)          MOD_CHECK=1; any_module=1 ;;
      --core)           MOD_CORE=1; any_module=1 ;;
      --desktop)        MOD_DESKTOP=1; any_module=1 ;;
      --terminal)       MOD_TERMINAL=1; any_module=1 ;;
      --audio)          MOD_AUDIO=1; any_module=1 ;;
      --development)    MOD_DEVELOPMENT=1; any_module=1 ;;
      --productivity)   MOD_PRODUCTIVITY=1; any_module=1 ;;
      --creative)       MOD_CREATIVE=1; any_module=1 ;;
      --theme)          MOD_THEME=1; any_module=1 ;;
      --packages)       PACKAGES_ONLY=1 ;;
      --all)
        MOD_CORE=1; MOD_DESKTOP=1; MOD_TERMINAL=1; MOD_AUDIO=1
        MOD_DEVELOPMENT=1; MOD_PRODUCTIVITY=1; MOD_CREATIVE=1; MOD_THEME=1
        any_module=1
        ;;
      --full)
        MOD_CORE=1; MOD_DESKTOP=1; MOD_TERMINAL=1; MOD_AUDIO=1
        MOD_DEVELOPMENT=1; MOD_PRODUCTIVITY=1; MOD_CREATIVE=1; MOD_THEME=1
        ALLOW_FLATPAK=1; ASSUME_YES=1
        any_module=1
        ;;
      --dry-run)        DRY_RUN=1 ;;
      --no-backup)      NO_BACKUP=1 ;;
      --interactive)    MOD_INTERACTIVE=1 ;;
      --uninstall)      MOD_UNINSTALL=1 ;;
      --packages-only)  PACKAGES_ONLY=1 ;;
      --config-only)    CONFIG_ONLY=1 ;;
      --allow-flatpak)  ALLOW_FLATPAK=1 ;;
      --allow-aur)      ALLOW_AUR=1 ;;
      -y|--yes)         ASSUME_YES=1 ;;
      -h|--help)        usage; exit 0 ;;
      *)                die "Unknown argument: $1 (use --help for usage)" ;;
    esac
    shift
  done

  if [[ "$PACKAGES_ONLY" -eq 1 && "$any_module" -eq 0 ]]; then
    MOD_CORE=1; MOD_DESKTOP=1; MOD_TERMINAL=1; MOD_AUDIO=1
    MOD_DEVELOPMENT=1; MOD_PRODUCTIVITY=1; MOD_CREATIVE=1; MOD_THEME=1
  fi
}

run_interactive_menu() {
  printf '\n%bSelect FocusOS modules to install:%b\n' "${C_BOLD}${C_YELLOW}" "$C_RESET"
  confirm "  1. Core (utilities, Roboto & JetBrainsMono Nerd fonts, icons)" && MOD_CORE=1
  confirm "  2. Desktop (i3, Polybar, Rofi, Dunst, Picom, feh, xss-lock)" && MOD_DESKTOP=1
  confirm "  3. Terminal & Files (Kitty, Zsh, Bash, tmux, fzf, rg, fd, zoxide, btop, Yazi, Caja)" && MOD_TERMINAL=1
  confirm "  4. Audio & Music (MPD user service, rmpc)" && MOD_AUDIO=1
  confirm "  5. Development (Kickstart.nvim, C/C++/Python/JS/TS toolchains)" && MOD_DEVELOPMENT=1
  confirm "  6. Productivity (Obsidian + FocusVault, Flameshot, focus-timer, PDF reader)" && MOD_PRODUCTIVITY=1
  confirm "  7. Creative (Kdenlive, Glaxnimate, Audacity)" && MOD_CREATIVE=1
  confirm "  8. Theme Engine (focus-theme, focus-wallpaper)" && MOD_THEME=1
  if confirm "  Run in --dry-run mode first?"; then
    DRY_RUN=1
  fi
}

run_system_check() {
  log_section "System Readiness Check"
  print_system_summary

  local disk_mb
  disk_mb="$(available_disk_mb "$FOCUSOS_HOME")"
  if [[ "$disk_mb" =~ ^[0-9]+$ && "$disk_mb" -lt 2048 ]]; then
    log_warn "Low disk space on $FOCUSOS_HOME (${disk_mb} MiB available; >= 2048 MiB recommended)."
  else
    log_ok "Disk space check passed (${disk_mb:-unknown} MiB available)."
  fi

  if check_internet; then
    log_ok "Internet connectivity check passed."
  else
    log_warn "No internet connectivity detected (offline config-only mode still works)."
  fi

  if [[ "$DISTRO_FAMILY" == "unsupported" ]]; then
    log_warn "Distribution '$DISTRO_ID' is not natively mapped. Use --config-only or install dependencies manually."
  else
    log_ok "Distribution family '$DISTRO_FAMILY' supported via '$PKG_MANAGER'."
  fi

  log_info "Checking installed tools:"
  local tool
  for tool in Xorg startx i3 polybar rofi dunst picom feh mpv i3lock xss-lock xclip kitty zsh tmux fzf rg fd zoxide btop yazi caja wpctl pactl pavucontrol amixer mpd mpc rmpc nvim obsidian flameshot kdenlive glaxnimate audacity ffmpeg brightnessctl playerctl acpi nmcli bluetoothctl git python3 node gcc; do
    if command -v "$tool" >/dev/null 2>&1; then
      printf '  %b[✓]%b %-14s %s\n' "$C_GREEN" "$C_RESET" "$tool" "$(command -v "$tool")"
    elif [[ -x "$FOCUSOS_LOCAL_BIN/$tool" ]]; then
      printf '  %b[✓]%b %-14s %s\n' "$C_GREEN" "$C_RESET" "$tool" "$FOCUSOS_LOCAL_BIN/$tool"
    elif [[ "$tool" == "fd" ]] && command -v fdfind >/dev/null 2>&1; then
      printf '  %b[✓]%b %-14s %s (via fdfind)\n' "$C_GREEN" "$C_RESET" "$tool" "$(command -v fdfind)"
    elif [[ "$tool" == "obsidian" ]] && obsidian_is_installed; then
      printf '  %b[✓]%b %-14s installed (Flatpak/AppImage)\n' "$C_GREEN" "$C_RESET" "$tool"
    else
      printf '  %b[ ]%b %-14s missing\n' "$C_DIM" "$C_RESET" "$tool"
    fi
  done

  log_info "Checking FocusOS scripts, wallpapers, themes, Zsh, Neovim & fonts:"
  local helper
  for helper in focus-theme focus-wallpaper focus-audio focus-timer focus-daily focus-record focus-sysinfo; do
    if [[ -x "$FOCUSOS_LOCAL_BIN/$helper" ]]; then
      printf '  %b[✓]%b %-26s %s\n' "$C_GREEN" "$C_RESET" "$helper" "$FOCUSOS_LOCAL_BIN/$helper"
    else
      printf '  %b[ ]%b %-26s missing\n' "$C_DIM" "$C_RESET" "$helper"
    fi
  done

  local wp_dir="$FOCUSOS_HOME/Pictures/Wallpapers"
  local wp_count=0
  if [[ -d "$wp_dir" ]]; then
    wp_count="$(find "$wp_dir" -maxdepth 2 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.ppm' -o -iname '*.gif' -o -iname '*.mp4' -o -iname '*.webm' \) 2>/dev/null | wc -l)"
  fi
  if [[ "$wp_count" -gt 0 ]]; then
    printf '  %b[✓]%b %-26s %d wallpaper(s) in %s\n' "$C_GREEN" "$C_RESET" "Wallpapers" "$wp_count" "$wp_dir"
  else
    printf '  %b[ ]%b %-26s missing (%s)\n' "$C_DIM" "$C_RESET" "Wallpapers" "$wp_dir"
  fi

  local theme_dir="$FOCUSOS_CONFIG_DIR/focusos/theme"
  if [[ -r "$theme_dir/colors.sh" && -r "$theme_dir/colors.json" && -r "$theme_dir/colors.lua" ]]; then
    local mode
    mode="$(cat "$theme_dir/current_mode" 2>/dev/null || echo mocha)"
    printf '  %b[✓]%b %-26s active (%s)\n' "$C_GREEN" "$C_RESET" "Dynamic Theme Engine" "$mode"
  else
    printf '  %b[ ]%b %-26s not initialized\n' "$C_DIM" "$C_RESET" "Dynamic Theme Engine"
  fi

  local plugin
  for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    if zsh_plugin_is_installed "$plugin"; then
      printf '  %b[✓]%b %-26s installed\n' "$C_GREEN" "$C_RESET" "$plugin"
    else
      printf '  %b[ ]%b %-26s missing\n' "$C_DIM" "$C_RESET" "$plugin"
    fi
  done

  if [[ -f "$FOCUSOS_CONFIG_DIR/nvim/init.lua" && -d "$FOCUSOS_HOME/.local/share/nvim/lazy/lazy.nvim" ]]; then
    printf '  %b[✓]%b %-26s installed\n' "$C_GREEN" "$C_RESET" "Kickstart.nvim (lazy.nvim)"
  elif [[ -f "$FOCUSOS_CONFIG_DIR/nvim/init.lua" ]]; then
    printf '  %b[~]%b %-26s config deployed (plugins pending)\n' "$C_YELLOW" "$C_RESET" "Kickstart.nvim (lazy.nvim)"
  else
    printf '  %b[ ]%b %-26s missing\n' "$C_DIM" "$C_RESET" "Kickstart.nvim (lazy.nvim)"
  fi

  local font_spec fam subdir
  for font_spec in "JetBrainsMono Nerd Font|JetBrainsMonoNerdFont" "Symbols Nerd Font Mono|NerdFontsSymbolsOnly"; do
    fam="${font_spec%%|*}"
    subdir="${font_spec#*|}"
    if font_is_installed "$fam" "$FOCUSOS_HOME/.local/share/fonts/$subdir"; then
      printf '  %b[✓]%b %-26s installed\n' "$C_GREEN" "$C_RESET" "$fam"
    else
      printf '  %b[ ]%b %-26s missing\n' "$C_DIM" "$C_RESET" "$fam"
    fi
  done

  local cfg_spec cfg_label cfg_path
  for cfg_spec in \
    "i3 config & shortcuts|$FOCUSOS_CONFIG_DIR/i3/config" \
    "Polybar config|$FOCUSOS_CONFIG_DIR/polybar/config.ini" \
    "Kitty config|$FOCUSOS_CONFIG_DIR/kitty/kitty.conf" \
    "Zsh FocusOS config|$FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc" \
    "Yazi config|$FOCUSOS_CONFIG_DIR/yazi/yazi.toml" \
    "rmpc config|$FOCUSOS_CONFIG_DIR/rmpc/config.ron" \
    "MPD config|$FOCUSOS_CONFIG_DIR/mpd/mpd.conf" \
    "FocusVault|$FOCUSOS_HOME/FocusVault"; do
    cfg_label="${cfg_spec%%|*}"
    cfg_path="${cfg_spec#*|}"
    if [[ -e "$cfg_path" ]]; then
      printf '  %b[✓]%b %-26s %s\n' "$C_GREEN" "$C_RESET" "$cfg_label" "$cfg_path"
    else
      printf '  %b[ ]%b %-26s missing\n' "$C_DIM" "$C_RESET" "$cfg_label"
    fi
  done
}

verify_selected_modules() {
  log_section "Post-Install Verification & Auto-Retry"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    if [[ "$MOD_CORE" -eq 1 ]]; then
      verify_or_install_tool "curl"    "core_utils" || true
      verify_or_install_tool "unzip"   "core_utils" || true
      verify_or_install_tool "jq"      "core_utils" || true
      verify_or_install_tool "python3" "python_pil" || true
      ensure_nerd_fonts
    fi

    if [[ "$MOD_DESKTOP" -eq 1 ]]; then
      verify_or_install_tool "i3"       "i3"       || true
      verify_or_install_tool "polybar"  "polybar"  || true
      verify_or_install_tool "rofi"     "rofi"     || true
      verify_or_install_tool "dunst"    "dunst"    || true
      verify_or_install_tool "picom"    "picom"    || true
      verify_or_install_tool "feh"      "feh"      || true
      verify_or_install_tool "mpv"      "mpv"      || true
      verify_or_install_tool "i3lock"   "i3lock"   || true
      verify_or_install_tool "xss-lock" "xss_lock" || true
      verify_or_install_tool "xclip"    "xclip"    || true
    fi

    if [[ "$MOD_TERMINAL" -eq 1 ]]; then
      verify_or_install_tool "kitty"     "kitty"   || true
      verify_or_install_tool "zsh"       "zsh"     || true
      verify_or_install_tool "tmux"      "tmux"    || true
      verify_or_install_tool "fzf"       "fzf"     || true
      verify_or_install_tool "rg"        "ripgrep" || true
      verify_or_install_tool "fd|fdfind" "fd"      || true
      verify_or_install_tool "zoxide"    "zoxide"  || true
      verify_or_install_tool "btop"      "btop"    || true
      verify_or_install_tool "caja"      "caja"    || true
      ensure_yazi || true
      ensure_nerd_fonts
      ensure_zsh_plugin "zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions.git" || true
      ensure_zsh_plugin "zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting.git" || true
    fi

    if [[ "$MOD_AUDIO" -eq 1 ]]; then
      verify_or_install_tool "pactl"       "pipewire_tools" || true
      verify_or_install_tool "wpctl"       "pipewire_tools" || true
      verify_or_install_tool "pavucontrol" "pipewire_tools" || true
      verify_or_install_tool "amixer"      "pipewire_tools" || true
      verify_or_install_tool "mpd"         "mpd"            || true
      verify_or_install_tool "mpc"         "mpd"            || true
      ensure_rmpc || true
    fi

    if [[ "$MOD_DEVELOPMENT" -eq 1 ]]; then
      verify_or_install_tool "nvim"    "neovim" || true
      verify_or_install_tool "git"     "git"    || true
      verify_or_install_tool "gcc"     "gcc"    || true
      verify_or_install_tool "cmake"   "cmake"  || true
      verify_or_install_tool "make"    "make"   || true
      verify_or_install_tool "python3" "python" || true
      verify_or_install_tool "node"    "nodejs" || true
    fi

    if [[ "$MOD_PRODUCTIVITY" -eq 1 ]]; then
      ensure_obsidian || true
      verify_or_install_tool "flameshot" "flameshot" || true
    fi

    if [[ "$MOD_CREATIVE" -eq 1 ]]; then
      verify_or_install_tool "kdenlive" "kdenlive" || true
      verify_or_install_tool "audacity" "audacity" || true
      verify_or_install_tool "ffmpeg"   "kdenlive" || true
    fi
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 && "$DRY_RUN" -ne 1 ]]; then
    local cfg
    if [[ "$MOD_DESKTOP" -eq 1 ]]; then
      for cfg in \
        "$FOCUSOS_CONFIG_DIR/i3/config" \
        "$FOCUSOS_CONFIG_DIR/polybar/config.ini" \
        "$FOCUSOS_LOCAL_BIN/focus-record"; do
        if [[ -r "$cfg" ]]; then
          log_ok "Verified config: $cfg"
        else
          log_error "Missing expected config after install: $cfg"
          REPORT_FAILED+=("config:$cfg")
        fi
      done
      # Ensure bundled wallpapers are present
      if ! find "$FOCUSOS_HOME/Pictures/Wallpapers" -maxdepth 2 -type f 2>/dev/null | grep -q .; then
        mkdir -p "$FOCUSOS_HOME/Pictures/Wallpapers"
        cp -n "$FOCUSOS_ROOT/wallpapers/"* "$FOCUSOS_HOME/Pictures/Wallpapers/" 2>/dev/null || true
      fi
      log_ok "Verified wallpapers in $FOCUSOS_HOME/Pictures/Wallpapers"
    fi

    if [[ "$MOD_TERMINAL" -eq 1 ]]; then
      for cfg in \
        "$FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc" \
        "$FOCUSOS_CONFIG_DIR/kitty/kitty.conf" \
        "$FOCUSOS_CONFIG_DIR/yazi/yazi.toml" \
        "$FOCUSOS_HOME/.zshrc"; do
        if [[ -r "$cfg" ]]; then
          log_ok "Verified config: $cfg"
        else
          log_error "Missing expected config after install: $cfg"
          REPORT_FAILED+=("config:$cfg")
        fi
      done
    fi

    if [[ "$MOD_AUDIO" -eq 1 ]]; then
      for cfg in \
        "$FOCUSOS_LOCAL_BIN/focus-audio" \
        "$FOCUSOS_CONFIG_DIR/mpd/mpd.conf" \
        "$FOCUSOS_CONFIG_DIR/rmpc/config.ron"; do
        if [[ -r "$cfg" ]]; then
          log_ok "Verified config: $cfg"
        else
          log_error "Missing expected config after install: $cfg"
          REPORT_FAILED+=("config:$cfg")
        fi
      done
    fi

    if [[ "$MOD_DEVELOPMENT" -eq 1 ]]; then
      if [[ -r "$FOCUSOS_CONFIG_DIR/nvim/init.lua" ]]; then
        log_ok "Verified config: $FOCUSOS_CONFIG_DIR/nvim/init.lua"
      else
        log_error "Missing expected config after install: $FOCUSOS_CONFIG_DIR/nvim/init.lua"
        REPORT_FAILED+=("config:$FOCUSOS_CONFIG_DIR/nvim/init.lua")
      fi
    fi

    if [[ "$MOD_THEME" -eq 1 ]]; then
      local theme_dir="$FOCUSOS_CONFIG_DIR/focusos/theme"
      if [[ ! -r "$theme_dir/colors.sh" || ! -r "$theme_dir/colors.json" ]] && [[ -x "$FOCUSOS_LOCAL_BIN/focus-theme" ]]; then
        FOCUSOS_HOME="$FOCUSOS_HOME" FOCUSOS_CONFIG_DIR="$FOCUSOS_CONFIG_DIR" \
          "$FOCUSOS_LOCAL_BIN/focus-theme" mocha --no-reload || true
      fi
      for cfg in \
        "$FOCUSOS_LOCAL_BIN/focus-theme" \
        "$FOCUSOS_LOCAL_BIN/focus-wallpaper" \
        "$theme_dir/colors.sh" \
        "$theme_dir/colors.json" \
        "$theme_dir/colors.lua"; do
        if [[ -r "$cfg" ]]; then
          log_ok "Verified theme file: $cfg"
        else
          log_error "Missing expected theme file: $cfg"
          REPORT_FAILED+=("theme:$cfg")
        fi
      done
    fi
  fi
}

run_uninstall() {
  log_section "FocusOS Uninstall & Rollback"
  log_info "This restores your most recent backed-up configs and removes FocusOS scripts from $FOCUSOS_LOCAL_BIN."
  log_info "Personal files, Music, FocusVault, and installed system packages are NEVER deleted."

  if ! confirm "Proceed with FocusOS config rollback?"; then
    log_info "Uninstall cancelled."
    return 0
  fi

  rollback_backup || true

  local bin
  for bin in focus-theme focus-wallpaper focus-audio focus-timer focus-sysinfo focus-record focus-daily; do
    if [[ -e "$FOCUSOS_LOCAL_BIN/$bin" || -L "$FOCUSOS_LOCAL_BIN/$bin" ]]; then
      run_cmd rm -f "$FOCUSOS_LOCAL_BIN/$bin"
      log_ok "Removed $FOCUSOS_LOCAL_BIN/$bin"
    fi
  done
}

print_installation_summary() {
  printf '\n%b=== Planned FocusOS Actions ===%b\n' "${C_BOLD}${C_YELLOW}" "$C_RESET"
  printf '  Mode            : %s (packages=%s, configs=%s)\n' \
    "$([[ "$DRY_RUN" -eq 1 ]] && echo "DRY-RUN" || echo "APPLY")" \
    "$([[ "$CONFIG_ONLY" -eq 1 ]] && echo "skip" || echo "install")" \
    "$([[ "$PACKAGES_ONLY" -eq 1 ]] && echo "skip" || echo "deploy")"
  printf '  Backup          : %s\n' "$([[ "$NO_BACKUP" -eq 1 ]] && echo "DISABLED" || echo "$FOCUSOS_BACKUP_DIR")"
  printf '  Selected Modules:'
  [[ "$MOD_CORE" -eq 1 ]] && printf ' core'
  [[ "$MOD_DESKTOP" -eq 1 ]] && printf ' desktop'
  [[ "$MOD_TERMINAL" -eq 1 ]] && printf ' terminal'
  [[ "$MOD_AUDIO" -eq 1 ]] && printf ' audio'
  [[ "$MOD_DEVELOPMENT" -eq 1 ]] && printf ' development'
  [[ "$MOD_PRODUCTIVITY" -eq 1 ]] && printf ' productivity'
  [[ "$MOD_CREATIVE" -eq 1 ]] && printf ' creative'
  [[ "$MOD_THEME" -eq 1 ]] && printf ' theme'
  printf '\n'
}

generate_report() {
  local report_file="$FOCUSOS_LOG_DIR/report-${FOCUSOS_TIMESTAMP}.txt"
  {
    printf 'FocusOS Installation Report (%s)\n' "$FOCUSOS_TIMESTAMP"
    printf '========================================\n'
    printf 'Distribution : %s (%s / %s)\n' "$DISTRO_NAME" "$DISTRO_FAMILY" "$PKG_MANAGER"
    printf 'Dry-run      : %s\n' "$DRY_RUN"
    printf 'Log file     : %s\n' "$FOCUSOS_LOG_FILE"
    printf 'Backup dir   : %s\n\n' "$FOCUSOS_BACKUP_DIR"

    printf 'Installed packages (%d):\n' "${#REPORT_INSTALLED[@]}"
    for item in "${REPORT_INSTALLED[@]}"; do printf '  + %s\n' "$item"; done

    printf '\nConfigured items (%d):\n' "${#REPORT_CONFIGURED[@]}"
    for item in "${REPORT_CONFIGURED[@]}"; do printf '  * %s\n' "$item"; done

    printf '\nBacked up items (%d):\n' "${#REPORT_BACKED_UP[@]}"
    for item in "${REPORT_BACKED_UP[@]}"; do printf '  ~ %s\n' "$item"; done

    printf '\nSkipped items (%d):\n' "${#REPORT_SKIPPED[@]}"
    for item in "${REPORT_SKIPPED[@]}"; do printf '  - %s\n' "$item"; done

    printf '\nFailed items (%d):\n' "${#REPORT_FAILED[@]}"
    for item in "${REPORT_FAILED[@]}"; do printf '  ! %s\n' "$item"; done

    printf '\nRollback:\n  ./install.sh --uninstall\n'
    printf 'Return to MATE / previous desktop:\n  Log out of i3 and choose your previous session in the display manager.\n'
  } > "$report_file"

  log_section "Installation Report"
  printf '  Installed  : %d\n' "${#REPORT_INSTALLED[@]}"
  printf '  Configured : %d\n' "${#REPORT_CONFIGURED[@]}"
  printf '  Backed up  : %d\n' "${#REPORT_BACKED_UP[@]}"
  printf '  Skipped    : %d\n' "${#REPORT_SKIPPED[@]}"
  printf '  Failed     : %d\n' "${#REPORT_FAILED[@]}"
  printf '  Full report: %s\n' "$report_file"
  printf '  Rollback   : ./install.sh --uninstall\n'
}

main() {
  check_not_root
  case ":$PATH:" in
    *":$FOCUSOS_LOCAL_BIN:"*) ;;
    *) export PATH="$FOCUSOS_LOCAL_BIN:$PATH" ;;
  esac
  init_logging
  parse_args "$@"
  detect_system
  load_package_map || true

  if [[ "$MOD_UNINSTALL" -eq 1 ]]; then
    run_uninstall
    exit 0
  fi

  if [[ "$MOD_CHECK" -eq 1 ]]; then
    run_system_check
    exit 0
  fi

  print_system_summary

  if [[ "$MOD_INTERACTIVE" -eq 1 ]]; then
    run_interactive_menu
  fi

  if [[ "$MOD_CORE" -eq 0 && "$MOD_DESKTOP" -eq 0 && "$MOD_TERMINAL" -eq 0 && \
        "$MOD_AUDIO" -eq 0 && "$MOD_DEVELOPMENT" -eq 0 && "$MOD_PRODUCTIVITY" -eq 0 && \
        "$MOD_CREATIVE" -eq 0 && "$MOD_THEME" -eq 0 ]]; then
    log_warn "No modules selected. Use --help to see available options."
    exit 0
  fi

  print_installation_summary

  if ! confirm "Proceed with FocusOS installation?"; then
    log_info "Installation cancelled by user."
    exit 0
  fi

  export PACKAGES_ONLY CONFIG_ONLY

  [[ "$MOD_CORE" -eq 1 ]]         && source "$FOCUSOS_ROOT/setup/core.sh"         && setup_core
  [[ "$MOD_DESKTOP" -eq 1 ]]      && source "$FOCUSOS_ROOT/setup/desktop.sh"      && setup_desktop
  [[ "$MOD_TERMINAL" -eq 1 ]]     && source "$FOCUSOS_ROOT/setup/terminal.sh"     && setup_terminal
  [[ "$MOD_AUDIO" -eq 1 ]]        && source "$FOCUSOS_ROOT/setup/audio.sh"        && setup_audio
  [[ "$MOD_DEVELOPMENT" -eq 1 ]]  && source "$FOCUSOS_ROOT/setup/development.sh"  && setup_development
  [[ "$MOD_PRODUCTIVITY" -eq 1 ]] && source "$FOCUSOS_ROOT/setup/productivity.sh" && setup_productivity
  [[ "$MOD_CREATIVE" -eq 1 ]]     && source "$FOCUSOS_ROOT/setup/creative.sh"     && setup_creative
  [[ "$MOD_THEME" -eq 1 ]]        && source "$FOCUSOS_ROOT/setup/theme.sh"        && setup_theme

  verify_selected_modules
  generate_report
}

main "$@"
