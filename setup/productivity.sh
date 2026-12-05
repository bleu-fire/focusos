#!/usr/bin/env bash
# FocusOS Module: Productivity (Obsidian + FocusVault, Flameshot, focus-timer, PDF reader)

setup_productivity() {
  log_section "Module: Productivity (Obsidian, FocusVault, Flameshot, Timer)"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      flameshot \
      pdf_reader
    ensure_obsidian || true
    verify_or_install_tool "flameshot" "flameshot" || true
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    # Deploy focus-timer (lightweight Pomodoro CLI, zero background daemon)
    deploy_file \
      "$FOCUSOS_ROOT/scripts/focus-timer" \
      "$FOCUSOS_LOCAL_BIN/focus-timer" \
      "0755"

    # Deploy focus-daily (Obsidian-synced daily note & todo manager)
    deploy_file \
      "$FOCUSOS_ROOT/scripts/focus-daily" \
      "$FOCUSOS_LOCAL_BIN/focus-daily" \
      "0755"

    # Deploy Flameshot config (expand ~ to real HOME because Qt QSettings does not expand ~)
    local flameshot_tmp
    flameshot_tmp="$(mktemp)"
    sed "s|^savePath=~/|savePath=${FOCUSOS_HOME}/|" \
      "$FOCUSOS_ROOT/configs/flameshot/flameshot.ini" > "$flameshot_tmp"
    deploy_file \
      "$flameshot_tmp" \
      "$FOCUSOS_CONFIG_DIR/flameshot/flameshot.ini"
    rm -f "$flameshot_tmp"

    # Deploy Obsidian user flags (fixes Electron X11/Wayland mismatch on i3)
    deploy_file \
      "$FOCUSOS_ROOT/configs/obsidian/user-flags.conf" \
      "$FOCUSOS_CONFIG_DIR/obsidian/user-flags.conf"

    # Create FocusVault non-destructively (never overwrite user notes!)
    local vault_dir="$FOCUSOS_HOME/FocusVault"
    local subdirs=(
      "00-Inbox"
      "01-Daily"
      "02-Projects"
      "03-Learning"
      "04-Programming"
      "05-Content-Creation"
      "06-Resources"
      "07-Archive"
      "Templates"
    )

    if [[ "$DRY_RUN" -eq 1 ]]; then
      log_info "[DRY-RUN] Would create FocusVault structure at $vault_dir"
    else
      local d
      for d in "${subdirs[@]}"; do
        mkdir -p "$vault_dir/$d"
      done
      # Copy templates only if they do not already exist (never overwrite user edits)
      local tpl base
      for tpl in "$FOCUSOS_ROOT/vault/Templates/"*.md; do
        [[ -f "$tpl" ]] || continue
        base="$(basename "$tpl")"
        if [[ ! -f "$vault_dir/Templates/$base" ]]; then
          cp "$tpl" "$vault_dir/Templates/$base"
          log_ok "Created template $vault_dir/Templates/$base"
        else
          log_info "Preserved existing template $vault_dir/Templates/$base"
        fi
      done
      # Copy README/Welcome note if absent
      if [[ ! -f "$vault_dir/README.md" && -f "$FOCUSOS_ROOT/vault/README.md" ]]; then
        cp "$FOCUSOS_ROOT/vault/README.md" "$vault_dir/README.md"
      fi
      # Deploy FocusOS Obsidian CSS snippet
      mkdir -p "$vault_dir/.obsidian/snippets"
      deploy_file \
        "$FOCUSOS_ROOT/themes/templates/obsidian-focusos.css" \
        "$vault_dir/.obsidian/snippets/focusos-theme.css"
      REPORT_CONFIGURED+=("$vault_dir")
    fi
  fi
}
