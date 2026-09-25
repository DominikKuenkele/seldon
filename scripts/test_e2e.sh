#!/usr/bin/env bash
# Runs the Flutter integration tests (frontend/test/integration) against a real
# backend and a disposable Postgres, on spare ports; never touches dev servers.
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "$0")/.." && pwd)
db_port=${E2E_DB_PORT:-5436}
api_port=${E2E_API_PORT:-3097}
container=shopping-e2e-postgres
workdir=$(mktemp -d)
backend_pid=

cleanup() {
  status=$?
  if [ -n "$backend_pid" ]; then kill "$backend_pid" 2>/dev/null || true; fi
  if [ "$status" -ne 0 ] && [ -f "$workdir/backend.log" ]; then
    echo "--- backend log (tail) ---" >&2
    tail -n 40 "$workdir/backend.log" >&2
  fi
  docker stop "$container" >/dev/null 2>&1 || true
  rm -rf "$workdir"
}
trap cleanup EXIT

docker rm -f "$container" >/dev/null 2>&1 || true
docker run --rm -d --name "$container" \
  -e POSTGRES_DB=shopping -e POSTGRES_USER=shopping -e POSTGRES_PASSWORD=shopping \
  -p "$db_port:5432" postgres:16-alpine >/dev/null
until docker exec "$container" pg_isready -h 127.0.0.1 -U shopping -d shopping >/dev/null 2>&1; do
  sleep 0.3
done

(cd "$repo_root/backend" && cargo build -q)
sed -e "s/port: 3000/port: $api_port/" \
    -e "s/localhost:5433/localhost:$db_port/" \
    -e 's/level: "debug"/level: "info"/' \
    "$repo_root/backend/config/dev.yaml" > "$workdir/config.yaml"
"$repo_root/backend/target/debug/shopping" --config-file "$workdir/config.yaml" \
  > "$workdir/backend.log" 2>&1 &
backend_pid=$!

for _ in $(seq 100); do
  curl -s -o /dev/null "http://localhost:$api_port/auth/me" && break
  sleep 0.2
done

cd "$repo_root/frontend"
BACKEND_URL="http://localhost:$api_port" flutter test test/integration "$@"
