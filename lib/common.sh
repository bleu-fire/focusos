#!/usr/bin/env bash
# FocusOS Core Library: logging, strict helpers, backup/rollback, confirmation, dry-run

if [[ -n "${_FOCUSOS_COMMON_LOADED:-}" ]]; then
  return 0
fi
readonly _FOCUSOS_COMMON_LOADED=1

# Global defaults (overridable by install.sh or tests)
FOCUSOS_ROOT="${FOCUSOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
FOCUSOS_HOME="${FOCUSOS_HOME:-$HOME}"
FOCUSOS_CONFIG_DIR="${FOCUSOS_CONFIG_DIR:-$FOCUSOS_HOME/.config}"
FOCUSOS_LOCAL_BIN="${FOCUSOS_LOCAL_BIN:-$FOCUSOS_HOME/.local/bin}"
FOCUSOS_BACKUP_ROOT="${FOCUSOS_BACKUP_ROOT:-$FOCUSOS_ROOT/backups}"
FOCUSOS_LOG_DIR="${FOCUSOS_LOG_DIR:-$FOCUSOS_ROOT/logs}"

DRY_RUN="${DRY_RUN:-0}"
NO_BACKUP="${NO_BACKUP:-0}"
ASSUME_YES="${ASSUME_YES:-0}"
ALLOW_FLATPAK="${ALLOW_FLATPAK:-0}"
ALLOW_AUR="${ALLOW_AUR:-0}"

FOCUSOS_TIMESTAMP="${FOCUSOS_TIMESTAMP:-$(date +%Y%m%d-%H%M%S)}"
FOCUSOS_LOG_FILE="${FOCUSOS_LOG_FILE:-$FOCUSOS_LOG_DIR/focusos-${FOCUSOS_TIMESTAMP}.log}"
FOCUSOS_BACKUP_DIR="${FOCUSOS_BACKUP_DIR:-$FOCUSOS_BACKUP_ROOT/$FOCUSOS_TIMESTAMP}"
FOCUSOS_MANIFEST_FILE="$FOCUSOS_BACKUP_DIR/manifest.tsv"

# Counters for final installation report
REPORT_INSTALLED=()
REPORT_SKIPPED=()
REPORT_FAILED=()
REPORT_CONFIGURED=()
REPORT_BACKED_UP=()

# ANSI colors (Catppuccin Mocha inspired, disabled if not tty)
if [[ -t 1 ]]; then
  C_RESET='\033[0m'
  C_BOLD='\033[1m'
  C_DIM='\033[2m'
  C_YELLOW='\033[38;2;249;226;175m'
  C_LAVENDER='\033[38;2;203;166;247m'
  C_GREEN='\033[38;2;166;227;161m'
  C_RED='\033[38;2;243;139;168m'
  C_TEXT='\033[38;2;205;214;244m'
else
  C_RESET='' C_BOLD='' C_DIM='' C_YELLOW='' C_LAVENDER='' C_GREEN='' C_RED='' C_TEXT=''
fi

init_logging() {
  mkdir -p "$FOCUSOS_LOG_DIR"
  : > "$FOCUSOS_LOG_FILE"
}

_log_write() {
  local level="$1"
  shift
  local msg="$*"
  if [[ -n "${FOCUSOS_LOG_FILE:-}" && -d "$(dirname "$FOCUSOS_LOG_FILE")" ]]; then
    printf '[%s] [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$msg" >> "$FOCUSOS_LOG_FILE"
  fi
}

log_info() {
  _log_write "INFO" "$@"
  printf '%b[INFO]%b %s\n' "$C_LAVENDER" "$C_RESET" "$*"
}

log_ok() {
  _log_write "OK" "$@"
  printf '%b[ OK ]%b %s\n' "$C_GREEN" "$C_RESET" "$*"
}

log_warn() {
  _log_write "WARN" "$@"
  printf '%b[WARN]%b %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2
}

log_error() {
  _log_write "ERROR" "$@"
  printf '%b[ERR ]%b %s\n' "$C_RED" "$C_RESET" "$*" >&2
}

log_section() {
  _log_write "SECTION" "$@"
  printf '\n%b==> %s%b\n' "${C_BOLD}${C_YELLOW}" "$*" "$C_RESET"
}

die() {
  log_error "$@"
  exit 1
}

# Run a command or log it in dry-run mode
run_cmd() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] $*"
    return 0
  fi
  _log_write "CMD" "$*"
  "$@"
}

# Refuse running the entire installer as root
check_not_root() {
  if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    die "Do not run install.sh as root. Run as your regular user; sudo will be used only for system package installation."
  fi
}

# Check sudo availability only when needed
require_sudo() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  if ! command -v sudo >/dev/null 2>&1; then
    die "sudo is required for system package installation but was not found."
  fi
  sudo -v || die "Failed to obtain sudo privileges."
}

# Check internet connectivity safely
check_internet() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsSI --max-time 4 https://deb.debian.org >/dev/null 2>&1 \
      || curl -fsSI --max-time 4 https://archlinux.org >/dev/null 2>&1 \
      && return 0
  elif command -v ping >/dev/null 2>&1; then
    ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1 && return 0
  fi
  return 1
}

# Check available disk space in MiB on a given path
available_disk_mb() {
  local target="${1:-$FOCUSOS_HOME}"
  df -Pm "$target" 2>/dev/null | awk 'NR==2 {print $4}'
}

# Confirm action with the user
confirm() {
  local prompt="${1:-Proceed?}"
  if [[ "$ASSUME_YES" -eq 1 || "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  local reply=""
  read -r -p "$prompt [y/N]: " reply
  [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]]
}

# Safely back up an existing file or directory before overwriting
backup_path() {
  local target="$1"
  if [[ "$NO_BACKUP" -eq 1 ]]; then
    return 0
  fi
  if [[ ! -e "$target" && ! -L "$target" ]]; then
    return 0
  fi

  local rel_path
  rel_path="${target#/}"
  local dest="$FOCUSOS_BACKUP_DIR/$rel_path"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would back up $target -> $dest"
    return 0
  fi

  mkdir -p "$(dirname "$dest")"
  cp -a "$target" "$dest"
  mkdir -p "$FOCUSOS_BACKUP_DIR"
  printf '%s\t%s\n' "$target" "$dest" >> "$FOCUSOS_MANIFEST_FILE"
  REPORT_BACKED_UP+=("$target")
  log_info "Backed up $target -> $dest"
}

# Idempotently deploy a file (backing up any existing different file)
deploy_file() {
  local src="$1"
  local dst="$2"
  local mode="${3:-}"

  if [[ ! -f "$src" ]]; then
    log_error "Source file missing: $src"
    REPORT_FAILED+=("config:$dst")
    return 1
  fi

  if [[ -f "$dst" && ! -L "$dst" ]] && cmp -s "$src" "$dst"; then
    log_info "Unchanged: $dst"
    return 0
  fi

  if [[ -e "$dst" || -L "$dst" ]]; then
    backup_path "$dst"
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install $src -> $dst"
    REPORT_CONFIGURED+=("$dst")
    return 0
  fi

  mkdir -p "$(dirname "$dst")"
  cp -f "$src" "$dst"
  if [[ -n "$mode" ]]; then
    chmod "$mode" "$dst"
  fi
  REPORT_CONFIGURED+=("$dst")
  log_ok "Installed $dst"
}

# Idempotently deploy a directory tree (file-by-file so backups are granular)
deploy_dir() {
  local src_dir="$1"
  local dst_dir="$2"

  if [[ ! -d "$src_dir" ]]; then
    log_error "Source directory missing: $src_dir"
    REPORT_FAILED+=("config:$dst_dir")
    return 1
  fi

  local file rel mode
  while IFS= read -r -d '' file; do
    rel="${file#"$src_dir"/}"
    mode=""
    if [[ -x "$file" ]]; then
      mode="0755"
    fi
    deploy_file "$file" "$dst_dir/$rel" "$mode"
  done < <(find "$src_dir" -type f -print0 | sort -z)
}

# Append a managed block to a file idempotently (e.g. ~/.bashrc)
ensure_managed_block() {
  local target="$1"
  local marker="$2"
  local content="$3"
  local begin="# >>> FOCUSOS:${marker} >>>"
  local end="# <<< FOCUSOS:${marker} <<<"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would update managed block '$marker' in $target"
    return 0
  fi

  mkdir -p "$(dirname "$target")"
  if [[ -f "$target" ]]; then
    if grep -Fq "$begin" "$target"; then
      # Replace existing block cleanly
      backup_path "$target"
      local tmp
      tmp="$(mktemp)"
      awk -v b="$begin" -v e="$end" '
        $0 == b { skip=1; next }
        $0 == e { skip=0; next }
        !skip { print }
      ' "$target" > "$tmp"
      mv "$tmp" "$target"
    else
      backup_path "$target"
    fi
  fi

  {
    printf '\n%s\n' "$begin"
    printf '%s\n' "$content"
    printf '%s\n' "$end"
  } >> "$target"
  REPORT_CONFIGURED+=("$target ($marker)")
  log_ok "Updated managed block '$marker' in $target"
}

# Restore the most recent backup manifest (or a specific timestamp)
rollback_backup() {
  local backup_dir="${1:-}"
  if [[ -z "$backup_dir" ]]; then
    backup_dir="$(find "$FOCUSOS_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n1 || true)"
  fi

  if [[ -z "$backup_dir" || ! -f "$backup_dir/manifest.tsv" ]]; then
    log_warn "No FocusOS backup manifest found to restore."
    return 1
  fi

  log_section "Rolling back from $backup_dir"
  local orig saved
  while IFS=$'\t' read -r orig saved; do
    [[ -z "$orig" || -z "$saved" ]] && continue
    if [[ ! -e "$saved" && ! -L "$saved" ]]; then
      log_warn "Backup entry missing: $saved"
      continue
    fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
      log_info "[DRY-RUN] Would restore $saved -> $orig"
    else
      mkdir -p "$(dirname "$orig")"
      rm -rf "$orig"
      cp -a "$saved" "$orig"
      log_ok "Restored $orig"
    fi
  done < "$backup_dir/manifest.tsv"
}
