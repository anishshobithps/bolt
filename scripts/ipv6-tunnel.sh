#!/usr/bin/env bash
set -euo pipefail

TUNNEL=${BOLT_TUNNEL_NAME:-he-ipv6}

need() {
  if [ -z "${!1:-}" ]; then
    echo "set $1 (see https://bolt.n10nce.dev/docs/ip-rotation)" >&2
    exit 1
  fi
}

need_root() {
  if [ "$(id -u)" != 0 ]; then
    echo "run as root: sudo -E $0 $*" >&2
    exit 1
  fi
}

blocks() {
  need BOLT_IP_BLOCKS
  tr ',' '\n' <<<"$BOLT_IP_BLOCKS" | sed 's/[[:space:]]//g' | sed '/^$/d'
}

probe_address() {
  local base
  base=$(blocks | head -1)
  base=${base%%::/*}
  echo "$base:dead::beef"
}

up() {
  need_root up
  need BOLT_TUNNEL_SERVER
  need BOLT_TUNNEL_LOCAL
  need BOLT_TUNNEL_CLIENT
  ip tunnel add "$TUNNEL" mode sit remote "$BOLT_TUNNEL_SERVER" local "$BOLT_TUNNEL_LOCAL" ttl 255
  ip link set "$TUNNEL" up mtu 1480
  ip -6 addr add "$BOLT_TUNNEL_CLIENT" dev "$TUNNEL"
  ip -6 route replace default dev "$TUNNEL"
  while read -r block; do
    ip -6 route replace local "$block" dev lo
  done < <(blocks)
  sysctl -qw net.ipv6.ip_nonlocal_bind=1
  echo "tunnel $TUNNEL is up; run '$0 check' to verify"
}

down() {
  need_root down
  while read -r block; do
    ip -6 route del local "$block" dev lo 2>/dev/null || true
  done < <(blocks)
  ip link set "$TUNNEL" down 2>/dev/null || true
  ip tunnel del "$TUNNEL" 2>/dev/null || true
  echo "tunnel $TUNNEL is down"
}

check() {
  local probe
  probe=$(probe_address)
  echo "default IPv6 egress: $(curl -6 -s --max-time 10 https://ifconfig.co || echo unreachable)"
  echo "bound egress from $probe: $(curl -6 -s --max-time 10 --interface "$probe" https://ifconfig.co || echo failed)"
  echo "youtube from $probe: HTTP $(curl -6 -s --max-time 10 --interface "$probe" -o /dev/null -w '%{http_code}' https://www.youtube.com/generate_204 || echo failed)"
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  check) check ;;
  *)
    echo "usage: $0 up|down|check" >&2
    exit 2
    ;;
esac
