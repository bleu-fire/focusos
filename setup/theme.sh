#!/usr/bin/env bash
# FocusOS Module: Dynamic Wallpaper & Global Color Engine

setup_theme() {
  log_section "Module: Dynamic Wallpaper & Global Theme Engine"

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    local theme_dir="$FOCUSOS_CONFIG_DIR/focusos/theme"
    deploy_dir "$FOCUSOS_ROOT/themes/palettes"  "$theme_dir/palettes"
    deploy_dir "$FOCUSOS_ROOT/themes/templates" "$theme_dir/templates"

    deploy_file "$FOCUSOS_ROOT/scripts/focus-theme"     "$FOCUSOS_LOCAL_BIN/focus-theme"     "0755"
    deploy_file "$FOCUSOS_ROOT/scripts/focus-wallpaper" "$FOCUSOS_LOCAL_BIN/focus-wallpaper" "0755"
    deploy_file "$FOCUSOS_ROOT/scripts/focus-palette.py" "$theme_dir/focus-palette.py"       "0755"

    local active_mode="mocha"
    if [[ -f "$theme_dir/current_mode" ]]; then
      active_mode="$(tr -d '[:space:]' < "$theme_dir/current_mode")"
      [[ -z "$active_mode" ]] && active_mode="mocha"
    fi

    if [[ "$DRY_RUN" -eq 1 ]]; then
      log_info "[DRY-RUN] Would initialize FocusOS palette via focus-theme $active_mode"
    else
      FOCUSOS_HOME="$FOCUSOS_HOME" FOCUSOS_CONFIG_DIR="$FOCUSOS_CONFIG_DIR" \
        "$FOCUSOS_LOCAL_BIN/focus-theme" "$active_mode" --no-reload || true
    fi
  fi
}
