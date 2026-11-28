# Voucher operations redesign

Uses SanThai Feedback / website manager visual language: Lexend, navy surfaces, cyan tabs, blue-indigo primary buttons, compact table toolbars, native modal focus management. Tasks: see current status; prepare and open round; inspect/import codes. Main and backup remain separate tabs, each showing all five prizes.

Database operations migration updates the existing admin function from its live definition. Prepare is atomic (create + required entry deadline + optional inventory transfer). Activation requires future deadline, >=3 main prizes stocked, every prize with a nonexpired source, and no other active round. Close requires explicit settled confirmation. Transfers accept closed -> draft or active and preserve issued records and expiry constraints.

BOTCAKE_LIVE / CURRENT / legacy alias resolve the one active round at each request. Explicit ROUND IDs remain pinned. No fallback to obsolete static pools on resolver failure. This is sequential-round operation: operator MUST settle all old turns before closing. It does not identify an old delayed request after a new round opens; overlapping rounds or per-spin routing require an event/round binding not currently provided by Botcake. R4–R7 remain separate review items (empty-code handling, retry idempotency without event_id, shared fields, delivery acknowledgment).

UI does not publish campaign IDs. Review uses production data without creating sample vouchers; integration operations rollback. Existing historical code is retained, but WarehouseApp mounts only Operations and its new panels.
