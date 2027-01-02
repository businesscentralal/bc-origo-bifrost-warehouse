namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using Microsoft.Warehouse.Setup;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

/// <summary>Verifies Warehouse.Document.Print: PDF per document type, No. Printed and report changes rolled back, refusals, permissions and help (#110).</summary>
codeunit 97067 "Whse Document Print Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Capture: Codeunit "Whse Print Capture Tst ori";
        SeedExternalNoTok: Label 'XWH110-SEED', Locked = true;
        FailTextTok: Label 'XWH110-RENDER-FAILED', Locked = true;

    /// <summary>AC01: PickPrints.</summary>
    [Test]
    procedure Scenario_AC01_PickPrints()
    begin
        // Story #110, AC01 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('pick', 'Pick', 5752);
    end;

    /// <summary>AC02: PutAwayPrints.</summary>
    [Test]
    procedure Scenario_AC02_PutAwayPrints()
    begin
        // Story #110, AC02 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('putAway', 'Put-away', 5751);
    end;

    /// <summary>AC03: MovementPrints.</summary>
    [Test]
    procedure Scenario_AC03_MovementPrints()
    begin
        // Story #110, AC03 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('movement', 'Movement', 7301);
    end;

    /// <summary>AC04: InvtPickPrints.</summary>
    [Test]
    procedure Scenario_AC04_InvtPickPrints()
    begin
        // Story #110, AC04 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('inventoryPick', 'Invt. Pick', 5752);
    end;

    /// <summary>AC05: InvtPutAwayPrints.</summary>
    [Test]
    procedure Scenario_AC05_InvtPutAwayPrints()
    begin
        // Story #110, AC05 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('inventoryPutAway', 'Invt. Put-away', 5751);
    end;

    /// <summary>AC06: InvtMovementPrints.</summary>
    [Test]
    procedure Scenario_AC06_InvtMovementPrints()
    begin
        // Story #110, AC06 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('inventoryMovement', 'Invt. Movement', 7301);
    end;

    /// <summary>AC07: ReceiptPrints.</summary>
    [Test]
    procedure Scenario_AC07_ReceiptPrints()
    begin
        // Story #110, AC07 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('receipt', 'Receipt', 7316);
    end;

    /// <summary>AC08: ShipmentPrints.</summary>
    [Test]
    procedure Scenario_AC08_ShipmentPrints()
    begin
        // Story #110, AC08 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('shipment', 'Shipment', 7317);
    end;

    /// <summary>AC09: PostedReceiptPrints.</summary>
    [Test]
    procedure Scenario_AC09_PostedReceiptPrints()
    begin
        // Story #110, AC09 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('postedReceipt', 'Posted Receipt', 7308);
    end;

    /// <summary>AC10: PostedShipmentPrints.</summary>
    [Test]
    procedure Scenario_AC10_PostedShipmentPrints()
    begin
        // Story #110, AC10 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertPrints('postedShipment', 'Posted Shipment', 7309);
    end;

    /// <summary>AC11: PickCounterKept.</summary>
    [Test]
    procedure Scenario_AC11_PickCounterKept()
    begin
        // Story #110, AC11 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertCounterKept('pick', 'Pick', 5752);
    end;

    /// <summary>AC12: PutAwayCounterKept.</summary>
    [Test]
    procedure Scenario_AC12_PutAwayCounterKept()
    begin
        // Story #110, AC12 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertCounterKept('putAway', 'Put-away', 5751);
    end;

    /// <summary>AC13: MovementCounterKept.</summary>
    [Test]
    procedure Scenario_AC13_MovementCounterKept()
    begin
        // Story #110, AC13 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertCounterKept('movement', 'Movement', 7301);
    end;

    /// <summary>AC14: InvtPickCounterKept.</summary>
    [Test]
    procedure Scenario_AC14_InvtPickCounterKept()
    begin
        // Story #110, AC14 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertCounterKept('inventoryPick', 'Invt. Pick', 5752);
    end;

    /// <summary>AC15: InvtPutAwayCounterKept.</summary>
    [Test]
    procedure Scenario_AC15_InvtPutAwayCounterKept()
    begin
        // Story #110, AC15 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertCounterKept('inventoryPutAway', 'Invt. Put-away', 5751);
    end;

    /// <summary>AC16: InvtMoveCounterKept.</summary>
    [Test]
    procedure Scenario_AC16_InvtMoveCounterKept()
    begin
        // Story #110, AC16 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        AssertCounterKept('inventoryMovement', 'Invt. Movement', 7301);
    end;

    /// <summary>AC17: ChangingReportSucceeds.</summary>
    [Test]
    procedure Scenario_AC17_ChangingReportSucceeds()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC17 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97069, Response, ActivityNo);
        Success(Response);
        Assert.IsTrue(TextOf(Response, 'contentBase64').StartsWith('JVBER'), 'A PDF came back.');
    end;

    /// <summary>AC18: ChangingReportNotSaved.</summary>
    [Test]
    procedure Scenario_AC18_ChangingReportNotSaved()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC18 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97069, Response, ActivityNo);
        Success(Response);
        AssertSeedKept(ActivityNo);
    end;

    /// <summary>AC19: RenderErrorRefused.</summary>
    [Test]
    procedure Scenario_AC19_RenderErrorRefused()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC19 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97070, Response, ActivityNo);
        AssertRefused(Response, 'PreconditionFailed');
        Assert.IsTrue(TextOf(Response, 'error').Contains(FailTextTok), 'Business Central text is carried: ' + JsonText(Response));
    end;

    /// <summary>AC20: RenderErrorNothingSaved.</summary>
    [Test]
    procedure Scenario_AC20_RenderErrorNothingSaved()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC20 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97070, Response, ActivityNo);
        AssertRefused(Response, 'PreconditionFailed');
        AssertSeedKept(ActivityNo);
    end;

    /// <summary>AC21: RenderErrorNextStep.</summary>
    [Test]
    procedure Scenario_AC21_RenderErrorNextStep()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC21 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97070, Response, ActivityNo);
        Assert.AreNotEqual('', TextOf(Response, 'nextStep'), 'The render failure explains the next step.');
    end;

    /// <summary>AC22: RenderErrorHelpEntry.</summary>
    [Test]
    procedure Scenario_AC22_RenderErrorHelpEntry()
    var
        Impl: Codeunit "Whse Document Print Impl ori";
        Errors: JsonArray;
        Entry: JsonToken;
        Found: Boolean;
    begin
        // Story #110, AC22 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Impl.GetErrors(Errors);
        foreach Entry in Errors do
            if TextOf(Entry.AsObject(), 'code') = 'PreconditionFailed' then
                if TextOf(Entry.AsObject(), 'when').Contains('failed to render') and (TextOf(Entry.AsObject(), 'nextStep') <> '') then
                    Found := true;
        Assert.IsTrue(Found, 'Help lists the render failure with a next step.');
    end;

    /// <summary>AC23: NoSelectionRefused.</summary>
    [Test]
    procedure Scenario_AC23_NoSelectionRefused()
    var
        TempBackup: Record "Report Selection Warehouse" temporary;
        Usage: Enum "Report Selection Warehouse Usage";
        Response: JsonObject;
        PickNo: Code[20];
    begin
        // Story #110, AC23 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        Usage := Usage::Pick;
        BackupAndClearSelection(Usage, TempBackup);
        Print('{"documentType":"pick","documentNo":"' + PickNo + '"}', 1033, Response);
        RestoreSelection(TempBackup);
        AssertRefused(Response, 'PreconditionFailed');
    end;

    /// <summary>AC24: UnknownTypeRefused.</summary>
    [Test]
    procedure Scenario_AC24_UnknownTypeRefused()
    begin
        // Story #110, AC24 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refuse('{"documentType":"invoice","documentNo":"X1"}', 'InvalidParameter');
    end;

    /// <summary>AC25: MissingTypeRefused.</summary>
    [Test]
    procedure Scenario_AC25_MissingTypeRefused()
    begin
        // Story #110, AC25 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refuse('{"documentNo":"X1"}', 'MissingParameter');
    end;

    /// <summary>AC26: UnknownKeyRefused.</summary>
    [Test]
    procedure Scenario_AC26_UnknownKeyRefused()
    begin
        // Story #110, AC26 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refuse('{"documentType":"pick","documentNo":"X1","surprise":true}', 'UnknownParameter');
    end;

    /// <summary>Story #168 AC2: The removed id alias is refused in both languages.</summary>
    [Test]
    procedure Scenario_168_AC2_IdRefused()
    begin
        // Story #168, AC2 | Time: independent of Today and WorkDate | Risk: no document writes.
        AssertIdRefused('{"documentType":"pick","id":"' + Format(CreateGuid(), 0, 4) + '"}');
    end;

    /// <summary>Story #168 AC2: A valid systemId does not hide the unknown id key.</summary>
    [Test]
    procedure Scenario_168_AC2_IdWithSystemIdRefused()
    var
        ActivityHeader: Record "Warehouse Activity Header";
        ActivityNo: Code[20];
        DocumentId: Text;
    begin
        // Story #168, AC2 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ActivityNo := CreateActivity("Warehouse Activity Type"::Pick);
        ActivityHeader.Get("Warehouse Activity Type"::Pick, ActivityNo);
        DocumentId := Format(ActivityHeader.SystemId, 0, 4);
        AssertIdRefused('{"documentType":"pick","systemId":"' + DocumentId + '","id":"' + DocumentId + '"}');
    end;

    /// <summary>Story #168 AC1: systemId still renders a PDF in both languages.</summary>
    [Test]
    procedure Scenario_168_AC1_SystemIdPrints()
    var
        ActivityHeader: Record "Warehouse Activity Header";
        English: JsonObject;
        Icelandic: JsonObject;
        ActivityNo: Code[20];
        RequestText: Text;
    begin
        // Story #168, AC1 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ActivityNo := CreateActivity("Warehouse Activity Type"::Pick);
        ActivityHeader.Get("Warehouse Activity Type"::Pick, ActivityNo);
        SelectReport('Pick', 5752);
        RequestText := '{"documentType":"pick","systemId":"' + Format(ActivityHeader.SystemId, 0, 4) + '"}';
        Print(RequestText, 1033, English);
        Print(RequestText, 1039, Icelandic);
        ClearTestSelections();
        Success(English);
        Success(Icelandic);
        Assert.AreEqual(ActivityNo, TextOf(English, 'documentNo'), 'English resolves systemId.');
        Assert.AreEqual(ActivityNo, TextOf(Icelandic, 'documentNo'), 'Icelandic resolves systemId.');
        Assert.IsTrue(TextOf(English, 'contentBase64').StartsWith('JVBER'), 'English PDF.');
        Assert.IsTrue(TextOf(Icelandic, 'contentBase64').StartsWith('JVBER'), 'Icelandic PDF.');
        AssertPrintedKept("Warehouse Activity Type"::Pick, ActivityNo);
    end;

    /// <summary>AC27: UnknownDocumentRefused.</summary>
    [Test]
    procedure Scenario_AC27_UnknownDocumentRefused()
    begin
        // Story #110, AC27 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refuse('{"documentType":"pick","documentNo":"XWH110-NONE"}', 'RecordNotFound');
    end;

    /// <summary>AC28: ConflictingIdsRefused.</summary>
    [Test]
    procedure Scenario_AC28_ConflictingIdsRefused()
    var
        Second: Record "Warehouse Activity Header";
        FirstNo: Code[20];
        SecondNo: Code[20];
    begin
        // Story #110, AC28 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        FirstNo := CreateActivity("Warehouse Activity Type"::Pick);
        SecondNo := CreateActivity("Warehouse Activity Type"::Pick);
        Second.Get("Warehouse Activity Type"::Pick, SecondNo);
        Refuse('{"documentType":"pick","documentNo":"' + FirstNo + '","systemId":"' + Format(Second.SystemId, 0, 4) + '"}', 'ConflictingIdentifiers');
    end;

    /// <summary>AC29: UnknownLanguageRefused.</summary>
    [Test]
    procedure Scenario_AC29_UnknownLanguageRefused()
    var
        PickNo: Code[20];
    begin
        // Story #110, AC29 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        Refuse('{"documentType":"pick","documentNo":"' + PickNo + '","languageCode":"QQQQQ"}', 'InvalidParameter');
    end;

    /// <summary>#232 AC2: a lock while the chosen report writes answers Retryable, also for a user with few rights.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_232_Lock_IsRetryable()
    var
        ContractAssert: Codeunit "Whse Contract Assert ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        ActivityNo: Code[20];
    begin
        ActivityNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', Report::"Whse Print Fail Tst ori");
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtMod Tst ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        LowerPermissions.AddPermissionSet('Whse RollbackTst ori');
        // The report ends in an error of its own, so the call is not repeated.
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Document.Print", '{"documentType":"pick","documentNo":"' + ActivityNo + '"}', Database::"Warehouse Activity Header", false);
    end;

    /// <summary>AC30: NoDocumentReadDenied.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC30_NoDocumentReadDenied()
    var
        Receipt: Record "Warehouse Receipt Header";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // Story #110, AC30 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        Assert.IsFalse(Receipt.ReadPermission(), 'Receipt table is not readable.');
        Print('{"documentType":"receipt","documentNo":"XWH110"}', 1033, Response);
        AssertRefused(Response, 'PermissionDenied');
    end;

    /// <summary>AC31: NoSelectionReadDenied.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC31_NoSelectionReadDenied()
    var
        ReportSelection: Record "Report Selection Warehouse";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // Story #110, AC31 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        Assert.IsFalse(ReportSelection.ReadPermission(), 'Report selection is not readable.');
        Print('{"documentType":"pick","documentNo":"XWH110"}', 1033, Response);
        AssertRefused(Response, 'PermissionDenied');
    end;

    /// <summary>AC32: BifrostReaderSucceeds (shipment and inventory pick, read only).</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC32_BifrostReaderSucceeds()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        ShipmentNo: Code[20];
    begin
        // Story #110, AC32 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ShipmentNo := CreateDocument('Shipment');
        SelectReport('Shipment', 7317);
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '"}', 1033, Response);
        Success(Response);
        Assert.IsTrue(IntegerOf(Response, 'sizeBytes') > 0, 'The shipment PDF is not empty.');
    end;

    /// <summary>#158 AC1: PickReaderPrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC1_PickReaderPrints()
    begin
        // Story #158, AC1 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('pick', "Warehouse Activity Type"::"Pick", 'Pick', 5752, false);
    end;

    /// <summary>#158 AC1: PutAwayReaderPrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC1_PutAwayReaderPrints()
    begin
        // Story #158, AC1 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('putAway', "Warehouse Activity Type"::"Put-away", 'Put-away', 5751, false);
    end;

    /// <summary>#158 AC1: MovementReaderPrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC1_MovementReaderPrints()
    begin
        // Story #158, AC1 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('movement', "Warehouse Activity Type"::"Movement", 'Movement', 7301, false);
    end;

    /// <summary>#158 AC1: InvtPickReaderPrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC1_InvtPickReaderPrints()
    begin
        // Story #158, AC1 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('inventoryPick', "Warehouse Activity Type"::"Invt. Pick", 'Invt. Pick', 5752, false);
    end;

    /// <summary>#158 AC1: InvtPutAwayReaderPrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC1_InvtPutAwayReaderPrints()
    begin
        // Story #158, AC1 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('inventoryPutAway', "Warehouse Activity Type"::"Invt. Put-away", 'Invt. Put-away', 5751, false);
    end;

    /// <summary>#158 AC1: InvtMovementReaderPrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC1_InvtMovementReaderPrints()
    begin
        // Story #158, AC1 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('inventoryMovement', "Warehouse Activity Type"::"Invt. Movement", 'Invt. Movement', 7301, false);
    end;

    /// <summary>#158 AC2: PickRolePrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC2_PickRolePrints()
    begin
        // Story #158, AC2 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('pick', "Warehouse Activity Type"::"Pick", 'Pick', 5752, true);
    end;

    /// <summary>#158 AC2: PutAwayRolePrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC2_PutAwayRolePrints()
    begin
        // Story #158, AC2 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('putAway', "Warehouse Activity Type"::"Put-away", 'Put-away', 5751, true);
    end;

    /// <summary>#158 AC2: MovementRolePrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC2_MovementRolePrints()
    begin
        // Story #158, AC2 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('movement', "Warehouse Activity Type"::"Movement", 'Movement', 7301, true);
    end;

    /// <summary>#158 AC2: InvtPickRolePrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC2_InvtPickRolePrints()
    begin
        // Story #158, AC2 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('inventoryPick', "Warehouse Activity Type"::"Invt. Pick", 'Invt. Pick', 5752, true);
    end;

    /// <summary>#158 AC2: InvtPutAwayRolePrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC2_InvtPutAwayRolePrints()
    begin
        // Story #158, AC2 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('inventoryPutAway', "Warehouse Activity Type"::"Invt. Put-away", 'Invt. Put-away', 5751, true);
    end;

    /// <summary>#158 AC2: InvtMovementRolePrints.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC2_InvtMovementRolePrints()
    begin
        // Story #158, AC2 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertRolePrints('inventoryMovement', "Warehouse Activity Type"::"Invt. Movement", 'Invt. Movement', 7301, true);
    end;

    /// <summary>#158 AC4 (1033): a report that writes to the activity is refused with PermissionDenied for a reader.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC4_WritingReportDenied1033()
    begin
        // Story #158, AC4 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertWritingReportDenied(1033);
    end;

    /// <summary>#158 AC4 (1039): a report that writes to the activity is refused with PermissionDenied for a reader.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC4_WritingReportDenied1039()
    begin
        // Story #158, AC4 | Time: seeded print date and time | Risk: isolated self-created data.
        AssertWritingReportDenied(1039);
    end;

    /// <summary>#158 requirement 3: a chosen report that fails without writing stays PreconditionFailed for a reader.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC4_FailingReportNotDenied()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        PickNo: Code[20];
    begin
        // Story #158, AC4 | Time: seeded print date and time | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', 97073);
        PushReader(LowerPermissions);
        Print('{"documentType":"pick","documentNo":"' + PickNo + '"}', 1033, Response);
        AssertRefused(Response, 'PreconditionFailed');
        Assert.IsTrue(TextOf(Response, 'error').Contains('XWH158-NO-WRITE'), 'Business Central text is carried: ' + JsonText(Response));
        AssertSeedKept(PickNo);
    end;

    /// <summary>#158 requirement 3: with the warehouse role, a failing writing report stays PreconditionFailed.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC4_FailingReportWithRole()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        PickNo: Code[20];
    begin
        // Story #158, AC4 | Time: seeded print date and time | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', 97070);
        PushReader(LowerPermissions);
        LowerPermissions.AddPermissionSet('Whse PrtMod Tst ori');
        Print('{"documentType":"pick","documentNo":"' + PickNo + '"}', 1033, Response);
        AssertRefused(Response, 'PreconditionFailed');
        AssertSeedKept(PickNo);
    end;

    /// <summary>#158 AC5: after a successful and after a failed Bifrost render, normal printing counts the print.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC5_NormalPrintStillCounts()
    var
        ReportSelection: Record "Report Selection Warehouse";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        PickNo: Code[20];
        MovementNo: Code[20];
    begin
        // Story #158, AC5 | Time: seeded print date and time | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        MovementNo := CreateActivity("Warehouse Activity Type"::Movement);
        SelectReport('Pick', 5752);
        ReportSelection.Init();
        ReportSelection.Usage := ReportSelection.Usage::Movement;
        ReportSelection.Sequence := '0';
        ReportSelection."Report ID" := 97070;
        ReportSelection.Insert(false);
        PushReader(LowerPermissions);
        LowerPermissions.AddPermissionSet('Whse PrtMod Tst ori');

        Print('{"documentType":"pick","documentNo":"' + PickNo + '"}', 1033, Response);
        Success(Response);
        AssertNormalPrintCounts(PickNo, 3);

        Print('{"documentType":"movement","documentNo":"' + MovementNo + '"}', 1033, Response);
        AssertRefused(Response, 'PreconditionFailed');
        AssertNormalPrintCounts(PickNo, 4);
    end;

    /// <summary>#158 AC6: the help ties write access only to a chosen report that writes.</summary>
    [Test]
    procedure Scenario_158_AC6_HelpWriteAccess()
    var
        Impl: Codeunit "Whse Document Print Impl ori";
        Errors: JsonArray;
        Entry: JsonToken;
        Notes: Text;
        Found: Boolean;
    begin
        // Story #158, AC6 | Time: independent of Today and WorkDate | Risk: reads help only.
        Impl.GetNotes(Notes);
        Assert.IsTrue(Notes.Contains('need no write access'), Notes);
        Impl.GetErrors(Errors);
        foreach Entry in Errors do
            if TextOf(Entry.AsObject(), 'code') = 'PermissionDenied' then
                Found := TextOf(Entry.AsObject(), 'when').Contains('attempts to write') and not TextOf(Entry.AsObject(), 'when').Contains('or prints a pick');
        Assert.IsTrue(Found, 'PermissionDenied names the writing report only.');
    end;

    /// <summary>AC32: ActivityWithOwnRoleSucceeds.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC32_ActivityWithOwnRoleSucceeds()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        PickNo: Code[20];
    begin
        // Story #110, AC32 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', 5752);
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        LowerPermissions.AddPermissionSet('Whse PrtMod Tst ori');
        Print('{"documentType":"pick","documentNo":"' + PickNo + '"}', 1033, Response);
        Success(Response);
        Assert.IsTrue(TextOf(Response, 'contentBase64').StartsWith('JVBER'), 'A PDF came back.');
        AssertPrintedKept("Warehouse Activity Type"::Pick, PickNo);
    end;

    /// <summary>AC33: NoRoleDenied.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC33_NoRoleDenied()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        PickNo: Code[20];
    begin
        // Story #110, AC33 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', 5752);
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        // BIFROST Read ori gives no table rights, so the caller gets the refusal that names the missing right and no Bifrost set.
        Print('{"documentType":"pick","documentNo":"' + PickNo + '"}', 1033, Response);
        AssertRefused(Response, 'PermissionDenied');
        Assert.AreEqual('You do not have permission to print this warehouse document. Missing: read on Report Selection Warehouse.', TextOf(Response, 'error'), 'The refusal names the table and the right.');
        Assert.AreEqual('Ask an administrator to give you a permission set with these rights.', TextOf(Response, 'nextStep'), 'The next step asks for a set with these rights.');
        Assert.IsFalse(JsonText(Response).Contains('BIFROST'), 'No Bifrost set gives this right: ' + JsonText(Response));
    end;

    /// <summary>AC34: EffectRead.</summary>
    [Test]
    procedure Scenario_AC34_EffectRead()
    var
        Helper: Codeunit "Whse Shipment Test Helper ori";
        Response: JsonObject;
        Token: JsonToken;
    begin
        // Story #110, AC34 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Commit();
        Assert.IsTrue(Helper.RunLocalizedMessage("Message Type ori"::"Help.Implementation.Get", '{"messageTypes":["Warehouse.Document.Print"],"chapters":["effect"]}', 1033, Response), 'Help is JSON.');
        Success(Response);
        Response := First(Response, 'result');
        Response.Get('effect', Token);
        Assert.AreEqual('read', TextOf(Token.AsObject(), 'effect'), 'Printing is a read.');
        Assert.IsFalse(BooleanOf(Token.AsObject(), 'idempotent'), 'A staged print creates a new file on each call, so it is not idempotent.');
    end;

    /// <summary>AC35: Chargeable.</summary>
    [Test]
    procedure Scenario_AC35_Chargeable()
    var
        Helper: Codeunit "Whse Shipment Test Helper ori";
        Response: JsonObject;
        Token: JsonToken;
    begin
        // Story #110, AC35 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Commit();
        Assert.IsTrue(Helper.RunLocalizedMessage("Message Type ori"::"Help.Implementation.Get", '{"messageTypes":["Warehouse.Document.Print"],"chapters":["metering"]}', 1033, Response), 'Help is JSON.');
        Success(Response);
        Response := First(Response, 'result');
        Response.Get('metering', Token);
        Assert.IsTrue(BooleanOf(Token.AsObject(), 'chargeable'), 'Warehouse operations are chargeable.');
    end;

    /// <summary>AC36: Discovery1033.</summary>
    [Test]
    procedure Scenario_AC36_Discovery1033()
    var
        Impl: Codeunit "Whse Document Print Impl ori";
        OriginalLanguage: Integer;
        Description: Text;
    begin
        // Story #110, AC36 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Description := Impl.GetDescription();
        GlobalLanguage(OriginalLanguage);
        Assert.IsTrue(Description.StartsWith('Prints a warehouse'), 'English discovery text: ' + Description);
    end;

    /// <summary>AC37: Discovery1039.</summary>
    [Test]
    procedure Scenario_AC37_Discovery1039()
    var
        Impl: Codeunit "Whse Document Print Impl ori";
        OriginalLanguage: Integer;
        Description: Text;
    begin
        // Story #110, AC37 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Description := Impl.GetDescription();
        GlobalLanguage(OriginalLanguage);
        Assert.IsTrue(Description.StartsWith('Prentar'), 'Icelandic discovery text: ' + Description);
    end;

    /// <summary>AC38: Refusal1039.</summary>
    [Test]
    procedure Scenario_AC38_Refusal1039()
    var
        English: JsonObject;
        Icelandic: JsonObject;
    begin
        // Story #110, AC38 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Print('{"documentType":"pick","documentNo":"X1","surprise":true}', 1033, English);
        Print('{"documentType":"pick","documentNo":"X1","surprise":true}', 1039, Icelandic);
        Assert.AreEqual('UnknownParameter', TextOf(Icelandic, 'code'), 'Stable machine code.');
        Assert.AreNotEqual(TextOf(English, 'error'), TextOf(Icelandic, 'error'), 'Refusal translated.');
    end;

    /// <summary>AC39: NextStep1039.</summary>
    [Test]
    procedure Scenario_AC39_NextStep1039()
    var
        English: JsonObject;
        Icelandic: JsonObject;
    begin
        // Story #110, AC39 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Print('{"documentType":"pick","documentNo":"X1","surprise":true}', 1033, English);
        Print('{"documentType":"pick","documentNo":"X1","surprise":true}', 1039, Icelandic);
        Assert.AreNotEqual('', TextOf(Icelandic, 'nextStep'), 'A next step is given.');
        Assert.AreNotEqual(TextOf(English, 'nextStep'), TextOf(Icelandic, 'nextStep'), 'Next step translated.');
    end;

    /// <summary>AC40: ChapterStaysEnglish.</summary>
    [Test]
    procedure Scenario_AC40_ChapterStaysEnglish()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        EnglishContract: JsonObject;
        IcelandicContract: JsonObject;
        OriginalLanguage: Integer;
    begin
        // Story #110, AC40 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        ContractMgt.GetContract("Message Type ori"::"Warehouse.Document.Print", EnglishContract);
        GlobalLanguage(1039);
        ContractMgt.GetContract("Message Type ori"::"Warehouse.Document.Print", IcelandicContract);
        GlobalLanguage(OriginalLanguage);
        Assert.AreEqual(JsonText(EnglishContract), JsonText(IcelandicContract), 'Every help chapter stays English.');
    end;

    /// <summary>AC42: CommittingReportSucceeds.</summary>
    [Test]
    procedure Scenario_AC42_CommittingReportSucceeds()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC42 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97071, Response, ActivityNo);
        Success(Response);
        Assert.IsTrue(TextOf(Response, 'contentBase64').StartsWith('JVBER'), 'A PDF came back.');
    end;

    /// <summary>AC43: CommittingReportNotSaved.</summary>
    [Test]
    procedure Scenario_AC43_CommittingReportNotSaved()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC43 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97071, Response, ActivityNo);
        Success(Response);
        AssertSeedKept(ActivityNo);
    end;

    /// <summary>AC44: CommitThenErrorRefused.</summary>
    [Test]
    procedure Scenario_AC44_CommitThenErrorRefused()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC44 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97072, Response, ActivityNo);
        AssertRefused(Response, 'PreconditionFailed');
        Assert.IsTrue(TextOf(Response, 'error').Contains(FailTextTok), 'Business Central text is carried: ' + JsonText(Response));
    end;

    /// <summary>AC45: CommitThenErrorNothingSaved.</summary>
    [Test]
    procedure Scenario_AC45_CommitThenErrorNothingSaved()
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #110, AC45 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        RunChanging(97072, Response, ActivityNo);
        AssertRefused(Response, 'PreconditionFailed');
        AssertSeedKept(ActivityNo);
    end;

    /// <summary>#170 AC1/AC2: the staged answer has no inline content and the staged file holds the PDF.</summary>
    [Test]
    procedure Scenario_170_StagedCreatedAndReadBack()
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        GoneBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        Response: JsonObject;
        StagedStream: InStream;
        StagingId: Guid;
        StoredType: Text;
        StoredName: Text;
        ShipmentNo: Code[20];
        Encoded: Text;
    begin
        // Story #170, AC1, AC2, AC5 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ShipmentNo := CreateDocument('Shipment');
        SelectReport('Shipment', 7317);
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '","output":"Staged"}', 1033, Response);
        UnbindSubscription(Capture);
        ClearTestSelections();
        Success(Response);
        Assert.AreEqual(1, Capture.Count(), 'One PDF is captured for the call.');
        Assert.IsTrue(Capture.WasStaged(), 'The capture is of a staged call.');
        Assert.IsFalse(Response.Contains('contentBase64'), 'A staged answer has no inline content.');
        Assert.IsTrue(BooleanOf(Response, 'staged'), 'staged is true.');
        Assert.AreEqual('application/pdf', TextOf(Response, 'contentType'), 'contentType.');
        Assert.AreEqual('shipment-' + ShipmentNo + '.pdf', TextOf(Response, 'fileName'), 'fileName.');
        Assert.IsTrue(IntegerOf(Response, 'byteSize') > 0, 'byteSize is positive.');
        Assert.AreEqual(IntegerOf(Response, 'byteSize'), IntegerOf(Response, 'sizeBytes'), 'sizeBytes and byteSize agree.');
        Assert.AreEqual(LowerCase(TextOf(Response, 'stagingId')), TextOf(Response, 'stagingId'), 'stagingId is lowercase.');
        Assert.IsFalse(TextOf(Response, 'stagingId').Contains('{'), 'stagingId has no braces.');
        Assert.IsTrue(Evaluate(StagingId, TextOf(Response, 'stagingId')), 'stagingId is a GUID.');
        Assert.IsTrue(BlobStaging.Take(StagingId, TempBlob, StoredType, StoredName), 'The staged file belongs to the caller.');
        Assert.AreEqual(IntegerOf(Response, 'byteSize'), TempBlob.Length(), 'The staged file has byteSize bytes.');
        Assert.AreEqual('application/pdf', StoredType, 'Stored content type.');
        Assert.AreEqual(TextOf(Response, 'fileName'), StoredName, 'Stored file name.');
        TempBlob.CreateInStream(StagedStream);
        Encoded := Base64Convert.ToBase64(StagedStream);
        Assert.IsTrue(Encoded.StartsWith('JVBER'), 'The staged file is a PDF.');
        Assert.AreEqual(Capture.Length(), TempBlob.Length(), 'Captured and staged lengths agree.');
        Assert.IsTrue(Capture.EqualsBlob(TempBlob), 'Every staged byte equals the PDF captured in the same call.');
        Assert.IsFalse(BlobStaging.Take(StagingId, GoneBlob), 'Taking deleted the staged file.');
    end;

    /// <summary>#170 AC07 in both languages: staged bytes equal the same-call capture.</summary>
    [Test]
    procedure Scenario_170_Staged1039BytesEqualCapture()
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Response: JsonObject;
        StagingId: Guid;
        ShipmentNo: Code[20];
    begin
        // Story #170, AC07 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ShipmentNo := CreateDocument('Shipment');
        SelectReport('Shipment', 7317);
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '","output":"staged"}', 1039, Response);
        UnbindSubscription(Capture);
        ClearTestSelections();
        Success(Response);
        Assert.AreEqual(1, Capture.Count(), 'One PDF is captured.');
        Assert.IsTrue(Evaluate(StagingId, TextOf(Response, 'stagingId')), 'stagingId is a GUID.');
        Assert.IsTrue(BlobStaging.Take(StagingId, TempBlob), 'The staged file is taken.');
        Assert.IsTrue(Capture.EqualsBlob(TempBlob), 'Every staged byte equals the captured PDF (1039).');
        Assert.IsFalse(BlobStaging.Take(StagingId, TempBlob), 'The id is consumed.');
    end;

    /// <summary>#170 AC01/AC02: inline bytes equal the same-call capture, default and explicit.</summary>
    [Test]
    procedure Scenario_170_InlineBytesEqualCapture()
    var
        Absent: JsonObject;
        Explicit: JsonObject;
        ShipmentNo: Code[20];
    begin
        // Story #170, AC01, AC02 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ShipmentNo := CreateDocument('Shipment');
        SelectReport('Shipment', 7317);
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '"}', 1033, Absent);
        Assert.IsFalse(Capture.WasStaged(), 'Default is inline.');
        Assert.IsTrue(Capture.EqualsBase64(TextOf(Absent, 'contentBase64')), 'Default inline bytes equal the capture.');
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '","output":"InLiNe"}', 1039, Explicit);
        UnbindSubscription(Capture);
        ClearTestSelections();
        Assert.AreEqual(2, Capture.Count(), 'One capture per call.');
        Assert.IsTrue(Capture.EqualsBase64(TextOf(Explicit, 'contentBase64')), 'Explicit inline bytes equal the capture.');
        Assert.IsFalse(Capture.WasStaged(), 'Explicit inline is not staged.');
    end;

    /// <summary>#170 AC15: a staged print whose report fails stages nothing.</summary>
    [Test]
    procedure Scenario_170_StagedRenderErrorStagesNothing()
    var
        Response: JsonObject;
        Icelandic: JsonObject;
        ActivityNo: Code[20];
    begin
        // Story #170, AC15 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ActivityNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', 97070);
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"pick","documentNo":"' + ActivityNo + '","output":"staged"}', 1033, Response);
        Print('{"documentType":"pick","documentNo":"' + ActivityNo + '","output":"staged"}', 1039, Icelandic);
        UnbindSubscription(Capture);
        ClearTestSelections();
        AssertRefused(Response, 'PreconditionFailed');
        AssertRefused(Icelandic, 'PreconditionFailed');
        Assert.AreEqual(0, Capture.Count(), 'A failed render reaches neither capture nor staging.');
        Assert.IsFalse(Response.Contains('stagingId'), 'No stagingId on a failed render.');
        Assert.IsFalse(Icelandic.Contains('stagingId'), 'No stagingId on a failed render (1039).');
        AssertSeedKept(ActivityNo);
    end;

    /// <summary>#170 AC16: a staged shipment prints for a read-only Bifrost reader.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_170_StagedBifrostReaderSucceeds()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        ShipmentNo: Code[20];
    begin
        // Story #170, AC16 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ShipmentNo := CreateDocument('Shipment');
        SelectReport('Shipment', 7317);
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '","output":"staged"}', 1033, Response);
        UnbindSubscription(Capture);
        Success(Response);
        Assert.IsTrue(BooleanOf(Response, 'staged'), 'The answer is staged.');
        Assert.AreEqual(1, Capture.Count(), 'One PDF is captured.');
        Assert.AreEqual(Capture.Length(), IntegerOf(Response, 'byteSize'), 'byteSize is the captured length.');
        TakeStaged(Response);
    end;

    /// <summary>#170 AC25: a staged receipt print without document read access is refused and stages nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_170_StagedNoDocumentReadDenied()
    var
        Receipt: Record "Warehouse Receipt Header";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // Story #170, AC25 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        Assert.IsFalse(Receipt.ReadPermission(), 'Receipt table is not readable.');
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"receipt","documentNo":"XWH110","output":"staged"}', 1033, Response);
        UnbindSubscription(Capture);
        AssertRefused(Response, 'PermissionDenied');
        Assert.AreEqual(0, Capture.Count(), 'A refusal never reaches capture or staging.');
        Assert.IsFalse(Response.Contains('stagingId'), 'No stagingId on a refusal.');
    end;

    /// <summary>#170 AC16 (1039): a staged shipment prints for a read-only Bifrost reader in Icelandic.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_170_StagedBifrostReaderSucceeds1039()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        ShipmentNo: Code[20];
    begin
        // Story #170, AC16 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ShipmentNo := CreateDocument('Shipment');
        SelectReport('Shipment', 7317);
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '","output":"staged"}', 1039, Response);
        UnbindSubscription(Capture);
        Success(Response);
        Assert.IsTrue(BooleanOf(Response, 'staged'), 'The answer is staged (1039).');
        Assert.AreEqual(1, Capture.Count(), 'One PDF is captured (1039).');
        Assert.AreEqual(Capture.Length(), IntegerOf(Response, 'byteSize'), 'byteSize is the captured length (1039).');
        TakeStaged(Response);
    end;

    /// <summary>#170 AC25 (1039): a staged receipt print without document read access is refused and stages nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_170_StagedNoDocumentReadDenied1039()
    var
        Receipt: Record "Warehouse Receipt Header";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // Story #170, AC25 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
        Assert.IsFalse(Receipt.ReadPermission(), 'Receipt table is not readable.');
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"receipt","documentNo":"XWH110","output":"staged"}', 1039, Response);
        UnbindSubscription(Capture);
        AssertRefused(Response, 'PermissionDenied');
        Assert.AreEqual(0, Capture.Count(), 'A refusal never reaches capture or staging (1039).');
        Assert.IsFalse(Response.Contains('stagingId'), 'No stagingId on a refusal (1039).');
    end;

    local procedure TakeStaged(Response: JsonObject)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        StagingId: Guid;
    begin
        Assert.IsTrue(Evaluate(StagingId, TextOf(Response, 'stagingId')), 'stagingId is a GUID.');
        Assert.IsTrue(BlobStaging.Take(StagingId, TempBlob), 'The staged file is taken.');
        Assert.IsTrue(Capture.EqualsBlob(TempBlob), 'Every staged byte equals the captured PDF.');
    end;

    /// <summary>#170 AC1: inline is the default and explicit inline is the same.</summary>
    [Test]
    procedure Scenario_170_InlineDefault()
    var
        Absent: JsonObject;
        Explicit: JsonObject;
        NullValue: JsonObject;
        ShipmentNo: Code[20];
    begin
        // Story #170, AC1 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        ShipmentNo := CreateDocument('Shipment');
        SelectReport('Shipment', 7317);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '"}', 1033, Absent);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '","output":"INLINE"}', 1033, Explicit);
        Print('{"documentType":"shipment","documentNo":"' + ShipmentNo + '","output":null}', 1033, NullValue);
        ClearTestSelections();
        AssertInline(Absent);
        AssertInline(Explicit);
        AssertInline(NullValue);
    end;

    /// <summary>#170 AC3: every invalid output is refused, with the code the ruling names.</summary>
    [Test]
    procedure Scenario_170_InvalidOutputRefused()
    var
        Response: JsonObject;
    begin
        // Story #170, AC3 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refuse('{"documentType":"pick","documentNo":"X1","output":"pdf"}', 'InvalidParameter');
        Refuse('{"documentType":"pick","documentNo":"X1","output":""}', 'InvalidParameter');
        Refuse('{"documentType":"pick","documentNo":"X1","output":" staged"}', 'InvalidParameter');
        Refuse('{"documentType":"pick","documentNo":"X1","output":"staged "}', 'InvalidParameter');
        Refuse('{"documentType":"pick","documentNo":"X1","output":"' + PadStr('', 300, 'x') + '"}', 'InvalidParameter');
        Refuse('{"documentType":"pick","documentNo":"X1","output":true}', 'InvalidParameterFormat');
        Refuse('{"documentType":"pick","documentNo":"X1","output":5}', 'InvalidParameterFormat');
        Refuse('{"documentType":"pick","documentNo":"X1","output":{}}', 'InvalidParameterFormat');
        Refuse('{"documentType":"pick","documentNo":"X1","output":["staged"]}', 'InvalidParameterFormat');
        Print('{"documentType":"pick","documentNo":"X1","output":"pdf"}', 1033, Response);
        Assert.AreEqual('output', TextOf(Response, 'parameter'), JsonText(Response));
        Assert.AreEqual('inline, staged', TextOf(Response, 'expected'), JsonText(Response));
    end;

    /// <summary>#170 AC3: output together with another invalid value gives MultipleErrors.</summary>
    [Test]
    procedure Scenario_170_OutputWithOtherErrorIsMultiple()
    var
        Response: JsonObject;
    begin
        // Story #170, AC3 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Print('{"documentType":"invoice","documentNo":"X1","output":"pdf"}', 1033, Response);
        Assert.AreEqual('MultipleErrors', TextOf(Response, 'code'), JsonText(Response));
        Print('{"documentType":"pick","documentNo":"X1","output":"pdf","languageCode":"QQQQQ"}', 1033, Response);
        Assert.AreEqual('MultipleErrors', TextOf(Response, 'code'), JsonText(Response));
    end;

    /// <summary>#170 AC3: the output refusal is localized in 1033 and 1039.</summary>
    [Test]
    procedure Scenario_170_InvalidOutput1039()
    var
        English: JsonObject;
        Icelandic: JsonObject;
    begin
        // Story #170, AC3 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Print('{"documentType":"pick","documentNo":"X1","output":"pdf"}', 1033, English);
        Print('{"documentType":"pick","documentNo":"X1","output":"pdf"}', 1039, Icelandic);
        AssertRefused(English, 'InvalidParameter');
        AssertRefused(Icelandic, 'InvalidParameter');
        Assert.AreNotEqual(TextOf(English, 'error'), TextOf(Icelandic, 'error'), 'Refusal text is translated.');
        Assert.AreNotEqual(TextOf(English, 'nextStep'), TextOf(Icelandic, 'nextStep'), 'Next step is translated.');
    end;

    /// <summary>#170 AC4: the help names output staged and @N.stagingId chaining in 1033 and 1039.</summary>
    [Test]
    procedure Scenario_170_HelpDocumentsStaged()
    begin
        // Story #170, AC4 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Commit();
        AssertHelpStaged(1033);
        AssertHelpStaged(1039);
    end;

    local procedure AssertHelpStaged(LanguageId: Integer)
    var
        Helper: Codeunit "Whse Shipment Test Helper ori";
        Response: JsonObject;
        HelpText: Text;
    begin
        Assert.IsTrue(Helper.RunLocalizedMessage("Message Type ori"::"Help.Implementation.Get", '{"messageTypes":["Warehouse.Document.Print"],"chapters":["parameters","response","errors","examples","notes","effect"]}', LanguageId, Response), 'Help is JSON.');
        Success(Response);
        Response.WriteTo(HelpText);
        Assert.IsTrue(HelpText.Contains('"output"'), 'output is a declared parameter.');
        Assert.IsTrue(HelpText.Contains('@N.stagingId'), 'Chaining is documented.');
        Assert.IsTrue(HelpText.Contains('byteSize'), 'The staged response fields are documented.');
        Assert.IsTrue(HelpText.Contains('inline or staged'), 'The values are documented.');
    end;

    local procedure AssertInline(Response: JsonObject)
    begin
        Success(Response);
        Assert.IsTrue(TextOf(Response, 'contentBase64').StartsWith('JVBER'), 'Inline content is a PDF.');
        Assert.IsFalse(Response.Contains('stagingId'), 'No stagingId inline.');
        Assert.IsFalse(Response.Contains('staged'), 'No staged flag inline.');
        Assert.IsFalse(Response.Contains('byteSize'), 'Inline shape is unchanged.');
        Assert.IsTrue(IntegerOf(Response, 'sizeBytes') > 0, 'sizeBytes is set.');
    end;

    local procedure AssertPrints(DocumentType: Text; UsageName: Text; ReportId: Integer)
    var
        Response: JsonObject;
        DocumentNo: Code[20];
    begin
        DocumentNo := CreateDocument(UsageName);
        SelectReport(UsageName, ReportId);
        Print('{"documentType":"' + DocumentType + '","documentNo":"' + DocumentNo + '"}', 1033, Response);
        ClearTestSelections();
        Success(Response);
        Assert.AreEqual(DocumentType, TextOf(Response, 'documentType'), 'Document type echoed.');
        Assert.AreEqual(DocumentNo, TextOf(Response, 'documentNo'), 'Document number echoed.');
        Assert.AreEqual(ReportId, IntegerOf(Response, 'reportId'), 'The selected report ran.');
        Assert.AreEqual('application/pdf', TextOf(Response, 'mimeType'), 'PDF mime type.');
        Assert.IsTrue(IntegerOf(Response, 'sizeBytes') > 0, 'The PDF is not empty.');
        Assert.IsTrue(TextOf(Response, 'contentBase64').StartsWith('JVBER'), 'The content is a PDF.');
    end;

    local procedure AssertCounterKept(DocumentType: Text; UsageName: Text; ReportId: Integer)
    var
        ActivityType: Enum "Warehouse Activity Type";
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        Evaluate(ActivityType, UsageName);
        ActivityNo := CreateActivity(ActivityType);
        SelectReport(UsageName, ReportId);
        Print('{"documentType":"' + DocumentType + '","documentNo":"' + ActivityNo + '"}', 1033, Response);
        ClearTestSelections();
        Success(Response);
        AssertPrintedKept(ActivityType, ActivityNo);
    end;

    local procedure RunChanging(ReportId: Integer; var Response: JsonObject; var ActivityNo: Code[20])
    begin
        ActivityNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', ReportId);
        Print('{"documentType":"pick","documentNo":"' + ActivityNo + '"}', 1033, Response);
        ClearTestSelections();
    end;

    local procedure AssertPrintedKept(ActivityType: Enum "Warehouse Activity Type"; ActivityNo: Code[20])
    var
        ActivityHeader: Record "Warehouse Activity Header";
    begin
        ActivityHeader.Get(ActivityType, ActivityNo);
        Assert.AreEqual(2, ActivityHeader."No. Printed", 'No. Printed is as before.');
        Assert.AreEqual(SeedPrintDate(), ActivityHeader."Date of Last Printing", 'Date of the last print is as before.');
        Assert.AreEqual(SeedPrintTime(), ActivityHeader."Time of Last Printing", 'Time of the last print is as before.');
    end;

    local procedure SeedPrintDate(): Date
    begin
        exit(DMY2Date(1, 1, 2020));
    end;

    local procedure SeedPrintTime(): Time
    begin
        exit(120000T);
    end;

    local procedure PushReader(var LowerPermissions: Codeunit "Library - Lower Permissions")
    begin
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse PrtRead Tst ori');
    end;

    local procedure AssertRolePrints(DocumentType: Text; ActivityType: Enum "Warehouse Activity Type"; UsageName: Text; ReportId: Integer; WarehouseRole: Boolean)
    var
        ActivityHeader: Record "Warehouse Activity Header";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        ActivityNo := CreateActivity(ActivityType);
        SelectReport(UsageName, ReportId);
        PushReader(LowerPermissions);
        if WarehouseRole then
            LowerPermissions.AddPermissionSet('Whse PrtMod Tst ori');
        Assert.AreEqual(WarehouseRole, ActivityHeader.WritePermission(), 'Write access to the activity header at the call.');
        Print('{"documentType":"' + DocumentType + '","documentNo":"' + ActivityNo + '"}', 1033, Response);
        Success(Response);
        Assert.AreEqual(ReportId, IntegerOf(Response, 'reportId'), 'The standard report ran.');
        Assert.IsTrue(IntegerOf(Response, 'sizeBytes') > 0, 'The PDF is not empty.');
        Assert.IsTrue(TextOf(Response, 'contentBase64').StartsWith('JVBER'), 'A PDF came back.');
        AssertPrintedKept(ActivityType, ActivityNo);
    end;

    local procedure AssertWritingReportDenied(LanguageId: Integer)
    var
        ActivityHeader: Record "Warehouse Activity Header";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        PickNo: Code[20];
    begin
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        SelectReport('Pick', 97069);
        PushReader(LowerPermissions);
        Assert.IsFalse(ActivityHeader.WritePermission(), 'The reader cannot write the activity header.');
        Print('{"documentType":"pick","documentNo":"' + PickNo + '"}', LanguageId, Response);
        AssertRefused(Response, 'PermissionDenied');
        if LanguageId = 1039 then begin
            Assert.IsTrue(TextOf(Response, 'error').StartsWith('Valda skýrslan reynir að skrifa í aðgerðina'), JsonText(Response));
            Assert.IsTrue(TextOf(Response, 'nextStep').StartsWith('Veldu skýrslu sem skrifar ekki'), JsonText(Response));
        end else begin
            Assert.IsTrue(TextOf(Response, 'error').StartsWith('The selected report attempts to write the activity'), JsonText(Response));
            Assert.IsTrue(TextOf(Response, 'error').Contains('Warehouse Activity Header'), 'Business Central text is carried: ' + JsonText(Response));
            Assert.IsTrue(TextOf(Response, 'nextStep').StartsWith('Choose a report that does not write'), JsonText(Response));
        end;
        Assert.IsFalse(Response.Contains('contentBase64'), 'No PDF is returned with a refusal.');
        AssertSeedKept(PickNo);
    end;

    /// <summary>#158 AC1: none of the six standard reports asks Whse.-Printed to write during our render, so no write is tried.</summary>
    [Test]
    procedure Scenario_158_AC1_ReportSkipsPrintCounter()
    begin
        // Story #158, AC1 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        // Independent of the permissions in force: it counts the calls of the codeunit that writes.
        AssertNoPrintCounterCall('pick', "Warehouse Activity Type"::Pick, 'Pick', 5752);
        AssertNoPrintCounterCall('putAway', "Warehouse Activity Type"::"Put-away", 'Put-away', 5751);
        AssertNoPrintCounterCall('movement', "Warehouse Activity Type"::Movement, 'Movement', 7301);
        AssertNoPrintCounterCall('inventoryPick', "Warehouse Activity Type"::"Invt. Pick", 'Invt. Pick', 5752);
        AssertNoPrintCounterCall('inventoryPutAway', "Warehouse Activity Type"::"Invt. Put-away", 'Invt. Put-away', 5751);
        AssertNoPrintCounterCall('inventoryMovement', "Warehouse Activity Type"::"Invt. Movement", 'Invt. Movement', 7301);
    end;

    /// <summary>#158 AC4: the error code Business Central gives a denied write is the one the refusal looks for.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_158_AC4_DeniedWriteErrorCode()
    var
        ActivityHeader: Record "Warehouse Activity Header";
        NewActivityHeader: Record "Warehouse Activity Header";
        Impl: Codeunit "Whse Document Print Impl ori";
        Render: Codeunit "Whse Print Render ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PickNo: Code[20];
        ModifyCode: Text;
        ModifyText: Text;
    begin
        // Story #158, AC4 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        PickNo := CreateActivity("Warehouse Activity Type"::Pick);
        ActivityHeader.Get("Warehouse Activity Type"::Pick, PickNo);
        Commit();
        PushReader(LowerPermissions);

        ActivityHeader."External Document No." := 'XWH158-WRITE';
        asserterror ActivityHeader.Modify();
        ModifyCode := GetLastErrorCode();
        ModifyText := GetLastErrorText();
        Assert.AreEqual('DB:ClientModifyDenied', ModifyCode, 'Code of a denied Modify: ' + ModifyText);
        Assert.IsTrue(Impl.IsRefusedWrite(ModifyCode), 'A denied Modify is a refused write.');

        asserterror ActivityHeader.Delete();
        Assert.AreEqual('DB:ClientDeleteDenied', GetLastErrorCode(), 'Code of a denied Delete: ' + GetLastErrorText());
        Assert.IsTrue(Impl.IsRefusedWrite(GetLastErrorCode()), 'A denied Delete is a refused write.');

        NewActivityHeader.Type := NewActivityHeader.Type::Pick;
        NewActivityHeader."No." := 'XWH158-INSERT';
        asserterror NewActivityHeader.Insert();
        Assert.AreEqual('DB:ClientInsertDenied', GetLastErrorCode(), 'Code of a denied Insert: ' + GetLastErrorText());
        Assert.IsTrue(Impl.IsRefusedWrite(GetLastErrorCode()), 'A denied Insert is a refused write.');

        Render.Setup(97069, Database::"Warehouse Activity Header", ActivityHeader.SystemId);
        if Render.Run() then;
        Assert.IsTrue(Impl.IsRefusedWrite(GetLastErrorCode()), 'A writing report gives the code [' + GetLastErrorCode() + ']: ' + GetLastErrorText());

        Render.Setup(97073, Database::"Warehouse Activity Header", ActivityHeader.SystemId);
        if Render.Run() then;
        Assert.IsFalse(Impl.IsRefusedWrite(GetLastErrorCode()), 'A report that only fails is not a denied write: [' + GetLastErrorCode() + ']');
    end;

    local procedure AssertNoPrintCounterCall(DocumentType: Text; ActivityType: Enum "Warehouse Activity Type"; UsageName: Text; ReportId: Integer)
    var
        Response: JsonObject;
        ActivityNo: Code[20];
    begin
        ActivityNo := CreateActivity(ActivityType);
        SelectReport(UsageName, ReportId);
        Capture.Reset();
        BindSubscription(Capture);
        Print('{"documentType":"' + DocumentType + '","documentNo":"' + ActivityNo + '"}', 1033, Response);
        UnbindSubscription(Capture);
        ClearTestSelections();
        Success(Response);
        Assert.AreEqual(0, Capture.PrintCounterCalls(), 'Report ' + Format(ReportId) + ' tried to write the print count (' + DocumentType + ').');
        AssertPrintedKept(ActivityType, ActivityNo);
    end;

    local procedure AssertNormalPrintCounts(ActivityNo: Code[20]; Expected: Integer)
    var
        ActivityHeader: Record "Warehouse Activity Header";
        TempBlob: Codeunit "Temp Blob";
        RecordReference: RecordRef;
        PdfStream: OutStream;
    begin
        Commit();
        ActivityHeader.Get("Warehouse Activity Type"::Pick, ActivityNo);
        ActivityHeader.SetRecFilter();
        RecordReference.GetTable(ActivityHeader);
        TempBlob.CreateOutStream(PdfStream);
        Capture.Reset();
        BindSubscription(Capture);
        Report.SaveAs(5752, '', ReportFormat::Pdf, PdfStream, RecordReference);
        UnbindSubscription(Capture);
        Assert.AreEqual(1, Capture.PrintCounterCalls(), 'Normal printing calls the print counter.');
        ActivityHeader.Get("Warehouse Activity Type"::Pick, ActivityNo);
        Assert.AreEqual(Expected, ActivityHeader."No. Printed", 'Normal printing counts the print.');
    end;

    local procedure AssertSeedKept(ActivityNo: Code[20])
    var
        ActivityHeader: Record "Warehouse Activity Header";
    begin
        ActivityHeader.Get("Warehouse Activity Type"::Pick, ActivityNo);
        Assert.AreEqual(SeedExternalNoTok, ActivityHeader."External Document No.", 'External Document No. is as before.');
        Assert.AreEqual(2, ActivityHeader."No. Printed", 'No. Printed is as before.');
    end;

    local procedure CreateDocument(UsageName: Text): Code[20]
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
        PostedReceipt: Record "Posted Whse. Receipt Header";
        PostedShipment: Record "Posted Whse. Shipment Header";
        ActivityType: Enum "Warehouse Activity Type";
        DocumentNo: Code[20];
    begin
        if Evaluate(ActivityType, UsageName) then
            exit(CreateActivity(ActivityType));
        DocumentNo := CopyStr('XWH110' + CopyStr(Format(CreateGuid(), 0, 3), 1, 10), 1, 20);
        case UsageName of
            'Receipt':
                begin
                    ReceiptHeader.Init();
                    ReceiptHeader."No." := DocumentNo;
                    ReceiptHeader.Insert(false);
                end;
            'Shipment':
                begin
                    ShipmentHeader.Init();
                    ShipmentHeader."No." := DocumentNo;
                    ShipmentHeader.Insert(false);
                end;
            'Posted Receipt':
                begin
                    PostedReceipt.Init();
                    PostedReceipt."No." := DocumentNo;
                    PostedReceipt.Insert(false);
                end;
            'Posted Shipment':
                begin
                    PostedShipment.Init();
                    PostedShipment."No." := DocumentNo;
                    PostedShipment.Insert(false);
                end;
        end;
        exit(DocumentNo);
    end;

    local procedure CreateActivity(ActivityType: Enum "Warehouse Activity Type"): Code[20]
    var
        ActivityHeader: Record "Warehouse Activity Header";
        TestData: Codeunit "Whse Test Data ori";
        ActivityNo: Code[20];
    begin
        ActivityNo := CopyStr('XWH110' + CopyStr(Format(CreateGuid(), 0, 3), 1, 10), 1, 20);
        TestData.CreateActivity(ActivityType, ActivityNo, '', '', '');
        ActivityHeader.Get(ActivityType, ActivityNo);
        ActivityHeader."External Document No." := SeedExternalNoTok;
        ActivityHeader."No. Printed" := 2;
        ActivityHeader."Date of Last Printing" := SeedPrintDate();
        ActivityHeader."Time of Last Printing" := SeedPrintTime();
        ActivityHeader.Modify(false);
        exit(ActivityNo);
    end;

    local procedure SelectReport(UsageName: Text; ReportId: Integer)
    var
        ReportSelection: Record "Report Selection Warehouse";
        Usage: Enum "Report Selection Warehouse Usage";
    begin
        ClearTestSelections();
        Evaluate(Usage, UsageName);
        ReportSelection.Init();
        ReportSelection.Usage := Usage;
        ReportSelection.Sequence := '0';
        ReportSelection."Report ID" := ReportId;
        ReportSelection.Insert(false);
    end;

    local procedure ClearTestSelections()
    var
        ReportSelection: Record "Report Selection Warehouse";
    begin
        ReportSelection.SetRange(Sequence, '0');
        ReportSelection.DeleteAll(false);
    end;

    local procedure BackupAndClearSelection(Usage: Enum "Report Selection Warehouse Usage"; var TempBackup: Record "Report Selection Warehouse" temporary)
    var
        ReportSelection: Record "Report Selection Warehouse";
    begin
        ClearTestSelections();
        ReportSelection.SetRange(Usage, Usage);
        if ReportSelection.FindSet() then
            repeat
                TempBackup := ReportSelection;
                TempBackup.Insert();
            until ReportSelection.Next() = 0;
        ReportSelection.DeleteAll(false);
    end;

    local procedure RestoreSelection(var TempBackup: Record "Report Selection Warehouse" temporary)
    var
        ReportSelection: Record "Report Selection Warehouse";
    begin
        if TempBackup.FindSet() then
            repeat
                ReportSelection := TempBackup;
                ReportSelection.Insert(false);
            until TempBackup.Next() = 0;
    end;

    local procedure Print(RequestText: Text; LanguageId: Integer; var Response: JsonObject)
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseContentType: Text[100];
        ResponseText: Text;
        ResponseTime: Duration;
        EmptyTask: Guid;
        MessageId: Guid;
    begin
        Clear(Response);
        RequestContent.AddText(RequestText);
        Commit();
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Warehouse.Document.Print", "Message Version ori"::"1.0", '',
            'XWAREHOUSE110', 'application/json', RequestContent, EmptyTask, LanguageId, MessageId,
            ResponseContent, ResponseContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1, ResponseContent.Length());
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Dispatcher returns JSON: ' + ResponseText);
    end;

    local procedure Refuse(RequestText: Text; ExpectedCode: Text)
    var
        Response: JsonObject;
    begin
        Print(RequestText, 1033, Response);
        AssertRefused(Response, ExpectedCode);
        Assert.IsFalse(Response.Contains('contentBase64'), 'No PDF is returned with a refusal.');
    end;

    local procedure AssertIdRefused(RequestText: Text)
    var
        English: JsonObject;
        Icelandic: JsonObject;
    begin
        Print(RequestText, 1033, English);
        Print(RequestText, 1039, Icelandic);
        AssertRefused(English, 'UnknownParameter');
        AssertRefused(Icelandic, 'UnknownParameter');
        Assert.AreEqual('The key id is not a parameter of this message type.', TextOf(English, 'error'), 'English names the unknown key.');
        Assert.AreEqual('Lykillinn id er ekki viðfang þessarar skilaboðagerðar.', TextOf(Icelandic, 'error'), 'Icelandic names the unknown key.');
        Assert.AreNotEqual(TextOf(English, 'nextStep'), TextOf(Icelandic, 'nextStep'), 'Next step translated.');
        Assert.IsFalse(English.Contains('contentBase64'), 'No English PDF on refusal.');
        Assert.IsFalse(Icelandic.Contains('contentBase64'), 'No Icelandic PDF on refusal.');
    end;

    local procedure AssertRefused(Response: JsonObject; ExpectedCode: Text)
    begin
        Assert.AreEqual('Error', TextOf(Response, 'status'), JsonText(Response));
        Assert.AreEqual(ExpectedCode, TextOf(Response, 'code'), JsonText(Response));
        Assert.AreNotEqual('', TextOf(Response, 'nextStep'), 'Every refusal explains the next step: ' + JsonText(Response));
    end;

    local procedure Success(Response: JsonObject)
    begin
        Assert.AreEqual('Success', TextOf(Response, 'status'), JsonText(Response));
    end;

    local procedure First(Response: JsonObject; PropertyName: Text): JsonObject
    var
        Token: JsonToken;
        Items: JsonArray;
    begin
        Response.Get(PropertyName, Token);
        Items := Token.AsArray();
        Items.Get(0, Token);
        exit(Token.AsObject());
    end;

    local procedure TextOf(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(PropertyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure IntegerOf(Source: JsonObject; PropertyName: Text): Integer
    var
        Token: JsonToken;
    begin
        Source.Get(PropertyName, Token);
        exit(Token.AsValue().AsInteger());
    end;

    local procedure BooleanOf(Source: JsonObject; PropertyName: Text): Boolean
    var
        Token: JsonToken;
    begin
        Source.Get(PropertyName, Token);
        exit(Token.AsValue().AsBoolean());
    end;

    local procedure JsonText(Source: JsonObject): Text
    var
        Result: Text;
    begin
        Source.WriteTo(Result);
        exit(CopyStr(Result, 1, 2000));
    end;
}
