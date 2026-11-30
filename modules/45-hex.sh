# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# Hex (dictation) settings.

if command -v hex &>/dev/null; then
  echo "==> Configuring Hex..."

  if systemctl --user list-unit-files hex.service &>/dev/null; then
    if ! systemctl --user is-enabled hex.service &>/dev/null; then
      echo "==> Enabling hex.service on login..."
      systemctl --user enable hex.service
    else
      echo "==> hex.service already enabled, skipping."
    fi
  fi

  hex_settings="$HOME/.local/share/hex/settings.json"
  hex_changed=false
  if command -v python3 &>/dev/null; then
    if python3 - "$hex_settings" <<'PY'
import json
import os
import sys

path = sys.argv[1]
os.makedirs(os.path.dirname(path), exist_ok=True)

data = {}
if os.path.exists(path):
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)

desired = {
    "dictation_hotkey": {
        "keys": [
            {"modifier": "command", "side": "any"},
            {"code": 0, "label": "D"},
        ]
    },
    "indicator_position": "bottom",
    "paste_with_shift": True,
}

changed = False
for k, v in desired.items():
    if data.get(k) != v:
        data[k] = v
        changed = True

# Paste the transcript automatically when dictation ends (not clipboard-only)
labs = data.setdefault("labs", {})
if labs.get("copy_only") is not False:
    labs["copy_only"] = False
    changed = True

if changed:
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)
    sys.exit(0)
sys.exit(10)
PY
    then
      hex_changed=true
      echo "==> Updated Hex settings (Super+D dictate, HUD bottom, auto-paste with Ctrl+Shift+V)."
    else
      rc=$?
      if (( rc == 10 )); then
        echo "==> Hex settings already configured, skipping."
      else
        exit "$rc"
      fi
    fi
  else
    echo "==> python3 not found, skipping Hex settings update."
  fi

  if [[ "$hex_changed" == true ]] && pgrep -x hex &>/dev/null; then
    echo "==> Note: Hex is currently running; run 'hex restart' for settings changes to take effect."
  fi
fi
