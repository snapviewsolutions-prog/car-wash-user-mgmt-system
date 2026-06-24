# ADR 0001: RDS PostgreSQL and Expo React Native for mobile/APK

**Status:** Accepted  
**Date:** 2026-05-23  
**Context:** [GAP_CLOSURE_AND_APK_DELIVERABLE_MASTER_PLAN.md](../GAP_CLOSURE_AND_APK_DELIVERABLE_MASTER_PLAN.md) Phase P0.1  

## Decision

1. **Primary relational store:** PostgreSQL on **Amazon RDS** (optionally Aurora in production later). Operational tables and repositories will replace long-term use of `InMemoryDb`, with migrations managed explicitly (Flyway, Prisma, or Liquibase — to be finalized in Phase 3).
2. **Mobile client:** Keep **Expo + React Native** as the authoritative path for an **Android APK** (via EAS Build or `expo prebuild` + Gradle). Flutter parity remains out of scope unless stakeholders reallocate the mobile stack.

## Rationale

- PostgreSQL aligns with tenancy, transactional workflows (washes, images, audits), reporting SQL, and common AWS operator skills.
- The monorepo already ships `packages/mobile` on Expo; rebuilding on Flutter would defer APK delivery without commensurate product gain for Phase 3–11.

## Consequences

- Phase 3 work must introduce a real persistence layer behind existing repository seams.
- APK and CI must account for Expo application IDs, keystores, and env injection (`eas.json`), not Xcode-only tooling.
