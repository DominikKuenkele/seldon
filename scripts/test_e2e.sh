#!/usr/bin/env bash
# Runs the Flutter integration tests (frontend/test/integration) against a real
# backend and a disposable Postgres, on spare ports; never touches dev servers.
# With E2E_DATABASE_URL and E2E_MAIL_HOST set (CI), it uses those instead of containers.
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "$0")/.." && pwd)
db_port=${E2E_DB_PORT:-5436}
api_port=${E2E_API_PORT:-3097}
mail_smtp_port=${E2E_MAIL_SMTP_PORT:-1027}
mail_api_port=${E2E_MAIL_API_PORT:-8027}
container=seldon-e2e-postgres
mail_container=seldon-e2e-mailpit
workdir=$(mktemp -d)
backend_pid=

cleanup() {
  status=$?
  if [ -n "$backend_pid" ]; then kill "$backend_pid" 2>/dev/null || true; fi
  if [ "$status" -ne 0 ] && [ -f "$workdir/backend.log" ]; then
    echo "--- backend log (tail) ---" >&2
    tail -n 40 "$workdir/backend.log" >&2
  fi
  docker stop "$container" "$mail_container" >/dev/null 2>&1 || true
  rm -rf "$workdir"
}
trap cleanup EXIT

if [ -n "${E2E_DATABASE_URL:-}" ]; then
  database_url=$E2E_DATABASE_URL
  mail_host=${E2E_MAIL_HOST:?E2E_MAIL_HOST is required with E2E_DATABASE_URL}
  mail_smtp_port=1025
  mail_api_port=8025
else
  database_url="postgres://seldon:seldon@localhost:$db_port/seldon"
  mail_host=localhost
  docker rm -f "$container" "$mail_container" >/dev/null 2>&1 || true
  docker run --rm -d --name "$mail_container" \
    -p "$mail_smtp_port:1025" -p "$mail_api_port:8025" axllent/mailpit >/dev/null
  docker run --rm -d --name "$container" \
    -e POSTGRES_DB=seldon -e POSTGRES_USER=seldon -e POSTGRES_PASSWORD=seldon \
    -p "$db_port:5432" postgres:16-alpine >/dev/null
  until docker exec "$container" pg_isready -h 127.0.0.1 -U seldon -d seldon >/dev/null 2>&1; do
    sleep 0.3
  done
fi

(cd "$repo_root/backend" && cargo build -q)
sed -e "s/port: 3000/port: $api_port/" \
    -e "s#database_url: .*#database_url: \"$database_url\"#" \
    -e "s/^  host: localhost$/  host: $mail_host/" \
    -e 's/level: "debug"/level: "info"/' \
    -e "s/port: 1025/port: $mail_smtp_port/" \
    -e "s/requests_per_minute: .*/requests_per_minute: 10000/" \
    "$repo_root/backend/config/dev.yaml" > "$workdir/config.yaml"
"$repo_root/backend/target/debug/seldon" --config-file "$workdir/config.yaml" \
  > "$workdir/backend.log" 2>&1 &
backend_pid=$!

for _ in $(seq 100); do
  curl -s -o /dev/null "http://localhost:$api_port/api/auth/me" && break
  sleep 0.2
done

cd "$repo_root/frontend"
BACKEND_URL="http://localhost:$api_port" MAIL_URL="http://$mail_host:$mail_api_port" \
  flutter test test/integration "$@"
