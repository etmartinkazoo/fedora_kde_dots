# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# System packages: update, install, remove, unwanted services.

echo "==> Updating system packages..."
sudo dnf upgrade --refresh -y

echo "==> Updating Flatpaks..."
flatpak update -y --noninteractive || true
flatpak update --user -y --noninteractive || true

PACKAGES=(
  git
  bash
  curl
  wget
  unzip
  ranger
  tmux
  neovim
  fastfetch
  papirus-icon-theme
  desktop-backgrounds-kde  # Fedora's original KDE wallpapers
  snapper                  # Btrfs snapshots around every dnf transaction
  libdnf5-plugin-actions   #   (dnf5 hook that calls snapper)
  dnf5-plugin-automatic    # automatic updates
  stow                     # dotfiles: symlinks stow/ packages into $HOME
  fd-find                  # fast find (Neovim/Telescope)
  ripgrep                  # fast grep (Neovim/Telescope)
  gh                       # GitHub CLI (from GitHub's signed repo, added below)
)

# Third-party repos needed by PACKAGES (dnf5: `config-manager addrepo`)
if ! dnf config-manager --help &>/dev/null; then
  sudo dnf install -y 'dnf-command(config-manager)'
fi
if [[ ! -f /etc/yum.repos.d/gh-cli.repo ]]; then
  echo "==> Adding GitHub CLI repo..."
  sudo dnf config-manager addrepo --from-repofile=https://cli.github.com/packages/rpm/gh-cli.repo
fi

missing_pkgs=()
for pkg in "${PACKAGES[@]}"; do
  if ! rpm -q "$pkg" &>/dev/null; then
    missing_pkgs+=("$pkg")
  fi
done

if (( ${#missing_pkgs[@]} > 0 )); then
  echo "==> Installing missing system packages: ${missing_pkgs[*]}"
  sudo dnf install -y "${missing_pkgs[@]}"
else
  echo "==> All system packages already installed, skipping."
fi

# Keep Fedora's wallpapers from being swept up by "dnf autoremove" below
if ! dnf repoquery --userinstalled --qf '%{name}\n' 2>/dev/null | grep -qx desktop-backgrounds-kde; then
  sudo dnf mark user -y desktop-backgrounds-kde &>/dev/null || true
fi

UNWANTED_PACKAGES=(
  firefox
  fedora-bookmarks
  # KDE PIM / Akonadi
  akonadi-server
  akonadi-server-mysql
  akonadi-import-wizard
  kdepim-runtime
  kmail
  kmail-account-wizard
  kontact
  korganizer
  kaddressbook
  akregator
  grantlee-editor
  pim-data-exporter
  pim-sieve-editor
  kunifiedpush
  # Redundant with your stack
  konsole
  kwrite
  neochat
  # Games & extra wallpapers
  kmahjongg
  kmines
  kpat
  plasma-workspace-wallpapers
  # Office & heavy optional runtimes
  libreoffice-core
  libreoffice-writer
  libreoffice-calc
  libreoffice-impress
  libreoffice-draw
  libreoffice-math
  libreoffice-help-en
  java-25-openjdk-headless
  qt6-qtwebengine
  # Unused KDE apps, media, scanning, remote desktop & installer leftovers
  dragon
  elisa-player
  kamoso
  kolourpaint
  skanpage
  kamera
  audiocd-kio
  qrca
  kfind
  krdc
  krfb
  krdp
  plasma-welcome
  mediawriter
  anaconda-live
  anaconda-webui
  # Crash reporting, Discover & KDE Connect
  abrt-desktop
  abrt-gui
  gnome-abrt
  plasma-discover
  plasma-discover-flatpak
  plasma-discover-notifier
  kde-connect
  kdeconnectd
  # Non-English IBus engines & accessibility
  ibus-anthy
  ibus-chewing
  ibus-hangul
  ibus-libpinyin
  ibus-m17n
  ibus-table
  ibus-typing-booster
  brltty
  orca
  kmouth
  # Live-installer leftovers, VM guest tools (this is real hardware), unused
  # storage stacks, LAN firmware cache server, duplicate syslog
  livesys-scripts
  open-vm-tools
  open-vm-tools-desktop
  virtualbox-guest-additions
  qemu-guest-agent
  stratisd
  stratis-cli
  iscsi-initiator-utils
  passim
  rsyslog
  # Inbound SSH is Tailscale SSH (tailnet identity, no open port); the ssh client stays
  openssh-server
)

# Intel-only daemons are useless on AMD; keep them on Intel machines
if [[ "$cpu_vendor" == "AuthenticAMD" ]]; then
  UNWANTED_PACKAGES+=(thermald intel-lpmd mcelog)
fi

present_unwanted=()
for pkg in "${UNWANTED_PACKAGES[@]}"; do
  if rpm -q "$pkg" &>/dev/null; then
    present_unwanted+=("$pkg")
  fi
done

if (( ${#present_unwanted[@]} > 0 )); then
  echo "==> Removing unwanted packages: ${present_unwanted[*]}"
  sudo dnf remove -y "${present_unwanted[@]}"
  sudo dnf autoremove -y
else
  echo "==> No unwanted packages installed, skipping."
fi

UNWANTED_SERVICES=(
  ModemManager.service
  NetworkManager-wait-online.service
)

for svc in "${UNWANTED_SERVICES[@]}"; do
  if systemctl is-enabled "$svc" &>/dev/null; then
    echo "==> Disabling $svc..."
    if [[ "$svc" == "ModemManager.service" ]]; then
      sudo systemctl disable --now "$svc"
    else
      sudo systemctl disable "$svc"
    fi
  else
    echo "==> $svc already disabled or absent, skipping."
  fi
done

# Smartcard daemon: not used (no smartcards / security-key PIV)
for unit in pcscd.socket pcscd.service; do
  if [[ "$(systemctl is-enabled "$unit" 2>/dev/null)" != "masked" ]] && systemctl list-unit-files "$unit" &>/dev/null; then
    echo "==> Masking $unit..."
    sudo systemctl mask --now "$unit" &>/dev/null || true
  fi
done

