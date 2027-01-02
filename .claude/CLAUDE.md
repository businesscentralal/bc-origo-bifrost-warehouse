# Bifrost Warehouse

> **Story writers and checkers:** read [docs/big-picture.md](../docs/big-picture.md) first: scope, neighbours, standing design rules with date and source, and what a story in this repository must always state. The cross-app rules are on the portfolio page in the private support repository.

- Namespace: `Origo.Bifrost.Warehouse`
- Test namespace: `Origo.Bifrost.Warehouse.Test`
- Foundation dependency: Bifrost Foundation `28.0.26.0` (`AddApp` with `HttpRequired`, #172; CI pins core build 1.0.23.1052 (28.0.26.1052) until 28.0.26 is released, core#1880); app and test app compile against it with CodeCop/UICop/AppSourceCop at 0 warnings (19.10.2026). `application` floor 28.0.0.0 (#123).
- Permissions: PermissionSetExtensions onto `BIFROST Read ori` / `BIFROST Full ori`
- Own permission sets only for the posting and invoicing gates (`BIFROST WhsePost ori`, `BIFROST WhseInv ori`). Both are `Assignable = true` on purpose: they are the only grants of the gate token tables (`Whse Posting ori`, `Whse Invoice ori`) and must stay out of the read/full extensions. No direct `Setup ori` tabledata access.
- Help: base `https://docs.bifrost.origo.is/{0}/help/warehouse/`. The setup wizard (10078385) declares `warehouse-setup-wizard` (en-US and is-IS pages in businesscentralal/bifrost); the Bifröst page extension (10078470) adds no slug and inherits Foundation help.
- AppSource build gate: see `tools/AppSourceBuildGate.md` (ported from Bifrost Inventory / Attachments). Build runs with `failOn: warning`.
- Message types: all `Warehouse.*` types in `app/src/MessageTypes/`.
- One Impl codeunit per message type. The write types of #41-#50 and #55-#57 run their own `OnRun` in
  `Codeunit.Run` isolation and share `Whse Write Context ori` for payload, result and request readers;
  do not add a Proc or Context codeunit per type. Their enum values reuse the Impl codeunit number.
  The #48-#57 types share `Whse Msg Values ori` (readers), `Whse Journal Helper ori` (journal batch and
  register), `Whse Worksheet Helper ori` and `Whse ActLine Helper ori` (activity and line resolution).
- Post and register types go through `Whse Posting Gate ori` (`BIFROST WhsePost ori`; `BIFROST WhseInv ori`
  for invoice = true).

## Object ID Ledger

App range: `10078385–10078484` (private block, 100 IDs).

| ID(s) | Allocation |
|---|---|
| 10078470 | page extension `Whse Bifrost Page ori` on Bifröst (#131) |
| 10078385 | page `Whse Setup Wizard ori`, codeunit `Whse Wizard Reg. ori`, `Whse MsgType EnumExt ori` (enum values 10078386–10078387, 10078396–10078405) |
| 10078386 | codeunit `Whse Wizard Mgt ori` |
| 10078387 | codeunit `Whse App Status ori` (Help.Apps.Get `OnGetAppStatus` subscriber, #149) |
| 10078388 | `Whse BinContent Get Impl ori` |
| 10078390 | `Whse Activity Get Impl ori` |
| 10078392 | `Warehouse Install ori` |
| 10078393 | `Warehouse Upgrade ori` |
| 10078394 | `BIFROST Whse - Read ori` |
| 10078395 | `BIFROST Whse - Full ori` |
| 10078406–10078417 | Impl and process codeunits of the ten moved `Warehouse.*` types (warehouse#4) |
| 10078418 | `Whse Bin Get Impl ori` and enum value `Warehouse.Bin.Get` (#45) |
| 10078419 | `Whse Bin Create Impl ori` and enum value `Warehouse.Bin.Create` (#45) |
| 10078420 | `Whse DefaultBin Set Impl ori` and enum value `Warehouse.DefaultBin.Set` (#46) |
| 10078421 | `Whse Movement Create Impl ori` and enum value `Warehouse.Movement.Create` (#41) |
| 10078422 | `Whse Movement Reg Impl ori` and enum value `Warehouse.Movement.Register` (#41) |
| 10078423 | `Whse InvtPick Create Impl ori` and enum value `Warehouse.InventoryPick.Create` (#42) |
| 10078424 | `Whse InvtPick Post Impl ori` and enum value `Warehouse.InventoryPick.Post` (#42) |
| 10078425 | `Whse InvtPut Create Impl ori` and enum value `Warehouse.InventoryPutAway.Create` (#43) |
| 10078426 | `Whse InvtPut Post Impl ori` and enum value `Warehouse.InventoryPutAway.Post` (#43) |
| 10078427 | `Whse InvtMove Create Impl ori` and enum value `Warehouse.InventoryMovement.Create` (#44) |
| 10078428 | `Whse InvtMove Reg Impl ori` and enum value `Warehouse.InventoryMovement.Register` (#44) |
| 10078429 | `Whse Bin Repl Calc Impl ori` and enum value `Warehouse.BinReplenishment.Calculate` (#47) |
| 10078430 | `Whse Write Context ori` (shared by the #41-#47 write types) |
| 10078431 | `Whse Rcpt GetSrcDocs Impl ori` and enum value `Warehouse.Receipt.GetSourceDocuments` (#51) |
| 10078432 | `Whse Ship GetSrcDocs Impl ori` and enum value `Warehouse.Shipment.GetSourceDocuments` (#52) |
| 10078433 | `Whse Shipment Release Impl ori` and enum value `Warehouse.Shipment.Release` (#53) |
| 10078434 | `Whse Shipment Reopen Impl ori` and enum value `Warehouse.Shipment.Reopen` (#53) |
| 10078435 | `Whse Request Get Impl ori` and enum value `Warehouse.Request.Get` (#58) |
| 10078436 | `Whse PostedDoc Get Impl ori` and enum value `Warehouse.PostedDocument.Get` (#58) |
| 10078437 | `Whse RegActivity Get Impl ori` and enum value `Warehouse.RegisteredActivity.Get` (#58) |
| 10078438 | `Whse Doc Line Qty ori` (per-line quantities for receipt and shipment post and preview, #54) |
| 10078446 | `Whse Journal Create Impl ori` and enum value `Warehouse.Journal.Create` (#48) |
| 10078447 | `Whse Journal Reg Impl ori` and enum value `Warehouse.Journal.Register` (#48) |
| 10078448 | `Whse PhysInvt Calc Impl ori` and enum value `Warehouse.PhysInventory.Calculate` (#49) |
| 10078449 | `Whse PhysInvt Reg Impl ori` and enum value `Warehouse.PhysInventory.Register` (#49) |
| 10078450 | `Whse Adjustment Calc Impl ori` and enum value `Warehouse.Adjustment.Calculate` (#50) |
| 10078451 | `Whse Journal Helper ori` (shared by #48 and #49) |
| 10078452 | table `Whse Posting ori` |
| 10078453 | `Whse Posting Gate ori` |
| 10078454 | permission set `BIFROST WhsePost ori` |
| 10078455 | `Whse Record Lookup ori` |
| 10078456 | table `Whse Invoice ori` |
| 10078457 | permission set `BIFROST WhseInv ori` |
| 10078458 | `Whse Data Restrict ori` |
| 10078459 | `Whse Contract Parts ori` (warehouse#10) |
| 10078460 | `Whse Wksh GetDocs Impl ori` and enum value `Warehouse.Worksheet.GetDocuments` (#55) |
| 10078461 | `Whse Wksh CreateAct Impl ori` and enum value `Warehouse.Worksheet.CreateActivities` (#55) |
| 10078462 | `Whse ActLine Split Impl ori` and enum value `Warehouse.ActivityLine.Split` (#56) |
| 10078463 | `Whse ActLine ChgBin Impl ori` and enum value `Warehouse.ActivityLine.ChangeBin` (#56) |
| 10078464 | `Whse ActLine SetQty Impl ori` and enum value `Warehouse.ActivityLine.SetQtyToHandle` (#56) |
| 10078465 | `Whse ActLine Track Impl ori` and enum value `Warehouse.ActivityLine.AssignTracking` (#57) |
| 10078466 | `Whse ActLine Helper ori` (shared by #56 and #57) |
| 10078467 | `Whse Msg Values ori` (readers shared by #48-#50 and #55-#57) |
| 10078468 | `Whse Worksheet Helper ori` (shared by #55) |
| 10078405 | `Whse Internal Doc Helper ori` (helper-only number, shared by #106) |
| 10078483 | `Whse IntPutAw Create Impl ori` and enum value `Warehouse.InternalPutaway.Create` (#106) |
| 10078484 | `Whse IntPick Create Impl ori` and enum value `Warehouse.InternalPick.Create` (#106) |
| 10078385 | page `Whse Setup Wizard ori`, codeunit `Whse Wizard Reg. ori` (ledger drift fixed in #106) |
| 10078386 | codeunit `Whse Wizard Mgt ori` (ledger drift fixed in #106) |
| 10078389, 10078391 | Reserved (do not use) |
| 10078439 | `Whse Document Get Impl ori` and enum value `Warehouse.Document.Get` (#104) |
| 10078440 | `Whse Availability Get Impl ori` and enum value `Warehouse.Availability.Get` (#107; moved from 10078439, which #104 owns on main) |
| 10078441 | `Whse Document Update Impl ori` and enum value `Warehouse.Document.Update` (#105) |
| 10078442 | `Whse Activity Assign Impl ori` and enum value `Warehouse.Activity.Assign` (#105) |
| 10078443 | `Whse Ship Date Confirm ori` (#105: noninteractive shipment date) |
| 10078444 | `Whse Rcpt CrossDock Impl ori` and enum value `Warehouse.Receipt.CalculateCrossDock` (#108) |
| 10078445 | `Whse CrossDock Scope ori` (manually bound receipt-line scope, #108) |
| 10078469 | `Whse Service Source ori` (#112: service source availability) |
| 10078471 | Free |
| 10078472 | `Whse Document Print Impl ori` and enum value `Warehouse.Document.Print` (#110) |
| 10078396 | codeunit `Whse Print Render ori` (render helper of Warehouse.Document.Print, #110) |
| 10078473 | `Whse Nothing Handled ori` (#181) |
| 10078482 | `Whse Assigned User ori` (assignedUserId check before creation, #241) |
| 10078474, 10078476–10078481 | Free (10078470 is the Bifröst page extension) |
| 10078475 | `Whse Location Get Impl ori` and enum value `Warehouse.Location.Get` (#109) |

Test range: `97000–97099`.

| ID(s) | Allocation |
|---|---|
| 97000 | `Whse BinContent Get Tests ori` |
| 97001 | `Whse Activity Get Tests ori` |
| 97002 | `Whse Test Data ori` |
| 97036 | `Whse Bifrost Page Tests` (#131) |
| 97003–97005 | Setup wizard tests (in use; see the test sources) |
| 97006 | `Whse Document Get Tests ori` (#104) |
| 97007 | codeunit `Whse Availability Tests ori` (#107; moved from 97006, which #104 owns) and permission set `Whse AvRead Tst ori` (#107) |
| 97008 | `Whse Activity Assign Tests ori` (#105) |
| 97009 | `Whse Document Update Tests ori` (#105) |
| 97010 | permission set `Whse NoRead Test ori` |
| 97011–97020 | Test codeunits of the ten moved `Warehouse.*` types |
| 97021–97022 | `Whse Shipment Test Helper ori`, `Whse Receipt Test Helper ori` |
| 97023–97024 | `Whse Posting Gate Tests ori`, `Whse Post Gate Grant Tests ori` |
| 97025 | permission set `Whse Gate Test ori` |
| 97025 | codeunit `Whse Confirm Target Tests ori` (#178, moved from 97097 on merge) |
| 97026 | `Whse Write Restrict Tests ori` |
| 97027 | `Whse Msg Contract Tests ori` (warehouse#10) |
| 97028 | `Whse Omit Commit Tests ori` (#18) |
| 97029 | `Whse Id Format Tests ori` (#21) |
| 97030 | `Whse Contract Assert ori` (help and answered-error assertions, #71) |
| 97031 | `Whse Contract Parity Tests ori` |
| 97032 | `Whse Negative Paging Tests ori` |
| 97033 | `Whse Test Confirmation ori` (#93) |
| 97034 | `Whse Confirmation Tests ori` (#93) |
| 97035 | `Whse CrossDock Tests ori` (#108) |
| 97037 | `Whse Source Location Tests ori` (#137) |
| 97038 | `Whse App Status Tests ori` (#149) |
| 97039 | `Whse Preview Read Tests ori` (#147: bilingual outbound preview dispatcher and help contracts) |
| 97040 | `Whse Rcpt GetSrcDocs Tests ori` (#51) |
| 97041 | `Whse Ship GetSrcDocs Tests ori` (#52) |
| 97042 | `Whse Ship Release Tests ori` (#53) |
| 97043 | `Whse Request Get Tests ori` (#58) |
| 97044 | `Whse PostedDoc Get Tests ori` (#58) |
| 97045 | `Whse RegActivity Get Tests ori` (#58) |
| 97046 | `Whse Partial Post Tests ori` (#54, and the #53/#54 write blocks) |
| 97047 | `Whse DocFlow Help Tests ori` (contracts and en-US/is-IS help of #51-#54, #58) |
| 97048 | Reserved for the document flow PR; free |
| 97049 | codeunit `Whse Create Rollback Tests ori` (#186) |
| 97010 | codeunit `Whse Create Fault ori` (#186; separate from permission set 97010) |
| 97050 | permission set `Whse RollbackTst ori` (#186; separate from codeunit 97050) |
| 97048–97049 | Reserved for the document flow PR; free |
| 97070 | `Whse Nothing Handled Tests ori` (#181) |
| 97050 | `Whse Jnl Test Helper ori` (fixtures of the #48-#57 tests) |
| 97051–97061 | `Whse Journal Create Tests ori`, `Whse Journal Reg Tests ori`, `Whse PhysInvt Calc Tests ori`, `Whse PhysInvt Reg Tests ori`, `Whse Adjustment Calc Tests ori`, `Whse Wksh GetDocs Tests ori`, `Whse Wksh CreateAct Tests ori`, `Whse ActLine Split Tests ori`, `Whse ActLine ChgBin Tests ori`, `Whse ActLine SetQty Tests ori`, `Whse ActLine Track Tests ori` |
| 97062 | `Whse Jnl Contract Tests ori` (contracts, bilingual help and write restrictions of #48-#57) |
| 97063 | permission set `Whse JnlGate Tst ori` (journal register posting-gate refusal) |
| 97063 | codeunit `Whse Refusal Text Tests ori` (#185; separate from permission set 97063) |
| 97064 | permission set `Whse RegUser Tst ori` (#70 allowed-user register tests) |
| 97064 | codeunit `Whse Jnl Staged Tests ori` (#197; separate from permission set 97064) |
| 97065 | `Whse Location Get Tests ori` (#109) |
| 97066 | permission set `Whse LocRead Tst ori` (#109) |
| 97067 | `Whse Document Print Tests ori` (#110) |
| 97068 | permission set `Whse PrtRead Tst ori` (#110) |
| 97068 | codeunit `Whse Bin Staged Tests ori` (#198, moved from 97025 on merge) |
| 97069 | codeunit `Whse Refusal Step Tests ori` and permission set `Whse LineWr Tst ori` (#230, #240, #241, #242, #244; separate from report 97069) |
| 97069–97072 | test reports `Whse Print Change Tst ori`, `Whse Print Fail Tst ori`, `Whse Print Commit Tst ori`, `Whse Print CommitFail Tst ori` (#110) |
| 97073 | permission set `Whse PrtMod Tst ori` (#110, stands for the user's own BC warehouse role) |
| 97074 | `Whse Setup Action Tests ori` and internal permission set `Whse Page Tst ori` (#165) |
| 97075 | Internal permission set `Whse Page Plat ori` (#165, platform-only notification reads/execute) |
| 97076 | `Whse Print Staged Tests ori` (#170) |
| 97077 | `Whse Print Capture Tst ori` (#170) |
| 97078 | `Whse Denied Rights Tests ori` (#188, #190) |
| 97079 | permission set `Whse DocRead Tst ori` (#188, #190) |
| 97080–97091 | Tests of #41-#47: `Whse Bin Get Tests ori`, `Whse Bin Create Tests ori`, `Whse DefBin Set Tests ori`, `Whse Movement Create Tests ori`, `Whse Movement Reg Tests ori`, `Whse InvtPick Create Tests ori`, `Whse InvtPick Post Tests ori`, `Whse InvtPut Create Tests ori`, `Whse InvtPut Post Tests ori`, `Whse InvtMove Create Tests ori`, `Whse InvtMove Reg Tests ori`, `Whse Bin Repl Tests ori` |
| 97092 | `Whse Count Help Tests ori` (#97) |
| 97093 | `Whse InvtPut ProdOut Tests ori` (#111) |
| 97094 | `Whse Pick Source Tests ori` (#111) |
| 97095 | `Whse Service Source Tests ori` (#112) |
| 97096 | permission set `Whse HdrWr Tst ori` (#190) |
| 97097 | `Whse Source Doc Tests ori` (#179, #180) |
| 97098 | `Whse IntPutAw Tests ori` (#106) |
| 97099 | `Whse IntPick Tests ori` (#106) |
