#!/usr/bin/env bash
# Write /opt/carwash/.env from an AWS Secrets Manager secret (JSON key/value).
# Usage (on EC2 or via SSM):
#   export AWS_REGION=eu-north-1
#   export CARWASH_SECRET_ID=carwash/prod/api
#   sudo -E ./load-env-from-secrets.sh
set -euo pipefail

SECRET_ID="${CARWASH_SECRET_ID:?set CARWASH_SECRET_ID}"
REGION="${AWS_REGION:?set AWS_REGION}"
OUT="${CARWASH_ENV_FILE:-/opt/carwash/.env}"

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

aws secretsmanager get-secret-value \
  --secret-id "$SECRET_ID" \
  --region "$REGION" \
  --query SecretString \
  --output text >"$TMP"

if command -v jq >/dev/null 2>&1; then
  jq -r 'to_entries | map("\(.key)=\(.value|tostring)") | .[]' "$TMP" >"$OUT"
else
  echo "jq is required to parse JSON secrets. Install: sudo dnf install -y jq" >&2
  exit 1
fi

chmod 600 "$OUT"
echo "Wrote $OUT ($(wc -l <"$OUT") keys)"
