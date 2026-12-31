namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Setup;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// Repeated calls (#180) and coded refusals (#179) of Warehouse.Receipt.Create and Warehouse.Shipment.Create,
/// through the public dispatcher.
/// </summary>
codeunit 97097 "Whse Source Doc Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";

    [Test]
    procedure Receipt_Repeated_AnswersAlreadyExisted()
    begin
        CheckRepeated(false);
    end;

    [Test]
    procedure Shipment_Repeated_AnswersAlreadyExisted()
    begin
        CheckRepeated(true);
    end;

    [Test]
    procedure Receipt_OneNewOneExisting_FlagPerEntry()
    begin
        CheckMixed(false);
    end;

    [Test]
    procedure Shipment_OneNewOneExisting_FlagPerEntry()
    begin
        CheckMixed(true);
    end;

    [Test]
    procedure Receipt_RemainingLines_NewDocumentNotExisted()
    begin
        CheckRemainingLines(false);
    end;

    [Test]
    procedure Shipment_RemainingLines_NewDocumentNotExisted()
    begin
        CheckRemainingLines(true);
    end;

    [Test]
    procedure Help_BothTypes_ListAlreadyExisted()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        ContractText: Text;
    begin
        Assert.IsTrue(ContractMgt.GetContract("Message Type ori"::"Warehouse.Receipt.Create", Contract), 'Receipt contract');
        Contract.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains('alreadyExisted'), 'The receipt help lists alreadyExisted.');
        Clear(Contract);
        Assert.IsTrue(ContractMgt.GetContract("Message Type ori"::"Warehouse.Shipment.Create", Contract), 'Shipment contract');
        Contract.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains('alreadyExisted'), 'The shipment help lists alreadyExisted.');
    end;

    [Test]
    procedure Receipt_WrongShape_CodedRefusals()
    begin
        CheckShape(false);
    end;

    [Test]
    procedure Shipment_WrongShape_CodedRefusals()
    begin
        CheckShape(true);
    end;

    [Test]
    procedure Receipt_BadSecondEntry_CreatesNothing()
    begin
        CheckBadSecondEntry(false);
    end;

    [Test]
    procedure Shipment_BadSecondEntry_CreatesNothing()
    begin
        CheckBadSecondEntry(true);
    end;

    [Test]
    procedure Receipt_SourceState_CodedRefusals()
    begin
        CheckState(false);
    end;

    [Test]
    procedure Shipment_SourceState_CodedRefusals()
    begin
        CheckState(true);
    end;

    [Test]
    procedure Receipt_TransferOrder_CodedRefusals()
    begin
        CheckTransfer(false);
    end;

    [Test]
    procedure Shipment_TransferOrder_CodedRefusals()
    begin
        CheckTransfer(true);
    end;

    [Test]
    procedure Receipt_ClosedLocationCode_PermissionDenied()
    begin
        CheckClosedField(false);
    end;

    [Test]
    procedure Shipment_ClosedLocationCode_PermissionDenied()
    begin
        CheckClosedField(true);
    end;

    local procedure CheckRepeated(IsShipment: Boolean)
    var
        Location: Record Location;
        Item: Record Item;
        First: JsonObject;
        Second: JsonObject;
        DocumentNo: Code[20];
        PostingDate: Date;
        CountAfterFirst: Integer;
    begin
        // [GIVEN] A released order.
        DocumentNo := CreateOrder(IsShipment, Location, Item);
        // [WHEN] The same request is sent twice, the second time with a posting date.
        First := Create(IsShipment, Request(IsShipment, DocumentNo));
        CountAfterFirst := DocumentCount(IsShipment);
        PostingDate := CalcDate('<+5D>', WorkDate());
        Second := Create(IsShipment, Request(IsShipment, DocumentNo).Replace('{"sourceDocuments"', '{"postingDate":"' + Format(PostingDate, 0, 9) + '","sourceDocuments"'));
        // [THEN] The second answer shows the same document as existing, and nothing new was created.
        Assert.IsFalse(Flag(First, IsShipment, 0), 'The first call creates.');
        Assert.IsTrue(Flag(Second, IsShipment, 0), 'The second call finds the document.');
        Assert.AreEqual(Value(First, IsShipment, 0, 'no'), Value(Second, IsShipment, 0, 'no'), 'Same document.');
        Assert.AreEqual(CountAfterFirst, DocumentCount(IsShipment), 'No new document.');
        // [THEN] The posting date is still written to the existing document.
        Assert.AreEqual(PostingDate, DocumentPostingDate(IsShipment, Value(Second, IsShipment, 0, 'no')), 'Posting date written.');
    end;

    local procedure CheckMixed(IsShipment: Boolean)
    var
        Location: Record Location;
        Item: Record Item;
        Response: JsonObject;
        ExistingNo: Code[20];
        NewNo: Code[20];
    begin
        // [GIVEN] One order with a warehouse document and one without.
        ExistingNo := CreateOrder(IsShipment, Location, Item);
        NewNo := CreateOrder(IsShipment, Location, Item);
        Create(IsShipment, Request(IsShipment, ExistingNo));
        // [WHEN] Both are sent in one call.
        Response := Create(IsShipment, '{"sourceDocuments":[' + SourceEntry(IsShipment, ExistingNo) + ',' + SourceEntry(IsShipment, NewNo) + ']}');
        // [THEN] The flag is set per entry.
        Assert.IsTrue(Flag(Response, IsShipment, 0), 'The first source had a document.');
        Assert.IsFalse(Flag(Response, IsShipment, 1), 'The second source gets a new one.');
    end;

    local procedure CheckRemainingLines(IsShipment: Boolean)
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
        First: JsonObject;
        Second: JsonObject;
        DocumentNo: Code[20];
    begin
        // [GIVEN] An order with a warehouse document, then a new line on the order.
        DocumentNo := CreateOrder(IsShipment, Location, Item);
        First := Create(IsShipment, Request(IsShipment, DocumentNo));
        if IsShipment then begin
            SalesHeader.Get(SalesHeader."Document Type"::Order, DocumentNo);
            ReleaseSalesDocument.PerformManualReopen(SalesHeader);
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 2);
            SalesLine.Validate("Location Code", Location.Code);
            SalesLine.Modify(true);
            ReleaseSalesDocument.PerformManualRelease(SalesHeader);
        end else begin
            PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, DocumentNo);
            ReleasePurchaseDocument.PerformManualReopen(PurchaseHeader);
            LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 2);
            PurchaseLine.Validate("Location Code", Location.Code);
            PurchaseLine.Modify(true);
            ReleasePurchaseDocument.PerformManualRelease(PurchaseHeader);
        end;
        // [WHEN] The call is repeated.
        Second := Create(IsShipment, Request(IsShipment, DocumentNo));
        // [THEN] The entry shows the new document as created.
        Assert.IsFalse(Flag(Second, IsShipment, 0), 'A second document is new.');
        Assert.AreNotEqual(Value(First, IsShipment, 0, 'no'), Value(Second, IsShipment, 0, 'no'), 'A different document.');
    end;

    local procedure CheckShape(IsShipment: Boolean)
    var
        Kind: Text;
    begin
        if IsShipment then
            Kind := 'SalesOrder'
        else
            Kind := 'PurchaseOrder';
        CheckRefusal(IsShipment, '{}', 'MissingParameter', 'sourceDocuments');
        CheckRefusal(IsShipment, '{"sourceDocuments":null}', 'MissingParameter', 'sourceDocuments');
        CheckRefusal(IsShipment, '{"sourceDocuments":[]}', 'MissingParameter', 'sourceDocuments');
        CheckRefusal(IsShipment, '{"sourceDocuments":"x"}', 'InvalidParameterFormat', 'sourceDocuments');
        CheckRefusal(IsShipment, '{"sourceDocuments":["x"]}', 'InvalidParameterFormat', 'sourceDocuments[0]');
        CheckRefusal(IsShipment, '{"sourceDocuments":[{"documentNo":"X"}]}', 'MissingParameter', 'sourceDocuments[0].sourceType');
        CheckRefusal(IsShipment, '{"sourceDocuments":[{"sourceType":"' + Kind + '"}]}', 'MissingParameter', 'sourceDocuments[0].documentNo');
        CheckRefusal(IsShipment, '{"sourceDocuments":[{"sourceType":"' + Kind + '","documentNo":""}]}', 'MissingParameter', 'sourceDocuments[0].documentNo');
        CheckRefusal(IsShipment, '{"sourceDocuments":[{"sourceType":"' + Kind + '","documentNo":{}}]}', 'InvalidParameterFormat', 'sourceDocuments[0].documentNo');
        if IsShipment then
            CheckRefusal(IsShipment, '{"sourceDocuments":[{"sourceType":"PurchaseOrder","documentNo":"X"}]}', 'InvalidParameter', 'sourceDocuments[0].sourceType')
        else
            CheckRefusal(IsShipment, '{"sourceDocuments":[{"sourceType":"SalesOrder","documentNo":"X"}]}', 'InvalidParameter', 'sourceDocuments[0].sourceType');
        CheckRefusal(IsShipment, '{"sourceDocuments":[{"sourceType":"' + Kind + '","documentNo":"NOSUCHDOC"}]}', 'RecordNotFound', 'sourceDocuments[0].documentNo');
    end;

    local procedure CheckBadSecondEntry(IsShipment: Boolean)
    var
        Location: Record Location;
        Item: Record Item;
        DocumentNo: Code[20];
        CountBefore: Integer;
    begin
        DocumentNo := CreateOrder(IsShipment, Location, Item);
        CountBefore := DocumentCount(IsShipment);
        CheckRefusal(IsShipment, '{"sourceDocuments":[' + SourceEntry(IsShipment, DocumentNo) + ',{"sourceType":"Nope","documentNo":"X"}]}', 'InvalidParameter', 'sourceDocuments[1].sourceType');
        CheckRefusal(IsShipment, '{"sourceDocuments":[' + SourceEntry(IsShipment, DocumentNo) + ',5]}', 'InvalidParameterFormat', 'sourceDocuments[1]');
        Assert.AreEqual(CountBefore, DocumentCount(IsShipment), 'The first source creates nothing.');
    end;

    local procedure CheckState(IsShipment: Boolean)
    var
        Location: Record Location;
        OtherLocation: Record Location;
        PlainLocation: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
        DocumentNo: Code[20];
        PlainNo: Code[20];
    begin
        DocumentNo := CreateOrder(IsShipment, Location, Item);
        // Wrong location.
        LibraryWarehouse.CreateLocationWMS(OtherLocation, false, false, false, not IsShipment, IsShipment);
        CheckRefusal(IsShipment, Request(IsShipment, DocumentNo).Replace('{"sourceDocuments"', '{"locationCode":"' + OtherLocation.Code + '","sourceDocuments"'), 'PreconditionFailed', 'locationCode');
        // Nothing created: the location does not require warehouse handling.
        LibraryWarehouse.CreateLocationWMS(PlainLocation, false, false, false, false, false);
        if IsShipment then
            ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", PlainLocation.Code, 2)
        else
            ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", PlainLocation.Code, 2);
        if IsShipment then
            PlainNo := SalesHeader."No."
        else
            PlainNo := PurchaseHeader."No.";
        CheckRefusal(IsShipment, Request(IsShipment, PlainNo), 'PreconditionFailed', 'sourceDocuments[0].documentNo');
        // Not released.
        if IsShipment then begin
            SalesHeader.Get(SalesHeader."Document Type"::Order, DocumentNo);
            ReleaseSalesDocument.PerformManualReopen(SalesHeader);
        end else begin
            PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, DocumentNo);
            ReleasePurchaseDocument.PerformManualReopen(PurchaseHeader);
        end;
        CheckRefusal(IsShipment, Request(IsShipment, DocumentNo), 'PreconditionFailed', 'sourceDocuments[0].documentNo');
    end;

    /// <summary>A purchase order at a location without Require Receive is refused with the location and the setting (#223).</summary>
    [Test]
    procedure Receipt_PurchaseOrder_LocationWithoutReceive_NamesLocation()
    var
        PurchaseHeader: Record "Purchase Header";
        Location: Record Location;
        Item: Record Item;
    begin
        SetupPlainLocation(false, Location, Item);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        CheckLocationRefusal(false, 'PurchaseOrder', PurchaseHeader."No.", Location.Code);
    end;

    /// <summary>A sales return order at a location without Require Receive is refused the same way (#223).</summary>
    [Test]
    procedure Receipt_SalesReturnOrder_LocationWithoutReceive_NamesLocation()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Location: Record Location;
        Item: Record Item;
    begin
        SetupPlainLocation(false, Location, Item);
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::"Return Order", '', Item."No.", 2, Location.Code, WorkDate());
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        CheckLocationRefusal(false, 'SalesReturnOrder', SalesHeader."No.", Location.Code);
    end;

    /// <summary>A sales order at a location without Require Shipment is refused with the location and the setting (#223).</summary>
    [Test]
    procedure Shipment_SalesOrder_LocationWithoutShipment_NamesLocation()
    var
        SalesHeader: Record "Sales Header";
        Location: Record Location;
        Item: Record Item;
    begin
        SetupPlainLocation(true, Location, Item);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        CheckLocationRefusal(true, 'SalesOrder', SalesHeader."No.", Location.Code);
    end;

    /// <summary>Lines without a location: Warehouse Setup decides, and the refusal points there (#223).</summary>
    [Test]
    procedure Receipt_BlankLocation_NamesWarehouseSetup()
    var
        PurchaseHeader: Record "Purchase Header";
        Location: Record Location;
        Item: Record Item;
    begin
        SetupPlainLocation(false, Location, Item);
        SetBlankLocationHandling(false);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", '', 5);
        CheckLocationRefusal(false, 'PurchaseOrder', PurchaseHeader."No.", '');
    end;

    /// <summary>The same for a shipment of lines without a location (#223).</summary>
    [Test]
    procedure Shipment_BlankLocation_NamesWarehouseSetup()
    var
        SalesHeader: Record "Sales Header";
        Location: Record Location;
        Item: Record Item;
    begin
        SetupPlainLocation(true, Location, Item);
        SetBlankLocationHandling(false);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", '', 5);
        CheckLocationRefusal(true, 'SalesOrder', SalesHeader."No.", '');
    end;

    /// <summary>One location with the setting and one without: the receipt is created for the first, as before (#223).</summary>
    [Test]
    procedure Receipt_MixedLocations_CreatesForTheHandledLocation()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Location: Record Location;
        PlainLocation: Record Location;
        Item: Record Item;
        Response: JsonObject;
    begin
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        LibraryWarehouse.CreateLocationWMS(PlainLocation, false, false, false, false, false);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        LibraryPurchase.ReopenPurchaseDocument(PurchaseHeader);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 3);
        PurchaseLine.Validate("Location Code", PlainLocation.Code);
        PurchaseLine.Modify(true);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        Response := Create(false, Request(false, PurchaseHeader."No."));

        Assert.AreEqual(Location.Code, Value(Response, false, 0, 'locationCode'), 'The handled location.');
        Assert.AreEqual('1', Value(Response, false, 0, 'linesCreated'), 'Only the line at that location.');
    end;

    /// <summary>A fully received order keeps the earlier text: nothing remains (#223).</summary>
    [Test]
    procedure Receipt_NothingRemains_KeepsEarlierText()
    var
        PurchaseHeader: Record "Purchase Header";
        Location: Record Location;
        Item: Record Item;
        Response: JsonObject;
    begin
        SetupPlainLocation(false, Location, Item);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        ReceiptHelper.RunMessageInLanguage(MessageTypeOf(false), '', Request(false, PurchaseHeader."No."), Response, 1033);

        Assert.AreEqual('PreconditionFailed', TextOf(Response, 'code'), TextOf(Response, 'error'));
        Assert.IsTrue(TextOf(Response, 'error').Contains('no lines remain to receive'), TextOf(Response, 'error'));
    end;

    /// <summary>A documentNo one character longer than an existing number is refused and creates nothing (#223).</summary>
    [Test]
    procedure Receipt_DocumentNoTooLong_CreatesNothing()
    begin
        CheckTooLongNumber(false);
    end;

    /// <summary>The same for a shipment (#223).</summary>
    [Test]
    procedure Shipment_DocumentNoTooLong_CreatesNothing()
    begin
        CheckTooLongNumber(true);
    end;

    local procedure CheckTooLongNumber(IsShipment: Boolean)
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ShipmentLine: Record "Warehouse Shipment Line";
        ReceiptLine: Record "Warehouse Receipt Line";
        Location: Record Location;
        Item: Record Item;
        Response: JsonObject;
        DocumentNo: Code[20];
        LinesBefore: Integer;
        HeadersBefore: Integer;
        LanguageId: Integer;
    begin
        DocumentNo := CopyStr('W223' + DelChr(Format(CreateGuid()), '=', '{}-'), 1, 20);
        if IsShipment then begin
            ShipmentHelper.SetupLocationAndItem(Location, Item, 0);
            SalesHeader.Init();
            SalesHeader."Document Type" := SalesHeader."Document Type"::Order;
            SalesHeader."No." := DocumentNo;
            SalesHeader.Insert(true);
            SalesHeader.Validate("Sell-to Customer No.", LibrarySales.CreateCustomerNo());
            SalesHeader.Modify(true);
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 1);
            SalesLine.Validate("Location Code", Location.Code);
            SalesLine.Modify(true);
            LibrarySales.ReleaseSalesDocument(SalesHeader);
            LinesBefore := ShipmentLine.Count();
        end else begin
            ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
            PurchaseHeader.Init();
            PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
            PurchaseHeader."No." := DocumentNo;
            PurchaseHeader.Insert(true);
            PurchaseHeader.Validate("Buy-from Vendor No.", LibraryPurchase.CreateVendorNo());
            PurchaseHeader.Modify(true);
            LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
            PurchaseLine.Validate("Location Code", Location.Code);
            PurchaseLine.Modify(true);
            LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
            LinesBefore := ReceiptLine.Count();
        end;
        HeadersBefore := DocumentCount(IsShipment);

        foreach LanguageId in TestLanguages() do begin
            // The long number is the second entry: no entry is processed.
            ReceiptHelper.RunMessageInLanguage(MessageTypeOf(IsShipment), '', Request(IsShipment, DocumentNo).Replace(']}', ',' + SourceEntry(IsShipment, DocumentNo).Replace(DocumentNo, DocumentNo + 'X') + ']}'), Response, LanguageId);
            Assert.AreEqual('InvalidParameterFormat', TextOf(Response, 'code'), TextOf(Response, 'error'));
            Assert.AreEqual('sourceDocuments[1].documentNo', TextOf(Response, 'parameter'), TextOf(Response, 'error'));
            if LanguageId = 1033 then begin
                Assert.AreEqual('Parameter sourceDocuments[1].documentNo is longer than 20 characters.', TextOf(Response, 'error'), 'error');
                Assert.AreEqual('Send a shorter value.', TextOf(Response, 'nextStep'), 'nextStep');
            end else begin
                Assert.AreEqual('Viðfangið sourceDocuments[1].documentNo er lengra en 20 stafir.', TextOf(Response, 'error'), 'error');
                Assert.AreEqual('Sendu styttra gildi.', TextOf(Response, 'nextStep'), 'nextStep');
            end;
            Assert.AreEqual(HeadersBefore, DocumentCount(IsShipment), 'No header is created.');
            if IsShipment then
                Assert.AreEqual(LinesBefore, ShipmentLine.Count(), 'No line is created.')
            else
                Assert.AreEqual(LinesBefore, ReceiptLine.Count(), 'No line is created.');
        end;

        // The exact number succeeds.
        Response := Create(IsShipment, Request(IsShipment, DocumentNo));
        Assert.AreEqual(DocumentNo, Value(Response, IsShipment, 0, 'sourceDocumentNo'), 'The order.');
    end;

    local procedure TestLanguages() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure SetupPlainLocation(IsShipment: Boolean; var Location: Record Location; var Item: Record Item)
    var
        HandledLocation: Record Location;
    begin
        // The helpers create the item and the posting setup; the order goes to a location without warehouse handling.
        if IsShipment then
            ShipmentHelper.SetupLocationAndItem(HandledLocation, Item, 0)
        else
            ReceiptHelper.SetupLocationAndItem(HandledLocation, Item, 0);
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
    end;

    local procedure SetBlankLocationHandling(Required: Boolean)
    var
        WarehouseSetup: Record "Warehouse Setup";
    begin
        if not WarehouseSetup.Get() then
            WarehouseSetup.Insert();
        WarehouseSetup."Require Receive" := Required;
        WarehouseSetup."Require Shipment" := Required;
        WarehouseSetup.Modify();
    end;

    /// <summary>Runs the create in 1033 and 1039 and compares the whole refusal; a blank LocationCode means lines without one.</summary>
    local procedure CheckLocationRefusal(IsShipment: Boolean; SourceType: Text; DocumentNo: Code[20]; LocationCode: Code[10])
    var
        English: JsonObject;
        Icelandic: JsonObject;
        RequestText: Text;
        CountBefore: Integer;
        Expected1Tok: Label 'No Warehouse Shipment was created for %1 ''%2''. Require Shipment is off on the Location card of: %3.', Locked = true;
        Expected2Tok: Label 'Engin vöruhúsaafhending var stofnuð fyrir %1 ''%2''. Krefjast afhendingar er ekki valið á birgðageymsluspjaldi: %3.', Locked = true;
        Expected3Tok: Label 'No Warehouse Receipt was created for %1 ''%2''. Require Receive is off on the Location card of: %3.', Locked = true;
        Expected4Tok: Label 'Engin vöruhúsamóttaka var stofnuð fyrir %1 ''%2''. Krefjast móttöku er ekki valið á birgðageymsluspjaldi: %3.', Locked = true;
        Expected5Tok: Label 'No Warehouse Shipment was created for %1 ''%2''. The lines have no location and Require Shipment is off in Warehouse Setup.', Locked = true;
        Expected6Tok: Label 'Engin vöruhúsaafhending var stofnuð fyrir %1 ''%2''. Línurnar eru án birgðageymslu og Krefjast afhendingar er ekki valið í grunni vöruhúss.', Locked = true;
        Expected7Tok: Label 'No Warehouse Receipt was created for %1 ''%2''. The lines have no location and Require Receive is off in Warehouse Setup.', Locked = true;
        Expected8Tok: Label 'Engin vöruhúsamóttaka var stofnuð fyrir %1 ''%2''. Línurnar eru án birgðageymslu og Krefjast móttöku er ekki valið í grunni vöruhúss.', Locked = true;
    begin
        RequestText := '{"sourceDocuments":[{"sourceType":"' + SourceType + '","documentNo":"' + DocumentNo + '"}]}';
        CountBefore := DocumentCount(IsShipment);
        ReceiptHelper.RunMessageInLanguage(MessageTypeOf(IsShipment), '', RequestText, English, 1033);
        ReceiptHelper.RunMessageInLanguage(MessageTypeOf(IsShipment), '', RequestText, Icelandic, 1039);

        Assert.AreEqual('PreconditionFailed', TextOf(English, 'code'), TextOf(English, 'error'));
        Assert.AreEqual('PreconditionFailed', TextOf(Icelandic, 'code'), TextOf(Icelandic, 'error'));
        Assert.AreEqual('sourceDocuments[0].documentNo', TextOf(English, 'parameter'), 'parameter');
        ContractAssert.AssertAnswerDeclared(MessageTypeOf(IsShipment), English);
        Assert.AreEqual(CountBefore, DocumentCount(IsShipment), 'A refusal creates nothing.');
        case true of
            IsShipment and (LocationCode <> ''):
                begin
                    Assert.AreEqual(StrSubstNo(Expected1Tok, SourceType, DocumentNo, LocationCode), TextOf(English, 'error'), 'error');
                    Assert.AreEqual(StrSubstNo(Expected2Tok, SourceType, DocumentNo, LocationCode), TextOf(Icelandic, 'error'), 'error');
                    Assert.AreEqual('Turn on Require Shipment on the Location card and send the request again.', TextOf(English, 'nextStep'), 'nextStep');
                end;
            (LocationCode <> ''):
                begin
                    Assert.AreEqual(StrSubstNo(Expected3Tok, SourceType, DocumentNo, LocationCode), TextOf(English, 'error'), 'error');
                    Assert.AreEqual(StrSubstNo(Expected4Tok, SourceType, DocumentNo, LocationCode), TextOf(Icelandic, 'error'), 'error');
                    Assert.AreEqual('Turn on Require Receive on the Location card and send the request again.', TextOf(English, 'nextStep'), 'nextStep');
                end;
            IsShipment:
                begin
                    Assert.AreEqual(StrSubstNo(Expected5Tok, SourceType, DocumentNo), TextOf(English, 'error'), 'error');
                    Assert.AreEqual(StrSubstNo(Expected6Tok, SourceType, DocumentNo), TextOf(Icelandic, 'error'), 'error');
                    Assert.AreEqual('Turn on Require Shipment in Warehouse Setup, or set a location on the lines, and send the request again.', TextOf(English, 'nextStep'), 'nextStep');
                end;
            else begin
                Assert.AreEqual(StrSubstNo(Expected7Tok, SourceType, DocumentNo), TextOf(English, 'error'), 'error');
                Assert.AreEqual(StrSubstNo(Expected8Tok, SourceType, DocumentNo), TextOf(Icelandic, 'error'), 'error');
                Assert.AreEqual('Turn on Require Receive in Warehouse Setup, or set a location on the lines, and send the request again.', TextOf(English, 'nextStep'), 'nextStep');
            end;
        end;
        Assert.AreNotEqual(TextOf(English, 'nextStep'), TextOf(Icelandic, 'nextStep'), 'nextStep is translated.');
    end;

    local procedure CheckTransfer(IsShipment: Boolean)
    var
        Location: Record Location;
        PlainLocation: Record Location;
        OtherLocation: Record Location;
        InTransit: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        RequestText: Text;
    begin
        // [GIVEN] A released transfer order whose warehouse side has a location without warehouse handling.
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        LibraryWarehouse.CreateLocationWMS(PlainLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(OtherLocation, false, false, false, false, false);
        ReceiptHelper.CreateInTransitLocation(InTransit);
        if IsShipment then
            ReceiptHelper.CreateReleasedTransferOrder(TransferHeader, Item."No.", PlainLocation.Code, OtherLocation.Code, InTransit.Code, 1)
        else
            ReceiptHelper.CreateReleasedTransferOrder(TransferHeader, Item."No.", OtherLocation.Code, PlainLocation.Code, InTransit.Code, 1);
        RequestText := '{"sourceDocuments":[{"sourceType":"TransferOrder","documentNo":"' + TransferHeader."No." + '"}]}';
        CheckRefusal(IsShipment, RequestText, 'PreconditionFailed', 'sourceDocuments[0].documentNo');
        CheckRefusal(IsShipment, RequestText.Replace('{"sourceDocuments"', '{"locationCode":"' + Location.Code + '","sourceDocuments"'), 'PreconditionFailed', 'locationCode');
    end;

    local procedure CheckClosedField(IsShipment: Boolean)
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
        TableNo: Integer;
        FieldNo: Integer;
    begin
        if IsShipment then begin
            TableNo := Database::"Warehouse Shipment Header";
            FieldNo := ShipmentHeader.FieldNo("Location Code");
        end else begin
            TableNo := Database::"Warehouse Receipt Header";
            FieldNo := ReceiptHeader.FieldNo("Location Code");
        end;
        JnlHelper.CloseFieldForWrite(TableNo, FieldNo);
        CheckRefusal(IsShipment, Request(IsShipment, 'X').Replace('{"sourceDocuments"', '{"locationCode":"X","sourceDocuments"'), 'PermissionDenied', 'locationCode');
        JnlHelper.OpenFieldForWrite(TableNo, FieldNo);
    end;

    /// <summary>Sends the request in 1033 and 1039: same code and parameter, a declared and translated nextStep.</summary>
    local procedure CheckRefusal(IsShipment: Boolean; RequestText: Text; ExpectedCode: Text; ExpectedParameter: Text)
    var
        English: JsonObject;
        Icelandic: JsonObject;
        CountBefore: Integer;
    begin
        CountBefore := DocumentCount(IsShipment);
        ReceiptHelper.RunMessageInLanguage(MessageTypeOf(IsShipment), '', RequestText, English, 1033);
        ReceiptHelper.RunMessageInLanguage(MessageTypeOf(IsShipment), '', RequestText, Icelandic, 1039);
        Assert.AreEqual('Error', TextOf(English, 'status'), RequestText);
        Assert.AreEqual(ExpectedCode, TextOf(English, 'code'), RequestText);
        Assert.AreEqual(ExpectedCode, TextOf(Icelandic, 'code'), RequestText);
        Assert.AreEqual(ExpectedParameter, TextOf(English, 'parameter'), RequestText);
        Assert.AreEqual(ExpectedParameter, TextOf(Icelandic, 'parameter'), RequestText);
        Assert.AreNotEqual('', TextOf(English, 'nextStep'), RequestText);
        Assert.AreNotEqual(TextOf(English, 'nextStep'), TextOf(Icelandic, 'nextStep'), 'nextStep is translated: ' + RequestText);
        Assert.AreNotEqual(TextOf(English, 'error'), TextOf(Icelandic, 'error'), 'error is translated: ' + RequestText);
        if ExpectedCode = 'RecordNotFound' then
            Assert.IsTrue(ContractAssert.IsDeclared(MessageTypeOf(IsShipment), ExpectedCode, ''), ExpectedCode + ' is declared.')
        else
            ContractAssert.AssertAnswerDeclared(MessageTypeOf(IsShipment), English);
        Assert.AreEqual(CountBefore, DocumentCount(IsShipment), 'A refusal creates nothing: ' + RequestText);
    end;

    local procedure CreateOrder(IsShipment: Boolean; var Location: Record Location; var Item: Record Item): Code[20]
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
    begin
        if Location.Code = '' then
            if IsShipment then
                ShipmentHelper.SetupLocationAndItem(Location, Item, 0)
            else
                ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        if IsShipment then begin
            ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
            exit(SalesHeader."No.");
        end;
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        exit(PurchaseHeader."No.");
    end;

    local procedure MessageTypeOf(IsShipment: Boolean): Enum "Message Type ori"
    begin
        if IsShipment then
            exit("Message Type ori"::"Warehouse.Shipment.Create");
        exit("Message Type ori"::"Warehouse.Receipt.Create");
    end;

    local procedure SourceEntry(IsShipment: Boolean; DocumentNo: Code[20]): Text
    var
        Kind: Text;
    begin
        if IsShipment then
            Kind := 'SalesOrder'
        else
            Kind := 'PurchaseOrder';
        exit('{"sourceType":"' + Kind + '","documentNo":"' + DocumentNo + '"}');
    end;

    local procedure Request(IsShipment: Boolean; DocumentNo: Code[20]): Text
    begin
        exit('{"sourceDocuments":[' + SourceEntry(IsShipment, DocumentNo) + ']}');
    end;

    local procedure Create(IsShipment: Boolean; RequestText: Text) Response: JsonObject
    begin
        ReceiptHelper.RunMessage(MessageTypeOf(IsShipment), '', RequestText, Response);
        Assert.AreEqual('Success', TextOf(Response, 'status'), TextOf(Response, 'error'));
    end;

    local procedure Value(Response: JsonObject; IsShipment: Boolean; Index: Integer; KeyName: Text): Text
    var
        Token: JsonToken;
        Entry: JsonToken;
    begin
        if IsShipment then
            Response.Get('shipments', Token)
        else
            Response.Get('receipts', Token);
        Token.AsArray().Get(Index, Entry);
        Assert.IsTrue(Entry.AsObject().Contains(KeyName), KeyName + ' is missing.');
        exit(TextOf(Entry.AsObject(), KeyName));
    end;

    local procedure Flag(Response: JsonObject; IsShipment: Boolean; Index: Integer): Boolean
    var
        Result: Boolean;
    begin
        Evaluate(Result, Value(Response, IsShipment, Index, 'alreadyExisted'), 9);
        exit(Result);
    end;

    local procedure TextOf(Source: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(KeyName, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure DocumentCount(IsShipment: Boolean): Integer
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
    begin
        if IsShipment then
            exit(ShipmentHeader.Count());
        exit(ReceiptHeader.Count());
    end;

    local procedure DocumentPostingDate(IsShipment: Boolean; DocumentNo: Text): Date
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
    begin
        if IsShipment then begin
            ShipmentHeader.Get(DocumentNo);
            exit(ShipmentHeader."Posting Date");
        end;
        ReceiptHeader.Get(DocumentNo);
        exit(ReceiptHeader."Posting Date");
    end;
}
