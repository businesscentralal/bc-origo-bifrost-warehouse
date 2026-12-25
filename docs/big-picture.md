# Bifrost Warehouse: big picture for story writers

> Draft 05.12.2026. Read with the portfolio page kept in the private support repository. Lines marked
> `UNVERIFIED (from architect memory, <date>)` were not found in this repo's `.claude/CLAUDE.md`, `AGENTS.md` or
> `README.md` on 05.12.2026.

## Purpose
Warehouse work from an assistant or integration: receipts, put-aways, picks and shipments, with bin content and open
warehouse activities (README, public docs data).

## In scope
- Warehouse document and activity message types, including posting with the app's own posting gate.

## Out of scope
- Inventory-only operations (Bifrost Inventory); generic record access (Foundation).

## Neighbours and ownership
- Depends on Foundation 28.0.26 (app.json; `AddApp` with `HttpRequired`, #172). Warehouse reports its own setup status to Help.Apps.Get. Warehouse types moved here from Foundation (core#163 / warehouse#4).
  UNVERIFIED (from architect memory, 29.09.2026).
- Replaces a legacy Cloud Events permission set through Foundation's take-over registry (core CLAUDE.md, warehouse#9).

## Standing design rules
| Rule | Date | Source |
|---|---|---|
| Own posting gate: `Warehouse.Shipment.Post` always calls `AssertCanPost` (permission set `BIFROST WhsePost ori`) and calls `AssertCanInvoice` only when `invoice = true`; that check is write permission on the `Whse Invoice ori` token table, granted by `BIFROST WhseInv ori`, not a G/L permission. Preview never consults the gate | 29.09.2026 | `WhseShipmentPostImpl.Codeunit.al:250`, `WhsePostingGate.Codeunit.al:80`, `WhseShipPrevPostImpl.Codeunit.al:31`, `.claude/CLAUDE.md:9,18` (verified) |
| `application` 28.0.0.0 (README still says BC 28.3) | 26.11.2026 | app.json (verified); README stale |
| Three-part names (`Domain.Entity.Action`) | 16.10.2026 | `AGENTS.md:47` (verified) |
| New message types need Gunnar's decision; `irreversible` is declared by effect, not by name: posting (`Warehouse.*.Post`) and registering (`Warehouse.Pick.Register`, `WhsePickRegisterImpl.Codeunit.al:115`) are both irreversible and both go through the posting gate | 06.11 / 21.11.2026 | decision part UNVERIFIED in this repo; irreversible declarations verified in code |

## Current direction and sequencing
- Released on AppSource (public version UNVERIFIED here; `app/app.json` is 28.3.6.0). `.claude/CLAUDE.md` holds the standing rules (namespace, Foundation floor, permission sets, posting and invoicing gates, one Impl codeunit per message type, lines 5-19) as well as the object-ID ledger.

## A story here must always state
1. Affected message types with effect and commit behaviour; whether any is new (Gunnar decision link).
2. Posting gate checks per type and permission sets touched.
3. Bin/location setup the change depends on, and the refusal when it is missing.
4. Object IDs: range `10078385-10078484` from `app/app.json` (`idRanges`); per-object IDs from the ledger in `.claude/CLAUDE.md`; checked against open PRs.
