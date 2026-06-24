#!/usr/bin/env bash
# Install dependencies and prepare a new developer machine for the carwash monorepo.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v node >/dev/null 2>&1; then
  echo "[setup] ERROR: Node.js not found. Install Node >= 20 from https://nodejs.org/" >&2
  exit 1
fi

exec node "$ROOT/scripts/setup.mjs"
