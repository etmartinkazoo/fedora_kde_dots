# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.
# Rex (superlogical.com/rex): remote dev server. Installed from Rex's signed dnf
# repo (same repo file its install.sh writes), so dnf updates keep it current,
# then a personal server for this account via `rex server install` (systemd
# user service, started at boot, keeps running while logged out).
# Docs: https://www.superlogical.com/rex/docs/linux/installation

rex_repo="https://pkgs.superlogical.com/rex"

# Stable channel once it exists (no tagged releases yet), else preview.
if curl -fsSL -o /dev/null "$rex_repo/rpm/stable/x86_64/repodata/repomd.xml" 2>/dev/null; then
  rex_channel=stable
else
  rex_channel=preview
fi

# Fedora's unrelated Perl tool "Rex" (capital R) also owns /usr/bin/rex.
if rpm -q Rex &>/dev/null; then
  echo "==> Removing Fedora's unrelated Rex package (conflicts on /usr/bin/rex)..."
  sudo dnf remove -y Rex
fi

rex_repo_changed=false
if write_root_file /etc/yum.repos.d/rex.repo "[rex]
name=Rex ($rex_channel)
baseurl=$rex_repo/rpm/$rex_channel/\$basearch
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$rex_repo/keys/rex.asc"; then
  rex_repo_changed=true
fi

if ! rpm -q rex &>/dev/null; then
  echo "==> Installing Rex ($rex_channel)..."
  sudo dnf install -y rex
elif [[ "$rex_repo_changed" == true ]]; then
  echo "==> Rex channel is now $rex_channel, syncing..."
  sudo dnf distro-sync -y --refresh rex
else
  echo "==> Rex already installed, skipping (dnf upgrades keep it current)."
fi

# Personal server for this account (no system-wide rex.service/socket).
if command -v rex &>/dev/null; then
  if systemctl --user list-unit-files 'rex*' --no-legend 2>/dev/null | grep -q enabled; then
    echo "==> Rex server already set up, skipping."
  else
    echo "==> Setting up the Rex server for $USER..."
    rex server install
  fi
fi
