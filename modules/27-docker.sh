# shellcheck shell=bash
# Sourced by setup.sh; helpers come from lib/common.sh.
# Docker Engine from Docker's signed dnf repo (so dnf/automatic updates keep it
# current), plus the Linux post-install steps.
# Docs: https://docs.docker.com/engine/install/fedora/
#       https://docs.docker.com/engine/install/linux-postinstall/

# Conflicting packages: the old distro "docker" names Docker lists, plus Fedora's
# Moby build and podman-docker (both own /usr/bin/docker). Podman itself stays.
DOCKER_CONFLICTS=(
  docker docker-client docker-client-latest docker-common docker-latest
  docker-latest-logrotate docker-logrotate docker-selinux docker-engine-selinux
  docker-engine moby-engine podman-docker
)
present_conflicts=()
for pkg in "${DOCKER_CONFLICTS[@]}"; do
  if rpm -q "$pkg" &>/dev/null; then
    present_conflicts+=("$pkg")
  fi
done
if (( ${#present_conflicts[@]} > 0 )); then
  echo "==> Removing packages that conflict with Docker: ${present_conflicts[*]}"
  sudo dnf remove -y "${present_conflicts[@]}"
fi

if [[ ! -f /etc/yum.repos.d/docker-ce.repo ]]; then
  echo "==> Adding Docker repo..."
  sudo dnf config-manager addrepo --from-repofile=https://download.docker.com/linux/fedora/docker-ce.repo
fi

DOCKER_PACKAGES=(
  docker-ce
  docker-ce-cli
  containerd.io
  docker-buildx-plugin
  docker-compose-plugin
)
missing_docker=()
for pkg in "${DOCKER_PACKAGES[@]}"; do
  if ! rpm -q "$pkg" &>/dev/null; then
    missing_docker+=("$pkg")
  fi
done
if (( ${#missing_docker[@]} > 0 )); then
  echo "==> Installing Docker Engine: ${missing_docker[*]}"
  sudo dnf install -y "${missing_docker[@]}"
else
  echo "==> Docker Engine already installed, skipping."
fi

# Post-install: default to the "local" log driver, which rotates and compresses
# (the json-file default grows without bound). Applies to new containers.
if write_root_file /etc/docker/daemon.json '{
  "log-driver": "local"
}'; then
  docker_config_changed=true
else
  docker_config_changed=false
fi

# Post-install: start Docker and containerd on boot.
for svc in docker.service containerd.service; do
  if ! systemctl is-enabled "$svc" &>/dev/null; then
    sudo systemctl enable --now "$svc"
  fi
done
if [[ "$docker_config_changed" == true ]] && systemctl is-active docker &>/dev/null; then
  sudo systemctl restart docker
fi

# Post-install: run docker without sudo via the docker group (root-equivalent).
if ! getent group docker &>/dev/null; then
  sudo groupadd docker
fi
if ! id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
  echo "==> Adding $USER to the docker group (log out and back in, or run: newgrp docker)..."
  sudo usermod -aG docker "$USER"
fi

# Post-install: ~/.docker created by an earlier `sudo docker` is root-owned,
# which breaks the CLI for this user ("Error loading config file").
if [[ -d "$HOME/.docker" ]] && find "$HOME/.docker" ! -user "$USER" -print -quit | grep -q .; then
  echo "==> Fixing ownership of ~/.docker..."
  sudo chown -R "$USER:$USER" "$HOME/.docker"
  sudo chmod -R g+rwx "$HOME/.docker"
fi

# Post-install: verify once that this user can run containers without sudo.
# `sg docker` picks up the new group now (like `newgrp docker`), no re-login.
docker_verified="$HOME/.local/state/dotfiles/docker-postinstall-verified"
if [[ ! -f "$docker_verified" ]]; then
  echo "==> Verifying Docker without sudo (docker run hello-world)..."
  if sg docker -c 'docker run --rm hello-world' >/dev/null; then
    mkdir -p "$(dirname "$docker_verified")"
    touch "$docker_verified"
    echo "    Docker works without sudo (new shells need a re-login or: newgrp docker)."
  else
    echo "    Docker verification failed; check: systemctl status docker" >&2
  fi
fi
