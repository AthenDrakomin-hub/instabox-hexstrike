#!/bin/bash
set -euo pipefail
CHAIN=HEXSTRIKE-EGRESS
GUARD=HEXSTRIKE-HOST-GUARD
CONTAINER_IP=172.30.250.2
ALLOW_FILE=/data/hexstrike/firewall-allow.list
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

# Validate the allowlist before touching iptables; bad entries abort the apply.
python3 - "$ALLOW_FILE" > "$TMP" <<'PY'
import ipaddress, pathlib, sys
p = pathlib.Path(sys.argv[1])
text = p.read_text(encoding='utf-8') if p.exists() else ''
for raw in text.splitlines():
    s = raw.split('#', 1)[0].strip()
    if not s:
        continue
    try:
        net = ipaddress.ip_network(s, strict=False)
    except ValueError:
        print(f"invalid allowlist entry: {raw!r}", file=sys.stderr)
        sys.exit(2)
    if net.version != 4:
        print(f"IPv6 entry is not supported by this container network: {raw!r}", file=sys.stderr)
        sys.exit(3)
    print(net)
PY

for i in $(seq 1 30); do
  if iptables -L DOCKER-USER -n >/dev/null 2>&1 && iptables -L INPUT -n >/dev/null 2>&1; then break; fi
  sleep 1
done
iptables -L DOCKER-USER -n >/dev/null
iptables -L INPUT -n >/dev/null

# Outbound (forwarded) allowlist: container -> non-host destinations.
iptables -N "$CHAIN" 2>/dev/null || true
iptables -F "$CHAIN"
iptables -A "$CHAIN" -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
count=0
while IFS= read -r cidr; do
  [ -z "$cidr" ] && continue
  iptables -A "$CHAIN" -d "$cidr" -j RETURN
  count=$((count + 1))
done < "$TMP"
iptables -A "$CHAIN" -j DROP

while iptables -C DOCKER-USER -s "$CONTAINER_IP" -j "$CHAIN" 2>/dev/null; do
  iptables -D DOCKER-USER -s "$CONTAINER_IP" -j "$CHAIN"
done
iptables -I DOCKER-USER 1 -s "$CONTAINER_IP" -j "$CHAIN"

# Host isolation: container -> host stack (gateway, eth0, loopback-bound services).
iptables -N "$GUARD" 2>/dev/null || true
iptables -F "$GUARD"
iptables -A "$GUARD" -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
iptables -A "$GUARD" -j DROP

while iptables -C INPUT -s "$CONTAINER_IP" -j "$GUARD" 2>/dev/null; do
  iptables -D INPUT -s "$CONTAINER_IP" -j "$GUARD"
done
iptables -I INPUT 1 -s "$CONTAINER_IP" -j "$GUARD"

echo "hexstrike firewall applied: container_ip=$CONTAINER_IP egress_allow_cidrs=$count host_input_guard=drop"
