# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# System hardening: firewall, DNS, NetworkManager, automatic updates,
# firmware metadata refresh, Btrfs snapshots.

# Firewall: nothing inbound except DHCPv6 and mDNS (FedoraWorkstation opens 1025-65535)
if command -v firewall-cmd &>/dev/null; then
  if ! sudo firewall-cmd --permanent --get-zones | tr ' ' '\n' | grep -qx laptop; then
    echo "==> Creating strict 'laptop' firewall zone..."
    sudo firewall-cmd --permanent --new-zone=laptop >/dev/null
    sudo firewall-cmd --permanent --zone=laptop --set-description="Inbound: DHCPv6 and mDNS only" >/dev/null
    for svc in dhcpv6-client mdns; do
      sudo firewall-cmd --permanent --zone=laptop --add-service="$svc" >/dev/null
    done
    sudo firewall-cmd --reload >/dev/null
  fi
  if [[ "$(sudo firewall-cmd --get-default-zone)" != "laptop" ]]; then
    echo "==> Making 'laptop' the default firewall zone..."
    sudo firewall-cmd --set-default-zone=laptop >/dev/null
  fi
  # Connections pinned to the old zone follow the default instead
  while IFS=: read -r con zone; do
    if [[ "$zone" == "FedoraWorkstation" ]]; then
      sudo nmcli connection modify "$con" connection.zone "" || true
    fi
  done < <(nmcli -t -f NAME,ZONE connection show 2>/dev/null)
fi

# DNS: no LLMNR (spoofable legacy name resolution on port 5355)
if write_root_file /etc/systemd/resolved.conf.d/90-no-llmnr.conf '[Resolve]
LLMNR=no'; then
  echo "==> Disabled LLMNR."
  sudo systemctl restart systemd-resolved
fi

# DNS: Cloudflare for everything (Domains=~. overrides the router's DNS), encrypted
# with DNS-over-TLS. Browsers use system DNS, so they follow this too.
if write_root_file /etc/systemd/resolved.conf.d/91-cloudflare-dns.conf '[Resolve]
DNS=1.1.1.1#cloudflare-dns.com 1.0.0.1#cloudflare-dns.com 2606:4700:4700::1111#cloudflare-dns.com 2606:4700:4700::1001#cloudflare-dns.com
FallbackDNS=
Domains=~.
DNSOverTLS=yes'; then
  echo "==> Using Cloudflare DNS (DNS-over-TLS)."
  sudo systemctl restart systemd-resolved
fi

# NetworkManager: IPv6 privacy addresses, no connectivity pings to fedoraproject.org
if write_root_file /etc/NetworkManager/conf.d/90-privacy.conf '[connectivity]
enabled=false

[connection-90-ipv6-privacy]
ipv6.ip6-privacy=2'; then
  echo "==> NetworkManager: IPv6 privacy addresses on, connectivity check off (applies on next connect)."
  sudo nmcli general reload conf || true
fi

# Automatic updates: all dnf updates daily (no automatic reboot)
if rpm -q dnf5-plugin-automatic &>/dev/null; then
  if write_root_file /etc/dnf/automatic.conf '[commands]
upgrade_type = default
download_updates = yes
apply_updates = yes
reboot = never

[emitters]
emit_via = stdio'; then
    echo "==> Configured automatic dnf updates."
  fi
  if ! systemctl is-enabled dnf5-automatic.timer &>/dev/null; then
    sudo systemctl enable --now dnf5-automatic.timer
  fi
fi

# Automatic Flatpak updates for system apps (root timer). User apps (Ladybird)
# are updated by the user timer from the systemd-user stow package.
fu_changed=false
write_root_file /etc/systemd/system/flatpak-update.service "$(cat "$FILES_DIR/flatpak-update.service")" && fu_changed=true
write_root_file /etc/systemd/system/flatpak-update.timer "$(cat "$FILES_DIR/flatpak-update.timer")" && fu_changed=true
if [[ "$fu_changed" == true ]]; then
  sudo systemctl daemon-reload
fi
if ! systemctl is-enabled flatpak-update.timer &>/dev/null; then
  sudo systemctl enable --now flatpak-update.timer
fi

# Firmware update alerts: fwupd's own timer refreshes LVFS metadata; the
# weekly notifier (user timer + script) comes from the systemd-user/bin stow
# packages. Nothing is installed automatically -- run `fwupdmgr update` yourself.
if command -v fwupdmgr &>/dev/null && ! systemctl is-enabled fwupd-refresh.timer &>/dev/null; then
  sudo systemctl enable --now fwupd-refresh.timer
fi

# Btrfs snapshots of / before and after every dnf transaction
if command -v snapper &>/dev/null && [[ "$(findmnt -no FSTYPE /)" == "btrfs" ]]; then
  if ! sudo snapper list-configs 2>/dev/null | awk '{print $1}' | grep -qx root; then
    echo "==> Creating snapper config for / ..."
    sudo snapper -c root create-config /
    sudo snapper -c root set-config TIMELINE_CREATE=no NUMBER_CLEANUP=yes NUMBER_LIMIT=10 NUMBER_LIMIT_IMPORTANT=5
  fi
  if write_root_file /etc/dnf/libdnf5-plugins/actions.d/snapper.actions "$(cat "$FILES_DIR/snapper.actions")"; then
    echo "==> Enabled snapper snapshots around dnf transactions."
  fi
fi
