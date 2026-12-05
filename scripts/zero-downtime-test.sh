#!/usr/bin/env bash
# Deploys <new image> while hitting the site ~10x a second. Fails on any error.
# Usage: scripts/zero-downtime-test.sh <stack dir> <url> <new image>
set -euo pipefail
dir="$1" url="$2" image="$3"

ok=0 fail=0
( end=$((SECONDS + 30))
  while [ $SECONDS -lt $end ]; do
    if curl -skf -m 2 "$url" -o /dev/null; then ok=$((ok + 1)); else fail=$((fail + 1)); fi
    sleep 0.1
  done
  echo "$ok $fail" > "$dir/.load" ) &
sleep 3
"$dir/deploy.sh" "$image"
wait
read -r ok fail < "$dir/.load"
echo "requests: $ok ok, $fail failed"
[ "$fail" -eq 0 ]
