# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# KDE Plasma / KWin: appearance, input, workspaces, titlebar, effects,
# panel, wallpaper, cursor, shortcuts.

if command -v kwriteconfig6 &>/dev/null && command -v kreadconfig6 &>/dev/null; then
  echo "==> Configuring KDE appearance, keyboard, workspaces, titlebar, and shortcuts..."
  kde_changed=false
  icons_changed=false

  set_kconfig() {
    local file="$1" group="$2" key="$3" desired="$4"
    local current
    current="$(kreadconfig6 --file "$file" --group "$group" --key "$key" 2>/dev/null || true)"
    if [[ "$current" != "$desired" ]]; then
      kwriteconfig6 --file "$file" --group "$group" --key "$key" "$desired"
      kde_changed=true
      return 0
    fi
    return 1
  }

  # Icon theme (Papirus) and default terminal/fixed-width font (JetBrainsMono Nerd Font)
  if set_kconfig kdeglobals Icons Theme Papirus; then
    icons_changed=true
  fi
  set_kconfig kdeglobals General fixed "JetBrainsMono Nerd Font,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1" || true

  # Wallpaper: KDE "Next" on the desktop and lock screen. Fedora's originals
  # (F45) stay installed and selectable in the wallpaper picker.
  wallpaper="file:///usr/share/wallpapers/Next/"
  if [[ -d /usr/share/wallpapers/Next ]]; then
    lock_current="$(kreadconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image 2>/dev/null || true)"
    if [[ "$lock_current" != "$wallpaper" ]]; then
      kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.image
      kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "$wallpaper"
      kde_changed=true
    fi
    wallpaper_script="
      const img = \"$wallpaper\";
      let changed = false;
      for (const d of desktops()) {
        if (d.wallpaperPlugin !== \"org.kde.image\") { d.wallpaperPlugin = \"org.kde.image\"; changed = true; }
        d.currentConfigGroup = [\"Wallpaper\", \"org.kde.image\", \"General\"];
        if (d.readConfig(\"Image\") !== img) { d.writeConfig(\"Image\", img); changed = true; }
      }
      print(changed ? \"CHANGED\n\" : \"UNCHANGED\n\");
    "
    if command -v qdbus-qt6 &>/dev/null && pgrep -x plasmashell &>/dev/null; then
      if wp_out="$(qdbus-qt6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$wallpaper_script" 2>/dev/null)" &&
         grep -qx "CHANGED" <<<"$wp_out"; then
        kde_changed=true
      fi
    fi
  fi

  # Clipboard history only for the current session (copied passwords never hit disk)
  if set_kconfig klipperrc General KeepClipboardContents false; then
    rm -f "$HOME/.local/share/klipper/history2.lst"
  fi

  # File indexing (Baloo) off, and its index removed
  if command -v balooctl6 &>/dev/null &&
     [[ "$(kreadconfig6 --file baloofilerc --group "Basic Settings" --key Indexing-Enabled)" != "false" ]]; then
    echo "==> Disabling Baloo file indexing..."
    balooctl6 disable &>/dev/null || true
    balooctl6 purge &>/dev/null || true
    kwriteconfig6 --file baloofilerc --group "Basic Settings" --key Indexing-Enabled false
  fi

  # Kwi terminal (Flatpak): 85% opacity with KWin blur behind it, the same
  # frosted look as the panel. (Kwi 0.1.x has no padding setting; its terminal
  # margins are fixed in the app. Waiting on upstream.)
  mkdir -p "$HOME/.var/app/org.kde.kwi/config"
  set_kconfig "$HOME/.var/app/org.kde.kwi/config/kwirc" Appearance BackgroundOpacity 0.85 || true
  set_kconfig "$HOME/.var/app/org.kde.kwi/config/kwirc" Appearance BackgroundBlur true || true

  # Cursor theme (Bibata Original Classic)
  cursor_changed=false
  if [[ -f /usr/share/icons/Bibata-Original-Classic/index.theme ]] &&
     set_kconfig kcminputrc Mouse cursorTheme Bibata-Original-Classic; then
    cursor_changed=true
  fi

  # Swap Ctrl and Caps Lock
  set_kconfig kxkbrc Layout ResetOldOptions true || true
  set_kconfig kxkbrc Layout Options "ctrl:swapcaps" || true

  # Titlebars: close button only (no minimize/maximize). KWin reads the
  # kdecoration2 group; GTK/Flatpak apps get the same layout via their settings.
  set_kconfig kwinrc org.kde.kdecoration2 ButtonsOnRight X || true
  if [[ -n "$(kreadconfig6 --file kwinrc --group org.kde.kdecoration3 --key ButtonsOnRight)" ]]; then
    kwriteconfig6 --file kwinrc --group org.kde.kdecoration3 --key ButtonsOnRight --delete
  fi
  for gtk_ini in "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini"; do
    if [[ "$(kreadconfig6 --file "$gtk_ini" --group Settings --key gtk-decoration-layout)" != "icon:close" ]]; then
      mkdir -p "$(dirname "$gtk_ini")"
      kwriteconfig6 --file "$gtk_ini" --group Settings --key gtk-decoration-layout "icon:close"
      kde_changed=true
    fi
  done
  xsettings="$HOME/.config/xsettingsd/xsettingsd.conf"
  if [[ -f "$xsettings" ]] && grep -q '^Gtk/DecorationLayout' "$xsettings" &&
     ! grep -qx 'Gtk/DecorationLayout "icon:close"' "$xsettings"; then
    sed -i 's|^Gtk/DecorationLayout .*|Gtk/DecorationLayout "icon:close"|' "$xsettings"
  fi

  # Virtual desktops (4 workspaces)
  set_kconfig kwinrc Desktops Number 4 || true
  set_kconfig kwinrc Desktops Rows 1 || true

  # Disable workspace switching animations
  set_kconfig kwinrc Plugins slideEnabled false || true
  set_kconfig kwinrc Plugins fadedesktopEnabled false || true

  # Disable the bouncing app-launch cursor
  set_kconfig kwinrc Plugins startupfeedbackEnabled false || true
  set_kconfig klaunchrc FeedbackStyle BusyCursor false || true
  set_kconfig klaunchrc BusyCursorSettings Bouncing false || true

  # Maximize-with-gaps KWin script: files come from the kwin-gaps stow package
  gaps_script_changed="${STOW_CHANGED_kwin_gaps:-false}"
  if [[ "$gaps_script_changed" == true ]]; then
    kde_changed=true
  fi
  set_kconfig kwinrc Plugins maximize-gapsEnabled true || true

  # Move panel workspace switcher (pager) to the left side of the right-hand module
  panel_script='
    const rightSideTypes = [
      "org.kde.plasma.marginsseparator",
      "org.kde.plasma.systemtray",
      "org.kde.plasma.digitalclock",
      "org.kde.plasma.showdesktop"
    ];
    let changed = false;
    for (const panel of panels()) {
      const widgetIds = panel.widgetIds.map(String);
      const pagerId = widgetIds.find(id => {
        const w = panel.widgetById(Number(id));
        return w && w.type === "org.kde.plasma.pager";
      });
      if (!pagerId) continue;

      panel.currentConfigGroup = ["General"];
      const currentRaw = String(panel.readConfig("AppletOrder") || "").trim();
      const order = currentRaw ? currentRaw.split(";").filter(Boolean) : widgetIds.slice();
      for (const id of widgetIds) {
        if (!order.includes(id)) order.push(id);
      }

      const withoutPager = order.filter(id => id !== pagerId);
      let targetIdx = -1;
      for (let i = 0; i < withoutPager.length; i++) {
        const w = panel.widgetById(Number(withoutPager[i]));
        if (w && rightSideTypes.includes(w.type)) {
          targetIdx = i;
          break;
        }
      }
      if (targetIdx === -1) {
        const taskIdx = withoutPager.findIndex(id => {
          const w = panel.widgetById(Number(id));
          return w && (w.type === "org.kde.plasma.icontasks" || w.type === "org.kde.plasma.taskmanager");
        });
        if (taskIdx !== -1) targetIdx = taskIdx + 1;
      }
      if (targetIdx === -1) continue;

      const desired = withoutPager.slice();
      desired.splice(targetIdx, 0, pagerId);
      const desiredStr = desired.join(";");
      if (desiredStr !== currentRaw) {
        panel.currentConfigGroup = ["General"];
        panel.writeConfig("AppletOrder", desiredStr);
        changed = true;
      }
    }
    print(changed ? "CHANGED\n" : "UNCHANGED\n");
  '

  panel_updated=false
  if command -v qdbus-qt6 &>/dev/null && pgrep -x plasmashell &>/dev/null; then
    if panel_out="$(qdbus-qt6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$panel_script" 2>/dev/null)"; then
      panel_updated=true
      if grep -qx "CHANGED" <<<"$panel_out"; then
        kde_changed=true
      fi
    fi
  fi

  applets_rc="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
  if [[ "$panel_updated" == false && -f "$applets_rc" ]] && command -v python3 &>/dev/null; then
    while IFS=$'\t' read -r cid desired_order; do
      [[ -n "$cid" && -n "$desired_order" ]] || continue
      kwriteconfig6 --file plasma-org.kde.plasma.desktop-appletsrc \
        --group Containments --group "$cid" --group General --key AppletOrder "$desired_order"
      kde_changed=true
    done < <(python3 - "$applets_rc" <<'PY'
import re
import sys

RIGHT_TYPES = {
    "org.kde.plasma.marginsseparator",
    "org.kde.plasma.systemtray",
    "org.kde.plasma.digitalclock",
    "org.kde.plasma.showdesktop",
}
TASK_TYPES = {"org.kde.plasma.icontasks", "org.kde.plasma.taskmanager"}

panels = {}
applets = {}
orders = {}
section = None

with open(sys.argv[1], "r", encoding="utf-8") as f:
    for raw in f:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line
            continue
        if "=" not in line or not section:
            continue
        key, val = line.split("=", 1)
        m = re.fullmatch(r"\[Containments\]\[(\d+)\]", section)
        if m and key == "plugin":
            panels[m.group(1)] = val
            continue
        m = re.fullmatch(r"\[Containments\]\[(\d+)\]\[Applets\]\[(\d+)\]", section)
        if m and key == "plugin":
            applets.setdefault(m.group(1), {})[m.group(2)] = val
            continue
        m = re.fullmatch(r"\[Containments\]\[(\d+)\]\[General\]", section)
        if m and key == "AppletOrder":
            orders[m.group(1)] = val.strip()

for cid, plugin in panels.items():
    if plugin != "org.kde.panel":
        continue
    widgets = applets.get(cid, {})
    pager_ids = [aid for aid, wtype in widgets.items() if wtype == "org.kde.plasma.pager"]
    if not pager_ids:
        continue
    pager_id = pager_ids[0]
    current_raw = orders.get(cid, "")
    order = [x for x in current_raw.split(";") if x] if current_raw else sorted(widgets.keys(), key=int)
    for aid in sorted(widgets.keys(), key=int):
        if aid not in order:
            order.append(aid)
    without_pager = [x for x in order if x != pager_id]
    target_idx = next((i for i, aid in enumerate(without_pager) if widgets.get(aid) in RIGHT_TYPES), None)
    if target_idx is None:
        task_idx = next((i for i, aid in enumerate(without_pager) if widgets.get(aid) in TASK_TYPES), None)
        if task_idx is not None:
            target_idx = task_idx + 1
    if target_idx is None:
        continue
    desired = without_pager[:target_idx] + [pager_id] + without_pager[target_idx:]
    desired_str = ";".join(desired)
    if desired_str != current_raw:
        print(f"{cid}\t{desired_str}")
PY
    )
  fi

  # Workspace switching (Super + 1..4) and move window (Super + Shift + 1..4)
  # On Wayland, Shift+digit arrives as the shifted symbol (Meta+Shift+1 -> Meta+!),
  # so bind the US-layout symbol alongside the Shift+digit form.
  shifted=("" "!" "@" "#" "\$")
  for i in 1 2 3 4; do
    set_kconfig kglobalshortcutsrc plasmashell "activate task manager entry $i" "none,Meta+$i,Activate Task Manager Entry $i" || true
    set_kconfig kglobalshortcutsrc kwin "Switch to Desktop $i" "Meta+$i,Ctrl+F$i,Switch to Desktop $i" || true
    set_kconfig kglobalshortcutsrc kwin "Window to Desktop $i" "Meta+${shifted[$i]}"$'\t'"Meta+Shift+$i,none,Window to Desktop $i" || true
  done

  # App launchers: Super launches apps/system tools, Alt manages windows.
  #   Super+Enter terminal, Super+Shift+Enter browser, Super+Alt+Enter 2nd browser,
  #   Super+E mail, Super+F files, Super+C ChatGPT, Super+S Slack, Super+Space search.
  #   Plasma defaults kept: Super+I settings, Super+Esc system monitor, Super+. emoji,
  #   Super+V clipboard, Super+L lock, Super+Shift+S screenshot.
  set_launch() {
    local desktop="$1" keys="$2" current
    current="$(kreadconfig6 --file kglobalshortcutsrc --group services --group "$desktop" --key _launch 2>/dev/null || true)"
    if [[ "$current" != "$keys" ]]; then
      kwriteconfig6 --file kglobalshortcutsrc --group services --group "$desktop" --key _launch "$keys"
      kde_changed=true
    fi
  }
  set_launch org.kde.kwi.desktop              "Meta+Return"
  set_launch org.mozilla.firefox.desktop      "Meta+Shift+Return"
  set_launch org.ladybird.Ladybird.desktop    "Meta+Alt+Return"
  set_launch org.mozilla.thunderbird.desktop  "Meta+E"
  set_launch org.kde.dolphin.desktop          "Meta+F"
  set_launch chatgpt.desktop                  "Meta+C"
  set_launch com.slack.Slack.desktop          "Meta+S"
  set_launch org.kde.krunner.desktop          $'Meta+Space\tAlt+Space\tAlt+F2\tSearch'

  # Hex: Annotate was bound to Meta+D, colliding with dictation; restore its F9 default
  if grep -q '^\[anomaly.hex\]' "${XDG_CONFIG_HOME:-$HOME/.config}/kglobalshortcutsrc" 2>/dev/null; then
    set_kconfig kglobalshortcutsrc anomaly.hex capture-F9 "F9,F9,Annotate" || true
  fi

  # Window management shortcuts (Alt + key)
  # Alt+A / Alt+S go to the maximize-gaps script's tiling (same gaps as maximize)
  set_kconfig kglobalshortcutsrc kwin "Window Quick Tile Left"  "Meta+Left,Meta+Left,Quick Tile Window to the Left" || true
  set_kconfig kglobalshortcutsrc kwin "Window Quick Tile Right" "Meta+Right,Meta+Right,Quick Tile Window to the Right" || true
  set_kconfig kglobalshortcutsrc kwin "TileLeftWithGaps"        "Alt+A,Alt+A,Tile Window Left (with gaps)" || true
  set_kconfig kglobalshortcutsrc kwin "TileRightWithGaps"       "Alt+S,Alt+S,Tile Window Right (with gaps)" || true
  set_kconfig kglobalshortcutsrc kwin "Window Minimize"         "Alt+H,Meta+PgDown,Minimize Window" || true
  set_kconfig kglobalshortcutsrc kwin "Window Close"            "Alt+W,Alt+F4,Close Window" || true
  set_kconfig kglobalshortcutsrc kwin "Show Desktop"            "Alt+D,Meta+D,Peek at Desktop" || true
  # Alt+M goes to the maximize-gaps script's own toggle (no resize flicker)
  set_kconfig kglobalshortcutsrc kwin "Window Maximize"         "Meta+PgUp,Meta+PgUp,Maximize Window" || true
  set_kconfig kglobalshortcutsrc kwin "MaximizeWithGaps"        "Alt+M,Alt+M,Maximize Window (with gaps)" || true
  set_kconfig kglobalshortcutsrc kwin "Make Window Fullscreen"  "Alt+F,none,Make Window Fullscreen" || true

  if [[ "$icons_changed" == true && -x /usr/libexec/plasma-changeicons && -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]]; then
    /usr/libexec/plasma-changeicons Papirus &>/dev/null || true
  fi

  if [[ "$cursor_changed" == true ]] && command -v plasma-apply-cursortheme &>/dev/null && [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]]; then
    plasma-apply-cursortheme Bibata-Original-Classic &>/dev/null || true
  fi

  if [[ "$kde_changed" == true ]]; then
    if command -v qdbus-qt6 &>/dev/null && { pgrep -x kwin_wayland &>/dev/null || pgrep -x kwin_x11 &>/dev/null; }; then
      if [[ "$gaps_script_changed" == true ]]; then
        qdbus-qt6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript maximize-gaps &>/dev/null || true
      fi
      qdbus-qt6 org.kde.KWin /KWin reconfigure &>/dev/null || true
      qdbus-qt6 org.kde.KWin /Scripting org.kde.kwin.Scripting.start &>/dev/null || true
      # Free Alt+M from KWin's maximize (now Meta+PgUp) so the gaps script can own it
      if command -v gdbus &>/dev/null; then
        gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
          --method org.kde.KGlobalAccel.setForeignShortcutKeys \
          "['kwin','Window Maximize','KWin','Maximize Window']" "[([285212694, 0, 0, 0],)]" &>/dev/null || true
        gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
          --method org.kde.KGlobalAccel.setForeignShortcutKeys \
          "['kwin','Window Quick Tile Left','KWin','Quick Tile Window to the Left']" "[([285212690, 0, 0, 0],)]" &>/dev/null || true
        gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
          --method org.kde.KGlobalAccel.setForeignShortcutKeys \
          "['kwin','Window Quick Tile Right','KWin','Quick Tile Window to the Right']" "[([285212692, 0, 0, 0],)]" &>/dev/null || true
        # Window to Desktop 1..4: Meta+!/@/#/$ (what Wayland delivers) plus Meta+Shift+digit
        sym_keys=(0 33 64 35 36)
        for i in 1 2 3 4; do
          gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
            --method org.kde.KGlobalAccel.setForeignShortcutKeys \
            "['kwin','Window to Desktop $i','KWin','Window to Desktop $i']" \
            "[([$((0x10000000 + sym_keys[i])), 0, 0, 0],), ([$((0x12000030 + i)), 0, 0, 0],)]" &>/dev/null || true
        done
        qdbus-qt6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript maximize-gaps &>/dev/null || true
        qdbus-qt6 org.kde.KWin /Scripting org.kde.kwin.Scripting.start &>/dev/null || true
      fi
      for effect in slide fadedesktop startupfeedback; do
        qdbus-qt6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect "$effect" &>/dev/null || true
      done
    fi
    echo "==> KDE configuration updated (log out and back in if shortcuts/keyboard changes don't take effect immediately)."
  else
    echo "==> KDE configuration already up to date, skipping."
  fi
else
  echo "==> kwriteconfig6/kreadconfig6 not found, skipping KDE configuration."
fi
