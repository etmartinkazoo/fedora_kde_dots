# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# Thunderbird: sandbox, user.js (privacy/security/layout), one-time cleanup.

if flatpak info org.mozilla.thunderbird &>/dev/null; then
  echo "==> Configuring Thunderbird (privacy, security, layout)..."

  # Tighten the sandbox: GPU only (no camera/all devices), no ptrace, no GnuPG,
  # smartcard, Kerberos or X11 access. Thunderbird's OpenPGP uses its built-in RNP.
  flatpak override --user org.mozilla.thunderbird \
    --nodevice=all --device=dri --disallow=devel \
    --nofilesystem='~/.gnupg' --nofilesystem=xdg-run/gnupg \
    --nofilesystem=/run/.heim_org.h5l.kcm-socket \
    --nosocket=pcsc --nosocket=fallback-x11 --nosocket=x11

  tb_running=false
  if flatpak ps --columns=application 2>/dev/null | grep -qx org.mozilla.thunderbird; then
    tb_running=true
  fi

  python3 - "$HOME/.var/app/org.mozilla.thunderbird/.thunderbird" "$tb_running" <<'PY'
import configparser
import json
import os
import re
import shutil
import sys

root, running = sys.argv[1], sys.argv[2] == "true"
ini_path = os.path.join(root, "profiles.ini")
if not os.path.exists(ini_path):
    print("    No Thunderbird profile yet; launch Thunderbird once, then re-run setup.")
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
    print("    Could not find the default Thunderbird profile, skipping.")
    sys.exit(0)
profile = os.path.join(root, default)

PREFS = {
    # --- Telemetry and phoning home ---
    "datareporting.healthreport.uploadEnabled": False,
    "datareporting.policy.dataSubmissionEnabled": False,
    "datareporting.usage.uploadEnabled": False,
    "toolkit.telemetry.enabled": False,
    "toolkit.telemetry.unified": False,
    "toolkit.telemetry.archive.enabled": False,
    "browser.crashReports.unsubmittedCheck.autoSubmit2": False,
    "mailnews.start_page.enabled": False,
    "mail.inappnotifications.enabled": False,
    "mail.accounthub.thundermail.enabled": False,
    "extensions.htmlaboutaddons.recommendations.enabled": False,
    "extensions.getAddons.showPane": False,
    "network.connectivity-service.enabled": False,
    "network.captive-portal-service.enabled": False,
    # --- Privacy ---
    "mail.mdn.report.enabled": False,               # never send read receipts
    "mailnews.headers.sendUserAgent": False,        # don't reveal client/version in sent mail
    "mail.collect_email_address_outgoing": False,
    "mail.cloud_files.enabled": False,
    "network.cookie.cookieBehavior": 1,             # block third-party cookies
    "network.dns.disablePrefetch": True,
    "network.prefetch-next": False,
    "network.predictor.enabled": False,
    "privacy.globalprivacycontrol.enabled": True,
    # --- Security: no remote content, Simple HTML rendering ---
    "mailnews.message_display.disable_remote_image": True,
    "mailnews.display.prefer_plaintext": False,
    "mailnews.display.html_as": 3,
    "mailnews.display.disallow_mime_handlers": 1,
    "mail.phishing.detection.enabled": True,
    # --- Look: dark UI (follows KDE), messages always light ---
    "layout.css.prefers-color-scheme.content-override": 1,
    "browser.theme.content-theme": 1,
    "mail.dark-reader.enabled": False,
    "mail.dark-reader.show-toggle": False,
    # --- Layout: Apple Mail-like ---
    "mail.pane_config.dynamic": 2,                  # vertical 3-column view
    "mail.threadpane.listview": 0,                  # cards with preview
    "mail.threadpane.cardsview.rowcount": 3,
    "mailnews.default_sort_type": 18,               # by date
    "mailnews.default_sort_order": 2,               # newest first
    "mailnews.default_view_flags": 1,               # grouped by conversation
    "mail.uidensity": 1,
    "mail.tabs.autoHide": True,
}

def js(v):
    return ("true" if v else "false") if isinstance(v, bool) else json.dumps(v)

user_js = "// Managed by setup.sh -- changes here are overwritten.\n" + "".join(
    f'user_pref("{k}", {js(v)});\n' for k, v in PREFS.items())
user_js_path = os.path.join(profile, "user.js")
current = open(user_js_path, encoding="utf-8").read() if os.path.exists(user_js_path) else None
if current != user_js:
    with open(user_js_path, "w", encoding="utf-8") as f:
        f.write(user_js)
    print("    Wrote user.js (applies on next Thunderbird start).")

if running:
    print("    Thunderbird is running; close it and re-run setup to finish the one-time cleanup.")
    sys.exit(0)

# --- One-time cleanup (only while Thunderbird is closed) ---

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

# 2. prefs.js: broken calendar entries, the local "Home" calendar, cached telemetry IDs
prefs_path = os.path.join(profile, "prefs.js")
lines = open(prefs_path, encoding="utf-8").read().splitlines(keepends=True)
pat = re.compile(r'^user_pref\("([^"]+)",\s*(.*)\);\s*$')
cals = {}
for line in lines:
    m = pat.match(line)
    if m and m.group(1).startswith("calendar.registry."):
        cid, _, prop = m.group(1)[len("calendar.registry."):].partition(".")
        cals.setdefault(cid, {})[prop] = m.group(2)
drop_cals = {cid for cid, p in cals.items()
             if "type" not in p or "uri" not in p
             or (p.get("type") == '"storage"' and p.get("name") == '"Home"')}
drop_keys = {"toolkit.telemetry.cachedClientID", "toolkit.telemetry.cachedProfileGroupID",
             "datareporting.dau.cachedUsageProfileID", "datareporting.dau.cachedUsageProfileGroupID"}
out, changed = [], False
for line in lines:
    m = pat.match(line)
    if m:
        key = m.group(1)
        if key in drop_keys or (key.startswith("calendar.registry.") and
                                key[len("calendar.registry."):].partition(".")[0] in drop_cals):
            changed = True
            continue
        if key == "calendar.list.sortOrder" and drop_cals:
            ids = [i for i in json.loads(m.group(2)).split() if i not in drop_cals]
            new = f'user_pref("calendar.list.sortOrder", {json.dumps(" ".join(ids))});\n'
            changed |= new != line
            line = new
    out.append(line)
if changed:
    with open(prefs_path, "w", encoding="utf-8") as f:
        f.writelines(out)
    if drop_cals:
        names = [json.loads(cals[c].get("name", '"(unnamed)"')) for c in drop_cals]
        print(f"    Removed calendars: {', '.join(names)}")
    print("    Cleared cached telemetry IDs.")

# 3. Hide the spaces toolbar
xul_path = os.path.join(profile, "xulstore.json")
xul = json.load(open(xul_path, encoding="utf-8")) if os.path.exists(xul_path) else {}
win = xul.setdefault("chrome://messenger/content/messenger.xhtml", {})
if win.get("spacesToolbar", {}).get("hidden") != "true":
    win.setdefault("spacesToolbar", {})["hidden"] = "true"
    with open(xul_path, "w", encoding="utf-8") as f:
        json.dump(xul, f)
    print("    Hid the spaces toolbar.")
PY
else
  echo "==> Thunderbird not installed, skipping its configuration."
fi
