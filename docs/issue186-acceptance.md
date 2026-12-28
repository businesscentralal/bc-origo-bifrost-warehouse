# Inventory creation rollback (#186)

Issue: https://github.com/businesscentralal/bc-origo-bifrost-warehouse/issues/186

The 27 December 2026 Architect ruling requires intermediate standard commits to be ignored while creating inventory picks, put-aways and movements. Successful creation still retains the document; a failed call rolls back its header and lines. Existing empty documents are unchanged.

| Criterion | Implementation | Regression assertion |
| --- | --- | --- |
| AC1: no new inventory pick after failure | `CreatePicks`: `CommitBehavior::Ignore` | `Pick_FailureAfterHeader_RollsBack` observes the inserted header, injects an error, repeats the call and checks that no new header or lines remain. |
| AC2: check put-away and movement | `CreatePutaways`, `CreateFromLines`, `CreateFromSource`: `CommitBehavior::Ignore` | Corresponding `PutAway`, `MovementLines` and `MovementSource` tests check failure and successful retention. |
| AC3: automated post-insert failure | Manually bound test codeunit `Whse Create Fault ori` | The subscriber reads the inserted header before raising its error; the public dispatcher returns an error, and the header count is unchanged. |

Each scenario keeps an existing empty header and checks it survives both attempts. Successful inline movements remain repeatable; successful source calls retain the existing activity. The tests explicitly require codeunit isolation. They set their own posting-date prerequisites within that isolation.

The pick/movement injection uses `OnBeforeMakeWarehouseActivityLine`. Put-away observes the ruling's `OnInsertWhseActivLineOnBeforeCommit` event but injects at `OnBeforeInsertWhseActivLine`: in BC 29 the former is before the standard commit, so an error there alone would not detect the original fault. The later event proves the commit is ignored.

`Help_DescribesRollbackInBothLanguages` checks the effect, English-only overview and localized catalogue selection guidance. Help, effect and notes no longer say a failed creation leaves a committed document. No request parameter, response field, object permission or public procedure signature changes.

Verification artifacts and exact-head counts are recorded in the PR's Current state comment. Screenshots are not applicable: no page or action changes. Licence-path checks are NOT_RUN per the standing ruling.
