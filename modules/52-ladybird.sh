# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# Ladybird: sandbox and privacy settings.

if flatpak info --user org.ladybird.Ladybird &>/dev/null; then
  echo "==> Configuring Ladybird (privacy, security)..."

  # Sandbox: drop full session-bus access (the KDE names it needs stay allowed),
  # X11 fallback and input devices.
  flatpak override --user org.ladybird.Ladybird \
    --nosocket=session-bus --nosocket=fallback-x11 --nodevice=input

  lb_running=false
  if flatpak ps --columns=application 2>/dev/null | grep -qx org.ladybird.Ladybird; then
    lb_running=true
  fi

  python3 - "$HOME/.var/app/org.ladybird.Ladybird" "$lb_running" <<'PY'
import json
import os
import sys
import urllib.request

root, running = sys.argv[1], sys.argv[2] == "true"
settings_path = os.path.join(root, "config/Ladybird/Profiles/default/Settings.json")
lists_dir = os.path.join(root, "data/Ladybird/Profiles/default/ContentBlocking/Lists")

DESIRED = {
    "firstRunComplete": True,
    "newTabPageURL": "about:blank",
    "searchEngine": {"engine": "DuckDuckGo", "suggestions": False},
    "globalPrivacyControl": True,
    "crashReportSending": "never",
    "notifications": {"policy": "block"},
    "dnsSettings": {"mode": "system"},
    "backgroundNetworking": {"enabled": True, "features": {
        "contentBlockerSubscriptionUpdates": True, "updateChecks": False}},
    "contentBlockers": {"enabled": True, "builtInLists": {
        "easyList": True, "easyPrivacy": True, "easyListCookie": True}},
    "configVariables": {"ui.toolbar.show_feedback_button": False},
}
LISTS = {
    "easyList": "https://easylist.to/easylist/easylist.txt",
    "easyPrivacy": "https://easylist.to/easylist/easyprivacy.txt",
    "easyListCookie": "https://secure.fanboy.co.nz/fanboy-cookiemonster.txt",
}

def merge(dst, src):
    changed = False
    for k, v in src.items():
        if isinstance(v, dict) and isinstance(dst.get(k), dict):
            changed |= merge(dst[k], v)
        elif dst.get(k) != v:
            dst[k] = v
            changed = True
    return changed

if running:
    print("    Ladybird is running; close it and re-run setup to apply its settings.")
    sys.exit(0)

settings = {}
if os.path.exists(settings_path):
    with open(settings_path, encoding="utf-8") as f:
        settings = json.load(f)
if merge(settings, DESIRED):
    os.makedirs(os.path.dirname(settings_path), exist_ok=True)
    with open(settings_path, "w", encoding="utf-8") as f:
        json.dump(settings, f, indent=4)
    print("    Updated Ladybird settings.")

# Ladybird only fetches filter lists when they're toggled in its UI, so seed
# them once; it keeps them updated afterwards.
os.makedirs(lists_dir, exist_ok=True)
for name, url in LISTS.items():
    path = os.path.join(lists_dir, f"{name}.txt")
    if not os.path.exists(path):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            data = urllib.request.urlopen(req, timeout=60).read()
            with open(path, "wb") as f:
                f.write(data)
            print(f"    Downloaded {name} filter list.")
        except Exception as e:
            print(f"    Could not download {name} filter list ({e}); enable it in Ladybird's settings.")
PY
fi
