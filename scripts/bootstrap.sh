#!/bin/bash
# Idempotent initial deployment for the Instabox work VM.
# Run from the repository root on the VM: sudo bash scripts/bootstrap.sh
set -euo pipefail

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DATA_DIR=/data/hexstrike
TOOLS_DIR=/data/hexstrike-tools
IMAGE=${IMAGE:-hexstrike-kali:v6}
UNIT=/etc/systemd/system/hexstrike-egress-firewall.service

if [ "$(id -u)" -ne 0 ]; then
  echo "Run with sudo: sudo bash scripts/bootstrap.sh" >&2
  exit 1
fi
command -v docker >/dev/null || { echo "docker not found" >&2; exit 1; }
command -v systemctl >/dev/null || { echo "systemctl not found" >&2; exit 1; }
command -v iptables >/dev/null || { echo "iptables not found" >&2; exit 1; }
command -v python3 >/dev/null || { echo "python3 not found" >&2; exit 1; }

mkdir -p "$DATA_DIR/work" "$TOOLS_DIR/bin" "$TOOLS_DIR/wordlists" "$TOOLS_DIR/seclists"
install -m 644 "$REPO_DIR/docker/Dockerfile" "$DATA_DIR/Dockerfile"
install -m 755 "$REPO_DIR/scripts/run-hexstrike.sh" "$DATA_DIR/run-hexstrike.sh"
install -m 755 "$REPO_DIR/scripts/firewall-apply.sh" "$DATA_DIR/firewall-apply.sh"
install -m 755 "$REPO_DIR/scripts/allow-target.sh" "$DATA_DIR/allow-target.sh"
install -m 755 "$REPO_DIR/scripts/install-remote-tools.sh" "$DATA_DIR/install-remote-tools.sh"
if [ ! -e "$DATA_DIR/firewall-allow.list" ]; then
  install -m 644 "$REPO_DIR/config/firewall-allow.list" "$DATA_DIR/firewall-allow.list"
fi
install -m 644 "$REPO_DIR/systemd/hexstrike-egress-firewall.service" "$UNIT"
chown root:root "$DATA_DIR/firewall-apply.sh" "$DATA_DIR/allow-target.sh"
systemctl daemon-reload

DOCKER_ROOT=$(docker info --format '{{.DockerRootDir}}')
if [ "$DOCKER_ROOT" != "/data/docker" ]; then
  echo "NOTE: DockerRootDir=$DOCKER_ROOT; see README step 2 to move Docker/containerd data to /data." >&2
fi

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  echo "Building $IMAGE ..."
  docker build -f "$DATA_DIR/Dockerfile" -t "$IMAGE" "$DATA_DIR"
fi

if ! docker ps --format '{{.Names}}' | grep -qx hexstrike; then
  IMAGE="$IMAGE" bash "$DATA_DIR/run-hexstrike.sh"
fi

systemctl enable --now hexstrike-egress-firewall.service
systemctl restart hexstrike-egress-firewall.service
echo "bootstrap complete: container=hexstrike image=$IMAGE allowlist=$DATA_DIR/firewall-allow.list"
echo "next: edit $DATA_DIR/firewall-allow.list, then run: sudo bash scripts/smoke-test.sh"
