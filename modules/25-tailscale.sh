# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.
# Tailscale: mesh VPN + Tailscale SSH (replaces OpenSSH for inbound access).
# Installed from Tailscale's signed dnf repo, so dnf/automatic updates keep it current.

if ! rpm -q tailscale &>/dev/null; then
  echo "==> Installing Tailscale..."
  if [[ ! -f /etc/yum.repos.d/tailscale.repo ]]; then
    sudo dnf config-manager addrepo --overwrite \
      --from-repofile=https://pkgs.tailscale.com/stable/fedora/tailscale.repo
  fi
  sudo dnf install -y tailscale
else
  echo "==> Tailscale already installed, skipping."
fi

if rpm -q tailscale &>/dev/null; then
  if ! systemctl is-enabled tailscaled &>/dev/null; then
    sudo systemctl enable --now tailscaled
  fi

  # MagicDNS (100.100.100.100) can't do DNS-over-TLS; exempt only tailscale0 from
  # the strict system-wide DoT (Cloudflare stays encrypted for everything else).
  if write_root_file /etc/systemd/system/tailscaled.service.d/10-magicdns-no-dot.conf '[Service]
ExecStartPost=/bin/sh -c '"'"'for i in $(seq 30); do resolvectl dnsovertls tailscale0 no 2>/dev/null && exit 0; sleep 1; done; exit 0'"'"''; then
    sudo systemctl daemon-reload
    sudo systemctl restart tailscaled
  fi

  # Firewall: allow WireGuard so peers connect directly instead of via relays.
  # Tailscale SSH is handled inside tailscaled, so no SSH port is opened.
  if command -v firewall-cmd &>/dev/null &&
     ! sudo firewall-cmd --permanent --zone=laptop --query-port=41641/udp &>/dev/null; then
    sudo firewall-cmd --permanent --zone=laptop --add-port=41641/udp >/dev/null
    sudo firewall-cmd --reload >/dev/null
  fi

  # Log in (interactive: prints a URL to approve), with Tailscale SSH enabled and
  # you as operator (so `tailscale` and the tray icon work without sudo).
  ts_state="$(tailscale status --json 2>/dev/null | python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("BackendState",""))' 2>/dev/null || true)"
  if [[ "$ts_state" == "NeedsLogin" || "$ts_state" == "NoState" || -z "$ts_state" ]]; then
    if [[ -t 0 ]]; then
      echo "==> Logging in to Tailscale (open the URL it prints)..."
      sudo tailscale up --ssh --operator="$USER" || echo "    Tailscale login didn't finish; run: sudo tailscale up --ssh --operator=$USER"
    else
      echo "==> Tailscale needs login; run: sudo tailscale up --ssh --operator=$USER"
    fi
  else
    sudo tailscale set --ssh --operator="$USER" || true
  fi
fi
