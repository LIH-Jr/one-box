#!/usr/bin/env bash
# Proves backups work: restores the latest snapshot to a temp folder and
# checks the stack files came back. A backup you never restored is a guess.
set -euo pipefail
# Written by Ansible on the server.
# shellcheck source=/dev/null
set -a; source /etc/restic.env; set +a

target=$(mktemp -d)
trap 'rm -rf "$target"' EXIT

restic restore latest --tag onebox --target "$target" --include /opt/one-box
for f in compose.yml Caddyfile .env; do
  [ -f "$target/opt/one-box/$f" ] || { echo "✗ missing $f in backup"; exit 1; }
done
echo "✓ restore test passed · $(restic snapshots --tag onebox --latest 1 --json | jq -r '.[0].time')"
