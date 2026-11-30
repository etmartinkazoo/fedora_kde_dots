#!/usr/bin/env bash
# Fedora KDE setup (AMD and Intel). Idempotent: safe to re-run any time.
#
#   ./setup.sh                 run every module in modules/, in order
#   ./setup.sh kde firefox     run only the named modules
#   ./setup.sh --list          list modules
#
# Static config files live in stow/<package>/ and are symlinked into $HOME by
# the "dotfiles" module; generated or root-owned config lives in the modules
# (larger system files in files/). Machine-specific modules go in local/
# (gitignored), named NN-name.sh like modules/.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
export DOTFILES_DIR
# shellcheck source=lib/common.sh
source "$DOTFILES_DIR/lib/common.sh"

module_name() { local n; n="$(basename "$1" .sh)"; echo "${n#[0-9][0-9]-}"; }

# modules/ (published) and local/ (gitignored, machine-specific), ordered by
# their NN- prefix so a local module can slot in between published ones.
mapfile -t all_modules < <(
  for f in "$DOTFILES_DIR"/modules/[0-9][0-9]-*.sh "$DOTFILES_DIR"/local/[0-9][0-9]-*.sh; do
    [[ -f "$f" ]] && printf '%s\t%s\n' "$(basename "$f")" "$f"
  done | sort | cut -f2
)

if [[ "${1:-}" == "--list" || "${1:-}" == "-l" ]]; then
  for m in "${all_modules[@]}"; do module_name "$m"; done
  exit 0
fi

selected=()
for m in "${all_modules[@]}"; do
  if (( $# == 0 )) || [[ " $* " == *" $(module_name "$m") "* ]]; then
    selected+=("$m")
  fi
done
if (( ${#selected[@]} == 0 )); then
  echo "No module named: $*" >&2
  echo "Modules: $(for m in "${all_modules[@]}"; do printf '%s ' "$(module_name "$m")"; done)" >&2
  exit 2
fi

echo "==> Detected CPU vendor: ${cpu_vendor:-unknown}"
for m in "${selected[@]}"; do
  echo "### $(module_name "$m")"
  # shellcheck source=/dev/null
  source "$m"
done

echo "==> Setup complete!"
