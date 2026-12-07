#!/bin/sh
# Entry point for the TechCorp network container lab (NET-PRC-008).
#   run-lab.sh [OUTDIR]                 full run: verification matrix + all fault scenarios
#   run-lab.sh --exercise SC-NET-007    one fault injected, then an interactive shell
# Local (Docker Desktop) and CI (GitHub Actions) use the same command - see README.md.
set -eu
if command -v apk >/dev/null 2>&1; then
  apk add -q --no-progress iproute2 nftables dnsmasq python3 busybox-extras conntrack-tools >/dev/null
fi
HERE=$(dirname "$0")
case "${1:-}" in
  --*) exec python3 "$HERE/netlab.py" --root "$HERE/../.." "$@" ;;
  *)   exec python3 "$HERE/netlab.py" --root "$HERE/../.." --out "${1:-/out}" ;;
esac
