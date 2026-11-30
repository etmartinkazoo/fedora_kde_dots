# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# Firefox: sandbox, enterprise policies (extensions, search, privacy), user.js.

if flatpak info org.mozilla.firefox &>/dev/null; then
  echo "==> Configuring Firefox (privacy, security, extensions)..."

  # Sandbox: no ptrace, smartcard, Kerberos or X11. Keep devices (webcam, mic,
  # security keys / passkeys).
  flatpak override --user org.mozilla.firefox \
    --disallow=devel --nosocket=pcsc --nosocket=fallback-x11 --nosocket=x11 \
    --nofilesystem=/run/.heim_org.h5l.kcm-socket

  # Enterprise policies (Flathub reads them from the systemconfig extension point).
  # Installs + pins Bitwarden and uBlock Origin, DuckDuckGo search, blank pages,
  # no telemetry/sponsored/AI, strict tracking protection, HTTPS-Only, system DNS.
  ff_policies_dir="/var/lib/flatpak/extension/org.mozilla.firefox.systemconfig/x86_64/stable/policies"
  ff_policies="$(cat "$FILES_DIR/firefox-policies.json")"
  if [[ "$(cat "$ff_policies_dir/policies.json" 2>/dev/null)" != "$ff_policies" ]]; then
    echo "==> Writing Firefox policies (needs sudo)..."
    sudo mkdir -p "$ff_policies_dir"
    printf '%s\n' "$ff_policies" | sudo tee "$ff_policies_dir/policies.json" >/dev/null
  fi

  ff_running=false
  if flatpak ps --columns=application 2>/dev/null | grep -qx org.mozilla.firefox; then
    ff_running=true
  fi

  python3 - "$HOME/.var/app/org.mozilla.firefox/config/mozilla/firefox" "$ff_running" <<'PY'
import configparser
import os
import re
import shutil
import sys

root, running = sys.argv[1], sys.argv[2] == "true"
ini_path = os.path.join(root, "profiles.ini")
if not os.path.exists(ini_path):
    print("    No Firefox profile yet; launch Firefox once, then re-run setup.")
    sys.exit(0)

ini = configparser.RawConfigParser()
ini.optionxform = str
ini.read(ini_path)
default = next((ini.get(s, "Default") for s in ini.sections()
                if s.startswith("Install") and ini.has_option(s, "Default")), None)
if not default:
    default = next((ini.get(s, "Path") for s in ini.sections()
                    if s.startswith("Profile") and ini.get(s, "Default", fallback="0") == "1"), None)
if not default:
    print("    Could not find the default Firefox profile, skipping.")
    sys.exit(0)
profile = os.path.join(root, default)

# Prefs that policies don't cover
PREFS = {
    "datareporting.usage.uploadEnabled": "false",
    "browser.crashReports.unsubmittedCheck.autoSubmit2": "false",
    "dom.private-attribution.submission.enabled": "false",
    "privacy.globalprivacycontrol.enabled": "true",
    "browser.ipProtection.enabled": "false",
    "signon.rememberSignons": "false",
    # Minimal toolbar: no bookmarks bar, account button or fire button
    "browser.toolbars.bookmarks.visibility": '"never"',
    "identity.fxaccounts.toolbar.enabled": "false",
    "browser.fireButton.enabled": "false",
    # Wayland: extension popups (Bitwarden) open at a fallback size, then are
    # re-created at their measured size; skip move-to-rect positioning (Mozilla
    # bug 1754950), which is implicated in that popup resize flicker.
    "widget.use-move-to-rect": "false",
}
user_js = "// Managed by setup.sh -- changes here are overwritten.\n" + "".join(
    f'user_pref("{k}", {v});\n' for k, v in PREFS.items())
user_js_path = os.path.join(profile, "user.js")
current = open(user_js_path, encoding="utf-8").read() if os.path.exists(user_js_path) else None
if current != user_js:
    with open(user_js_path, "w", encoding="utf-8") as f:
        f.write(user_js)
    print("    Wrote user.js (applies on next Firefox start).")

if running:
    print("    Firefox is running; close it and re-run setup to finish the one-time cleanup.")
    sys.exit(0)

# --- One-time cleanup (only while Firefox is closed) ---

# 1. Unused, never-launched profiles
profiles = [s for s in ini.sections() if s.startswith("Profile")]
keep, removed = [], []
for s in profiles:
    path = ini.get(s, "Path")
    full = os.path.join(root, path) if ini.get(s, "IsRelative", fallback="1") == "1" else path
    if path != default and not os.path.exists(os.path.join(full, "prefs.js")):
        shutil.rmtree(full, ignore_errors=True)
        removed.append(path)
    else:
        keep.append({k: v for k, v in ini.items(s)})
if removed:
    for s in profiles:
        ini.remove_section(s)
    for i, opts in enumerate(keep):
        sec = f"Profile{i}"
        ini.add_section(sec)
        for k, v in opts.items():
            if k != "Default":
                ini.set(sec, k, v)
        if opts["Path"] == default:
            ini.set(sec, "Default", "1")
    with open(ini_path, "w", encoding="utf-8") as f:
        ini.write(f, space_around_delimiters=False)
    print(f"    Removed unused profile(s): {', '.join(removed)}")

# 2. Cached telemetry / study / ad-context IDs
prefs_path = os.path.join(profile, "prefs.js")
drop = re.compile(r'^user_pref\("(toolkit\.telemetry\.cached(ClientID|ProfileGroupID)|'
                  r'datareporting\.dau\.cachedUsageProfile(ID|GroupID)|app\.normandy\.user_id|'
                  r'browser\.contextual-services\.contextId(\.timestamp-in-seconds)?|'
                  r'browser\.newtabpage\.activity-stream\.(impressionId|discoverystream\.spoc\.impressions))"')
lines = open(prefs_path, encoding="utf-8").read().splitlines(keepends=True)
kept = [l for l in lines if not drop.match(l)]
if len(kept) != len(lines):
    with open(prefs_path, "w", encoding="utf-8") as f:
        f.writelines(kept)
    print("    Cleared cached telemetry, study and ad-context IDs.")
PY
else
  echo "==> Firefox not installed, skipping its configuration."
fi
