#!/usr/bin/env bash
# FocusOS Module: Core utilities, fonts, icons, fontconfig, and sysinfo helper

setup_core() {
  log_section "Module: Core Utilities & Typography"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      core_utils \
      fonts_roboto \
      fonts_jetbrains \
      fonts_symbols \
      papirus_icons \
      bibata_cursor \
      python_pil

    ensure_nerd_fonts
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    deploy_file \
      "$FOCUSOS_ROOT/configs/fontconfig/fonts.conf" \
      "$FOCUSOS_CONFIG_DIR/fontconfig/fonts.conf"

    deploy_file \
      "$FOCUSOS_ROOT/scripts/focus-sysinfo" \
      "$FOCUSOS_LOCAL_BIN/focus-sysinfo" \
      "0755"

    if [[ "$DRY_RUN" -ne 1 ]] && command -v fc-cache >/dev/null 2>&1; then
      fc-cache -f >/dev/null 2>&1 || true
      log_ok "Refreshed font cache."
    fi
  fi
}
