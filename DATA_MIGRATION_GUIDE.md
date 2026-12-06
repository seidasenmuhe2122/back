# Data Migration Guide

## Objective
Migrate existing Django/PostgreSQL data into the Firebase Firestore model without losing IDs, relationships, or audit quality.

## Safe migration process

1. Freeze writes on the existing Django system.
2. Export current records from PostgreSQL.
3. Run a dry-run conversion to validate schema and counts.
4. Compare source record counts to target Firestore document counts.
5. Import in batches with resumable checkpointing.
6. Validate article references, user mappings, and image references.
7. Only then proceed to the production-readiness review.

## Requirements

- Keep original Django/PostgreSQL data intact
- Do not overwrite production data automatically
- Support idempotent imports
- Produce validation reports and failed-record reports
- Maintain a rollback procedure

## Verification checklist

- Document counts match expectations
- No duplicate user IDs or article IDs
- Published article status is consistent
- Image references resolve to valid Cloud Storage objects
- Duplicate bookmarks and notification receipts are prevented

## Blocker
This migration is not executed against live Firebase data in the current workspace. It must be performed only after the owner confirms the target project, billing, and data ownership.
