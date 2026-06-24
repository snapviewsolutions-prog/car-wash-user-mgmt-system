#!/usr/bin/env bash
# Seed a tenant row into TenantRegistry (after deploy).
# Usage: ./scripts/seed-tenant.sh <table-name> [tenant-json-file]
set -euo pipefail

TABLE="${1:?Table name required}"
FILE="${2:-scripts/sample-tenant.json}"

aws dynamodb put-item \
  --table-name "$TABLE" \
  --item "$(jq -c '
    {
      tenantCode: { S: .tenantCode },
      apiBaseUrl: { S: .apiBaseUrl },
      cognitoUserPoolId: { S: .cognitoUserPoolId },
      cognitoClientId: { S: .cognitoClientId },
      cognitoRegion: { S: .cognitoRegion },
      status: { S: .status }
    }
  ' "$FILE")"

echo "Seeded $(jq -r .tenantCode "$FILE") into $TABLE"
