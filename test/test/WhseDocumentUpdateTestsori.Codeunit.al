namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests Warehouse.Document.Update (#105): receipt header and line bins, the released shipment refusal, all or nothing,
/// refusals, permission and help.
/// </summary>
codeunit 97009 "Whse Document Update Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Location: Record Location;
        Item: Record Item;
        LineBin: Record Bin;
        Assert: Codeunit "Library Assert";
        Helper: Codeunit "Whse Jnl Test Helper ori";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        UpdateRequest1Lbl: Label '{"documentType":"receipt","documentNo":"%1","header":{"postingDate":"%2","vendorShipmentNo":"VS-105"},"lines":[{"lineNo":%3,"binCode":"%4"}]}', Locked = true;
        UpdateRequest2Lbl: Label '{"documentType":"receipt","documentNo":"%1","header":{"vendorShipmentNo":"VS-BAD"},"lines":[{"lineNo":%2,"binCode":"NOBIN105"}]}', Locked = true;
        UpdateRequest3Lbl: Label '{"documentType":"shipment","documentNo":"%1","header":{"externalDocumentNo":"EXT-105"}}', Locked = true;
        UpdateRequest4Lbl: Label '{"documentNo":"%1","header":{"vendorShipmentNo":"X"}}', Locked = true;
        UpdateRequest5Lbl: Label '{"documentType":"invoice","documentNo":"%1","header":{"vendorShipmentNo":"X"}}', Locked = true;
        UpdateRequest6Lbl: Label '{"documentType":"receipt","documentNo":"%1","header":{"postingDate":"tomorrow-ish"}}', Locked = true;
        UpdateRequest7Lbl: Label '{"documentType":"receipt","documentNo":"%1","header":{"externalDocumentNo":"X"}}', Locked = true;
        UpdateRequest8Lbl: Label '{"documentType":"receipt","documentNo":"%1","lines":[{"lineNo":999999}]}', Locked = true;
        UpdateRequest9Lbl: Label '{"documentType":"receipt","documentNo":"%1","systemId":"%2","header":{"vendorShipmentNo":"X"}}', Locked = true;
        UpdateRequest10Lbl: Label '{"documentType":"shipment","documentNo":"%1","header":{"shipmentDate":"%2"}}', Locked = true;
        UpdateRequest11Lbl: Label '{"documentType":"receipt","documentNo":"%1","header":{"vendorShipmentNo":"VS-225"}}', Locked = true;
        UpdateRequest12Lbl: Label '{"documentType":"shipment","documentNo":"%1","lines":[{"lineNo":%2,"zoneCode":"Z225"}]}', Locked = true;

    /// <summary>AC04: posting date, vendor shipment no. and a line bin are validated and stored on a receipt.</summary>
    [Test]
    procedure Update_Receipt_HeaderAndLineBin_Stored()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
        ResponseJson: JsonObject;
        NewDate: Date;
    begin
        CreateReceipt(ReceiptHeader, ReceiptLine);
        NewDate := CalcDate('<+3D>', WorkDate());

        ResponseJson := Send(StrSubstNo(UpdateRequest1Lbl, ReceiptHeader."No.", Format(NewDate, 0, 9), ReceiptLine."Line No.", LineBin.Code));

        Helper.AssertSuccess(ResponseJson);
        Assert.AreEqual(1, Helper.IntegerValue(ResponseJson, 'updatedCount'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual('VS-105', Helper.TextValue(Helper.ObjectValue(ResponseJson, 'header'), 'vendorShipmentNo'), 'The stored value is echoed.');
        Assert.AreEqual(LineBin.Code, Helper.TextValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'binCode'), 'The line bin is echoed.');
        ReceiptHeader.Get(ReceiptHeader."No.");
        Assert.AreEqual(NewDate, ReceiptHeader."Posting Date", 'The posting date is stored.');
        Assert.AreEqual('VS-105', ReceiptHeader."Vendor Shipment No.", 'The vendor shipment no. is stored.');
        ReceiptLine.Get(ReceiptLine."No.", ReceiptLine."Line No.");
        Assert.AreEqual(LineBin.Code, ReceiptLine."Bin Code", 'The line bin is stored.');
    end;

    /// <summary>#232 AC2: a lock while a receipt is updated answers Retryable.</summary>
    [Test]
    procedure Update_Receipt_Lock_IsRetryable()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
        ContractAssert: Codeunit "Whse Contract Assert ori";
    begin
        CreateReceipt(ReceiptHeader, ReceiptLine);

        ContractAssert.AssertLockIsRetryable(Enum::"Message Type ori"::"Warehouse.Document.Update", StrSubstNo(UpdateRequest1Lbl, ReceiptHeader."No.", Format(WorkDate(), 0, 9), ReceiptLine."Line No.", LineBin.Code), Database::"Warehouse Receipt Header", true);
    end;

    /// <summary>The shipment date of an open shipment with lines changes without a dialog and is copied to the lines in the write.</summary>
    [Test]
    procedure Update_OpenShipmentWithLines_ShipmentDate_CopiedToLines()
    var
        ShipmentHeader: Record "Warehouse Shipment Header";
        ShipmentLine: Record "Warehouse Shipment Line";
        NewDate: Date;
    begin
        CreateOpenShipment(ShipmentHeader);
        NewDate := CalcDate('<+4D>', WorkDate());

        Helper.AssertSuccess(Send(StrSubstNo(UpdateRequest10Lbl, ShipmentHeader."No.", Format(NewDate, 0, 9))));

        ShipmentHeader.Get(ShipmentHeader."No.");
        Assert.AreEqual(NewDate, ShipmentHeader."Shipment Date", 'The shipment date is stored on the header.');
        ShipmentLine.SetRange("No.", ShipmentHeader."No.");
        Assert.IsFalse(ShipmentLine.IsEmpty(), 'The shipment has lines.');
        ShipmentLine.FindSet();
        repeat
            Assert.AreEqual(NewDate, ShipmentLine."Shipment Date", 'The shipment date is copied to every line.');
        until ShipmentLine.Next() = 0;
    end;

    /// <summary>#225: a line bin that Field Access closes is refused, also next to open fields, before anything is written.</summary>
    [Test]
    procedure Update_ClosedLineBin_PermissionDenied_NothingChanged()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
        BinBefore: Code[20];
    begin
        CreateReceipt(ReceiptHeader, ReceiptLine);
        BinBefore := ReceiptLine."Bin Code";

        AssertClosedFieldRefused(
            Database::"Warehouse Receipt Line", ReceiptLine.FieldNo("Bin Code"), 'lines[0].binCode',
            StrSubstNo(UpdateRequest1Lbl, ReceiptHeader."No.", Format(CalcDate('<+3D>', WorkDate()), 0, 9), ReceiptLine."Line No.", LineBin.Code));

        ReceiptHeader.Get(ReceiptHeader."No.");
        Assert.AreEqual('', ReceiptHeader."Vendor Shipment No.", 'The header is unchanged.');
        ReceiptLine.Get(ReceiptLine."No.", ReceiptLine."Line No.");
        Assert.AreEqual(BinBefore, ReceiptLine."Bin Code", 'The line bin is unchanged.');
    end;

    /// <summary>#225: a receipt header field that Field Access closes is refused with the closed-field next step.</summary>
    [Test]
    procedure Update_ClosedReceiptHeaderField_PermissionDenied_NothingChanged()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
    begin
        CreateReceipt(ReceiptHeader, ReceiptLine);

        AssertClosedFieldRefused(
            Database::"Warehouse Receipt Header", ReceiptHeader.FieldNo("Vendor Shipment No."), 'header.vendorShipmentNo',
            StrSubstNo(UpdateRequest11Lbl, ReceiptHeader."No."));

        ReceiptHeader.Get(ReceiptHeader."No.");
        Assert.AreEqual('', ReceiptHeader."Vendor Shipment No.", 'The header is unchanged.');
    end;

    /// <summary>#225: a shipment header field that Field Access closes is refused with the closed-field next step.</summary>
    [Test]
    procedure Update_ClosedShipmentHeaderField_PermissionDenied_NothingChanged()
    var
        ShipmentHeader: Record "Warehouse Shipment Header";
        ExternalDocumentNo: Code[35];
    begin
        CreateOpenShipment(ShipmentHeader);
        ExternalDocumentNo := ShipmentHeader."External Document No.";

        AssertClosedFieldRefused(
            Database::"Warehouse Shipment Header", ShipmentHeader.FieldNo("External Document No."), 'header.externalDocumentNo',
            StrSubstNo(UpdateRequest3Lbl, ShipmentHeader."No."));

        ShipmentHeader.Get(ShipmentHeader."No.");
        Assert.AreEqual(ExternalDocumentNo, ShipmentHeader."External Document No.", 'The header is unchanged.');
    end;

    /// <summary>#225: a shipment line zone that Field Access closes is refused with the closed-field next step.</summary>
    [Test]
    procedure Update_ClosedShipmentLineZone_PermissionDenied_NothingChanged()
    var
        ShipmentHeader: Record "Warehouse Shipment Header";
        ShipmentLine: Record "Warehouse Shipment Line";
        ZoneBefore: Code[10];
    begin
        CreateOpenShipment(ShipmentHeader);
        ShipmentLine.SetRange("No.", ShipmentHeader."No.");
        ShipmentLine.FindFirst();
        ZoneBefore := ShipmentLine."Zone Code";

        AssertClosedFieldRefused(
            Database::"Warehouse Shipment Line", ShipmentLine.FieldNo("Zone Code"), 'lines[0].zoneCode',
            StrSubstNo(UpdateRequest12Lbl, ShipmentHeader."No.", ShipmentLine."Line No."));

        ShipmentLine.Get(ShipmentLine."No.", ShipmentLine."Line No.");
        Assert.AreEqual(ZoneBefore, ShipmentLine."Zone Code", 'The line zone is unchanged.');
    end;

    /// <summary>AC05: a bin that does not exist leaves the header unchanged although its fields were valid.</summary>
    [Test]
    procedure Update_Receipt_BadLineBin_NothingChanged()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
        ResponseJson: JsonObject;
    begin
        CreateReceipt(ReceiptHeader, ReceiptLine);

        ResponseJson := Send(StrSubstNo(UpdateRequest2Lbl, ReceiptHeader."No.", ReceiptLine."Line No."));

        Helper.ExpectError(ResponseJson, 'PreconditionFailed', 'Correct the value Business Central refused and send the request again; nothing was changed.');
        ReceiptHeader.Get(ReceiptHeader."No.");
        Assert.AreEqual('', ReceiptHeader."Vendor Shipment No.", 'All or nothing: the header is unchanged.');
    end;

    /// <summary>AC04: a released shipment is refused with the reopen nextStep and is not reopened.</summary>
    [Test]
    procedure Update_ReleasedShipment_PreconditionFailed()
    var
        ShipmentHeader: Record "Warehouse Shipment Header";
        ExternalDocumentNo: Code[35];
    begin
        Helper.CreateReleasedShipment(Location, ShipmentHeader, 1);
        ExternalDocumentNo := ShipmentHeader."External Document No.";

        Helper.ExpectError(Send(StrSubstNo(UpdateRequest3Lbl, ShipmentHeader."No.")), 'PreconditionFailed', 'Reopen the shipment first with Warehouse.Shipment.Reopen.');
        ShipmentHeader.Get(ShipmentHeader."No.");
        Assert.AreEqual(ShipmentHeader.Status::Released, ShipmentHeader.Status, 'The shipment stays released.');
        Assert.AreEqual(ExternalDocumentNo, ShipmentHeader."External Document No.", 'Nothing is changed.');
    end;

    /// <summary>AC06: each refusal answers its code with a nextStep and changes nothing.</summary>
    [Test]
    procedure Update_Refusals_AnswerCodeAndNextStep()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
    begin
        CreateReceipt(ReceiptHeader, ReceiptLine);
        Helper.ExpectError(Send(StrSubstNo(UpdateRequest4Lbl, ReceiptHeader."No.")), 'MissingParameter', '');
        Helper.ExpectError(Send(StrSubstNo(UpdateRequest5Lbl, ReceiptHeader."No.")), 'InvalidParameter', '');
        Helper.ExpectError(Send(StrSubstNo(UpdateRequest6Lbl, ReceiptHeader."No.")), 'InvalidParameterFormat', '');
        Helper.ExpectError(Send(StrSubstNo(UpdateRequest7Lbl, ReceiptHeader."No.")), 'UnknownParameter', 'Remove this key or consult Help.Implementation.Get for the declared parameters.');
        Helper.ExpectError(Send('{"documentType":"receipt","documentNo":"NORCPT105","header":{"vendorShipmentNo":"X"}}'), 'RecordNotFound', '');
        Helper.ExpectError(Send(StrSubstNo(UpdateRequest8Lbl, ReceiptHeader."No.")), 'RecordNotFound', '');
        ReceiptHeader.Get(ReceiptHeader."No.");
        Assert.AreEqual('', ReceiptHeader."Vendor Shipment No.", 'Nothing is changed by a refusal.');
    end;

    /// <summary>AC06: identifiers that name different documents are ConflictingIdentifiers.</summary>
    [Test]
    procedure Update_ConflictingIdentifiers_Refused()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
        OtherHeader: Record "Warehouse Receipt Header";
        OtherLine: Record "Warehouse Receipt Line";
    begin
        CreateReceipt(ReceiptHeader, ReceiptLine);
        CreateReceipt(OtherHeader, OtherLine);
        Helper.ExpectError(Send(StrSubstNo(UpdateRequest9Lbl, ReceiptHeader."No.", Format(OtherHeader.SystemId, 0, 4))), 'ConflictingIdentifiers', 'Send one identifier, or identifiers that name the same document.');
        ReceiptHeader.Get(ReceiptHeader."No.");
        Assert.AreEqual('', ReceiptHeader."Vendor Shipment No.", 'Nothing is changed.');
    end;

    /// <summary>AC07: without receipt and shipment write permission the type is disabled and answers PermissionDenied.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Update_WithoutPermission_ReturnsPermissionDenied()
    var
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        MessageTypeInterface: Interface "Msg Interface ori";
    begin
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse NoRead Test ori');
        MessageTypeInterface := Enum::"Message Type ori"::"Warehouse.Document.Update";
        Assert.IsFalse(MessageTypeInterface.IsEnabled(), 'Update must be disabled without write permission.');
        ContractAssert.AssertPermissionNextSteps(MessageTypeInterface, 'Ask an administrator to give you a permission set with these rights.', 'Biddu stjórnanda um að úthluta þér heimildasetti með þessum heimildum.');
    end;

    /// <summary>AC07: discovery text and refusals answer in English (1033) and Icelandic (1039).</summary>
    [Test]
    procedure Update_HelpAndRefusal_InEnglishAndIcelandic()
    var
        Discovery: Interface "Msg Interface ori";
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        Discovery := Enum::"Message Type ori"::"Warehouse.Document.Update";
        GlobalLanguage(1033);
        Assert.AreEqual('Changes header data and line bins on an open warehouse receipt or shipment.', Discovery.GetDescription(), 'English description.');
        GlobalLanguage(1039);
        Assert.IsTrue(Discovery.GetDescription().StartsWith('Breytir hausgögnum og hólfum lína á opinni vöruhúsamóttöku eða -afhendingu. Leitarorð:'), 'Icelandic description.');
        GlobalLanguage(OriginalLanguage);
        Helper.ExpectError(Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Document.Update", '', '{"documentNo":"X","header":{}}', 1039), 'MissingParameter', 'Sendu gildið sem vantar; Help.Implementation.Get sýnir viðföngin.');
        Helper.ExpectError(Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Document.Update", '', '{"documentNo":"X","header":{}}', 1033), 'MissingParameter', 'Send the missing value; Help.Implementation.Get lists the parameters.');
    end;

    local procedure CreateReceipt(var ReceiptHeader: Record "Warehouse Receipt Header"; var ReceiptLine: Record "Warehouse Receipt Line")
    var
        PurchaseHeader: Record "Purchase Header";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
    begin
        Helper.SkipCommittedGuidAccounts();
        // Bin mandatory, receive required, no put-away or pick.
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, true, false);
        LibraryWarehouse.CreateBin(LineBin, Location.Code, CopyStr('B105' + Helper.NewCode(), 1, 20), '', '');
        Helper.CreateItem(Item);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 2);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(ReceiptHeader, PurchaseHeader);
        ReceiptLine.SetRange("No.", ReceiptHeader."No.");
        ReceiptLine.FindFirst();
    end;

    local procedure CreateOpenShipment(var ShipmentHeader: Record "Warehouse Shipment Header")
    var
        SalesHeader: Record "Sales Header";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
    begin
        Helper.SkipCommittedGuidAccounts();
        ShipmentHelper.SetupPickLocationAndItem(Location, Item, 20);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 1);
        ShipmentHelper.CreateWhseShipmentFromSalesOrder(ShipmentHeader, SalesHeader);
    end;

    local procedure AssertClosedFieldRefused(TableNo: Integer; FieldNo: Integer; ExpectedParameter: Text; RequestText: Text)
    var
        ContractAssert: Codeunit "Whse Contract Assert ori";
        English: JsonObject;
        Icelandic: JsonObject;
    begin
        Helper.CloseFieldForWrite(TableNo, FieldNo);
        English := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Document.Update", '', RequestText, 1033);
        Icelandic := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Document.Update", '', RequestText, 1039);
        Helper.OpenFieldForWrite(TableNo, FieldNo);
        // Committed, because the dispatch committed the closed field: a failed assert would otherwise close it for the next test.
        Commit();

        AssertClosedFieldAnswer(English, 1033, TableNo, FieldNo, ExpectedParameter, 'Field %1 is restricted for write on table %2.', 'Leave the field out; an administrator has closed it to writes.');
        AssertClosedFieldAnswer(Icelandic, 1039, TableNo, FieldNo, ExpectedParameter, 'Ekki er heimilt að skrifa í reitinn %1 í töflunni %2.', 'Slepptu reitnum; stjórnandi hefur lokað fyrir skrif í hann.');
        ContractAssert.AssertAnswerDeclared(Enum::"Message Type ori"::"Warehouse.Document.Update", English);
    end;

    local procedure AssertClosedFieldAnswer(ResponseJson: JsonObject; LanguageId: Integer; TableNo: Integer; FieldNo: Integer; ExpectedParameter: Text; ErrorPattern: Text; ExpectedNextStep: Text)
    var
        TableRef: RecordRef;
        ExpectedError: Text;
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        TableRef.Open(TableNo);
        ExpectedError := StrSubstNo(ErrorPattern, TableRef.Field(FieldNo).Caption(), TableRef.Caption());
        GlobalLanguage(OriginalLanguage);

        Helper.ExpectError(ResponseJson, 'PermissionDenied', ExpectedNextStep);
        Assert.AreEqual(ExpectedParameter, Helper.TextValue(ResponseJson, 'parameter'), 'The parameter names the closed field.');
        Assert.AreEqual(ExpectedError, Helper.TextValue(ResponseJson, 'error'), 'The error names the field and the table.');
    end;

    local procedure Send(RequestText: Text): JsonObject
    begin
        exit(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Document.Update", '', RequestText));
    end;
}
