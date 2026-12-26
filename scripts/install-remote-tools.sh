#!/bin/bash
# Install pinned Linux x86_64 versions of fscan/gogo/suo5/frp/chisel into the
# persistent tools volume (/data/hexstrike-tools/bin -> container /opt/tools/bin).
set -euo pipefail
B=/data/hexstrike-tools/bin
mkdir -p "$B"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

curl -fL --retry 3 --max-time 120 -o "$B/fscan" https://github.com/shadow1ng/fscan/releases/download/v2.2.4/fscan_2.2.4_linux_x64
curl -fL --retry 3 --max-time 120 -o "$B/gogo" https://github.com/chainreactors/gogo/releases/download/v2.15.0/gogo_linux_amd64
curl -fL --retry 3 --max-time 120 -o "$B/suo5" https://github.com/zema1/suo5/releases/download/v2.2.0/suo5-linux-amd64
curl -fL --retry 3 --max-time 120 -o "$TMP/frp.tgz" https://github.com/fatedier/frp/releases/download/v0.72.1/frp_0.72.1_linux_amd64.tar.gz
tar -xzf "$TMP/frp.tgz" -C "$TMP"
install -m 755 "$TMP"/frp_*/frpc "$B/frpc"
install -m 755 "$TMP"/frp_*/frps "$B/frps"
curl -fL --retry 3 --max-time 120 -o "$TMP/chisel.gz" https://github.com/jpillora/chisel/releases/download/v1.13.1/chisel_1.13.1_linux_amd64.gz
gzip -dc "$TMP/chisel.gz" > "$B/chisel"
chmod 755 "$B/fscan" "$B/gogo" "$B/suo5" "$B/frpc" "$B/frps" "$B/chisel"
echo "installed remote tools into $B: fscan gogo suo5 frpc frps chisel"
echo "verify in the container: docker exec hexstrike /opt/tools/bin/fscan 2>&1 | head -5"
