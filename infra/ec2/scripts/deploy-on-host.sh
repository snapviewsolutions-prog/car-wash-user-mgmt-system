#!/usr/bin/env bash
# Run on the EC2 instance (as root or with sudo) after /opt/carwash/.env exists.
set -euo pipefail

CARWASH_API_IMAGE="${CARWASH_API_IMAGE:?set CARWASH_API_IMAGE}"
AWS_REGION="${AWS_REGION:?set AWS_REGION}"
DIR="${CARWASH_DEPLOY_DIR:-/opt/carwash}"
COMPOSE_FILE="${DIR}/docker-compose.prod.yml"

if [[ ! -f "${DIR}/.env" ]]; then
  echo "Missing ${DIR}/.env — run load-env-from-secrets.sh or copy from packages/api/.env" >&2
  exit 1
fi

if [[ ! -f "$COMPOSE_FILE" ]]; then
  echo "Missing $COMPOSE_FILE — copy infra/ec2/docker-compose.prod.yml to the host" >&2
  exit 1
fi

ECR_REGISTRY="${CARWASH_API_IMAGE%%/*}"
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$ECR_REGISTRY"

export CARWASH_API_IMAGE
export CARWASH_ENV_FILE="${DIR}/.env"

cd "$DIR"
docker compose -f docker-compose.prod.yml up -d api

if [[ "${ENABLE_CLOUDFLARE_TUNNEL:-0}" == "1" ]]; then
  docker compose -f docker-compose.prod.yml --profile tunnel up -d cloudflared
fi

curl -fsS "http://127.0.0.1:3000/api/v1/health"
echo ""
echo "API healthy on localhost:3000"
