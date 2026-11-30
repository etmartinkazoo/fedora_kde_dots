# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# Apps installed outside dnf/Flatpak: fonts, cursor theme, ChatGPT, Hex, agy,
# Herdr, Antigravity App.

font_dir="$HOME/.local/share/fonts/JetBrainsMono"
if ! compgen -G "$font_dir/*.ttf" &>/dev/null && ! fc-list : family 2>/dev/null | grep -qi "JetBrainsMono Nerd Font"; then
  echo "==> Installing JetBrainsMono Nerd Font..."
  mkdir -p "$font_dir"
  curl -fLo /tmp/JetBrainsMono.zip https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/JetBrainsMono.zip
  unzip -o -q /tmp/JetBrainsMono.zip -d "$font_dir"
  rm -f /tmp/JetBrainsMono.zip
  fc-cache -f "$HOME/.local/share/fonts"
else
  echo "==> JetBrainsMono Nerd Font already installed, skipping."
fi

cursor_dir="/usr/share/icons/Bibata-Original-Classic"
if [[ ! -f "$cursor_dir/index.theme" ]]; then
  echo "==> Installing Bibata Original Classic cursor theme..."
  curl -fLo /tmp/Bibata-Original-Classic.tar.xz https://github.com/ful1e5/Bibata_Cursor/releases/download/v2.0.7/Bibata-Original-Classic.tar.xz
  sudo tar -xJf /tmp/Bibata-Original-Classic.tar.xz -C /usr/share/icons --no-same-owner
  rm -f /tmp/Bibata-Original-Classic.tar.xz
else
  echo "==> Bibata Original Classic cursor theme already installed, skipping."
fi

if ! rpm -q chatgpt &>/dev/null; then
  echo "==> Installing ChatGPT desktop app..."
  # The RPM adds OpenAI's signed dnf repo, so "dnf upgrade" keeps it updated afterwards.
  curl -fLo /tmp/chatgpt.x86_64.rpm https://persistent.oaistatic.com/codex-app-prod/linux/rpm/latest/chatgpt.x86_64.rpm
  sudo dnf install -y /tmp/chatgpt.x86_64.rpm
  rm -f /tmp/chatgpt.x86_64.rpm
else
  echo "==> ChatGPT desktop app already installed, skipping."
fi

if ! rpm -q hex &>/dev/null && ! command -v hex &>/dev/null; then
  echo "==> Installing Hex (voice dictation)..."
  curl -fLo /tmp/hex.rpm https://anoma.ly/hex/download/linux-x64-rpm
  sudo dnf install -y /tmp/hex.rpm
  rm -f /tmp/hex.rpm
else
  echo "==> Hex already installed, skipping."
fi

if ! command -v agy &>/dev/null && [[ ! -x "$HOME/.local/bin/agy" ]]; then
  echo "==> Installing Antigravity CLI (agy)..."
  curl -fsSL https://antigravity.google/cli/install.sh | bash
else
  echo "==> Antigravity CLI (agy) already installed, skipping."
fi

# Antigravity App (Google's agent app, "Antigravity 2"). Linux ships only as a
# tarball (no repo; its built-in updater doesn't cover tarballs), so install to
# ~/.local/opt and update whenever the download page links a newer build.
# No checksum is published; the download is HTTPS from Google's storage.
ag_dir="$HOME/.local/opt/antigravity"
ag_url="$(curl -fsSL https://antigravity.google/download 2>/dev/null |
  grep -oE 'https://storage\.googleapis\.com/antigravity-public/antigravity-hub/[^"/]+/linux-x64/Antigravity\.tar\.gz' |
  head -n1 || true)"
ag_url="${ag_url:-https://storage.googleapis.com/antigravity-public/antigravity-hub/2.36.0-5596661662220288/linux-x64/Antigravity.tar.gz}"
ag_ver="$(sed -E 's|.*/antigravity-hub/([^/]+)/linux-x64/.*|\1|' <<<"$ag_url")"
if [[ "$(cat "$ag_dir/.installed-version" 2>/dev/null)" == "$ag_ver" ]]; then
  echo "==> Antigravity App $ag_ver already installed, skipping."
elif pgrep -f "^$ag_dir/antigravity" &>/dev/null; then
  echo "==> Antigravity App $ag_ver available; close Antigravity and re-run to update."
else
  echo "==> Installing Antigravity App $ag_ver..."
  ag_tmp="$(mktemp -d)"
  curl -fsSL -o "$ag_tmp/Antigravity.tar.gz" "$ag_url"
  tar -xzf "$ag_tmp/Antigravity.tar.gz" -C "$ag_tmp"
  mkdir -p "$(dirname "$ag_dir")"
  rm -rf "$ag_dir"
  mv "$ag_tmp/Antigravity-x64" "$ag_dir"
  rm -rf "$ag_tmp"
  printf '%s\n' "$ag_ver" > "$ag_dir/.installed-version"

  # Icon lives inside app.asar (Electron archive: 16-byte header, JSON index, data)
  python3 -I - "$ag_dir/resources/app.asar" "$ag_dir/icon.png" <<'PY' || true
import json, struct, sys
with open(sys.argv[1], "rb") as f:
    _, header_size, _, json_len = struct.unpack("<4I", f.read(16))
    entry = json.loads(f.read(json_len))["files"]["icon.png"]
    f.seek(8 + header_size + int(entry["offset"]))
    data = f.read(entry["size"])
open(sys.argv[2], "wb").write(data)
PY

  mkdir -p "$HOME/.local/bin"
  ln -sf "$ag_dir/antigravity" "$HOME/.local/bin/antigravity"
fi

# Antigravity launcher. ag_write_launcher stays defined for local/ modules
# (e.g. a second launcher for another Google account with its own HOME).
ag_apps="$HOME/.local/share/applications"
ag_write_launcher() { # <file> <name> <exec>; returns 0 if it changed
  local content
  content="[Desktop Entry]
Type=Application
Name=$2
Comment=Google Antigravity agent app
Exec=$3 %U
Icon=$ag_dir/icon.png
Terminal=false
Categories=Development;"
  if [[ "$(cat "$ag_apps/$1" 2>/dev/null)" != "$content" ]]; then
    mkdir -p "$ag_apps"
    printf '%s\n' "$content" > "$ag_apps/$1"
    update-desktop-database "$ag_apps" &>/dev/null || true
    return 0
  fi
  return 1
}
if [[ -x "$ag_dir/antigravity" ]] &&
   ag_write_launcher antigravity.desktop "Antigravity" "$ag_dir/antigravity"; then
  echo "==> Updated Antigravity launcher."
fi

# Herdr (terminals + coding agents) and herdr-core; the app updates both after
# this. The installer verifies its downloads' SHA-256 against the release manifest.
if [[ ! -x "$HOME/.local/bin/herdr-app" ]]; then
  echo "==> Installing Herdr..."
  curl -fsSL https://releases.herdr.dev/app/install.sh | sh
else
  echo "==> Herdr already installed, skipping (it updates itself)."
fi

# Starship prompt: official release binary into ~/.local/bin, SHA-256 verified;
# updated whenever a newer release exists. Config/shell hook come from stow.
starship_arch="$(uname -m)"
case "$starship_arch" in
  x86_64 | aarch64) starship_target="$starship_arch-unknown-linux-musl" ;;
  *) starship_target="" ;;
esac
if [[ -n "$starship_target" ]]; then
  starship_latest="$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/starship/starship/releases/latest | sed 's#.*/tag/v##')"
  starship_current="$("$HOME/.local/bin/starship" --version 2>/dev/null | awk 'NR==1 {print $2}' || true)"
  if [[ -n "$starship_latest" && "$starship_current" != "$starship_latest" ]]; then
    echo "==> Installing Starship $starship_latest..."
    starship_tmp="$(mktemp -d)"
    starship_url="https://github.com/starship/starship/releases/download/v$starship_latest/starship-$starship_target.tar.gz"
    curl -fsSLo "$starship_tmp/starship.tar.gz" "$starship_url"
    curl -fsSLo "$starship_tmp/starship.tar.gz.sha256" "$starship_url.sha256"
    if [[ "$(sha256sum "$starship_tmp/starship.tar.gz" | cut -d' ' -f1)" == "$(tr -d '[:space:]' < "$starship_tmp/starship.tar.gz.sha256")" ]]; then
      tar -xzf "$starship_tmp/starship.tar.gz" -C "$starship_tmp"
      install -m 755 "$starship_tmp/starship" "$HOME/.local/bin/starship"
    else
      echo "    Starship checksum mismatch; not installed."
    fi
    rm -rf "$starship_tmp"
  else
    echo "==> Starship ${starship_current:-} up to date, skipping."
  fi
fi

# Tern: removed entirely (binary and its data/shell-integration directory)
if [[ -e "$HOME/.local/bin/tern" || -e "$HOME/.tern" ]]; then
  echo "==> Removing Tern..."
  pkill -x tern 2>/dev/null || true
  rm -rf "$HOME/.local/bin/tern" "$HOME/.tern"
fi
