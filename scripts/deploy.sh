#!/usr/bin/env bash
# Zero-downtime deploy: start the new image in the idle slot, wait until it is
# healthy, point Caddy at it, then stop the old slot.
# Usage: ./deploy.sh <image>   (run in the stack folder)
set -euo pipefail

image="${1:?usage: deploy.sh <image>}"
cd "$(dirname "$0")"

active=$(grep -oE 'app-(blue|green)' upstream.caddy | head -1 | cut -d- -f2)
[ "$active" = "blue" ] && idle="green" || idle="blue"
var="APP_$(echo "$idle" | tr '[:lower:]' '[:upper:]')_IMAGE"
echo "→ live: $active · deploying $image to $idle"

# Point the idle slot at the new image and start it.
sed -i.bak "s|^${var}=.*|${var}=${image}|" .env && rm -f .env.bak
docker compose pull "app-$idle" 2>/dev/null || true
docker compose up -d --no-deps "app-$idle"

# Wait for the healthcheck (up to 60s). Never switch to a broken build.
for _ in $(seq 1 30); do
  id=$(docker compose ps -a -q "app-$idle")
  state=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$id" 2>/dev/null || echo missing)
  [ "$state" = "healthy" ] && break
  sleep 2
done
if [ "$state" != "healthy" ]; then
  echo "✗ app-$idle is $state. Rolling back, $active stays live."
  docker compose logs --tail 30 "app-$idle"
  docker compose stop "app-$idle"
  exit 1
fi

# Switch traffic. Caddy reloads without dropping connections.
echo "reverse_proxy app-$idle:8080" > upstream.caddy
docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile
echo "✓ traffic → $idle"

# Let in-flight requests finish, then stop the old slot.
sleep 5
docker compose stop "app-$active"
echo "✓ done · $active stopped, rollback = ./deploy.sh <previous image>"
