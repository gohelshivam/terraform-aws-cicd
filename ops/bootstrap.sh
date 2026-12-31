#!/usr/bin/env bash
# Only for a fresh Canonical Ubuntu Server amd64 EC2 instance. Cloud-init runs as root.
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive PATH="/snap/bin:$PATH"
. /etc/os-release
[[ "$ID" == ubuntu && "$(dpkg --print-architecture)" == amd64 ]]
apt-get -o DPkg::Lock::Timeout=180 -o Acquire::Retries=3 update
apt-get -o DPkg::Lock::Timeout=180 install -y ca-certificates curl jq snapd
snap wait system seed.loaded
if ! snap list amazon-ssm-agent >/dev/null 2>&1 && ! systemctl is-enabled amazon-ssm-agent.service >/dev/null 2>&1; then
  snap install amazon-ssm-agent --classic
fi
if snap list amazon-ssm-agent >/dev/null 2>&1; then
  snap start --enable amazon-ssm-agent
else
  systemctl enable --now amazon-ssm-agent.service
fi
if ! command -v aws >/dev/null; then snap install aws-cli --classic; fi

install -m 0755 -d /etc/apt/keyrings
curl --retry 3 -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
cat >/etc/apt/sources.list.d/docker.sources <<SOURCES
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${UBUNTU_CODENAME:-$VERSION_CODENAME}
Components: stable
Architectures: amd64
Signed-By: /etc/apt/keyrings/docker.asc
SOURCES
apt-get -o Acquire::Retries=3 update
apt-get -o DPkg::Lock::Timeout=180 install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
docker version
docker compose version
aws --version
