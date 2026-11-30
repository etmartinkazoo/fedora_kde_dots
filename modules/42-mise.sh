# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.
# mise: tool version manager. Global tools (node, ruby, rust @latest, prebuilt
# binaries) come from stow/mise/.config/mise/config.toml; the shell hook from
# stow/bash/.bashrc.d/mise.sh.

if [[ ! -x "$HOME/.local/bin/mise" ]]; then
  echo "==> Installing mise..."
  curl -fsSL https://mise.run | sh
else
  echo "==> mise already installed, updating it..."
  "$HOME/.local/bin/mise" self-update -y &>/dev/null || true
fi

if [[ -x "$HOME/.local/bin/mise" ]]; then
  mise="$HOME/.local/bin/mise"
  echo "==> Installing/upgrading mise tools (node, ruby, rust, language servers)..."
  "$mise" install -y || echo "    Some mise tools failed to install; run 'mise install' to retry."
  "$mise" upgrade -y &>/dev/null || true
  # Make the tools usable by the rest of this run (same as the ~/.bashrc hook)
  eval "$("$mise" activate bash --shims)"
  # rust-analyzer for Neovim, from the same rustup toolchain mise installed
  if command -v rustup &>/dev/null && ! rustup component list --installed 2>/dev/null | grep -q '^rust-analyzer'; then
    rustup component add rust-analyzer || true
  fi
fi
