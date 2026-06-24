# Verification and troubleshooting

---

## Quick verification

| Check | Required? |
|-------|-----------|
| `npm run setup` OK | **Required** (first install) |
| `npm run api:dev` + `/api/v1/health` 200 | **Required** |
| AI logs after image upload | **Optional** (if using HF) |
| S3 upload | **Required** for image features (or LocalStack) |
| Discovery `POST /resolve` | **Required** for production-like mobile |
| Mobile Setup + app lock | **Optional** |
| Cognito sign-in | **Optional** |

---

## Common issues

| Symptom | Remedy |
|---------|--------|
| API exits listing missing env vars | Set **required** vars — [requirements.md](requirements.md) |
| AI / body analysis | Default **off** (`analyzeBodyEnabled: false` in tenant row). When on, stub completes in-process; check API logs. |
| Plate scan 403 | Tenant has `analyzePlateEnabled: false` — use manual plate entry. |
| Mobile cannot reach API on emulator | Use `http://10.0.2.2:3000`, not `localhost` |
| `TENANT_NOT_FOUND` | Seed Discovery or `DISCOVERY_TENANTS_JSON` |
| Cognito login fails | **Optional** path — pool IDs + provision user |
| Gradle / `JAVA_HOME` | [android-studio.md](android-studio.md) |
| S3 access denied | IAM policy + bucket region — [aws-deployment.md](aws-deployment.md) |
| Terraform: `No valid credential sources found` / `ec2imds` on Windows or laptop | Set `AWS_PROFILE` to SSO profile after `aws sso login`; CLI `[default]` + `login_session` often does not work in Terraform — [aws-deployment.md § Operator credentials](aws-deployment.md#operator-credentials-terraform-and-sam-cli) |
| Terraform plan only mentions new outputs, then credential error | Auth failed before a real plan; fix credentials, re-run `terraform plan` |
| Plan ends with *didn't use the -out option* | **Not an error** — informational only; use `plan -out=tfplan` + `apply tfplan` if apply must match the reviewed plan — [aws-deployment.md § Plan and apply](aws-deployment.md#plan-and-apply) |
| `aws sts` works but Terraform does not | Same terminal? Set `$env:AWS_PROFILE` (PowerShell) or `export AWS_PROFILE` (bash) in the shell that runs Terraform |
| Messaging not delivered | **Optional** feature — run `npm run configure` or check mock mode |
| EC2 API container exits immediately | Check `/opt/carwash/.env` and `docker logs carwash-api`; run `load-env-from-secrets.sh` — [ec2-api-deployment.md](ec2-api-deployment.md) |
| `curl` health OK on EC2 but not on `https://api.<domain>` | Cloudflare Tunnel token + public hostname → `http://localhost:3000` — [ec2-api-deployment.md § 4](ec2-api-deployment.md#4-https--cloudflare-tunnel-no-alb) |
| Docker build wrong architecture on EC2 | Use `linux/arm64` for t4g: `DOCKER_PLATFORM=linux/arm64 ./infra/ec2/scripts/build-push.sh` |

---

## Related documentation

| Document | Topic |
|----------|--------|
| [README.md](README.md) | Installation index |
| [requirements.md](requirements.md) | Required vs optional reference |
| [../MONOREPO.md](../MONOREPO.md) | Daily commands |
| [../ZERO_BUILD_SECRETS_AND_DISCOVERY.md](../ZERO_BUILD_SECRETS_AND_DISCOVERY.md) | Discovery |
| [../AWS_SNAPVIEW.md](../AWS_SNAPVIEW.md) | AWS topology |
| [../SmokeTestProcedure.md](../SmokeTestProcedure.md) | Smoke tests |
