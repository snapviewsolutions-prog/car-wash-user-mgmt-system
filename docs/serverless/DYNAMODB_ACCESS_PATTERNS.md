# DynamoDB access patterns (serverless ops table)

Single-table design for `carwash-ops-{slug}-{stage}`. Primary key: `pk` (HASH), `sk` (RANGE).

Tenant isolation: every `pk` starts with `ENT#{enterpriseId}`.

---

## Entity keys

| Entity | pk | sk | Attributes (summary) |
|--------|----|----|----------------------|
| Enterprise meta | `ENT#{enterpriseId}` | `META` | name, subscription, theme, analytics flags |
| Center | `ENT#{enterpriseId}` | `CENTER#{centerId}` | name, createdAt |
| Bay | `ENT#{enterpriseId}` | `BAY#{bayId}` | centerId, label, isActive |
| User | `ENT#{enterpriseId}` | `USER#{userId}` | email, passwordHash, role, centerId |
| Vehicle | `ENT#{enterpriseId}` | `VEHICLE#{vehicleId}` | registrationNumber, make, model, patronId |
| Job | `ENT#{enterpriseId}` | `JOB#{jobId}` | centerId, bayId, vehicleId, status, price, … |
| Job image | `ENT#{enterpriseId}` | `IMAGE#{imageId}` | jobId, vehicleId, storageKey, byteSize, segment |
| Patron | `ENT#{enterpriseId}` | `PATRON#{patronId}` | phone, tier, RFM fields |
| Patron secondary phone | `ENT#{enterpriseId}` | `PATRONPHONE#{patronId}#{phone}` | — |
| Tier override | `ENT#{enterpriseId}` | `TIEROVR#{patronId}` | floor tier, expiresAt |

---

## Global secondary indexes

### Gsi1CenterJobs — live queue + job lists

| gsi1pk | gsi1sk | Use |
|--------|--------|-----|
| `ENT#{enterpriseId}#CENTER#{centerId}#STATUS#{status}` | `{createdAt}#{jobId}` | `GET /jobs/queue`, list by center+status |

**Query:** `gsi1pk = ENT#acme#CENTER#c1#STATUS#Queued`, `ScanIndexForward = true`.

### Gsi2VehicleImages — retention purge

| gsi2pk | gsi2sk | Use |
|--------|--------|-----|
| `ENT#{enterpriseId}#VEHICLE#{vehicleId}` | `{createdAt}#{imageId}` | Rolling 7-day window, oldest-first purge |

**Query:** `gsi2pk = ENT#acme#VEHICLE#v1`, `sk >= windowStart`.

---

## Additional GSIs (Phase 2 — add when needed)

| Index | Key pattern | Use |
|-------|-------------|-----|
| Gsi3UserEmail | `ENT#{enterpriseId}#EMAIL#{email}` → `USER#{userId}` | Login lookup |
| Gsi4VehiclePlate | `ENT#{enterpriseId}#PLATE#{registrationNumber}` → `VEHICLE#{vehicleId}` | Plate lookup |
| Gsi5PatronPhone | `ENT#{enterpriseId}#PHONE#{phone}` → `PATRON#{patronId}` | Patron resolve |

Phase 0 template includes **Gsi1** and **Gsi2** only. Add Gsi3–5 in Phase 2 template update.

---

## Cache table (`carwash-cache-{slug}-{stage}`)

| cacheKey | Attributes |
|----------|------------|
| `CACHE#{enterpriseId}#{sha256(normalizedRequest)}` | `payload` (JSON string), `createdAt`, `ttl` (epoch) |

**TTL:** 30 minutes (`CacheTtlSeconds = 1800`).

**Cached endpoints (Phase 4):**

- `POST /analytics/query`
- `GET /analytics/status`
- `GET /enterprise/{id}/bootstrap`

---

## Sync quota table (`carwash-sync-quota-{slug}-{stage}`)

| pk | sk | Attributes |
|----|-----|------------|
| `SYNC#{enterpriseId}` | `USER#{userId}#DATE#{yyyy-mm-dd}` | `count`, `role`, `limit`, `ttl` |

**Limits:**

| Role | `limit` |
|------|---------|
| SUPERVISOR | 20 |
| OWNER | 30 |

Increment only when Athena runs (cache miss on `POST /analytics/query`).

---

## Write patterns

| Event | Writes |
|-------|--------|
| Create job | `JOB#` item + Gsi1 keys for queue status |
| Upload image complete | `IMAGE#` item + Gsi2 keys; enqueue SQS purge `{enterpriseId, vehicleId}` |
| Complete job | Update `JOB#`; update Gsi1 status keys; invalidate cache keys for enterprise analytics |
| Login | Read `USER#` via Gsi3 (Phase 2) |

---

## Migration from Postgres

One-time script (Phase 5): scan Postgres tables per enterprise → batch `PutItem` into ops table with computed GSI attributes. Keep `apps/api_server/migrations/` as schema reference.

See [README.md](README.md) for phase timeline.
