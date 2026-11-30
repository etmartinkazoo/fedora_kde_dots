# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.
# Speakers (Framework 13 Pro, Intel only): port the Windows Dolby Atmos speaker
# tuning to a PipeWire filter-chain with speaker-tuning-to-easyeffects.
#
# The EQ is generated here from Framework's own Windows driver bundle, never
# committed: it is derived from Dolby's tuning files, so it isn't redistributed.
# The filter attaches only to the internal speakers (headphones, HDMI, Bluetooth
# and USB bypass it). Undo with:
#   python3 ~/.local/share/speaker-tuning-to-easyeffects/dolby_to_pipewire.py --uninstall
#
# Setup: download the "Framework Laptop 13 Intel Core Ultra Series 3" Windows
# driver bundle from Framework's support site into ~/Downloads (or point
# SPEAKER_DRIVER_BUNDLE at it), then run: setup.sh speakers

SPK_TOOL_REPO="https://github.com/antoinecellerier/speaker-tuning-to-easyeffects.git"
SPK_TOOL_COMMIT="ab0bd278bc4244746c94cd8a1dcedcdd15b8ec8e"  # pinned; bump deliberately
SPK_TOOL_DIR="$HOME/.local/share/speaker-tuning-to-easyeffects"
SPK_ARGS=(--enable virtual-bass --force)  # virtual bass: noticeably fuller low end
SPK_STAMP="$HOME/.local/state/dotfiles/speaker-tuning.stamp"
SPK_PACKAGES=(
  python3-numpy python3-scipy python3-rich python3-rich-argparse
  lsp-plugins-lv2 lv2-calf-plugins lilv
  pipewire-utils                   # pw-dump: finds the internal speaker sink
  pipewire-module-filter-chain-lv2 # lets the filter-chain load LV2 plugins
  7zip                             # unpacks Framework's driver bundle
)

spk_bundle="${SPEAKER_DRIVER_BUNDLE:-}"
if [[ -z "$spk_bundle" ]]; then
  spk_bundle="$(ls -t "$HOME"/Downloads/Framework_Laptop_13_Intel_Core_Ultra_Series3_driver_bundle_*.exe 2>/dev/null | head -n1 || true)"
fi

if [[ "$cpu_vendor" != GenuineIntel || "$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)" != Framework ]]; then
  echo "==> Not an Intel Framework laptop, skipping speaker tuning."
elif [[ -z "$spk_bundle" || ! -f "$spk_bundle" ]]; then
  echo "==> Speaker tuning: no driver bundle found. Download the Framework Laptop 13"
  echo "    Intel Core Ultra Series 3 Windows driver bundle into ~/Downloads and re-run:"
  echo "    setup.sh speakers"
else
  spk_missing=()
  for p in "${SPK_PACKAGES[@]}"; do rpm -q "$p" &>/dev/null || spk_missing+=("$p"); done
  if (( ${#spk_missing[@]} )); then
    echo "==> Installing speaker-tuning dependencies: ${spk_missing[*]}"
    sudo dnf install -y "${spk_missing[@]}"
  fi

  if [[ ! -d "$SPK_TOOL_DIR/.git" ]]; then
    git clone -q "$SPK_TOOL_REPO" "$SPK_TOOL_DIR"
  fi
  if [[ "$(git -C "$SPK_TOOL_DIR" rev-parse HEAD)" != "$SPK_TOOL_COMMIT" ]]; then
    git -C "$SPK_TOOL_DIR" fetch -q origin
    git -C "$SPK_TOOL_DIR" checkout -q --detach "$SPK_TOOL_COMMIT"
  fi

  # Regenerate only when the bundle, tool version or options change.
  spk_sum="$(sha256sum "$spk_bundle" | cut -d' ' -f1) $SPK_TOOL_COMMIT ${SPK_ARGS[*]}"
  if [[ "$(cat "$SPK_STAMP" 2>/dev/null)" == "$spk_sum" ]] &&
     compgen -G "$HOME/.config/pipewire/pipewire.conf.d/Dolby_*.conf" >/dev/null; then
    echo "==> Speaker tuning up to date."
  else
    echo "==> Generating Dolby speaker filter-chain from $(basename "$spk_bundle") (PipeWire restarts)..."
    if (cd "$SPK_TOOL_DIR" && python3 dolby_to_pipewire.py "${SPK_ARGS[@]}" "$spk_bundle"); then
      mkdir -p "$(dirname "$SPK_STAMP")"
      printf '%s\n' "$spk_sum" > "$SPK_STAMP"
    else
      echo "    Speaker tuning failed; see output above (doctor: dolby_to_pipewire.py --doctor)."
    fi
  fi
fi
