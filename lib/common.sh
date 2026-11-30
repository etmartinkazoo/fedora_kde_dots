# shellcheck shell=bash
# Shared helpers and variables for setup.sh modules.

DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
FILES_DIR="$DOTFILES_DIR/files"
STOW_DIR="$DOTFILES_DIR/stow"
STOW="${STOW:-stow}"

# Tools installed into ~/.local/bin (mise, starship, herdr, ...) are usable by
# later modules without re-sourcing ~/.bashrc.
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

cpu_vendor="$(awk -F': ' '/^vendor_id/ {print $2; exit}' /proc/cpuinfo)"

# Write a root-owned config file only when its content differs. Returns 0 if changed.
write_root_file() {
  local path="$1" content="$2"
  if [[ "$(sudo cat "$path" 2>/dev/null)" != "$content" ]]; then
    sudo mkdir -p "$(dirname "$path")"
    printf '%s\n' "$content" | sudo tee "$path" >/dev/null
    return 0
  fi
  return 1
}

# stow_pkg <name>: symlink stow/<name>/ into $HOME (per-file links, no folding,
# so apps never write into the repo by accident). A real file already at a
# target is replaced when identical, otherwise moved aside to *.pre-stow.<date>.
# Sets STOW_CHANGED_<name> (dashes -> underscores) to true when the package's
# content changed since the last run, so modules can reload what uses it.
stow_pkg() {
  local pkg="$1" var="STOW_CHANGED_${1//-/_}" src rel target sum state
  while IFS= read -r -d '' src; do
    rel="${src#"$STOW_DIR/$pkg/"}"
    target="$HOME/$rel"
    if [[ -e "$target" && ! -L "$target" ]]; then
      if cmp -s "$src" "$target"; then
        rm -f "$target"
      else
        mv "$target" "$target.pre-stow.$(date +%Y%m%d%H%M%S)"
        echo "    Moved existing $target aside (*.pre-stow.*)"
      fi
    fi
  done < <(find "$STOW_DIR/$pkg" -type f -print0)
  "$STOW" --dir="$STOW_DIR" --target="$HOME" --no-folding --restow "$pkg"

  state="$HOME/.local/state/dotfiles/stow-$pkg.sha256"
  sum="$(cd "$STOW_DIR/$pkg" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)"
  mkdir -p "$(dirname "$state")"
  if [[ "$(cat "$state" 2>/dev/null)" != "$sum" ]]; then
    printf '%s\n' "$sum" > "$state"
    printf -v "$var" '%s' true
  else
    printf -v "$var" '%s' false
  fi
}
