#!/usr/bin/env bash
# Build, push to ECR, and deploy on EC2 over SSH.
#
#   export AWS_REGION=eu-north-1 AWS_PROFILE=dev-sso
#   export EC2_HOST=ec2-xx.compute.amazonaws.com   # or Elastic IP
#   ./infra/ec2/scripts/deploy.sh
#
# Optional: IMAGE_TAG=v1.0.0 ENABLE_CLOUDFLARE_TUNNEL=1
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
EC2_HOST="${EC2_HOST:?set EC2_HOST to the instance address}"
DEPLOY_USER="${DEPLOY_USER:-ec2-user}"
REMOTE_DIR="/opt/carwash"

"$ROOT/infra/ec2/scripts/build-push.sh"

TF_DIR="$ROOT/infra/ec2/terraform"
cd "$TF_DIR"
ECR_URL="$(terraform output -raw ecr_repository_url)"
IMAGE_TAG="${IMAGE_TAG:-latest}"
IMAGE="${ECR_URL}:${IMAGE_TAG}"
REGION="${AWS_REGION:?set AWS_REGION}"

scp -q "$ROOT/infra/ec2/docker-compose.prod.yml" "${DEPLOY_USER}@${EC2_HOST}:${REMOTE_DIR}/"
scp -q "$ROOT/infra/ec2/scripts/deploy-on-host.sh" "${DEPLOY_USER}@${EC2_HOST}:/tmp/carwash-deploy-on-host.sh"

TUNNEL_ENV=""
if [[ "${ENABLE_CLOUDFLARE_TUNNEL:-0}" == "1" ]]; then
  TUNNEL_ENV="ENABLE_CLOUDFLARE_TUNNEL=1"
fi

ssh "${DEPLOY_USER}@${EC2_HOST}" "set -euo pipefail
  sudo mv /tmp/carwash-deploy-on-host.sh ${REMOTE_DIR}/deploy-on-host.sh
  sudo chmod +x ${REMOTE_DIR}/deploy-on-host.sh
  export AWS_REGION=${REGION}
  export CARWASH_API_IMAGE=${IMAGE}
  ${TUNNEL_ENV} sudo -E ${REMOTE_DIR}/deploy-on-host.sh
"

echo "Done. Configure Cloudflare public hostname -> http://127.0.0.1:3000 if not using tunnel profile yet."
