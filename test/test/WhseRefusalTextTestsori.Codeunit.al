namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests the refusals of #185 in English and Icelandic: the next step of an unknown zone or bin type, the value checks of
/// Warehouse.Activity.Get and Warehouse.BinContent.Get, values that are too long or negative, status on a receipt, and a request left out by the date filter.
/// Also tests that an array or object sent for a single value is refused and writes nothing (#227).
/// </summary>
codeunit 97063 "Whse Refusal Text Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
        TooLongEnglishTxt: Label 'Parameter %1 is longer than %2 characters.', Comment = '%1 = parameter, %2 = maximum', Locked = true;
        TooLongIcelandicTxt: Label 'Viðfangið %1 er lengra en %2 stafir.', Comment = '%1 = parameter, %2 = maximum', Locked = true;
        ActivityTypesTxt: Label 'Put-away, Pick, Movement, Invt. Put-away, Invt. Pick, Invt. Movement', Locked = true;
        BooleanEnglishTxt: Label 'Parameter %1 must be true or false.', Comment = '%1 = parameter', Locked = true;
        BooleanIcelandicTxt: Label 'Viðfangið %1 verður að vera true eða false.', Comment = '%1 = parameter', Locked = true;
        IntegerEnglishTxt: Label 'Parameter %1 must be an integer.', Comment = '%1 = parameter', Locked = true;
        IntegerIcelandicTxt: Label 'Viðfangið %1 verður að vera heiltala.', Comment = '%1 = parameter', Locked = true;
        DecimalEnglishTxt: Label 'Parameter %1 must be a number.', Comment = '%1 = parameter', Locked = true;
        DecimalIcelandicTxt: Label 'Viðfangið %1 verður að vera tala.', Comment = '%1 = parameter', Locked = true;
        TextEnglishTxt: Label 'Parameter %1 must be text.', Comment = '%1 = parameter', Locked = true;
        TextIcelandicTxt: Label 'Viðfangið %1 verður að vera texti.', Comment = '%1 = parameter', Locked = true;
        ValueNextStepEnglishTxt: Label 'Send text for codes, numbers for quantities and true or false for options.', Locked = true;
        ValueNextStepIcelandicTxt: Label 'Sendu texta fyrir kóða, tölur fyrir magn og true eða false fyrir val.', Locked = true;
        BinNextStepEnglishTxt: Label 'Send text for codes, an integer for ranking, and true or false for dedicated and empty.', Locked = true;
        BinNextStepIcelandicTxt: Label 'Sendu texta fyrir kóða, heiltölu fyrir ranking og true eða false fyrir dedicated og empty.', Locked = true;
        ActivityNullsTxt: Label '"assignedUserId":null,"sortingMethod":null,"setBreakbulkFilter":null,"doNotFillQtyToHandle":"other"}', Locked = true;
        HeaderNullsTxt: Label '"locationCode":null,"assignedUserId":null}', Locked = true;

    /// <summary>An unknown zone or bin type on a directed location is told to use one that exists.</summary>
    [Test]
    procedure BinCreate_UnknownZoneAndType_NextStepNamesExisting()
    var
        Location: Record Location;
        ZoneRequest: Text;
        TypeRequest: Text;
    begin
        LibraryWarehouse.CreateFullWMSLocation(Location, 1);
        ZoneRequest := '{"locationCode":"' + Location.Code + '","bins":[{"code":"X-01","zoneCode":"NOPE","binTypeCode":"' + ExistingBinType() + '"}]}';
        TypeRequest := '{"locationCode":"' + Location.Code + '","bins":[{"code":"X-01","zoneCode":"' + ExistingZone(Location.Code) + '","binTypeCode":"NOPE"}]}';

        AssertRefusal(Enum::"Message Type ori"::"Warehouse.Bin.Create", ZoneRequest, 1033, 'InvalidParameter', 'Zone or bin type NOPE was not found.', 'Use a zone that exists at the location.');
        AssertRefusal(Enum::"Message Type ori"::"Warehouse.Bin.Create", ZoneRequest, 1039, 'InvalidParameter', 'Svæði eða hólfategund NOPE fannst ekki.', 'Notaðu svæði sem er til á staðsetningunni.');
        AssertRefusal(Enum::"Message Type ori"::"Warehouse.Bin.Create", TypeRequest, 1033, 'InvalidParameter', 'Zone or bin type NOPE was not found.', 'Use a bin type that exists.');
        AssertRefusal(Enum::"Message Type ori"::"Warehouse.Bin.Create", TypeRequest, 1039, 'InvalidParameter', 'Svæði eða hólfategund NOPE fannst ekki.', 'Notaðu hólfategund sem er til.');
    end;

    /// <summary>Activity.Get refuses values of the wrong type or too long instead of ignoring them.</summary>
    [Test]
    procedure ActivityGet_WrongValues_AreRefused()
    var
        ResponseJson: JsonObject;
        MessageType: Enum "Message Type ori";
        BooleanNextStep: Text;
    begin
        MessageType := MessageType::"Warehouse.Activity.Get";

        AssertRefusal(MessageType, '{"includeLines":"maybe"}', 1033, 'InvalidParameterFormat', 'Parameter includeLines must be true or false.', 'Send true or false.');
        BooleanNextStep := 'Sendu true eða false.';
        AssertRefusal(MessageType, '{"includeLines":"maybe"}', 1039, 'InvalidParameterFormat', 'Viðfangið includeLines verður að vera true eða false.', BooleanNextStep);
        AssertCode(MessageType, '{"locationCode":12345}', 'InvalidParameterFormat', 'locationCode');
        AssertCode(MessageType, '{"assignedUserId":true}', 'InvalidParameterFormat', 'assignedUserId');
        AssertCode(MessageType, '{"whseDocumentNo":{}}', 'InvalidParameterFormat', 'whseDocumentNo');
        AssertCode(MessageType, '{"locationCode":"ABCDEFGHIJK"}', 'InvalidParameterFormat', 'locationCode');

        AssertRefusal(MessageType, '{"activityType":12345}', 1033, 'InvalidParameterFormat', 'Parameter activityType must be text.', 'Send activityType as one of: ' + ActivityTypesTxt + '.');
        AssertRefusal(MessageType, '{"activityType":12345}', 1039, 'InvalidParameterFormat', 'Viðfangið activityType verður að vera texti.', 'Sendu activityType sem eitt af: ' + ActivityTypesTxt + '.');
        AssertRefusal(MessageType, '{"activityType":"Nope"}', 1033, 'InvalidParameter', '"Nope" is not a valid warehouse activity type (from activityType).', 'Send activityType as one of: ' + ActivityTypesTxt + '.');
        AssertRefusal(MessageType, '{"activityType":"Nope"}', 1039, 'InvalidParameter', '"Nope" er ekki gild tegund vöruhúsavirkni (úr activityType).', 'Sendu activityType sem eitt af: ' + ActivityTypesTxt + '.');

        // Combined problems are answered together; empty and null values still read as before.
        Run(MessageType, '{"includeLines":1,"locationCode":2}', 1033, ResponseJson);
        Assert.AreEqual('MultipleErrors', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Run(MessageType, '{"activityType":null,"locationCode":"","includeLines":null}', 1033, ResponseJson);
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
    end;

    /// <summary>A value that is too long or negative is refused; the Icelandic adjective agrees with the neuter word for parameter.</summary>
    [Test]
    procedure TooLongAndNegativeValues_AgreeInIcelandic()
    var
        MessageType: Enum "Message Type ori";
    begin
        AssertTooLong(MessageType::"Warehouse.Activity.Get", '{"locationCode":"ABCDEFGHIJK"}', 'locationCode', 10);
        AssertTooLong(MessageType::"Warehouse.Bin.Get", '{"locationCode":"ABCDEFGHIJK"}', 'locationCode', 10);
        AssertTooLong(MessageType::"Warehouse.Bin.Create", '{"locationCode":"ABCDEFGHIJK","bins":[{"code":"A-01"}]}', 'locationCode', 10);
        AssertTooLong(MessageType::"Warehouse.DefaultBin.Set", '{"locationCode":"ABCDEFGHIJK","itemNo":"ITEM","binCode":"A-01"}', 'locationCode', 10);

        AssertCodeAndError(MessageType::"Warehouse.Activity.Get", '{"skip":-1}', 1033, 'InvalidParameter', 'Parameter skip must be zero or greater.');
        AssertCodeAndError(MessageType::"Warehouse.Activity.Get", '{"skip":-1}', 1039, 'InvalidParameter', 'Viðfangið skip verður að vera núll eða stærra.');
    end;

    /// <summary>BinContent.Get refuses data that is not an object and values that are not text, with a translated next step.</summary>
    [Test]
    procedure BinContentGet_WrongValues_AreRefused()
    var
        ResponseJson: JsonObject;
        MessageType: Enum "Message Type ori";
    begin
        MessageType := MessageType::"Warehouse.BinContent.Get";

        AssertRefusal(MessageType, '"text"', 1033, 'InvalidParameterFormat', 'Parameter "data" must be a JSON object.', 'Send data as a JSON object.');
        AssertRefusal(MessageType, '"text"', 1039, 'InvalidParameterFormat', 'Viðfangið "data" verður að vera JSON-hlutur.', 'Sendu data sem JSON-hlut.');
        Run(MessageType, '{"itemNo":12345}', 1033, ResponseJson);
        Assert.AreEqual('InvalidParameterFormat', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('Parameter itemNo must be text.', TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
        Assert.AreNotEqual('', TextValue(ResponseJson, 'nextStep'), ResponseText(ResponseJson));
        Run(MessageType, '{"itemNo":12345}', 1039, ResponseJson);
        Assert.AreEqual('Viðfangið itemNo verður að vera texti.', TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
        Assert.AreNotEqual('', TextValue(ResponseJson, 'nextStep'), ResponseText(ResponseJson));
        AssertCode(MessageType, '{"locationCode":true}', 'InvalidParameterFormat', 'locationCode');
        AssertCode(MessageType, '{"binCode":[]}', 'InvalidParameterFormat', 'binCode');
        AssertCode(MessageType, '{"variantCode":1}', 'InvalidParameterFormat', 'variantCode');
        AssertCode(MessageType, '{"tableView":1}', 'InvalidParameterFormat', 'tableView');
        AssertCode(MessageType, '{"itemNo":"ABCDEFGHIJKLMNOPQRSTU"}', 'InvalidParameterFormat', 'itemNo');
    end;

    /// <summary>status on a receipt is told that it is for shipments only; an unknown shipment status keeps its text.</summary>
    [Test]
    procedure DocumentGet_StatusOnReceipt_SaysShipmentsOnly()
    var
        MessageType: Enum "Message Type ori";
    begin
        MessageType := MessageType::"Warehouse.Document.Get";

        AssertRefusal(MessageType, '{"documentType":"Receipt","status":"Open"}', 1033, 'InvalidParameter', 'Parameter status is for shipments only.', 'Leave status out for receipts.');
        AssertRefusal(MessageType, '{"documentType":"Receipt","status":"Open"}', 1039, 'InvalidParameter', 'Viðfangið status á aðeins við um afhendingar.', 'Slepptu status fyrir móttökur.');
        AssertRefusal(MessageType, '{"documentType":"Shipment","status":"Nope"}', 1033, 'InvalidParameter', 'Parameter status has the value Nope, which is not one of the values listed in the help.', 'Use one of the values listed in the help.');
        AssertRefusal(MessageType, '{"documentType":"Shipment","status":"Nope"}', 1039, 'InvalidParameter', 'Viðfangið status hefur gildið Nope sem er ekki eitt af gildunum sem talin eru upp í hjálpinni.', 'Notaðu eitt af gildunum sem talin eru upp í hjálpinni.');
    end;

    /// <summary>A released purchase order that the expected receipt date filter leaves out is not told to be released.</summary>
    [Test]
    procedure ReceiptSourceDocuments_LeftOutByDate_NamesTheDateFilter()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        MessageType: Enum "Message Type ori";
        RequestText: Text;
        DocumentNo: Text;
    begin
        MessageType := MessageType::"Warehouse.Receipt.GetSourceDocuments";
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 1);
        DocumentNo := PurchaseHeader."No.";
        RequestText := '{"locationCode":"' + Location.Code + '","sourceNos":["' + DocumentNo + '"],"expectedReceiptDateFrom":"2099-01-01"}';

        AssertRefusal(MessageType, RequestText, 1033, 'PreconditionFailed',
            'Source document ' + DocumentNo + ' has a released warehouse request at location ' + Location.Code + ', but the expected receipt date filter leaves it out.',
            'Leave expectedReceiptDateFrom and expectedReceiptDateTo out, or set the expected receipt date on the source document.');
        AssertRefusal(MessageType, RequestText, 1039, 'PreconditionFailed',
            'Upprunaskjal ' + DocumentNo + ' er með útgefna vöruhúsabeiðni á staðsetningu ' + Location.Code + ', en sían á áætlaða móttökudagsetningu útilokar það.',
            'Slepptu expectedReceiptDateFrom og expectedReceiptDateTo eða skráðu áætlaða móttökudagsetningu á upprunaskjalið.');
        AssertRefusal(MessageType, '{"locationCode":"' + Location.Code + '","sourceNos":["NOPE"],"expectedReceiptDateTo":"2099-01-01"}', 1033, 'PreconditionFailed',
            'Source document NOPE has no released warehouse request at location ' + Location.Code + '.',
            'Release the source documents first; read Warehouse.Request.Get.');
    end;

    /// <summary>A released sales order that the shipment date filter leaves out is not told to be released.</summary>
    [Test]
    procedure ShipmentSourceDocuments_LeftOutByDate_NamesTheDateFilter()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        MessageType: Enum "Message Type ori";
        RequestText: Text;
        DocumentNo: Text;
    begin
        MessageType := MessageType::"Warehouse.Shipment.GetSourceDocuments";
        ShipmentHelper.SetupLocationAndItem(Location, Item, 10);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 1);
        DocumentNo := SalesHeader."No.";
        RequestText := '{"locationCode":"' + Location.Code + '","sourceNos":["' + DocumentNo + '"],"shipmentDateFrom":"2099-01-01"}';

        AssertRefusal(MessageType, RequestText, 1033, 'PreconditionFailed',
            'Source document ' + DocumentNo + ' has a released warehouse request at location ' + Location.Code + ', but the shipment date filter leaves it out.',
            'Leave shipmentDateFrom and shipmentDateTo out, or set the shipment date on the source document.');
        AssertRefusal(MessageType, RequestText, 1039, 'PreconditionFailed',
            'Upprunaskjal ' + DocumentNo + ' er með útgefna vöruhúsabeiðni á staðsetningu ' + Location.Code + ', en sían á afhendingardagsetningu útilokar það.',
            'Slepptu shipmentDateFrom og shipmentDateTo eða skráðu afhendingardagsetningu á upprunaskjalið.');
        AssertRefusal(MessageType, '{"locationCode":"' + Location.Code + '","sourceNos":["NOPE"],"shipmentDateTo":"2099-01-01"}', 1033, 'PreconditionFailed',
            'Source document NOPE has no released warehouse request at location ' + Location.Code + '.',
            'Release the source documents first.');
    end;

    /// <summary>#227: an array or object sent for a boolean, integer or decimal is refused by every reader with its own next step.</summary>
    [Test]
    procedure ComplexValues_Readers_AreRefused()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Microsoft.Warehouse.Structure.Bin;
        SalesHeader: Record "Sales Header";
        ShipmentHeader: Record Microsoft.Warehouse.Document."Warehouse Shipment Header";
        ShipmentLine: Record Microsoft.Warehouse.Document."Warehouse Shipment Line";
        ResponseJson: JsonObject;
        MessageType: Enum "Message Type ori";
        Prefix: Text;
    begin
        // Issue #227, AC1 and AC3 | Time: helpers use WorkDate | Risk: none, every request is refused.
        AssertComplexRefused(MessageType::"Warehouse.Activity.Get", '{"includeLines":%1}', 'includeLines', BooleanEnglishTxt, BooleanIcelandicTxt, 'Send true or false.', 'Sendu true eða false.');
        AssertComplexRefused(MessageType::"Warehouse.Document.Get", '{"documentType":"Shipment","includeLines":%1}', 'includeLines', BooleanEnglishTxt, BooleanIcelandicTxt, 'Send true or false.', 'Sendu true eða false.');
        AssertComplexRefused(MessageType::"Warehouse.Document.Get", '{"documentType":"Shipment","sourceType":%1}', 'sourceType', IntegerEnglishTxt, IntegerIcelandicTxt, ValueNextStepEnglishTxt, ValueNextStepIcelandicTxt);

        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        AssertComplexRefused(MessageType::"Warehouse.Bin.Get", '{"locationCode":"' + Location.Code + '","empty":%1}', 'empty', BooleanEnglishTxt, BooleanIcelandicTxt, 'Send text for codes and true or false for empty and includeContent.', 'Sendu texta fyrir kóða og true eða false fyrir empty og includeContent.');
        Prefix := '{"locationCode":"' + Location.Code + '","bins":[{"code":"X-01","';
        AssertComplexRefused(MessageType::"Warehouse.Bin.Create", Prefix + 'dedicated":%1}]}', 'bins[0].dedicated', BooleanEnglishTxt, BooleanIcelandicTxt, BinNextStepEnglishTxt, BinNextStepIcelandicTxt);
        AssertComplexRefused(MessageType::"Warehouse.Bin.Create", Prefix + 'ranking":%1}]}', 'bins[0].ranking', IntegerEnglishTxt, IntegerIcelandicTxt, BinNextStepEnglishTxt, BinNextStepIcelandicTxt);
        Bin.SetRange("Location Code", Location.Code);
        Assert.IsTrue(Bin.IsEmpty(), 'A refused request creates no bin.');

        ShipmentHelper.SetupLocationAndItem(Location, Item, 10);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        ShipmentHelper.CreateWhseShipmentFromSalesOrder(ShipmentHeader, SalesHeader);
        ShipmentLine.SetRange("No.", ShipmentHeader."No.");
        ShipmentLine.FindFirst();
        Prefix := '{"shipmentNo":"' + ShipmentHeader."No." + '","lines":[{"lineNo":';
        AssertComplexRefused(MessageType::"Warehouse.Shipment.PreviewPost", Prefix + Format(ShipmentLine."Line No.", 0, 9) + ',"qtyToShip":%1}]}', 'lines[0].qtyToShip', DecimalEnglishTxt, DecimalIcelandicTxt, ValueNextStepEnglishTxt, ValueNextStepIcelandicTxt);
        AssertComplexRefused(MessageType::"Warehouse.Shipment.PreviewPost", Prefix + '%1,"qtyToShip":1}]}', 'lines[0].lineNo', IntegerEnglishTxt, IntegerIcelandicTxt, ValueNextStepEnglishTxt, ValueNextStepIcelandicTxt);

        // Two bad values are answered together; null still reads as omitted.
        Run(MessageType::"Warehouse.Document.Get", '{"documentType":"Shipment","sourceType":[],"includeLines":{}}', 1033, ResponseJson);
        Assert.AreEqual('MultipleErrors', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Run(MessageType::"Warehouse.Document.Get", '{"documentType":"Shipment","sourceType":null,"includeLines":null}', 1033, ResponseJson);
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
    end;

    /// <summary>#227: Pick.Create refuses arrays and objects before it creates a pick; null and other scalars read as before.</summary>
    [Test]
    procedure PickCreate_ComplexValues_CreateNothing()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ShipmentHeader: Record Microsoft.Warehouse.Document."Warehouse Shipment Header";
        ActivityHeader: Record Microsoft.Warehouse.Activity."Warehouse Activity Header";
        MessageType: Enum "Message Type ori";
        Prefix: Text;
    begin
        // Issue #227, AC1 to AC3 | Time: helpers use WorkDate | Risk: none.
        ShipmentHelper.SetupPickLocationAndItem(Location, Item, 100);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        ShipmentHelper.CreateWhseShipmentFromSalesOrder(ShipmentHeader, SalesHeader);
        Prefix := '{"whseShipmentNo":"' + ShipmentHeader."No." + '",';

        AssertActivityOptions(MessageType::"Warehouse.Pick.Create", Prefix);
        Assert.IsFalse(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), 'A refused request creates no pick.');

        AssertNullIsOmitted(MessageType::"Warehouse.Pick.Create", Prefix + ActivityNullsTxt);
        Assert.IsTrue(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), 'The pick is created.');
    end;

    /// <summary>#227: Putaway.Create refuses arrays and objects before it creates a put-away; null and other scalars read as before.</summary>
    [Test]
    procedure PutawayCreate_ComplexValues_CreateNothing()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ReceiptHeader: Record Microsoft.Warehouse.Document."Warehouse Receipt Header";
        PostedHeader: Record Microsoft.Warehouse.History."Posted Whse. Receipt Header";
        ActivityHeader: Record Microsoft.Warehouse.Activity."Warehouse Activity Header";
        MessageType: Enum "Message Type ori";
        Prefix: Text;
    begin
        // Issue #227, AC1 to AC3 | Time: helpers use WorkDate | Risk: none.
        ReceiptHelper.SetupReceivePutawayLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(ReceiptHeader, PurchaseHeader);
        ReceiptHelper.PostWhseReceipt(ReceiptHeader, PostedHeader);
        Prefix := '{"postedWhseReceiptNo":"' + PostedHeader."No." + '",';

        AssertActivityOptions(MessageType::"Warehouse.Putaway.Create", Prefix);
        Assert.IsFalse(ReceiptHelper.FindPutawayForPostedReceipt(PostedHeader."No.", ActivityHeader), 'A refused request creates no put-away.');

        AssertNullIsOmitted(MessageType::"Warehouse.Putaway.Create", Prefix + ActivityNullsTxt);
        Assert.IsTrue(ReceiptHelper.FindPutawayForPostedReceipt(PostedHeader."No.", ActivityHeader), 'The put-away is created.');
    end;

    /// <summary>#227: Receipt.Create refuses arrays and objects before it creates a receipt; null reads as omitted.</summary>
    [Test]
    procedure ReceiptCreate_ComplexValues_CreateNothing()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ReceiptLine: Record Microsoft.Warehouse.Document."Warehouse Receipt Line";
        MessageType: Enum "Message Type ori";
        Prefix: Text;
    begin
        // Issue #227, AC1 to AC3 | Time: helpers use WorkDate | Risk: none.
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        Prefix := '{"sourceDocuments":[{"sourceType":"PurchaseOrder","documentNo":"' + PurchaseHeader."No." + '"}],';
        ReceiptLine.SetRange("Source Type", Database::"Purchase Line");
        ReceiptLine.SetRange("Source No.", PurchaseHeader."No.");

        AssertHeaderOptions(MessageType::"Warehouse.Receipt.Create", Prefix);
        Assert.IsTrue(ReceiptLine.IsEmpty(), 'A refused request creates no receipt.');

        AssertNullIsOmitted(MessageType::"Warehouse.Receipt.Create", Prefix + HeaderNullsTxt);
        Assert.IsFalse(ReceiptLine.IsEmpty(), 'The receipt is created.');
    end;

    /// <summary>#227: Shipment.Create refuses arrays and objects before it creates a shipment; null reads as omitted.</summary>
    [Test]
    procedure ShipmentCreate_ComplexValues_CreateNothing()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ShipmentLine: Record Microsoft.Warehouse.Document."Warehouse Shipment Line";
        MessageType: Enum "Message Type ori";
        Prefix: Text;
    begin
        // Issue #227, AC1 to AC3 | Time: helpers use WorkDate | Risk: none.
        ShipmentHelper.SetupLocationAndItem(Location, Item, 10);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        Prefix := '{"sourceDocuments":[{"sourceType":"SalesOrder","documentNo":"' + SalesHeader."No." + '"}],';
        ShipmentLine.SetRange("Source Type", Database::"Sales Line");
        ShipmentLine.SetRange("Source No.", SalesHeader."No.");

        AssertHeaderOptions(MessageType::"Warehouse.Shipment.Create", Prefix);
        Assert.IsTrue(ShipmentLine.IsEmpty(), 'A refused request creates no shipment.');

        AssertNullIsOmitted(MessageType::"Warehouse.Shipment.Create", Prefix + HeaderNullsTxt);
        Assert.IsFalse(ShipmentLine.IsEmpty(), 'The shipment is created.');
    end;

    local procedure ExistingZone(LocationCode: Code[10]): Text
    var
        Zone: Record Microsoft.Warehouse.Structure.Zone;
    begin
        Zone.SetRange("Location Code", LocationCode);
        Zone.FindFirst();
        exit(Zone.Code);
    end;

    local procedure ExistingBinType(): Text
    var
        BinType: Record Microsoft.Warehouse.Structure."Bin Type";
    begin
        BinType.FindFirst();
        exit(BinType.Code);
    end;

    local procedure Run(MessageType: Enum "Message Type ori"; RequestText: Text; LanguageId: Integer; var ResponseJson: JsonObject)
    begin
        Clear(ResponseJson);
        Assert.IsTrue(ReceiptHelper.RunMessageInLanguage(MessageType, '', RequestText, ResponseJson, LanguageId), 'The response should be JSON.');
    end;

    local procedure AssertRefusal(MessageType: Enum "Message Type ori"; RequestText: Text; LanguageId: Integer; ExpectedCode: Text; ExpectedError: Text; ExpectedNextStep: Text)
    var
        ResponseJson: JsonObject;
    begin
        Run(MessageType, RequestText, LanguageId, ResponseJson);
        Assert.AreEqual(ExpectedCode, TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedError, TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedNextStep, TextValue(ResponseJson, 'nextStep'), ResponseText(ResponseJson));
    end;

    local procedure AssertActivityOptions(MessageType: Enum "Message Type ori"; Prefix: Text)
    var
        ResponseJson: JsonObject;
    begin
        AssertComplexRefused(MessageType, Prefix + '"assignedUserId":%1}', 'assignedUserId', TextEnglishTxt, TextIcelandicTxt, ValueNextStepEnglishTxt, ValueNextStepIcelandicTxt);
        AssertComplexRefused(MessageType, Prefix + '"sortingMethod":%1}', 'sortingMethod', TextEnglishTxt, TextIcelandicTxt, ValueNextStepEnglishTxt, ValueNextStepIcelandicTxt);
        AssertComplexRefused(MessageType, Prefix + '"setBreakbulkFilter":%1}', 'setBreakbulkFilter', BooleanEnglishTxt, BooleanIcelandicTxt, 'Send true or false.', 'Sendu true eða false.');
        AssertComplexRefused(MessageType, Prefix + '"doNotFillQtyToHandle":%1}', 'doNotFillQtyToHandle', BooleanEnglishTxt, BooleanIcelandicTxt, 'Send true or false.', 'Sendu true eða false.');
        AssertDeclared(MessageType, Prefix + '"assignedUserId":[]}');
        AssertDeclared(MessageType, Prefix + '"setBreakbulkFilter":[]}');
        AssertMultipleErrors(MessageType, Prefix + '"assignedUserId":{},"setBreakbulkFilter":[]}');
        // The text "true" is still read as true.
        Run(MessageType, Prefix + '"setBreakbulkFilter":"true"}', 1033, ResponseJson);
        Assert.AreEqual('InvalidParameter', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
    end;

    local procedure AssertHeaderOptions(MessageType: Enum "Message Type ori"; Prefix: Text)
    begin
        AssertComplexRefused(MessageType, Prefix + '"locationCode":%1}', 'locationCode', TextEnglishTxt, TextIcelandicTxt, ValueNextStepEnglishTxt, ValueNextStepIcelandicTxt);
        AssertComplexRefused(MessageType, Prefix + '"assignedUserId":%1}', 'assignedUserId', TextEnglishTxt, TextIcelandicTxt, ValueNextStepEnglishTxt, ValueNextStepIcelandicTxt);
        AssertDeclared(MessageType, Prefix + '"locationCode":[]}');
        // These types answer the first problem only.
        AssertCode(MessageType, Prefix + '"locationCode":{},"assignedUserId":[]}', 'InvalidParameterFormat', 'locationCode');
    end;

    local procedure AssertMultipleErrors(MessageType: Enum "Message Type ori"; RequestText: Text)
    var
        ResponseJson: JsonObject;
        Errors: JsonToken;
    begin
        Run(MessageType, RequestText, 1039, ResponseJson);
        Assert.AreEqual('Beiðnin hefur ógild gildi.', TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
        Run(MessageType, RequestText, 1033, ResponseJson);
        Assert.AreEqual('MultipleErrors', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('The request has invalid values.', TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
        Assert.IsTrue(ResponseJson.Get('errors', Errors), 'errors[] is missing.');
        Assert.AreEqual(2, Errors.AsArray().Count(), 'Both values are listed.');
        ContractAssert.AssertAnswerAndErrorsDeclared(MessageType, ResponseJson);
    end;

    local procedure AssertNullIsOmitted(MessageType: Enum "Message Type ori"; RequestText: Text)
    var
        ResponseJson: JsonObject;
    begin
        Run(MessageType, RequestText, 1033, ResponseJson);
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
    end;

    local procedure AssertComplexRefused(MessageType: Enum "Message Type ori"; RequestTemplate: Text; ParameterName: Text; EnglishError: Text; IcelandicError: Text; EnglishNextStep: Text; IcelandicNextStep: Text)
    var
        ResponseJson: JsonObject;
        ComplexValue: Text;
        KeyName: Text;
    begin
        KeyName := ParameterName.Substring(ParameterName.LastIndexOf('.') + 1);
        foreach ComplexValue in '[]|{}'.Split('|') do begin
            Run(MessageType, StrSubstNo(RequestTemplate, ComplexValue), 1039, ResponseJson);
            Assert.AreEqual('InvalidParameterFormat', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
            Assert.AreEqual(ParameterName, TextValue(ResponseJson, 'parameter'), ResponseText(ResponseJson));
            Assert.AreEqual(StrSubstNo(IcelandicError, KeyName), TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
            Assert.AreEqual(IcelandicNextStep, TextValue(ResponseJson, 'nextStep'), ResponseText(ResponseJson));
            Run(MessageType, StrSubstNo(RequestTemplate, ComplexValue), 1033, ResponseJson);
            Assert.AreEqual('Error', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
            Assert.AreEqual('InvalidParameterFormat', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
            Assert.AreEqual(ParameterName, TextValue(ResponseJson, 'parameter'), ResponseText(ResponseJson));
            Assert.AreEqual(StrSubstNo(EnglishError, KeyName), TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
            Assert.AreEqual(EnglishNextStep, TextValue(ResponseJson, 'nextStep'), ResponseText(ResponseJson));
        end;
    end;

    local procedure AssertDeclared(MessageType: Enum "Message Type ori"; RequestText: Text)
    var
        ResponseJson: JsonObject;
    begin
        Run(MessageType, RequestText, 1033, ResponseJson);
        ContractAssert.AssertAnswerDeclared(MessageType, ResponseJson);
    end;

    local procedure AssertTooLong(MessageType: Enum "Message Type ori"; RequestText: Text; ParameterName: Text; MaxLength: Integer)
    begin
        AssertRefusal(MessageType, RequestText, 1033, 'InvalidParameterFormat', StrSubstNo(TooLongEnglishTxt, ParameterName, MaxLength), 'Send a shorter value.');
        AssertRefusal(MessageType, RequestText, 1039, 'InvalidParameterFormat', StrSubstNo(TooLongIcelandicTxt, ParameterName, MaxLength), 'Sendu styttra gildi.');
    end;

    local procedure AssertCodeAndError(MessageType: Enum "Message Type ori"; RequestText: Text; LanguageId: Integer; ExpectedCode: Text; ExpectedError: Text)
    var
        ResponseJson: JsonObject;
    begin
        Run(MessageType, RequestText, LanguageId, ResponseJson);
        Assert.AreEqual(ExpectedCode, TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedError, TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
    end;

    local procedure AssertCode(MessageType: Enum "Message Type ori"; RequestText: Text; ExpectedCode: Text; ExpectedParameter: Text)
    var
        ResponseJson: JsonObject;
    begin
        Run(MessageType, RequestText, 1033, ResponseJson);
        Assert.AreEqual(ExpectedCode, TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedParameter, TextValue(ResponseJson, 'parameter'), ResponseText(ResponseJson));
    end;

    local procedure TextValue(Parent: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure ResponseText(ResponseJson: JsonObject) Result: Text
    begin
        ResponseJson.WriteTo(Result);
    end;
}
