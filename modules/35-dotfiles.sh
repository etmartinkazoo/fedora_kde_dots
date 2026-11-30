# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.
# Dotfiles: symlink every package in stow/ into $HOME with GNU Stow, then
# reload whatever uses a package that changed.

if ! command -v "$STOW" &>/dev/null; then
  echo "==> GNU Stow not installed (packages module installs it), skipping dotfiles."
else
  echo "==> Linking dotfiles with stow..."
  for pkg_dir in "$STOW_DIR"/*/; do
    stow_pkg "$(basename "$pkg_dir")"
  done

  # Audio: restart WirePlumber so the default-mic rule takes effect
  if [[ "${STOW_CHANGED_wireplumber:-false}" == true ]] &&
     systemctl --user is-active wireplumber.service &>/dev/null; then
    systemctl --user restart wireplumber.service
  fi

  # User units: Flatpak updates (user apps), firmware update alerts, Hex/portal fixes
  if [[ "${STOW_CHANGED_systemd_user:-false}" == true ]]; then
    systemctl --user daemon-reload
  fi
  for timer in flatpak-update.timer firmware-update-check.timer; do
    if ! systemctl --user is-enabled "$timer" &>/dev/null; then
      systemctl --user enable --now "$timer"
    fi
  done

  # Portal health at login: restart xdg-desktop-portal if it came up outside the
  # Plasma session (no GlobalShortcuts, so Hex's Super+D can't bind). Also runs
  # now, which repairs a portal that is broken in the current session.
  if ! systemctl --user is-enabled portal-session-check.service &>/dev/null; then
    systemctl --user enable portal-session-check.service
  fi
  if [[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* ]]; then
    systemctl --user start portal-session-check.service || true
  fi

  # Neovim: install plugins (vim.pack) on first run, update them on later runs
  if command -v nvim &>/dev/null; then
    if [[ ! -d "$HOME/.local/share/nvim/site/pack/core/opt/mini.nvim" ]]; then
      echo "==> Installing Neovim plugins..."
      nvim --headless +qa &>/dev/null || echo "    Neovim plugin install failed; open nvim to retry."
    else
      nvim --headless "+lua vim.pack.update(nil, { force = true })" +qa &>/dev/null || true
    fi
  fi
fi
