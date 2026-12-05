#!/usr/bin/env bash
# FocusOS Module: Desktop Environment (i3, Polybar + i3status fallback, Rofi, Dunst, Picom, feh, xss-lock)

setup_desktop() {
  log_section "Module: Desktop Environment (i3 / X11)"
  log_info "Existing desktop environments (e.g., MATE, Sway, GNOME) are preserved untouched."

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      xorg \
      i3 \
      polybar \
      rofi \
      dunst \
      picom \
      feh \
      mpv \
      xss_lock \
      i3lock \
      brightnessctl \
      playerctl \
      acpi \
      upower \
      networkmanager \
      bluez \
      pipewire_tools \
      xclip \
      clipboard_mgr \
      screen_recorder
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    deploy_dir "$FOCUSOS_ROOT/configs/i3"      "$FOCUSOS_CONFIG_DIR/i3"
    deploy_dir "$FOCUSOS_ROOT/configs/polybar" "$FOCUSOS_CONFIG_DIR/polybar"
    deploy_dir "$FOCUSOS_ROOT/configs/rofi"    "$FOCUSOS_CONFIG_DIR/rofi"
    deploy_dir "$FOCUSOS_ROOT/configs/dunst"   "$FOCUSOS_CONFIG_DIR/dunst"
    deploy_dir "$FOCUSOS_ROOT/configs/picom"   "$FOCUSOS_CONFIG_DIR/picom"

    # Deploy Polybar helper scripts
    deploy_dir "$FOCUSOS_ROOT/scripts/polybar" "$FOCUSOS_CONFIG_DIR/polybar/scripts"

    # Deploy screen recorder toggle helper
    deploy_file \
      "$FOCUSOS_ROOT/scripts/focus-record" \
      "$FOCUSOS_LOCAL_BIN/focus-record" \
      0755

    # Ensure Pictures/Wallpapers and bundled FocusOS wallpapers exist
    if [[ "$DRY_RUN" -eq 1 ]]; then
      log_info "[DRY-RUN] Would create $FOCUSOS_HOME/Pictures/Wallpapers and copy FocusOS wallpapers"
    else
      mkdir -p "$FOCUSOS_HOME/Pictures/Wallpapers" "$FOCUSOS_HOME/Pictures/Screenshots"
      local wp
      for wp in "$FOCUSOS_ROOT/wallpapers/"*; do
        [[ -f "$wp" ]] || continue
        cp -n "$wp" "$FOCUSOS_HOME/Pictures/Wallpapers/" 2>/dev/null || true
      done
    fi

    # GTK 3.0 dark theme + Papirus icons + Bibata cursor (preserves MATE settings)
    deploy_file \
      "$FOCUSOS_ROOT/configs/gtk/settings.ini" \
      "$FOCUSOS_CONFIG_DIR/gtk-3.0/settings.ini"

    # Create ~/.xinitrc for startx / X11 fallback only if missing (never overwrite existing)
    if [[ ! -e "$FOCUSOS_HOME/.xinitrc" ]]; then
      if [[ "$DRY_RUN" -eq 1 ]]; then
        log_info "[DRY-RUN] Would create $FOCUSOS_HOME/.xinitrc (exec i3)"
      else
        cat > "$FOCUSOS_HOME/.xinitrc" <<'EOF'
#!/bin/sh
if [ -d /etc/X11/xinit/xinitrc.d ]; then
  for f in /etc/X11/xinit/xinitrc.d/?*.sh; do
    [ -x "$f" ] && . "$f"
  done
  unset f
fi
exec i3
EOF
        chmod +x "$FOCUSOS_HOME/.xinitrc"
        log_ok "Created $FOCUSOS_HOME/.xinitrc"
        REPORT_CONFIGURED+=("$FOCUSOS_HOME/.xinitrc")
      fi
    fi

    # Validate deployed i3 config & reload live i3 session if running
    if [[ "$DRY_RUN" -ne 1 ]] && command -v i3 >/dev/null 2>&1 && [[ -f "$FOCUSOS_CONFIG_DIR/i3/config" ]]; then
      if i3 -C -c "$FOCUSOS_CONFIG_DIR/i3/config" >/dev/null 2>&1; then
        log_ok "Verified i3 configuration syntax: $FOCUSOS_CONFIG_DIR/i3/config"
      else
        log_warn "i3 config validation reported a warning for $FOCUSOS_CONFIG_DIR/i3/config"
      fi
    fi
    if [[ "$DRY_RUN" -ne 1 && "$FOCUSOS_HOME" == "$HOME" && -n "${DISPLAY:-}" ]] && command -v i3-msg >/dev/null 2>&1; then
      if i3-msg reload >/dev/null 2>&1; then
        log_ok "Reloaded live i3 window manager shortcuts & config"
      fi
    fi
  fi
}
