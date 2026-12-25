#!/bin/bash
# Post-deploy checks for the Instabox work VM.
# Run as root on the VM: sudo bash scripts/smoke-test.sh
set -euo pipefail

DATA_DIR=/data/hexstrike
CONTAINER=hexstrike
CONTAINER_IP=172.30.250.2
GATEWAY=172.30.250.1
failures=0

pass() { echo "PASS  $*"; }
fail() { echo "FAIL  $*"; failures=$((failures + 1)); }

if [ "$(id -u)" -ne 0 ]; then
  echo "Run with sudo: sudo bash scripts/smoke-test.sh" >&2
  exit 1
fi
for cmd in docker iptables systemctl python3; do
  command -v "$cmd" >/dev/null || { echo "missing command: $cmd" >&2; exit 1; }
done

# 1. container
state=$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null || true)
if [ "$state" = "true" ]; then
  image=$(docker inspect -f '{{.Config.Image}}' "$CONTAINER" 2>/dev/null || true)
  pass "container $CONTAINER running (image=$image)"
else
  fail "container $CONTAINER is not running"
fi

# 2. HexStrike health
if health=$(docker exec "$CONTAINER" curl -fsS --max-time 8 http://127.0.0.1:8888/health 2>/dev/null); then
  if python3 -c 'import json,sys; h=json.loads(sys.argv[1]); assert h.get("status")=="healthy"; assert h.get("all_essential_tools_available") is True; print("version=%s tools=%s/%s" % (h.get("version"), h.get("total_tools_available"), h.get("total_tools_count")))' "$health" >/tmp/hs-health-check.txt 2>/dev/null; then
    pass "HexStrike health $(cat /tmp/hs-health-check.txt)"
  else
    fail "HexStrike health JSON not healthy/essential"
  fi
  rm -f /tmp/hs-health-check.txt
else
  fail "HexStrike health endpoint unreachable"
fi

# 3. firewall unit and rules
if systemctl is-active --quiet hexstrike-egress-firewall.service; then
  pass "hexstrike-egress-firewall.service active"
else
  fail "hexstrike-egress-firewall.service inactive"
fi
if iptables -C DOCKER-USER -s "$CONTAINER_IP" -j HEXSTRIKE-EGRESS 2>/dev/null; then
  pass "DOCKER-USER -> HEXSTRIKE-EGRESS jump present"
else
  fail "DOCKER-USER egress jump missing"
fi
if iptables -S HEXSTRIKE-EGRESS 2>/dev/null | grep -q -- '-j DROP'; then
  pass "HEXSTRIKE-EGRESS has default DROP"
else
  fail "HEXSTRIKE-EGRESS default DROP missing"
fi
if iptables -C INPUT -s "$CONTAINER_IP" -j HEXSTRIKE-HOST-GUARD 2>/dev/null; then
  pass "INPUT -> HEXSTRIKE-HOST-GUARD jump present"
else
  fail "INPUT host guard jump missing"
fi
if iptables -S HEXSTRIKE-HOST-GUARD 2>/dev/null | grep -q -- '-j DROP'; then
  pass "HEXSTRIKE-HOST-GUARD has default DROP"
else
  fail "HEXSTRIKE-HOST-GUARD default DROP missing"
fi

# 4. container -> host gateway is blocked (connect_ex must time out, not connect/refuse)
rc=$(docker exec "$CONTAINER" python3 -c "import socket; s=socket.socket(); s.settimeout(2); print(s.connect_ex(('$GATEWAY',22)))" 2>/dev/null || echo err)
if [ "$rc" = "11" ] || [ "$rc" = "110" ]; then
  pass "container -> host gateway $GATEWAY is dropped (connect_ex=$rc)"
else
  fail "container -> host gateway test returned connect_ex=$rc"
fi

# 5. allowlist summary and default-deny check when empty
allow_count=$(python3 - "$DATA_DIR/firewall-allow.list" <<'PY'
import ipaddress, pathlib, sys
p = pathlib.Path(sys.argv[1])
lines = p.read_text(encoding='utf-8').splitlines() if p.exists() else []
count = 0
for raw in lines:
    s = raw.split('#', 1)[0].strip()
    if not s:
        continue
    ipaddress.ip_network(s, strict=False)
    count += 1
print(count)
PY
)
pass "egress allowlist entries: $allow_count"
if [ "$allow_count" = "0" ]; then
  if docker exec "$CONTAINER" curl -sS --max-time 3 -o /dev/null http://1.1.1.1 >/dev/null 2>&1; then
    fail "egress is open although allowlist is empty"
  else
    pass "empty allowlist blocks external egress"
  fi
else
  echo "SKIP  external allow test (allowlist has $allow_count entries)"
fi

if [ "$failures" -eq 0 ]; then
  echo "SMOKE TEST PASSED"
  exit 0
fi
echo "SMOKE TEST FAILED: $failures check(s)"
exit 1
