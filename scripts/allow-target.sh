#!/bin/bash
# Manage the HexStrike egress allowlist on the Instabox VM.
# Usage: sudo /data/hexstrike/allow-target.sh add <IPv4|CIDR>
#        sudo /data/hexstrike/allow-target.sh remove <IPv4|CIDR>
#        sudo /data/hexstrike/allow-target.sh list
#        sudo /data/hexstrike/allow-target.sh reload
set -euo pipefail
ALLOW_FILE=/data/hexstrike/firewall-allow.list
SERVICE=hexstrike-egress-firewall.service

if [ "$(id -u)" -ne 0 ]; then
  echo "run with sudo: sudo $0 $*" >&2
  exit 1
fi

usage() {
  echo "Usage: $0 add <IPv4|CIDR> | remove <IPv4|CIDR> | list | reload" >&2
}

cmd=${1:-list}
target=${2:-}
case "$cmd" in
  add|remove|rm|del)
    [ -n "$target" ] || { usage; exit 2; }
    ;;
  list|reload) ;;
  *) usage; exit 2 ;;
esac

python3 - "$ALLOW_FILE" "$cmd" "$target" <<'PY'
import ipaddress
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
cmd = sys.argv[2]
target = sys.argv[3]

def parse_net(value):
    try:
        net = ipaddress.ip_network(value, strict=False)
    except ValueError:
        raise SystemExit(f"invalid IPv4/CIDR: {value}")
    if net.version != 4:
        raise SystemExit(f"IPv4 only: {value}")
    return str(net)

def entries(lines):
    out = []
    for raw in lines:
        value = raw.split('#', 1)[0].strip()
        if not value:
            continue
        try:
            out.append(parse_net(value))
        except SystemExit as exc:
            print(f"WARN: {exc}", file=sys.stderr)
    return out

lines = path.read_text(encoding='utf-8').splitlines() if path.exists() else []
if cmd == 'list':
    current = entries(lines)
    print('\n'.join(current) if current else '(empty: default deny)')
    raise SystemExit(0)

net = parse_net(target)
if cmd == 'add':
    if net in entries(lines):
        print(f"already allowed: {net}")
    else:
        lines.append(net)
        path.write_text('\n'.join(lines).rstrip('\n') + '\n', encoding='utf-8')
        print(f"added: {net}")
elif cmd in ('remove', 'rm', 'del'):
    kept = []
    found = False
    for raw in lines:
        value = raw.split('#', 1)[0].strip()
        if value:
            try:
                parsed = parse_net(value)
            except SystemExit:
                kept.append(raw)
                continue
            if parsed == net:
                found = True
                continue
        kept.append(raw)
    if not found:
        print(f"not present: {net}")
    else:
        path.write_text('\n'.join(kept).rstrip('\n') + '\n', encoding='utf-8')
        print(f"removed: {net}")
PY

if [ "$cmd" != "list" ]; then
  systemctl restart "$SERVICE"
  echo "firewall reloaded ($SERVICE)"
fi
