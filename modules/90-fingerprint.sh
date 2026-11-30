# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# Fingerprint enrollment (interactive).

# Fingerprint (power-button sensor) for sudo, login and the lock screen.
# PAM support is already on (authselect with-fingerprint); this only enrolls.
if command -v fprintd-list &>/dev/null && fprintd-list "$USER" 2>/dev/null | grep -q "no fingers enrolled"; then
  if [[ -t 0 ]]; then
    echo "==> Enrolling your right index finger: touch the power-button sensor repeatedly..."
    fprintd-enroll -f right-index-finger || echo "==> Fingerprint enrollment didn't finish; run 'fprintd-enroll' later."
  else
    echo "==> No fingerprint enrolled; run 'fprintd-enroll' in a terminal."
  fi
fi

