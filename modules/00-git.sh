# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.
# Git identity: create ~/.gitconfig on first run, asking for name and email.

if [[ ! -f "$HOME/.gitconfig" ]]; then
  if [[ -t 0 ]]; then
    echo "==> No ~/.gitconfig yet; setting up your git identity."
    git_name="" git_email=""
    while [[ -z "$git_name" ]]; do read -rp "    Full name: " git_name; done
    while [[ ! "$git_email" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; do
      read -rp "    Email: " git_email
    done
    git config --global user.name "$git_name"
    git config --global user.email "$git_email"
    git config --global init.defaultBranch main
    git config --global pull.rebase true
    echo "==> Wrote ~/.gitconfig."
  else
    echo "==> No ~/.gitconfig and no terminal to ask in; run setup.sh interactively to create it."
  fi
else
  echo "==> ~/.gitconfig present, skipping."
fi
