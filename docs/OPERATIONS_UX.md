# Voucher operations redesign

Uses SanThai Feedback / website manager visual language: Lexend, navy surfaces, cyan tabs, blue-indigo primary buttons, compact table toolbars, native modal focus management. Tasks: see current status; prepare and open round; inspect/import codes. Main and backup remain separate tabs, each showing all five prizes.

Database operations migration updates the existing admin function from its live definition. Prepare is atomic (create + required entry deadline + optional inventory transfer). Activation requires future deadline, >=3 main prizes stocked, every prize with a nonexpired source, and no other active round. Close requires explicit settled confirmation. Transfers accept closed -> draft or active and preserve issued records and expiry constraints.

BOTCAKE_LIVE / CURRENT / legacy alias resolve the one active round at each request. Explicit ROUND IDs remain pinned. No fallback to obsolete static pools on resolver failure. This is sequential-round operation: operator MUST settle all old turns before closing. It does not identify an old delayed request after a new round opens; overlapping rounds or per-spin routing require an event/round binding not currently provided by Botcake. R4–R7 remain separate review items (empty-code handling, retry idempotency without event_id, shared fields, delivery acknowledgment).

UI does not publish campaign IDs. Review uses production data without creating sample vouchers; integration operations rollback. Existing historical code is retained, but WarehouseApp mounts only Operations and its new panels.

## History and split import (2026-11-30)

History uses the selected round and separates issued/unissued records, with prize, main/backup, current/archive, batch and code filters. Clearing batches show actor/time/count; original archived records remain immutable. An archived code currently present again is labelled reimported, not counted as separate live stock. Bulk selection and export include all filtered pages; exported code strings are deduplicated. Viewers can read; owner/manager can export. Export activity is logged.

A per-prize import accepts one list, previews normalized duplicates against all current voucher records, then allocates only eligible codes. Percentage rounding floors main and sends the remainder to backup; quantity mode is also available. A single database transaction locks the round and pool pair, verifies the preview fingerprint, inserts both allocations and records a request ID. Retrying that exact request returns its original result; conflicting previews fail without partial insertion. Existing allocation endpoints, inventories and historical issued records are unchanged.

Verification: 28 JS tests and production build; rollback-only database integration tests cover duplicates, main/backup allocation, idempotent retry, stale/invalid rejection, archive browsing, reimport labels, selected/all-except export, pagination, roles and closed rounds. Visual UI verification recorded separately after deployment.
