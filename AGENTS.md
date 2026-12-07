# Bifrost Warehouse

> **Story writers and checkers:** read [docs/big-picture.md](docs/big-picture.md) first: scope, neighbours, standing design rules with date and source, and what a story in this repository must always state. The cross-app rules are on the portfolio page in the private support repository.

- Namespace: `Origo.Bifrost.Warehouse` / `Origo.Bifrost.Warehouse.Test`
- Follow OrigoSoftwareSolutions/bc-dev-standards.
- Permissions: reads and document creation extend Foundation's `BIFROST Read ori` /
  `BIFROST Full ori` (`BIFROST Whse - Read ori`, `BIFROST Whse - Full ori`). The two assignable
  sets are the gates: `BIFROST WhsePost ori` (10078454; `Whse Posting Gate ori` checks write
  permission on the token table `Whse Posting ori`) for shipment/receipt posting and pick/put-away
  registering, and `BIFROST WhseInv ori` (10078457; token table `Whse Invoice ori`) for
  `Warehouse.Shipment.Post` with `invoice` true. Both must stay assignable and stay out of the
  read/full extensions: nothing else grants posting or invoicing. Add no other assignable set.
- Product and test app Foundation floor is 28.0.19.0 (the Bifröst page ships in Foundation
  28.0.19). CI probes and the AppSource gate approves the released Foundation 28.0.22.896
  (release `28.0.22`, build `896`);
- Product and test app Foundation floor is 28.0.22.0 (Help.Apps.Get `OnGetAppStatus` ships in Foundation
  28.0.22, #149; the Bifröst page shipped in 28.0.19). CI probes and the AppSource gate approves the released Foundation 28.0.20.865
  (release `28.0.20`, build `865`);
  `application` floor 28.0.0.0 (#123). CodeCop, UICop and AppSourceCop run on app and test app with
  `failOn: warning`.
- Help: `contextSensitiveHelpUrl` is `https://docs.bifrost.origo.is/{0}/help/warehouse/`. The Warehouse Setup
  Wizard (page 10078385) declares the slug `warehouse-setup-wizard`, with an en-US and an is-IS page in
  businesscentralal/bifrost. The Bifröst page extension (10078470) adds no slug and inherits Foundation help.
  A new page needs its own `ContextSensitiveHelpPage` slug and both locale pages.
- Do not grant or read Foundation's `Setup ori` table directly.
- App ID range: `10078385–10078484` (100 IDs; the warehouse#4 move and P2 Warehouse Movement both fit); test ID range: `97000–97099`.

- Help.Apps.Get: Bifrost Warehouse reports its own setup status (HTTP, a warehouse location) to `Help.Apps.Get`
  through `Whse App Status ori` (10078387), the `OnGetAppStatus` subscriber (#149).

## AppSource build gate

`tools/Assert-AppSourceBuild.ps1` runs from `.AL-Go/PipelineInitialize.ps1`,
`.AL-Go/CompileAppWithBcCompilerFolder.ps1`, `.AL-Go/PostCompileApp.ps1`,
`.AL-Go/PipelineFinalize.ps1` and the Pipeline stage step in `_BuildALGoProject.yaml`. It was
ported from Bifrost Inventory / Bifrost Attachments; see `tools/AppSourceBuildGate.md`. The Signed
stage is deferred (no NAVX trust on hosted runners). Changing the Foundation floor or the BC
artifact needs the pins in `tools/appsource_gate.py`, `tools/stage_foundation_inputs.py` and
`tools/check_build_inputs.py` reviewed together.

## Preserve the Bifrost build pipeline during system updates

Run `tools/Test-BifrostPipeline.ps1` and `tools/Test-SharedAlpacaContainer.ps1` before
opening a pipeline PR; the independent **Bifrost Pipeline Guards** workflow runs both.
AL-Go and Alpaca updates must retain sequential Default/Test builds, filtered container
creation, physical container identity, Test production-app republishing, Default internals
stripping, signing requests, deferred cleanup, merged settings before secrets, and Test-only
upgrade skipping. Keep this repository's app IDs, action versions, dependency settings and
deployment variables. Apply compatible upstream updates and reapply the Bifrost custom blocks
before pushing; do not disable the guard or exclude generated workflows from future updates.

## Message type names

Shipped message type names have exactly three nonempty dot-separated parts: `Domain.Entity.Action`.
Run `tools/Test-MessageTypeNames.ps1 -SelfTest` and `tools/Test-MessageTypeNames.ps1 -AppFolder ./app`.
The shared guard is adopted from Foundation core#1037; test apps are exempt from this naming rule.
