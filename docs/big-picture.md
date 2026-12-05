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
- Depends on Foundation 28.0.19 (app.json). Warehouse types moved here from Foundation (core#163 / warehouse#4).
  UNVERIFIED (from architect memory, 29.09.2026).
- Replaces a legacy Cloud Events permission set through Foundation's take-over registry (core CLAUDE.md, warehouse#9).

## Standing design rules
| Rule | Date | Source |
|---|---|---|
| Own posting gate: `Warehouse.Shipment.Post` always checks warehouse posting and adds the invoice/G-L check when `invoice = true`; preview never gated | 29.09.2026 | AGENTS/CLAUDE mention the posting gate (verified); behaviour UNVERIFIED (memory) |
| `application` 28.0.0.0 (README still says BC 28.3) | 26.11.2026 | app.json (verified); README stale |
| Three-part names; new types need Gunnar's decision; `irreversible` only for posting | 16.10 / 06.11 / 21.11.2026 | UNVERIFIED in this repo |

## Current direction and sequencing
- Released on AppSource (28.3.5 public). The repo `.claude/CLAUDE.md` is an object-ID ledger only (see GAPS.md).

## A story here must always state
1. Affected message types with effect and commit behaviour; whether any is new (Gunnar decision link).
2. Posting gate checks per type and permission sets touched.
3. Bin/location setup the change depends on, and the refusal when it is missing.
4. Object IDs from `app/app.json` and the ledger in `.claude/CLAUDE.md`, checked against open PRs.
