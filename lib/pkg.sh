#!/usr/bin/env bash
# FocusOS Cross-Distribution Package Abstraction Layer

if [[ -n "${_FOCUSOS_PKG_LOADED:-}" ]]; then
  return 0
fi
readonly _FOCUSOS_PKG_LOADED=1

declare -gA FOCUSOS_PKG_MAP=()
declare -gA FOCUSOS_VERIFIED_ITEMS=()
FOCUSOS_PKG_UPDATED=0
PACMAN_LOCK_FILE="${PACMAN_LOCK_FILE:-/var/lib/pacman/db.lck}"
PACMAN_LOCK_TIMEOUT="${PACMAN_LOCK_TIMEOUT:-30}"

pacman_lock_is_held() {
  if pgrep -x pacman >/dev/null 2>&1 || pgrep -x pamac >/dev/null 2>&1 || pgrep -x pamac-daemon >/dev/null 2>&1 || pgrep -x paru >/dev/null 2>&1 || pgrep -x yay >/dev/null 2>&1; then
    return 0
  fi
  if command -v fuser >/dev/null 2>&1 && sudo fuser "$PACMAN_LOCK_FILE" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

pacman_wait_for_lock() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  if [[ ! -e "$PACMAN_LOCK_FILE" ]]; then
    return 0
  fi

  # If no process holds the lock, wait briefly then clean up stale lock immediately
  if ! pacman_lock_is_held; then
    sleep 2
    if [[ -e "$PACMAN_LOCK_FILE" ]] && ! pacman_lock_is_held; then
      log_warn "Removing stale pacman lock file: $PACMAN_LOCK_FILE"
      sudo rm -f "$PACMAN_LOCK_FILE"
      return 0
    fi
  fi

  log_info "Waiting for active pacman/pamac database lock ($PACMAN_LOCK_FILE)..."
  local waited=0
  while [[ -e "$PACMAN_LOCK_FILE" && "$waited" -lt "$PACMAN_LOCK_TIMEOUT" ]]; do
    if ! pacman_lock_is_held; then
      break
    fi
    sleep 1
    waited=$((waited + 1))
  done

  if [[ ! -e "$PACMAN_LOCK_FILE" ]]; then
    log_info "Pacman database lock released after ${waited}s."
    return 0
  fi

  if pacman_lock_is_held; then
    log_warn "Pacman database is still locked by an active process after ${PACMAN_LOCK_TIMEOUT}s."
    return 1
  fi

  log_warn "Removing stale pacman lock file: $PACMAN_LOCK_FILE"
  sudo rm -f "$PACMAN_LOCK_FILE"
}

pacman_run_with_retry() {
  local max_attempts=3
  local attempt=1
  local rc=0

  while [[ "$attempt" -le "$max_attempts" ]]; do
    pacman_wait_for_lock || true
    rc=0
    "$@" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
      return 0
    fi

    if [[ -e "$PACMAN_LOCK_FILE" ]]; then
      log_warn "Pacman command failed while lock file present (attempt ${attempt}/${max_attempts}); retrying..."
      attempt=$((attempt + 1))
      sleep 1
      continue
    fi

    if [[ "$attempt" -lt "$max_attempts" ]]; then
      log_warn "Pacman command failed (exit=${rc}, attempt ${attempt}/${max_attempts}); retrying in 2s..."
      attempt=$((attempt + 1))
      sleep 2
      continue
    fi

    return "$rc"
  done

  return "$rc"
}

# Repair interrupted Debian/Ubuntu dpkg/apt state and retry safely
apt_repair_db() {
  if [[ "$DRY_RUN" -eq 1 || "$PKG_MANAGER" != "apt" ]]; then
    return 0
  fi
  log_warn "Attempting Debian apt/dpkg database repair (dpkg --configure -a && apt-get -f install)..."
  require_sudo
  sudo DEBIAN_FRONTEND=noninteractive dpkg --configure -a || true
  sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -f -y || true
  sudo apt-get -o DPkg::Lock::Timeout=60 update -qq || true
}

apt_run_with_retry() {
  local rc=0
  "$@" || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    return 0
  fi
  apt_repair_db
  rc=0
  "$@" || rc=$?
  return "$rc"
}

load_package_map() {
  FOCUSOS_PKG_MAP=()
  local map_file="$FOCUSOS_ROOT/packages/${DISTRO_FAMILY}.conf"
  if [[ ! -r "$map_file" ]]; then
    log_warn "No package mapping found for family '$DISTRO_FAMILY' ($map_file)"
    return 1
  fi

  local line key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    # Trim leading/trailing whitespace
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -z "$line" ]] && continue
    key="${line%%=*}"
    val="${line#*=}"
    FOCUSOS_PKG_MAP["$key"]="$val"
  done < "$map_file"
}

resolve_package() {
  local key="$1"
  printf '%s' "${FOCUSOS_PKG_MAP[$key]:-}"
}

pkg_refresh_index() {
  if [[ "$FOCUSOS_PKG_UPDATED" -eq 1 ]]; then
    return 0
  fi
  require_sudo
  case "$PKG_MANAGER" in
    apt)    apt_run_with_retry run_cmd sudo apt-get -o DPkg::Lock::Timeout=60 update -qq ;;
    pacman) pacman_run_with_retry run_cmd sudo pacman -Sy --noconfirm ;;
    dnf)    run_cmd sudo dnf makecache -q ;;
    *)
      log_warn "Unsupported package manager '$PKG_MANAGER'; skipping index refresh."
      return 1
      ;;
  esac
  FOCUSOS_PKG_UPDATED=1
}

pkg_is_installed_native() {
  local pkg="$1"
  case "$PKG_MANAGER" in
    apt)    dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed" ;;
    pacman) pacman -Qq "$pkg" >/dev/null 2>&1 ;;
    dnf)    rpm -q "$pkg" >/dev/null 2>&1 ;;
    *)      return 1 ;;
  esac
}

pkg_is_available_native() {
  local pkg="$1"
  case "$PKG_MANAGER" in
    apt)    apt-cache show "$pkg" >/dev/null 2>&1 ;;
    pacman) pacman -Si "$pkg" >/dev/null 2>&1 ;;
    dnf)    dnf info "$pkg" >/dev/null 2>&1 ;;
    *)      return 1 ;;
  esac
}

pkg_install_native() {
  local pkg="$1"
  if pkg_is_installed_native "$pkg"; then
    log_info "Already installed: $pkg"
    REPORT_SKIPPED+=("$pkg (installed)")
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install native package ($PKG_MANAGER): $pkg"
    REPORT_INSTALLED+=("$pkg (dry-run)")
    return 0
  fi

  if ! pkg_is_available_native "$pkg"; then
    log_warn "Package '$pkg' not found in $PKG_MANAGER repositories."
    REPORT_FAILED+=("$pkg (not in repo)")
    return 1
  fi

  pkg_refresh_index
  local rc=0
  case "$PKG_MANAGER" in
    apt)    apt_run_with_retry sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y --no-install-recommends "$pkg" || rc=$? ;;
    pacman) pacman_run_with_retry sudo pacman -S --needed --noconfirm "$pkg" || rc=$? ;;
    dnf)    sudo dnf install -y "$pkg" || rc=$? ;;
    *)      rc=1 ;;
  esac

  if [[ "$rc" -eq 0 ]] && pkg_is_installed_native "$pkg"; then
    log_ok "Installed $pkg"
    REPORT_INSTALLED+=("$pkg")
    return 0
  else
    log_error "Failed to install $pkg (exit=$rc)"
    REPORT_FAILED+=("$pkg")
    return 1
  fi
}

# Install a batch of native packages in a single transaction (avoids repeated db.lck / dpkg lock churn)
pkg_install_native_batch() {
  local pkgs=("$@")
  [[ "${#pkgs[@]}" -eq 0 ]] && return 0

  if [[ "$DRY_RUN" -eq 1 ]]; then
    local p
    for p in "${pkgs[@]}"; do
      log_info "[DRY-RUN] Would install native package ($PKG_MANAGER): $p"
      REPORT_INSTALLED+=("$p (dry-run)")
    done
    return 0
  fi

  pkg_refresh_index
  log_info "Installing ${#pkgs[@]} package(s) in one transaction ($PKG_MANAGER): ${pkgs[*]}"

  local rc=0
  case "$PKG_MANAGER" in
    apt)    apt_run_with_retry sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y --no-install-recommends "${pkgs[@]}" || rc=$? ;;
    pacman) pacman_run_with_retry sudo pacman -S --needed --noconfirm "${pkgs[@]}" || rc=$? ;;
    dnf)    sudo dnf install -y "${pkgs[@]}" || rc=$? ;;
    *)      rc=1 ;;
  esac

  local p
  if [[ "$rc" -eq 0 ]]; then
    for p in "${pkgs[@]}"; do
      if pkg_is_installed_native "$p"; then
        log_ok "Installed $p"
        REPORT_INSTALLED+=("$p")
      else
        log_error "Package missing after batch install: $p"
        REPORT_FAILED+=("$p")
      fi
    done
    return 0
  fi

  log_warn "Batch install exited $rc; falling back to per-package install for remaining items..."
  for p in "${pkgs[@]}"; do
    pkg_install_native "$p" || true
  done
}

pkg_install_flatpak() {
  local app_id="$1"
  if [[ "$ALLOW_FLATPAK" -ne 1 ]]; then
    log_warn "Flatpak fallback '$app_id' skipped (re-run with --allow-flatpak or install manually)."
    REPORT_SKIPPED+=("flatpak:$app_id (opt-in required)")
    return 0
  fi
  if ! command -v flatpak >/dev/null 2>&1; then
    pkg_install_native "flatpak" || return 1
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install Flatpak: $app_id"
    REPORT_INSTALLED+=("flatpak:$app_id (dry-run)")
    return 0
  fi
  if flatpak info "$app_id" >/dev/null 2>&1; then
    log_info "Already installed (Flatpak): $app_id"
    REPORT_SKIPPED+=("flatpak:$app_id")
    return 0
  fi
  flatpak remote-add --if-not-exists --user flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  if flatpak install --user -y flathub "$app_id"; then
    log_ok "Installed Flatpak $app_id"
    REPORT_INSTALLED+=("flatpak:$app_id")
  else
    log_error "Failed to install Flatpak $app_id"
    REPORT_FAILED+=("flatpak:$app_id")
    return 1
  fi
}

pkg_install_aur() {
  local aur_pkg="$1"
  if [[ "$ALLOW_AUR" -ne 1 ]]; then
    log_warn "AUR package '$aur_pkg' skipped (re-run with --allow-aur to approve AUR installation)."
    REPORT_SKIPPED+=("aur:$aur_pkg (opt-in required)")
    return 0
  fi
  local helper=""
  if command -v paru >/dev/null 2>&1; then
    helper="paru"
  elif command -v yay >/dev/null 2>&1; then
    helper="yay"
  else
    log_warn "No AUR helper (paru/yay) found for '$aur_pkg'. FocusOS will never auto-install an AUR helper without approval."
    REPORT_SKIPPED+=("aur:$aur_pkg (no helper)")
    return 0
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install AUR package via $helper: $aur_pkg"
    REPORT_INSTALLED+=("aur:$aur_pkg (dry-run)")
    return 0
  fi
  pacman_wait_for_lock || true
  if "$helper" -S --needed --noconfirm "$aur_pkg"; then
    log_ok "Installed AUR package $aur_pkg"
    REPORT_INSTALLED+=("aur:$aur_pkg")
  else
    log_error "Failed to install AUR package $aur_pkg"
    REPORT_FAILED+=("aur:$aur_pkg")
    return 1
  fi
}

# Install a list of logical package keys from the active distro map (batched native installs)
install_logical_packages() {
  if [[ "$DISTRO_FAMILY" == "unsupported" ]]; then
    log_warn "Unsupported distribution '$DISTRO_ID'. Listing required logical dependencies instead of installing:"
    printf '  - %s\n' "$@"
    return 0
  fi

  local native_batch=()
  local -A seen_native=()
  local deferred_fallbacks=()
  local key spec token

  for key in "$@"; do
    spec="$(resolve_package "$key")"
    if [[ -z "$spec" ]]; then
      log_warn "No package mapping for '$key' on $DISTRO_FAMILY"
      REPORT_SKIPPED+=("$key (unmapped)")
      continue
    fi
    if [[ "$spec" == "@skip" ]]; then
      log_info "Skipping optional package '$key' on $DISTRO_FAMILY"
      continue
    fi
    if [[ "$spec" == @flatpak:* ]]; then
      deferred_fallbacks+=("$key|${spec}")
      continue
    fi
    if [[ "$spec" == @aur:* ]]; then
      deferred_fallbacks+=("$key|${spec}")
      continue
    fi
    if [[ "$spec" == @manual:* ]]; then
      log_warn "Manual/official install recommended for '$key': ${spec#@manual:}"
      REPORT_SKIPPED+=("$key (manual: ${spec#@manual:})")
      continue
    fi

    # Space-separated native packages (may also contain fallback after '|')
    local primary="${spec%%|*}"
    local fallback=""
    if [[ "$spec" == *"|"* ]]; then
      fallback="${spec#*|}"
    fi

    local all_resolvable=1
    for token in $primary; do
      if pkg_is_installed_native "$token"; then
        log_info "Already installed: $token"
        REPORT_SKIPPED+=("$token (installed)")
      elif [[ "$DRY_RUN" -eq 1 ]] || pkg_is_available_native "$token"; then
        if [[ -z "${seen_native[$token]:-}" ]]; then
          seen_native["$token"]=1
          native_batch+=("$token")
        fi
      else
        log_warn "Package '$token' not found in $PKG_MANAGER repositories."
        all_resolvable=0
      fi
    done

    if [[ "$all_resolvable" -eq 0 ]]; then
      if [[ -n "$fallback" ]]; then
        deferred_fallbacks+=("$key|$fallback")
      else
        REPORT_FAILED+=("$key (not in repo)")
      fi
    fi
  done

  if [[ "${#native_batch[@]}" -gt 0 ]]; then
    pkg_install_native_batch "${native_batch[@]}"
  fi

  local entry fb_key fb_spec
  for entry in "${deferred_fallbacks[@]}"; do
    fb_key="${entry%%|*}"
    fb_spec="${entry#*|}"
    if [[ "$fb_spec" == @flatpak:* ]]; then
      pkg_install_flatpak "${fb_spec#@flatpak:}" || true
    elif [[ "$fb_spec" == @aur:* ]]; then
      pkg_install_aur "${fb_spec#@aur:}" || true
    elif [[ "$fb_spec" == @manual:* ]]; then
      log_warn "Manual fallback for '$fb_key': ${fb_spec#@manual:}"
      REPORT_SKIPPED+=("$fb_key (manual)")
    else
      local fb_batch=()
      for token in $fb_spec; do
        if ! pkg_is_installed_native "$token"; then
          fb_batch+=("$token")
        fi
      done
      [[ "${#fb_batch[@]}" -gt 0 ]] && pkg_install_native_batch "${fb_batch[@]}"
    fi
  done
}

# --- Verification & Automatic Retry / Fallback Installers ---

# Check whether any binary in a pipe-separated list (e.g. "fd|fdfind") is on PATH
tool_is_present() {
  local candidates="$1"
  local bin
  local IFS='|'
  for bin in $candidates; do
    if command -v "$bin" >/dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

# Verify a tool exists; if missing, attempt installation via its logical package key and re-verify
verify_or_install_tool() {
  local binaries="$1"
  local logical_key="$2"

  if [[ -n "${FOCUSOS_VERIFIED_ITEMS[tool:$logical_key]:-}" ]]; then
    return 0
  fi

  if tool_is_present "$binaries"; then
    FOCUSOS_VERIFIED_ITEMS["tool:$logical_key"]=1
    log_ok "Verified tool: $logical_key"
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    FOCUSOS_VERIFIED_ITEMS["tool:$logical_key"]=1
    log_info "[DRY-RUN] Tool '$logical_key' ($binaries) missing; would retry installation."
    return 0
  fi

  log_warn "Tool '$logical_key' ($binaries) not found; attempting installation..."
  install_logical_packages "$logical_key" || true

  # Refresh bash command hash table before re-checking
  hash -r 2>/dev/null || true

  if tool_is_present "$binaries"; then
    FOCUSOS_VERIFIED_ITEMS["tool:$logical_key"]=1
    log_ok "Verified after install: $logical_key"
    return 0
  fi

  log_warn "Still missing after install attempt: $logical_key ($binaries)"
  return 1
}

# Check whether a font family is installed (via fontconfig or user font dir)
font_is_installed() {
  local family="$1"
  local fallback_dir="${2:-}"

  if command -v fc-list >/dev/null 2>&1; then
    if fc-list : family 2>/dev/null | grep -Fqi "$family"; then
      return 0
    fi
  fi

  if [[ -n "$fallback_dir" && -d "$fallback_dir" ]]; then
    if find "$fallback_dir" -maxdepth 2 \( -name '*.ttf' -o -name '*.otf' \) 2>/dev/null | grep -q .; then
      return 0
    fi
  fi

  return 1
}

# Verify a Nerd Font is installed; if missing, download from official GitHub release and verify
ensure_nerd_font() {
  local family="$1"
  local zip_name="$2"
  local subdir="$3"
  local dest_dir="$FOCUSOS_HOME/.local/share/fonts/$subdir"

  if [[ -n "${FOCUSOS_VERIFIED_ITEMS[font:$family]:-}" ]]; then
    return 0
  fi

  if font_is_installed "$family" "$dest_dir"; then
    FOCUSOS_VERIFIED_ITEMS["font:$family"]=1
    log_ok "Verified font: $family"
    REPORT_SKIPPED+=("font:$family (installed)")
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    FOCUSOS_VERIFIED_ITEMS["font:$family"]=1
    log_info "[DRY-RUN] Would download & install Nerd Font '$family' -> $dest_dir"
    REPORT_INSTALLED+=("font:$family (dry-run)")
    return 0
  fi

  if ! command -v curl >/dev/null 2>&1 || ! command -v unzip >/dev/null 2>&1; then
    log_warn "Cannot auto-install Nerd Font '$family' (curl and unzip are required)."
    REPORT_FAILED+=("font:$family (missing curl/unzip)")
    return 1
  fi

  local url="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${zip_name}"
  local tmp_zip
  tmp_zip="$(mktemp -t "focusos-font-XXXXXX.zip")"

  log_info "Downloading Nerd Font '$family' from $url..."
  if curl -fsSL --max-time 60 "$url" -o "$tmp_zip"; then
    mkdir -p "$dest_dir"
    if unzip -oq "$tmp_zip" -d "$dest_dir"; then
      rm -f "$tmp_zip"
      if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f "$dest_dir" >/dev/null 2>&1 || fc-cache -f >/dev/null 2>&1 || true
      fi
      if font_is_installed "$family" "$dest_dir"; then
        FOCUSOS_VERIFIED_ITEMS["font:$family"]=1
        log_ok "Installed & verified font: $family"
        REPORT_INSTALLED+=("font:$family")
        return 0
      fi
    fi
  fi

  rm -f "$tmp_zip"
  log_warn "Failed to download/install Nerd Font '$family' (check internet connectivity)."
  REPORT_FAILED+=("font:$family")
  return 1
}

ensure_nerd_fonts() {
  ensure_nerd_font "JetBrainsMono Nerd Font" "JetBrainsMono.zip" "JetBrainsMonoNerdFont" || true
  ensure_nerd_font "Symbols Nerd Font Mono"  "NerdFontsSymbolsOnly.zip" "NerdFontsSymbolsOnly" || true
}

# Check whether a Zsh plugin is available from system packages or FocusOS user plugin dir
zsh_plugin_is_installed() {
  local plugin="$1"
  local user_dir="$FOCUSOS_CONFIG_DIR/focusos/zsh-plugins"
  local path
  for path in \
    "/usr/share/zsh/plugins/${plugin}/${plugin}.zsh" \
    "/usr/share/${plugin}/${plugin}.zsh" \
    "${user_dir}/${plugin}/${plugin}.zsh"; do
    [[ -r "$path" ]] && return 0
  done
  return 1
}

# Verify a Zsh plugin is installed; if missing, try native package then official git fallback
ensure_zsh_plugin() {
  local plugin="$1"
  local repo_url="$2"
  local user_dir="$FOCUSOS_CONFIG_DIR/focusos/zsh-plugins/${plugin}"

  if [[ -n "${FOCUSOS_VERIFIED_ITEMS[zsh-plugin:$plugin]:-}" ]]; then
    return 0
  fi

  if zsh_plugin_is_installed "$plugin"; then
    FOCUSOS_VERIFIED_ITEMS["zsh-plugin:$plugin"]=1
    log_ok "Verified Zsh plugin: $plugin"
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    FOCUSOS_VERIFIED_ITEMS["zsh-plugin:$plugin"]=1
    log_info "[DRY-RUN] Would verify/install Zsh plugin: $plugin"
    REPORT_INSTALLED+=("zsh-plugin:$plugin (dry-run)")
    return 0
  fi

  # 1. Try native package manager if available
  if [[ "$DISTRO_FAMILY" != "unsupported" ]] && pkg_is_available_native "$plugin"; then
    pkg_install_native "$plugin" || true
    if zsh_plugin_is_installed "$plugin"; then
      FOCUSOS_VERIFIED_ITEMS["zsh-plugin:$plugin"]=1
      log_ok "Verified Zsh plugin (native): $plugin"
      return 0
    fi
  fi

  # 2. Fallback to shallow git clone into ~/.config/focusos/zsh-plugins/
  if command -v git >/dev/null 2>&1; then
    log_info "Installing Zsh plugin '$plugin' from $repo_url..."
    mkdir -p "$(dirname "$user_dir")"
    if [[ -d "$user_dir/.git" ]]; then
      git -C "$user_dir" pull --ff-only >/dev/null 2>&1 || true
    else
      rm -rf "$user_dir"
      git clone --depth=1 "$repo_url" "$user_dir" >/dev/null 2>&1 || true
    fi
    if zsh_plugin_is_installed "$plugin"; then
      FOCUSOS_VERIFIED_ITEMS["zsh-plugin:$plugin"]=1
      log_ok "Installed & verified Zsh plugin: $plugin"
      REPORT_INSTALLED+=("zsh-plugin:$plugin")
      return 0
    fi
  fi

  log_warn "Failed to install Zsh plugin: $plugin"
  REPORT_FAILED+=("zsh-plugin:$plugin")
  return 1
}

# Resolve a matching asset download URL from a GitHub repo's latest release
github_latest_asset_url() {
  local repo="$1"
  local pattern="$2"
  command -v curl >/dev/null 2>&1 || return 1
  command -v python3 >/dev/null 2>&1 || return 1

  curl -fsSL --max-time 25 \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/${repo}/releases/latest" 2>/dev/null \
    | python3 -c '
import json, re, sys
pat = re.compile(sys.argv[1], re.I)
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(1)
for asset in data.get("assets", []):
    name = asset.get("name", "")
    url = asset.get("browser_download_url", "")
    if pat.search(name) and url:
        print(url)
        sys.exit(0)
sys.exit(1)
' "$pattern"
}

# Verify Yazi is installed; if missing, try native repo then official prebuilt GitHub release
ensure_yazi() {
  if [[ -n "${FOCUSOS_VERIFIED_ITEMS[app:yazi]:-}" ]]; then
    return 0
  fi

  if command -v yazi >/dev/null 2>&1 || [[ -x "$FOCUSOS_LOCAL_BIN/yazi" ]]; then
    FOCUSOS_VERIFIED_ITEMS["app:yazi"]=1
    log_ok "Verified tool: yazi"
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    FOCUSOS_VERIFIED_ITEMS["app:yazi"]=1
    log_info "[DRY-RUN] Would install Yazi (native package or official GitHub release -> $FOCUSOS_LOCAL_BIN/yazi)"
    REPORT_INSTALLED+=("yazi (dry-run)")
    return 0
  fi

  # 1. Try native package manager if available
  if [[ "$DISTRO_FAMILY" != "unsupported" ]] && pkg_is_available_native "yazi"; then
    pkg_install_native "yazi" || true
    hash -r 2>/dev/null || true
    if command -v yazi >/dev/null 2>&1; then
      FOCUSOS_VERIFIED_ITEMS["app:yazi"]=1
      log_ok "Verified tool (native): yazi"
      return 0
    fi
  fi

  # 2. Download official static prebuilt archive from sxyazi/yazi
  if ! command -v curl >/dev/null 2>&1 || ! command -v unzip >/dev/null 2>&1; then
    log_warn "Cannot auto-install Yazi (curl and unzip are required)."
    REPORT_FAILED+=("yazi (missing curl/unzip)")
    return 1
  fi

  local arch
  arch="$(uname -m)"
  case "$arch" in
    x86_64|aarch64) ;;
    *)
      log_warn "No prebuilt Yazi archive mapped for architecture '$arch'."
      REPORT_FAILED+=("yazi (unsupported arch: $arch)")
      return 1
      ;;
  esac

  local tmp_dir tmp_zip url
  tmp_dir="$(mktemp -d -t "focusos-yazi-XXXXXX")"
  tmp_zip="$tmp_dir/yazi.zip"

  for variant in musl gnu; do
    url="https://github.com/sxyazi/yazi/releases/latest/download/yazi-${arch}-unknown-linux-${variant}.zip"
    log_info "Downloading Yazi (${variant}) from $url..."
    if curl -fsSL --max-time 60 "$url" -o "$tmp_zip"; then
      if unzip -oq "$tmp_zip" -d "$tmp_dir/extract"; then
        local yazi_bin ya_bin
        yazi_bin="$(find "$tmp_dir/extract" -type f -name 'yazi' | head -n1 || true)"
        ya_bin="$(find "$tmp_dir/extract" -type f -name 'ya' | head -n1 || true)"
        if [[ -n "$yazi_bin" ]]; then
          mkdir -p "$FOCUSOS_LOCAL_BIN"
          install -m 0755 "$yazi_bin" "$FOCUSOS_LOCAL_BIN/yazi"
          [[ -n "$ya_bin" ]] && install -m 0755 "$ya_bin" "$FOCUSOS_LOCAL_BIN/ya"
          rm -rf "$tmp_dir"
          if "$FOCUSOS_LOCAL_BIN/yazi" --version >/dev/null 2>&1; then
            FOCUSOS_VERIFIED_ITEMS["app:yazi"]=1
            log_ok "Installed & verified Yazi -> $FOCUSOS_LOCAL_BIN/yazi"
            REPORT_INSTALLED+=("yazi")
            return 0
          fi
        fi
      fi
    fi
  done

  rm -rf "$tmp_dir"
  log_error "Failed to install Yazi automatically."
  REPORT_FAILED+=("yazi")
  return 1
}

# Verify rmpc (MPD music client) is installed; if missing, try native repo then official GitHub release
ensure_rmpc() {
  if [[ -n "${FOCUSOS_VERIFIED_ITEMS[app:rmpc]:-}" ]]; then
    return 0
  fi

  if command -v rmpc >/dev/null 2>&1 || [[ -x "$FOCUSOS_LOCAL_BIN/rmpc" ]]; then
    FOCUSOS_VERIFIED_ITEMS["app:rmpc"]=1
    log_ok "Verified tool: rmpc"
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    FOCUSOS_VERIFIED_ITEMS["app:rmpc"]=1
    log_info "[DRY-RUN] Would install rmpc (native package or official GitHub release -> $FOCUSOS_LOCAL_BIN/rmpc)"
    REPORT_INSTALLED+=("rmpc (dry-run)")
    return 0
  fi

  # 1. Try native package manager if available
  if [[ "$DISTRO_FAMILY" != "unsupported" ]] && pkg_is_available_native "rmpc"; then
    pkg_install_native "rmpc" || true
    hash -r 2>/dev/null || true
    if command -v rmpc >/dev/null 2>&1; then
      FOCUSOS_VERIFIED_ITEMS["app:rmpc"]=1
      log_ok "Verified tool (native): rmpc"
      return 0
    fi
  fi

  # 2. Download official prebuilt tarball from mierak/rmpc
  if ! command -v curl >/dev/null 2>&1 || ! command -v tar >/dev/null 2>&1; then
    log_warn "Cannot auto-install rmpc (curl and tar are required)."
    REPORT_FAILED+=("rmpc (missing curl/tar)")
    return 1
  fi

  local arch
  arch="$(uname -m)"
  case "$arch" in
    x86_64|aarch64) ;;
    *)
      log_warn "No prebuilt rmpc archive mapped for architecture '$arch'."
      REPORT_FAILED+=("rmpc (unsupported arch: $arch)")
      return 1
      ;;
  esac

  local tmp_dir tmp_tar url variant
  tmp_dir="$(mktemp -d -t "focusos-rmpc-XXXXXX")"
  tmp_tar="$tmp_dir/rmpc.tar.gz"

  for variant in musl gnu; do
    url="$(github_latest_asset_url "mierak/rmpc" "^rmpc-.*-${arch}-unknown-linux-${variant}\.tar\.gz$" || true)"
    [[ -z "$url" ]] && continue
    log_info "Downloading rmpc (${variant}) from $url..."
    if curl -fsSL --max-time 60 "$url" -o "$tmp_tar"; then
      mkdir -p "$tmp_dir/extract"
      if tar -xzf "$tmp_tar" -C "$tmp_dir/extract"; then
        local rmpc_bin
        rmpc_bin="$(find "$tmp_dir/extract" -type f -name 'rmpc' | head -n1 || true)"
        if [[ -n "$rmpc_bin" ]]; then
          mkdir -p "$FOCUSOS_LOCAL_BIN"
          install -m 0755 "$rmpc_bin" "$FOCUSOS_LOCAL_BIN/rmpc"
          rm -rf "$tmp_dir"
          if "$FOCUSOS_LOCAL_BIN/rmpc" --version >/dev/null 2>&1; then
            FOCUSOS_VERIFIED_ITEMS["app:rmpc"]=1
            log_ok "Installed & verified rmpc -> $FOCUSOS_LOCAL_BIN/rmpc"
            REPORT_INSTALLED+=("rmpc")
            return 0
          fi
        fi
      fi
    fi
  done

  rm -rf "$tmp_dir"
  log_error "Failed to install rmpc automatically."
  REPORT_FAILED+=("rmpc")
  return 1
}

# Check whether Obsidian is installed (native binary, local AppImage launcher, or Flatpak)
obsidian_is_installed() {
  if command -v obsidian >/dev/null 2>&1 || [[ -x "$FOCUSOS_LOCAL_BIN/obsidian" ]]; then
    return 0
  fi
  if command -v flatpak >/dev/null 2>&1 && flatpak info md.obsidian.Obsidian >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

# Verify Obsidian is installed; if missing, install via native repo, official .deb (Debian/Ubuntu), or AppImage
ensure_obsidian() {
  if [[ -n "${FOCUSOS_VERIFIED_ITEMS[app:obsidian]:-}" ]]; then
    return 0
  fi

  if obsidian_is_installed; then
    FOCUSOS_VERIFIED_ITEMS["app:obsidian"]=1
    log_ok "Verified tool: obsidian"
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    FOCUSOS_VERIFIED_ITEMS["app:obsidian"]=1
    log_info "[DRY-RUN] Would install Obsidian (native package, official .deb, or AppImage)"
    REPORT_INSTALLED+=("obsidian (dry-run)")
    return 0
  fi

  # 1. Native repository (e.g. Arch extra)
  if [[ "$DISTRO_FAMILY" != "unsupported" ]] && pkg_is_available_native "obsidian"; then
    pkg_install_native "obsidian" || true
    hash -r 2>/dev/null || true
    if obsidian_is_installed; then
      FOCUSOS_VERIFIED_ITEMS["app:obsidian"]=1
      log_ok "Verified tool (native): obsidian"
      return 0
    fi
  fi

  local arch deb_arch appimage_pat
  arch="$(uname -m)"
  case "$arch" in
    x86_64)  deb_arch="amd64"; appimage_pat="^Obsidian-[0-9].*(?<!arm64)\.AppImage$" ;;
    aarch64) deb_arch="arm64"; appimage_pat="^Obsidian-[0-9].*arm64\.AppImage$" ;;
    *)       deb_arch=""; appimage_pat="" ;;
  esac

  # 2. Debian/Ubuntu official .deb from obsidianmd/obsidian-releases
  if [[ "$PKG_MANAGER" == "apt" && -n "$deb_arch" ]]; then
    local deb_url tmp_deb
    deb_url="$(github_latest_asset_url "obsidianmd/obsidian-releases" "^obsidian_.*_${deb_arch}\.deb$" || true)"
    if [[ -n "$deb_url" ]]; then
      tmp_deb="$(mktemp -t "focusos-obsidian-XXXXXX.deb")"
      log_info "Downloading official Obsidian .deb from $deb_url..."
      if curl -fsSL --max-time 120 "$deb_url" -o "$tmp_deb"; then
        require_sudo
        if sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y "$tmp_deb"; then
          rm -f "$tmp_deb"
          hash -r 2>/dev/null || true
          if obsidian_is_installed; then
            FOCUSOS_VERIFIED_ITEMS["app:obsidian"]=1
            log_ok "Installed & verified Obsidian (.deb)"
            REPORT_INSTALLED+=("obsidian")
            return 0
          fi
        fi
      fi
      rm -f "$tmp_deb"
    fi
  fi

  # 3. Universal official AppImage (Fedora / fallback on any distro)
  if [[ -n "$appimage_pat" ]]; then
    local app_url app_dir app_path desktop_file
    app_url="$(github_latest_asset_url "obsidianmd/obsidian-releases" "$appimage_pat" || true)"
    if [[ -n "$app_url" ]]; then
      app_dir="$FOCUSOS_HOME/.local/share/obsidian"
      app_path="$app_dir/Obsidian.AppImage"
      mkdir -p "$app_dir" "$FOCUSOS_LOCAL_BIN" "$FOCUSOS_HOME/.local/share/applications"
      log_info "Downloading official Obsidian AppImage from $app_url..."
      if curl -fsSL --max-time 120 "$app_url" -o "$app_path"; then
        chmod 0755 "$app_path"
        cat > "$FOCUSOS_LOCAL_BIN/obsidian" <<EOF
#!/usr/bin/env bash
exec "$app_path" --no-sandbox "\$@"
EOF
        chmod 0755 "$FOCUSOS_LOCAL_BIN/obsidian"
        desktop_file="$FOCUSOS_HOME/.local/share/applications/obsidian.desktop"
        cat > "$desktop_file" <<EOF
[Desktop Entry]
Name=Obsidian
Comment=Knowledge base and Markdown notes
Exec=$FOCUSOS_LOCAL_BIN/obsidian %U
Terminal=false
Type=Application
Categories=Office;Utility;
EOF
        if obsidian_is_installed; then
          FOCUSOS_VERIFIED_ITEMS["app:obsidian"]=1
          log_ok "Installed & verified Obsidian (AppImage -> $FOCUSOS_LOCAL_BIN/obsidian)"
          REPORT_INSTALLED+=("obsidian")
          return 0
        fi
      fi
    fi
  fi

  # 4. Flatpak fallback if opted-in
  if [[ "$ALLOW_FLATPAK" -eq 1 ]]; then
    pkg_install_flatpak "md.obsidian.Obsidian" || true
    if obsidian_is_installed; then
      FOCUSOS_VERIFIED_ITEMS["app:obsidian"]=1
      log_ok "Verified tool (Flatpak): obsidian"
      return 0
    fi
  fi

  log_error "Failed to install Obsidian automatically."
  REPORT_FAILED+=("obsidian")
  return 1
}
