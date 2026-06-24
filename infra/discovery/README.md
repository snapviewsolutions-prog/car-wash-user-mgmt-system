# Serverless Discovery API (Option 2)

AWS SAM stack: DynamoDB `TenantRegistry` + Lambda `resolveTenant` + HTTP API `POST /resolve`.

Production URL (custom domain): `https://discovery.carwashplatform.com/resolve`

See also [`docs/ZERO_BUILD_SECRETS_AND_DISCOVERY.md`](../../docs/ZERO_BUILD_SECRETS_AND_DISCOVERY.md) and [`docs/installation/aws-deployment.md`](../../docs/installation/aws-deployment.md).

---

## Prerequisites

| Tool | Purpose |
|------|---------|
| **Node.js** 20.x | Lambda runtime matches `nodejs20.x` in `template.yaml` |
| **npm** | Install Lambda dependencies before `sam build` |
| **AWS SAM CLI** | `sam build`, `sam deploy`, `sam local` |
| **AWS CLI v2** | Credentials (`aws configure` or SSO), seed script |
| **jq** | `scripts/seed-tenant.sh` (Git Bash / WSL on Windows) |

IAM: CloudFormation, Lambda, API Gateway HTTP API, DynamoDB (see aws-deployment doc).

The Lambda is bundled with **esbuild** (`BuildMethod: esbuild` in `template.yaml`). SAM runs `npm install --production` in an isolated build folder, so **`esbuild` must be listed under `dependencies`** in `lambda/resolveTenant/package.json` (not `devDependencies`). It is used only at build time and is not shipped in the deployment artifact.

---

## Install and deploy

```bash
cd infra/discovery

# Install Lambda deps (includes esbuild for SAM's production install)
npm install --prefix lambda/resolveTenant

sam build
sam deploy --guided
```

On first deploy, `sam deploy --guided` writes `samconfig.toml`. Later deploys:

```bash
sam build
sam deploy
```

### Stack outputs

After deploy, note CloudFormation outputs (or `aws cloudformation describe-stacks`):

| Output | Meaning |
|--------|---------|
| `ResolveEndpoint` | Full URL for mobile Setup — `POST …/resolve` |
| `DiscoveryApiUrl` | API base including stage (append `/resolve` for the handler path) |
| `TenantRegistryTableName` | DynamoDB table for seeding tenants (e.g. `TenantRegistry-prod`) |

Map `discovery.carwashplatform.com` to the HTTP API via API Gateway custom domain + ACM (optional; see Phase C in setup guide).

---

## CloudFormation parameters (`template.yaml`)

Passed at deploy time (`sam deploy --guided`, `parameter_overrides` in `samconfig.toml`, or `sam deploy --parameter-overrides`).

| Parameter | Default | Meaning |
|-----------|---------|---------|
| **StageName** | `prod` | HTTP API stage name (`…amazonaws.com/{StageName}/resolve`). Also suffixes resource names: DynamoDB `TenantRegistry-{StageName}`, Lambda `resolveTenant-{StageName}`. Use separate values (e.g. `dev`, `staging`) for non-prod stacks. |
| **CorsAllowOrigin** | `*` | `Access-Control-Allow-Origin` on API Gateway CORS and Lambda responses. Set to your web origin in production (e.g. `https://app.example.com`) instead of `*` if browsers call `/resolve` directly. |

Example non-interactive deploy:

```bash
sam deploy --parameter-overrides StageName=prod CorsAllowOrigin='https://app.example.com'
```

---

## `sam deploy --guided` prompts

Typical first-run questions and what to choose:

| Prompt | Meaning |
|--------|---------|
| **Stack name** | CloudFormation stack id (default in repo: `carwash-discovery`) |
| **AWS Region** | Region for API, Lambda, DynamoDB (default in `samconfig.toml`: `us-east-1`) |
| **Confirm changes before deploy** | Review change set before apply (`y` recommended) |
| **Allow SAM CLI IAM role creation** | Let SAM create roles for deploy artifact upload (`y` if you lack a deploy role) |
| **Disable rollback** | Keep failed stack for debugging (`n` for first deploy) |
| **Save arguments to samconfig.toml** | Persist choices for `sam deploy` (`Y`) |
| **ResolveS3 / artifact bucket** | SAM creates or uses S3 for Lambda zip uploads (`y` / `resolve_s3 = true`) |
| **StageName** | See table above |
| **CorsAllowOrigin** | See table above |

`samconfig.toml` `[default.deploy.parameters]` mirrors stack name, region, `capabilities = "CAPABILITY_IAM"`, and `parameter_overrides`.

---

## Seed tenant

After deploy, put at least one row in `TenantRegistry` so `/resolve` can return config.

```bash
# Linux / macOS / Git Bash
TABLE=$(aws cloudformation describe-stacks \
  --stack-name carwash-discovery \
  --query "Stacks[0].Outputs[?OutputKey=='TenantRegistryTableName'].OutputValue" \
  --output text)

./scripts/seed-tenant.sh "$TABLE" scripts/sample-tenant.json
```

**`seed-tenant.sh` arguments**

| Argument | Required | Meaning |
|----------|----------|---------|
| `<table-name>` | Yes | `TenantRegistryTableName` output (e.g. `TenantRegistry-prod`) |
| `[tenant-json-file]` | No | JSON file path (default: `scripts/sample-tenant.json`) |

**Tenant JSON fields** (DynamoDB item written by the script)

| Field | Meaning |
|-------|---------|
| `tenantCode` | Code the user enters in mobile Setup (normalized to uppercase in Lambda) |
| `tenantId` | Must match provisioned users / JWT tenant scope (GSI `TenantIdIndex` for API policy lookup) |
| `apiBaseUrl` | Tenant API base URL stored in SecureStore after resolve (Lambda HTTP API URL in serverless deploy) |
| `analyzePlateEnabled` | Tenant-level: allow plate scan API (default `false` — manual plate entry) |
| `analyzeBodyEnabled` | Tenant-level: run stub body/scratch pipeline (default `false` — S3 reference photos only) |
| `cognitoUserPoolId` | Cognito user pool for that tenant |
| `cognitoClientId` | App client id for mobile auth |
| `cognitoRegion` | AWS region of the pool |
| `status` | Registry status; use `ACTIVE` for tenants that should resolve |

Edit `scripts/sample-tenant.json` (or add more files) before seeding. For emulator + local API, see `scripts/sample-tenant-demo.json` and [ZERO_BUILD doc](../../docs/ZERO_BUILD_SECRETS_AND_DISCOVERY.md).

---

## Local invoke

```bash
npm install --prefix lambda/resolveTenant
sam build
sam local invoke ResolveTenantFunction -e events/resolve-post.json
sam local start-api   # POST http://127.0.0.1:3000/resolve
```

Android emulator: use `http://10.0.2.2:3000/resolve` as discovery URL override in dev (see [mobile-android.md](../../docs/installation/mobile-android.md)).

---

## Request / response

```http
POST /resolve
Content-Type: application/json

{ "tenantCode": "KHALID-CO-01" }
```

```json
{
  "tenantCode": "KHALID-CO-01",
  "apiBaseUrl": "https://api.khalid-carwash.com",
  "cognitoUserPoolId": "us-east-1_abcdef",
  "cognitoClientId": "12345678901234567890",
  "cognitoRegion": "us-east-1",
  "analyzePlateEnabled": false,
  "analyzeBodyEnabled": false
}
```

Errors: `400 BAD_REQUEST`, `404 TENANT_NOT_FOUND`

**Note:** After deploying the API with [`infra/api`](../api/README.md), set `apiBaseUrl` to the SAM output `ApiBaseUrl` (not an EC2/Cloudflare host).
