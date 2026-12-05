#!/usr/bin/env bash
# FocusOS Module: Creative Suite (Kdenlive proxy/hw-accel, Glaxnimate, Audacity + PipeWire mic fix)

configure_audacity_pipewire() {
  local audacity_cfg="$FOCUSOS_CONFIG_DIR/audacity/audacity.cfg"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would configure Audacity for PipeWire voice/mic recording ($audacity_cfg)"
    return 0
  fi

  if [[ -f "$audacity_cfg" ]]; then
    backup_path "$audacity_cfg"
  fi

  mkdir -p "$(dirname "$audacity_cfg")"

  # Non-destructively set PipeWire-safe AudioIO & 48kHz Mono mic settings while preserving other user prefs
  python3 - "$audacity_cfg" <<'PY'
import sys
from pathlib import Path

cfg_path = Path(sys.argv[1])
lines = cfg_path.read_text(encoding="utf-8", errors="ignore").splitlines() if cfg_path.is_file() else ["NewPrefsInitialized=1"]

updates = {
    "AudioIO": {
        "Host": "ALSA",
        "PlaybackDevice": "pipewire",
        "RecordingDevice": "pipewire",
        "RecordChannels": "1",
    },
    "SamplingRate": {
        "DefaultProjectSampleRate": "48000",
    },
}

out = []
section = ""
applied = {sec: set() for sec in updates}

def flush_missing(sec):
    if sec in updates:
        for k, v in updates[sec].items():
            if k not in applied[sec]:
                out.append(f"{k}={v}")
                applied[sec].add(k)

for line in lines:
    stripped = line.strip()
    if stripped.startswith("[") and stripped.endswith("]"):
        flush_missing(section)
        section = stripped[1:-1]
        out.append(line)
        continue
    if section in updates and "=" in line:
        key = line.split("=", 1)[0].strip()
        if key in updates[section]:
            out.append(f"{key}={updates[section][key]}")
            applied[section].add(key)
            continue
    out.append(line)

flush_missing(section)

for sec, kv in updates.items():
    if not applied[sec]:
        if out and out[-1].strip() != "":
            out.append("")
        out.append(f"[{sec}]")
        for k, v in kv.items():
            out.append(f"{k}={v}")

cfg_path.write_text("\n".join(out) + "\n", encoding="utf-8")
PY

  REPORT_CONFIGURED+=("$audacity_cfg")
  log_ok "Configured Audacity for PipeWire audio & mono 48kHz voice recording ($audacity_cfg)"
}

setup_creative() {
  log_section "Module: Creative Applications (Kdenlive, Glaxnimate, Audacity)"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      pipewire_tools \
      kdenlive \
      glaxnimate \
      audacity
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    # Kdenlive lightweight proxy & VA-API hardware acceleration profile (non-destructive)
    local kdenlive_rc="$FOCUSOS_CONFIG_DIR/kdenliverc"
    if [[ ! -f "$kdenlive_rc" ]]; then
      deploy_file "$FOCUSOS_ROOT/configs/creative/kdenliverc" "$kdenlive_rc"
    else
      log_info "Preserved existing Kdenlive config at $kdenlive_rc (reference template in configs/creative/kdenliverc)"
    fi

    # Fix Audacity voice/mic recording on PipeWire (routes through PipeWire, 48kHz, Mono mic)
    configure_audacity_pipewire
  fi
}
