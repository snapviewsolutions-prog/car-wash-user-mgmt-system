# ADR 0002: Retention policy (Phase 8.2)

## Status

Accepted — regulatory owner: **platform engineering** (update owner field in your compliance tracker).

## Context

Wash media must be purged after treatment completes, not merely at upload time. Damage-evidence images may require different legal treatment.

## Decision

1. **Default clock:** `retentionDeletesAt = treatment_completed_at + 7 days` (see `packages/api/src/retention/retentionClock.ts`).
2. **Onboarding / pre-treatment images:** inherit the wash anchor when `scheduleRetentionForWash` runs on completion; until then, fallback `createdAt + 7d` applies.
3. **Damage evidence exemption:** `imageCategory === 'damage-evidence'` is **never** auto-scheduled for deletion (manual legal hold only).
4. **Policy DSL (v1):** no separate rule engine yet; exemptions are code-level enums. A future DSL may add tenant overrides via `retention_policy_json` on `customers` — not in v1.

## Consequences

- Nightly reconcile (`POST /api/v1/retention/reconcile`) deletes S3 objects and marks `ImageRecord.isDeleted`.
- EventBridge Scheduler (see `infra/terraform/retention_scheduler.tf`) should call the reconcile endpoint with `RETENTION_SCHEDULER_SECRET`.

## Sign-off

| Role | Status |
|------|--------|
| Engineering | Implemented |
| Legal / DPO | Pending customer-specific review |
