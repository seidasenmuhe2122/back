# Rollback Guide

## Immediate rollback triggers

- Invalid or insecure Firestore rule deployment
- Production data mismatch after import
- Broken image references or missing data integrity
- Missing owner approval for Firebase billing project changes
- Signing or app-store configuration not validated

## Rollback steps

1. Stop any production app rollout or store submission.
2. Keep the original Django/PostgreSQL environment untouched.
3. Restore the last known-good Firebase rules and config snapshot.
4. Remove or disable newly deployed Cloud Functions if they are nonessential.
5. Revert the app to the last verified API/base configuration.
6. Re-run validation from the local source tree before resuming work.

## Notes
Rollback must be explicit and reversible. No destructive migration or production deletion is allowed in this workspace.
