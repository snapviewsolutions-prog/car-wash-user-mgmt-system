#!/usr/bin/env bash
# Build the API image and push to ECR (linux/arm64 for t4g.micro).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
TF_DIR="$ROOT/infra/ec2/terraform"
IMAGE_TAG="${IMAGE_TAG:-latest}"
PLATFORM="${DOCKER_PLATFORM:-linux/arm64}"
REGION="${AWS_REGION:?set AWS_REGION}"

cd "$TF_DIR"
ECR_URL="$(terraform output -raw ecr_repository_url)"
IMAGE="${ECR_URL}:${IMAGE_TAG}"

aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "${ECR_URL%%/*}"

docker buildx build \
  --platform "$PLATFORM" \
  -t "$IMAGE" \
  -f "$ROOT/Dockerfile" \
  "$ROOT" \
  --push

echo "Pushed $IMAGE"
echo "On EC2: export CARWASH_API_IMAGE=$IMAGE && sudo -E ./deploy-on-host.sh"
