#!/bin/bash
set -euo pipefail
NET=hexnet
IP=172.30.250.2
SUBNET=172.30.250.0/24
IMAGE=${IMAGE:-hexstrike-kali:v6}

if ! docker network inspect "$NET" >/dev/null 2>&1; then
  docker network create --driver bridge --subnet "$SUBNET" "$NET" >/dev/null
fi

docker rm -f hexstrike >/dev/null 2>&1 || true
docker run -d --name hexstrike --restart unless-stopped \
  --network "$NET" --ip "$IP" \
  --cap-add NET_RAW --cap-add NET_ADMIN \
  -v /data/hexstrike/work:/work \
  -v /data/hexstrike-tools:/opt/tools \
  "$IMAGE" hexstrike_server --port 8888 >/dev/null
echo "hexstrike started on $NET ($IP), image=$IMAGE, tools=/opt/tools"
