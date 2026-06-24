# Deploying Car Wash Platform on AWS (SnapView account)

Object storage for wash images uses **Amazon S3 only** (`StorageProvider` → `S3StorageProvider`). Automated tests (`NODE_ENV=test`) use **in-memory** storage; they do **not** require AWS credentials.

Persistent **relational domain data remains in-memory** in the repo today (`InMemoryDb`). Migrating repositories to RDS/DynamoDB or fact-style analytics is tracked in **`docs/CARWASH_SNAPVIEW_IMPLEMENTATION_PLAN.md`**.

## Environment variables (`packages/api`)

| Variable | When | Notes |
|----------|------|-------|
| `AWS_REGION` | `NODE_ENV` ≠ `test` | e.g. `ap-south-1`. |
| `AWS_S3_BUCKET` | `NODE_ENV` ≠ `test` | Private bucket for wash images. Prefer a dedicated bucket per environment. |
| `AWS_S3_KEY_PREFIX` | Optional | Namespace keys per env/tenant (no leading `/`). Mirrors SnapView “prefix taxonomy” patterns. |
| *(none)* | — | AI jobs run **in-process** in the API (no Redis). For multi-instance prod later, consider SQS. |
| `AWS_ENDPOINT_URL` | Optional | LocalStack-compatible endpoint for local harnesses. |

On **ECS, EKS, App Runner, or Lambda**, attach an IAM role (no static keys when avoidable):

- `s3:PutObject`, `s3:GetObject`, `s3:DeleteObject`, `s3:PutObjectTagging`, `s3:GetObjectTagging`
- Scoped to `arn:aws:s3:::YOUR_BUCKET_NAME/*`.

### SnapView-style bucket layout (recommended)

Reuse the **single-bucket + prefixes** mindset from **`D:\Github\snapview\core-platform\aws-sam\template.yaml`**, e.g.:

```
s3://<customer-or-env-bucket>/
  carwash/outlets/<outlet_id>/washes/<wash_id>/...
  carwash/config/...            # optional future tenant config overlays
```

## Rough architecture

1. **API** — Docker on **EC2 t4g.micro** (see [`installation/ec2-api-deployment.md`](installation/ec2-api-deployment.md)) or, alternatively, App Runner / ECS Fargate in a VPC.  
2. **S3** — Private bucket; SSE-S3 or KMS as required by SnapView policy.  
3. **AI jobs** — Run in-process in the API container (no Redis). Scale-out later via SQS if needed.  
4. **Secrets** — Secrets Manager / SSM for JWT signing material and third-party API keys.

## Frontend / mobile

- **Web** — Static hosting (S3 + CloudFront); set `VITE_API_BASE` to the HTTPS API.  
- **Mobile (Expo)** — Point `EXPO_PUBLIC_API_URL` at the API base URL.

For parity with **`D:\Github\snapview\ui-mobile`**, long term you may align on **Flutter + `HttpBackendGateway`-style layering** or keep Expo but mirror the **domain / data / presentation** test layouts from that repo.

