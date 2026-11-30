# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.

# Flatpak remotes and apps (Ladybird from its own repo, ZapFast from FlatPark).

if ! flatpak remotes --columns=name | grep -qx flathub; then
  echo "==> Adding Flathub remote..."
  flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
fi

FLATPAKS=(
  org.kde.kwi
  org.mozilla.firefox
  org.mozilla.thunderbird
  com.slack.Slack
)

missing_flatpaks=()
for app in "${FLATPAKS[@]}"; do
  if ! flatpak info "$app" &>/dev/null; then
    missing_flatpaks+=("$app")
  fi
done

if (( ${#missing_flatpaks[@]} > 0 )); then
  echo "==> Installing missing Flatpaks: ${missing_flatpaks[*]}"
  flatpak install -y flathub "${missing_flatpaks[@]}"
else
  echo "==> All Flatpaks already installed, skipping."
fi


# Ladybird (for testing alongside Firefox) from Ladybird's own Flatpak repo
if ! flatpak info --user org.ladybird.Ladybird &>/dev/null; then
  echo "==> Installing Ladybird browser..."
  flatpak install --user -y --noninteractive https://flatpak.ladybird.org/ladybird.flatpakref
else
  echo "==> Ladybird already installed, skipping."
fi


# ZapFast from FlatPark (community Flatpak hub; runtimes come from Flathub).
# Docs: https://flatpark.org/docs/users/setup/
if ! flatpak remotes --user --columns=name | grep -qx flatpark; then
  echo "==> Adding FlatPark remote..."
  flatpak --user remote-add --if-not-exists flatpark https://dl.flatpark.org/flatpark.flatpakrepo
fi
if ! flatpak info --user rocks.zapfast.ZapFast &>/dev/null; then
  echo "==> Installing ZapFast..."
  flatpak install --user -y --noninteractive flatpark rocks.zapfast.ZapFast
else
  echo "==> ZapFast already installed, skipping."
fi
