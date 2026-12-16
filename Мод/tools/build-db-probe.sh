#!/usr/bin/env bash
# Pinned build for the separate database probe. Requires GitHub Linux runner.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
bash "$ROOT/Мод/tools/build-prototype.sh"
TOOL="$RUNNER_TEMP/vostera-pawn-build"
INCLUDE="$TOOL/omp-stdlib"
MYSQL_HEADER="$INCLUDE/mysql_samp.inc"
curl --fail --location --silent --show-error --retry 3 \
  -o "$MYSQL_HEADER" \
  "https://github.com/NullSablex/mysql_samp/releases/download/v1.4.1/mysql_samp.inc"
printf '%s  %s\n' \
  "9161b946b09ed203ad9bd6e5f4dae7913d18781957fe89585efcfd839a6b2cc0" "$MYSQL_HEADER" |
  sha256sum --check --status
PAWNCC="$(find "$TOOL/compiler" -name pawncc -type f -print -quit)"
LIBPAWN="$(find "$TOOL/compiler" -name libpawnc.so -type f -print -quit)"
test -n "$PAWNCC"
test -n "$LIBPAWN"
export LD_LIBRARY_PATH="$(dirname "$LIBPAWN"):$(dirname "$PAWNCC")"
OUT="$ROOT/Мод/build/vostera_database_probe.amx"
"$PAWNCC" -Z- "-i$INCLUDE" "-o$OUT" "$ROOT/Мод/prototypes/vostera_database_probe.pwn" 2>&1 | tee "$TOOL/db-compile.log"
if grep -Eiq '(^|[[:space:]])(warning|error) [0-9]+:' "$TOOL/db-compile.log"; then
  echo "ERROR: database probe produced compiler warnings/errors" >&2
  exit 1
fi
test -s "$OUT"
echo "OK: isolated database probe AMX built"
