#!/usr/bin/env bash
# FocusOS Module: Terminal & File Management (Kitty, Zsh, Bash, tmux, fzf, rg, fd, zoxide, btop, Yazi, Caja)

setup_terminal() {
  log_section "Module: Terminal & File Management"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      kitty \
      zsh \
      tmux \
      fzf \
      ripgrep \
      fd \
      zoxide \
      btop \
      yazi \
      yazi_previews \
      caja
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    deploy_dir "$FOCUSOS_ROOT/configs/kitty" "$FOCUSOS_CONFIG_DIR/kitty"
    deploy_dir "$FOCUSOS_ROOT/configs/tmux"  "$FOCUSOS_CONFIG_DIR/tmux"
    deploy_dir "$FOCUSOS_ROOT/configs/yazi"  "$FOCUSOS_CONFIG_DIR/yazi"
    deploy_file "$FOCUSOS_ROOT/configs/bash/focusos.bashrc" "$FOCUSOS_CONFIG_DIR/focusos/focusos.bashrc"
    deploy_file "$FOCUSOS_ROOT/configs/zsh/focusos.zshrc"   "$FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc"

    # Source FocusOS bashrc cleanly via a managed block in ~/.bashrc
    ensure_managed_block "$FOCUSOS_HOME/.bashrc" "BASHRC" \
      '[[ -r "$HOME/.config/focusos/focusos.bashrc" ]] && source "$HOME/.config/focusos/focusos.bashrc"'

    # Source FocusOS zshrc cleanly via a managed block in ~/.zshrc
    ensure_managed_block "$FOCUSOS_HOME/.zshrc" "ZSHRC" \
      '[[ -r "$HOME/.config/focusos/focusos.zshrc" ]] && source "$HOME/.config/focusos/focusos.zshrc"'

    # Provide Debian's fdfind -> fd user-local symlink if needed
    if [[ "$DRY_RUN" -ne 1 ]] && command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
      mkdir -p "$FOCUSOS_LOCAL_BIN"
      ln -sf "$(command -v fdfind)" "$FOCUSOS_LOCAL_BIN/fd"
      log_ok "Linked fdfind -> $FOCUSOS_LOCAL_BIN/fd"
    fi
  fi
}
