#!/usr/bin/env bash
# DB integration smoke: real open.mp + pinned external component + disposable MariaDB.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
: "$VOSTERA_DB_CI_PASSWORD"
AMX="$ROOT/Мод/build/vostera_database_probe.amx"
test -s "$AMX"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
curl --fail --location --silent --show-error --retry 3 \
  -o "$WORK/openmp.tar.gz" \
  "https://github.com/openmultiplayer/open.mp/releases/download/v1.6.7.3218/open.mp-linux-x86.tar.gz"
printf '%s  %s\n' "0f7bfe70bb68ea780fe24a910b69412046e53d10feb65a9d4a9de8ff1f7f1329" "$WORK/openmp.tar.gz" |
  sha256sum --check --status
mkdir -p "$WORK/server"
tar --no-same-owner -xzf "$WORK/openmp.tar.gz" -C "$WORK/server"
SERVER="$(find "$WORK/server" -maxdepth 5 -type f -name omp-server -print -quit)"
test -n "$SERVER"
chmod +x "$SERVER"
DIR="$(dirname "$SERVER")"
mkdir -p "$DIR/components" "$DIR/gamemodes"
cp "$AMX" "$DIR/gamemodes/vostera_database_probe.amx"
curl --fail --location --silent --show-error --retry 3 \
  -o "$DIR/components/mysql_samp.so" \
  "https://github.com/NullSablex/mysql_samp/releases/download/v1.4.1/mysql_samp.so"
printf '%s  %s\n' "2bf77c628ead3b1df0b36c923cff0c9d89ea9644faf9ec63f220f380545efd19" "$DIR/components/mysql_samp.so" |
  sha256sum --check --status
python3 "$ROOT/Мод/tools/smoke-db-probe.py" "$SERVER" "$DIR"
