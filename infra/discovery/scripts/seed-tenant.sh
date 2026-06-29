#!/usr/bin/env bash
# Seed one enterprise row into the Discovery DynamoDB registry.
# Usage: ./scripts/seed-tenant.sh <table-name> [item-json-path]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TABLE="${1:?Usage: $0 <table-name> [item-json-path]}"
ITEM="${2:-$ROOT/sample-tenant.json}"

aws dynamodb put-item --table-name "$TABLE" --item "file://${ITEM}"
echo "Seeded $(basename "$ITEM") into $TABLE"
