#!/bin/bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

if ! dpkg -s docker-ce docker-compose-plugin >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
  apt-get -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 update
  apt-get -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 install -y ca-certificates curl

  install -m 0755 -d /etc/apt/keyrings
  curl --fail --silent --show-error --location --retry 3 \
    https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod 0644 /etc/apt/keyrings/docker.asc

  . /etc/os-release
  cat >/etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: ${VERSION_CODENAME}
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

  apt-get -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 update
  apt-get -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 install -y \
    docker-ce docker-ce-cli containerd.io docker-compose-plugin
fi

systemctl enable --now docker.service
docker compose version
