namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests Warehouse.InventoryPutAway.Create through the public dispatcher and the permission denial path.
/// </summary>
codeunit 97087 "Whse InvtPut Create Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        NotReleasedNextStepTxt: Label 'Release the document first, or post it directly.', Locked = true;
        ReceiptNextStepTxt: Label 'Use Warehouse.Receipt.Create and Warehouse.Putaway.Create instead.', Locked = true;
        ExistsNextStepTxt: Label 'Use Warehouse.InventoryPutAway.Post for the existing inventory put-away.', Locked = true;

    /// <summary>A released purchase order at a require-put-away location returns one inventory put-away.</summary>
    [Test]
    procedure Create_ReleasedPurchaseOrder_CreatesPutAway()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
        PutawayJson: JsonObject;
    begin
        PreparePurchaseOrder(Location, Item, PurchaseHeader, true, true, false);

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreEqual('Purchase Order', TextValue(ResponseJson, 'sourceDocument'), 'The source document should be returned.');
        Assert.AreEqual(PurchaseHeader."No.", TextValue(ResponseJson, 'sourceNo'), 'The source number should be returned.');
        Assert.AreEqual(1, IntegerValue(ResponseJson, 'putawayCount'), 'One inventory put-away should be created.');
        PutawayJson := FirstPutaway(ResponseJson);
        Assert.AreEqual(Item."No.", TextValue(FirstLine(PutawayJson), 'itemNo'), 'The put-away line should name the item.');
        Assert.AreEqual('PUT', TextValue(FirstLine(PutawayJson), 'binCode'), 'The put-away line should suggest the purchase bin.');
        Assert.IsFalse(ResponseJson.Contains('warnings'), 'A put-away that covers the order has no warning.');
        Assert.IsTrue(ActivityHeader.Get(ActivityHeader.Type::"Invt. Put-away", CopyStr(TextValue(PutawayJson, 'putawayNo'), 1, MaxStrLen(ActivityHeader."No."))), 'The inventory put-away should exist.');
    end;

    /// <summary>An unreleased purchase order is refused and writes nothing.</summary>
    [Test]
    procedure Create_UnreleasedPurchaseOrder_IsRefused()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ResponseJson: JsonObject;
    begin
        PreparePurchaseOrder(Location, Item, PurchaseHeader, false, true, false);

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);

        Assert.AreEqual('PreconditionFailed', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(NotReleasedNextStepTxt, TextValue(ResponseJson, 'nextStep'), 'The next step should name release or direct post.');
        Assert.AreEqual(0, CountPutaways(PurchaseHeader."No."), 'An unreleased order must not get an inventory put-away.');
    end;

    /// <summary>A location that requires a warehouse receipt is refused and writes nothing.</summary>
    [Test]
    procedure Create_RequireReceiptLocation_IsRefused()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ResponseJson: JsonObject;
    begin
        PreparePurchaseOrder(Location, Item, PurchaseHeader, true, true, true);

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);

        Assert.AreEqual('PreconditionFailed', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(ReceiptNextStepTxt, TextValue(ResponseJson, 'nextStep'), 'The next step should name the receipt and put-away types.');
        // #71 item 4: the refusal names the key that identified the document, not sourceDocument with the location code.
        Assert.AreEqual('sourceNo', TextValue(ResponseJson, 'parameter'), 'The refusal names sourceNo.');
        Assert.AreEqual(PurchaseHeader."No.", TextValue(ResponseJson, 'received'), 'The refusal echoes the document number.');
        Run('{"sourceDocument":"Purchase Order"}', PurchaseHeader."No.", ResponseJson);
        Assert.AreEqual('PreconditionFailed', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('subject', TextValue(ResponseJson, 'parameter'), 'Sent as the subject, the refusal names the subject.');
        Assert.AreEqual(0, CountPutaways(PurchaseHeader."No."), 'A receipt location must not get an inventory put-away.');
    end;

    /// <summary>A location that does not require put-away is refused and writes nothing.</summary>
    [Test]
    procedure Create_LocationWithoutPutAway_IsRefused()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ResponseJson: JsonObject;
    begin
        PreparePurchaseOrder(Location, Item, PurchaseHeader, true, false, false);

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);

        Assert.AreEqual('PreconditionFailed', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(NotReleasedNextStepTxt, TextValue(ResponseJson, 'nextStep'), 'The next step should name release or direct post.');
        Assert.AreEqual(0, CountPutaways(PurchaseHeader."No."), 'A location without put-away must not get an inventory put-away.');
    end;

    /// <summary>A missing source document is refused.</summary>
    [Test]
    procedure Create_MissingSourceDocument_IsRefused()
    var
        ResponseJson: JsonObject;
    begin
        Run('{"sourceNo":"106001"}', '', ResponseJson);

        Assert.AreEqual('MissingParameter', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('sourceDocument', TextValue(ResponseJson, 'parameter'), 'The error should name sourceDocument.');
    end;

    /// <summary>An unknown key is refused and writes nothing.</summary>
    [Test]
    procedure Create_UnknownKey_IsRefused()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ResponseJson: JsonObject;
    begin
        PreparePurchaseOrder(Location, Item, PurchaseHeader, true, true, false);

        Run('{"sourceDocument":"Purchase Order","sourceNo":"' + PurchaseHeader."No." + '","note":"nope"}', '', ResponseJson);

        Assert.AreEqual('UnknownParameter', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('note', TextValue(ResponseJson, 'parameter'), 'The error should name the unknown key.');
        Assert.AreEqual(0, CountPutaways(PurchaseHeader."No."), 'An unknown key must not create an inventory put-away.');
    end;

    /// <summary>A source document sent as a number is refused.</summary>
    [Test]
    procedure Create_WrongSourceDocumentType_IsRefused()
    var
        ResponseJson: JsonObject;
    begin
        Run('{"sourceDocument":1,"sourceNo":"106001"}', '', ResponseJson);

        Assert.AreEqual('InvalidParameterFormat', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('sourceDocument', TextValue(ResponseJson, 'parameter'), 'The error should name sourceDocument.');
    end;

    /// <summary>An unknown document number is refused.</summary>
    [Test]
    procedure Create_UnknownSourceNo_IsRefused()
    var
        ResponseJson: JsonObject;
    begin
        Run('{"sourceDocument":"Purchase Order","sourceNo":"MISSING-PO"}', '', ResponseJson);

        Assert.AreEqual('RecordNotFound', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('sourceNo', TextValue(ResponseJson, 'parameter'), 'The error should name sourceNo.');
    end;

    /// <summary>A number and a different SystemId are refused and write nothing.</summary>
    [Test]
    procedure Create_ConflictingIdentifiers_IsRefused()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ResponseJson: JsonObject;
    begin
        PreparePurchaseOrder(Location, Item, PurchaseHeader, true, true, false);

        Run('{"sourceDocument":"Purchase Order","sourceNo":"' + PurchaseHeader."No." + '","systemId":"00000000-0000-0000-0000-000000000099"}', '', ResponseJson);

        Assert.AreEqual('ConflictingIdentifiers', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(0, CountPutaways(PurchaseHeader."No."), 'Conflicting identifiers must not create an inventory put-away.');
    end;

    /// <summary>A second create returns the open inventory put-away and a warning.</summary>
    [Test]
    procedure Create_ExistingPutAway_ReturnsItWithWarning()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ResponseJson: JsonObject;
        FirstNo: Text;
    begin
        PreparePurchaseOrder(Location, Item, PurchaseHeader, true, true, false);
        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        FirstNo := TextValue(FirstPutaway(ResponseJson), 'putawayNo');

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreEqual(FirstNo, TextValue(FirstPutaway(ResponseJson), 'putawayNo'), 'The existing put-away should be returned.');
        Assert.AreEqual('PreconditionFailed', TextValue(FirstWarning(ResponseJson), 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(ExistsNextStepTxt, TextValue(FirstWarning(ResponseJson), 'nextStep'), 'The warning should name inventory put-away post.');
        Assert.AreEqual(1, CountPutaways(PurchaseHeader."No."), 'A second create must not add another inventory put-away.');
    end;

    /// <summary>Create is disabled and returns PermissionDenied without activity write permission.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Create_WithoutPermission_ReturnsPermissionDenied()
    var
        TempArgument: Record "Message Argument ori" temporary;
        CreateImpl: Codeunit "Whse InvtPut Create Impl ori";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        MessageTypeInterface: Interface "Msg Interface ori";
        ResponseJson: JsonObject;
    begin
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse NoRead Test ori');
        LibraryLowerPermissions.AddPermissionSet('Whse Gate Test ori');
        MessageTypeInterface := Enum::"Message Type ori"::"Warehouse.InventoryPutAway.Create";
        Assert.IsFalse(MessageTypeInterface.IsEnabled(), 'Create must be disabled without activity write permission.');

        TempArgument.Init();
        TempArgument.Version := "Message Version ori"::"1.0";
        TempArgument.Insert(true);
        CreateImpl.ExecuteBifrostTask(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('PermissionDenied', TextValue(ResponseJson, 'code'), 'The denial must use PermissionDenied.');
        ContractAssert.AssertPermissionNextSteps(MessageTypeInterface, 'Ask an administrator to give you a permission set with these rights.', 'Biddu stjórnanda um að úthluta þér heimildasetti með þessum heimildum.');
    end;

    /// <summary>A line without a default bin is left out and named in one warning, in English and Icelandic (#184).</summary>
    [Test]
    procedure Create_LineWithoutDefaultBin_WarnsInBothLanguages()
    begin
        VerifyLeftOutWarning(1033);
        VerifyLeftOutWarning(1039);
    end;

    /// <summary>When no line has a bin the refusal names the item and Warehouse.DefaultBin.Set, in English and Icelandic (#184).</summary>
    [Test]
    procedure Create_NoLineHasBin_RefusalNamesDefaultBin()
    begin
        VerifyNoBinRefusal(1033);
        VerifyNoBinRefusal(1039);
    end;

    /// <summary>Always Create Put-away Line keeps the line on the put-away, so there is no warning (#184).</summary>
    [Test]
    procedure Create_AlwaysCreatePutAwayLine_NoWarning()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ResponseJson: JsonObject;
    begin
        PrepareBinPurchase(Location, Item, PurchaseHeader, false, true);

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreEqual(1, IntegerValue(FirstPutaway(ResponseJson), 'lineCount'), ResponseText(ResponseJson));
        Assert.IsFalse(ResponseJson.Contains('warnings'), ResponseText(ResponseJson));
    end;

    /// <summary>A line with no quantity to receive is not reported as left out (#184).</summary>
    [Test]
    procedure Create_LineWithNothingToReceive_NoWarning()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ResponseJson: JsonObject;
    begin
        PrepareBinPurchase(Location, Item, PurchaseHeader, true, false);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.Validate("Qty. to Receive", 0);
        PurchaseLine.Modify(true);

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.IsFalse(ResponseJson.Contains('warnings'), ResponseText(ResponseJson));
    end;

    /// <summary>A returned put-away also names the lines it does not cover; a default bin set later is not named as the cause (#184).</summary>
    [Test]
    procedure Create_ExistingPartialPutAway_WarnsForLeftOutLine()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        Bin: Record Bin;
        BinContent: Record "Bin Content";
        ResponseJson: JsonObject;
        Warning: JsonObject;
    begin
        PrepareBinPurchase(Location, Item, PurchaseHeader, true, false);
        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);
        Assert.AreEqual(1, IntegerValue(ResponseJson, 'putawayCount'), ResponseText(ResponseJson));

        Run(PurchaseRequest(PurchaseHeader."No."), '', ResponseJson);
        Assert.AreEqual(2, WarningCount(ResponseJson), ResponseText(ResponseJson));
        Assert.AreEqual(ExistsNextStepTxt, TextValue(FirstWarning(ResponseJson), 'nextStep'), ResponseText(ResponseJson));
        Warning := WarningAt(ResponseJson, 1);
        Assert.IsTrue(TextValue(Warning, 'message').Contains(Item."No."), ResponseText(ResponseJson));
        Assert.IsTrue(TextValue(Warning, 'nextStep').Contains('Warehouse.DefaultBin.Set'), ResponseText(ResponseJson));

        Bin.Get(Location.Code, 'PUT');
        LibraryWarehouse.CreateBinContent(BinContent, Location.Code, '', Bin.Code, Item."No.", '', Item."Base Unit of Measure");
        BinContent.Validate(Fixed, true);
        BinContent.Validate(Default, true);
        BinContent.Modify(true);

        VerifyLeftOutWithoutCause(1033, PurchaseHeader."No.", Item."No.");
        VerifyLeftOutWithoutCause(1039, PurchaseHeader."No.", Item."No.");
    end;

    /// <summary>A sales return order line without a default bin is named in a warning (#184).</summary>
    [Test]
    procedure Create_SalesReturnLineWithoutBin_Warns()
    var
        Location: Record Location;
        Item: Record Item;
        SecondItem: Record Item;
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Bin: Record Bin;
        LibrarySales: Codeunit "Library - Sales";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        ResponseJson: JsonObject;
    begin
        PrepareBinLocation(Location, Bin, false);
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItem(SecondItem);
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Return Order", Customer."No.");
        SalesHeader.Validate("Location Code", Location.Code);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 2);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Validate("Bin Code", Bin.Code);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, SecondItem."No.", 3);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Modify(true);
        ReleaseSalesDocument.Run(SalesHeader);

        Run('{"sourceDocument":"Sales Return Order","sourceNo":"' + SalesHeader."No." + '"}', '', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreEqual(1, IntegerValue(FirstPutaway(ResponseJson), 'lineCount'), ResponseText(ResponseJson));
        Assert.AreEqual(1, WarningCount(ResponseJson), ResponseText(ResponseJson));
        Assert.IsTrue(TextValue(FirstWarning(ResponseJson), 'message').Contains(SecondItem."No."), ResponseText(ResponseJson));
        Assert.IsTrue(TextValue(FirstWarning(ResponseJson), 'nextStep').Contains('Warehouse.DefaultBin.Set'), ResponseText(ResponseJson));
    end;

    /// <summary>A shipped transfer line without a default bin at the receiving location is named in a warning (#184).</summary>
    [Test]
    procedure Create_TransferLineWithoutBin_Warns()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransit: Record Location;
        Item: Record Item;
        SecondItem: Record Item;
        Bin: Record Bin;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Helper: Codeunit "Whse Receipt Test Helper ori";
        ResponseJson: JsonObject;
    begin
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateInTransitLocation(InTransit);
        PrepareBinLocation(ToLocation, Bin, false);
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItem(SecondItem);
        Helper.CreatePositiveAdjustment(Item."No.", FromLocation.Code, 2);
        Helper.CreatePositiveAdjustment(SecondItem."No.", FromLocation.Code, 3);
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocation.Code, ToLocation.Code, InTransit.Code);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 2);
        TransferLine.Validate("Transfer-To Bin Code", Bin.Code);
        TransferLine.Modify(true);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, SecondItem."No.", 3);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);

        Run('{"sourceDocument":"Inbound Transfer","sourceNo":"' + TransferHeader."No." + '"}', '', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreEqual(1, IntegerValue(FirstPutaway(ResponseJson), 'lineCount'), ResponseText(ResponseJson));
        Assert.AreEqual(1, WarningCount(ResponseJson), ResponseText(ResponseJson));
        Assert.IsTrue(TextValue(FirstWarning(ResponseJson), 'message').Contains(SecondItem."No."), ResponseText(ResponseJson));
        Assert.IsTrue(TextValue(FirstWarning(ResponseJson), 'nextStep').Contains('Warehouse.DefaultBin.Set'), ResponseText(ResponseJson));
    end;

    local procedure VerifyLeftOutWithoutCause(LanguageId: Integer; SourceNo: Code[20]; ItemNo: Code[20])
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
        ResponseJson: JsonObject;
        Warning: JsonObject;
        LeftOutTxt: Label 'Line %1 is not on the inventory put-away: item %2, quantity %3.', Comment = '%1 = source line number, %2 = item number, %3 = quantity', Locked = true;
        LeftOutIsTxt: Label 'Lína %1 er ekki á birgðafráganginum: vara %2, magn %3.', Comment = '%1 = source line number, %2 = item number, %3 = quantity', Locked = true;
        LeftOutNextStepTxt: Label 'Check the line on the source document. Then post this put-away and send Warehouse.InventoryPutAway.Create again for the rest.', Locked = true;
        LeftOutNextStepIsTxt: Label 'Athugaðu línuna á upprunaskjalinu. Bókaðu svo þennan frágang og sendu Warehouse.InventoryPutAway.Create aftur fyrir það sem eftir er.', Locked = true;
    begin
        Assert.IsTrue(Helper.RunMessageInLanguage(Enum::"Message Type ori"::"Warehouse.InventoryPutAway.Create", '', PurchaseRequest(SourceNo), ResponseJson, LanguageId), 'The response should be JSON.');

        Assert.AreEqual(2, WarningCount(ResponseJson), ResponseText(ResponseJson));
        Warning := WarningAt(ResponseJson, 1);
        Assert.AreEqual(StrSubstNo(InLanguage(LanguageId, LeftOutTxt, LeftOutIsTxt), 20000, ItemNo, 7), TextValue(Warning, 'message'), 'The warning names the line, item and quantity, and no cause.');
        Assert.AreEqual(InLanguage(LanguageId, LeftOutNextStepTxt, LeftOutNextStepIsTxt), TextValue(Warning, 'nextStep'), 'A line that has a default bin must not name it as the cause.');
    end;

    local procedure InLanguage(LanguageId: Integer; EnglishText: Text; IcelandicText: Text): Text
    begin
        if LanguageId = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    local procedure VerifyLeftOutWarning(LanguageId: Integer)
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        Helper: Codeunit "Whse Receipt Test Helper ori";
        ResponseJson: JsonObject;
        Warning: JsonObject;
        NoBinTxt: Label 'Line %1 was left out of the inventory put-away: item %2, quantity %3, has no default bin at location %4.', Comment = '%1 = source line number, %2 = item number, %3 = quantity, %4 = location', Locked = true;
        NoBinIsTxt: Label 'Línu %1 var sleppt úr birgðafráganginum: vara %2, magn %3, er ekki með sjálfgefið hólf á staðsetningu %4.', Comment = '%1 = source line number, %2 = item number, %3 = quantity, %4 = location', Locked = true;
        NoBinNextStepTxt: Label 'Set a default bin with Warehouse.DefaultBin.Set, or turn on Always Create Put-away Line on location %1. Then post this put-away and send Warehouse.InventoryPutAway.Create again for the rest.', Comment = '%1 = location', Locked = true;
        NoBinNextStepIsTxt: Label 'Stilltu sjálfgefið hólf með Warehouse.DefaultBin.Set, eða kveiktu á Always Create Put-away Line á staðsetningu %1. Bókaðu svo þennan frágang og sendu Warehouse.InventoryPutAway.Create aftur fyrir það sem eftir er.', Comment = '%1 = location', Locked = true;
    begin
        PrepareBinPurchase(Location, Item, PurchaseHeader, true, false);

        Assert.IsTrue(Helper.RunMessageInLanguage(Enum::"Message Type ori"::"Warehouse.InventoryPutAway.Create", '', PurchaseRequest(PurchaseHeader."No."), ResponseJson, LanguageId), 'The response should be JSON.');

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreEqual(1, IntegerValue(FirstPutaway(ResponseJson), 'lineCount'), ResponseText(ResponseJson));
        Assert.AreEqual(1, WarningCount(ResponseJson), ResponseText(ResponseJson));
        Warning := FirstWarning(ResponseJson);
        Assert.AreEqual('PreconditionFailed', TextValue(Warning, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual('sourceNo', TextValue(Warning, 'parameter'), ResponseText(ResponseJson));
        Assert.AreEqual(StrSubstNo(InLanguage(LanguageId, NoBinTxt, NoBinIsTxt), 20000, Item."No.", 7, Location.Code), TextValue(Warning, 'message'), 'The warning names the line, item, quantity and location in the language of the call.');
        Assert.AreEqual(StrSubstNo(InLanguage(LanguageId, NoBinNextStepTxt, NoBinNextStepIsTxt), Location.Code), TextValue(Warning, 'nextStep'), 'The next step names the default bin and the location in the language of the call.');
    end;

    local procedure VerifyNoBinRefusal(LanguageId: Integer)
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        Helper: Codeunit "Whse Receipt Test Helper ori";
        ResponseJson: JsonObject;
        RefusalTxt: Label 'No inventory put-away was created: there is no default bin for item %1 at location %2 (line %3, quantity %4).', Comment = '%1 = item number, %2 = location, %3 = source line number, %4 = quantity', Locked = true;
        RefusalIsTxt: Label 'Enginn birgðafrágangur var stofnaður: sjálfgefið hólf vantar fyrir vöru %1 á staðsetningu %2 (lína %3, magn %4).', Comment = '%1 = item number, %2 = location, %3 = source line number, %4 = quantity', Locked = true;
        RefusalNextStepTxt: Label 'Set a default bin with Warehouse.DefaultBin.Set, or turn on Always Create Put-away Line on location %1, then send the request again.', Comment = '%1 = location', Locked = true;
        RefusalNextStepIsTxt: Label 'Stilltu sjálfgefið hólf með Warehouse.DefaultBin.Set, eða kveiktu á Always Create Put-away Line á staðsetningu %1, og sendu svo beiðnina aftur.', Comment = '%1 = location', Locked = true;
    begin
        PrepareBinPurchase(Location, Item, PurchaseHeader, false, false);

        Assert.IsTrue(Helper.RunMessageInLanguage(Enum::"Message Type ori"::"Warehouse.InventoryPutAway.Create", '', PurchaseRequest(PurchaseHeader."No."), ResponseJson, LanguageId), 'The response should be JSON.');

        Assert.AreEqual('PreconditionFailed', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(StrSubstNo(InLanguage(LanguageId, RefusalTxt, RefusalIsTxt), Item."No.", Location.Code, 10000, 7), TextValue(ResponseJson, 'error'), 'The refusal names the item, location, line and quantity in the language of the call.');
        Assert.AreEqual(StrSubstNo(InLanguage(LanguageId, RefusalNextStepTxt, RefusalNextStepIsTxt), Location.Code), TextValue(ResponseJson, 'nextStep'), 'The next step names the default bin and the location in the language of the call.');
        Assert.AreEqual(0, CountPutaways(PurchaseHeader."No."), 'A refused call creates no put-away.');
    end;

    local procedure PrepareBinLocation(var Location: Record Location; var Bin: Record Bin; AlwaysCreate: Boolean)
    var
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
    begin
        LibraryWarehouse.CreateLocationWMS(Location, true, true, false, false, false);
        Location.Validate("Always Create Put-away Line", AlwaysCreate);
        Location.Modify(true);
        LibraryWarehouse.CreateBin(Bin, Location.Code, 'PUT', '', '');
        EnsureInventoryPutAwayNos();
        ShipmentHelper.RegisterCurrentUserAsWarehouseEmployee(Location.Code);
    end;

    /// <summary>Releases a purchase order. FirstLineHasBin adds a 1-piece line with bin PUT before the 7-piece line of Item, which has no bin.</summary>
    local procedure PrepareBinPurchase(var Location: Record Location; var Item: Record Item; var PurchaseHeader: Record "Purchase Header"; FirstLineHasBin: Boolean; AlwaysCreate: Boolean)
    var
        FirstItem: Record Item;
        Vendor: Record Vendor;
        PurchaseLine: Record "Purchase Line";
        Bin: Record Bin;
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
    begin
        PrepareBinLocation(Location, Bin, AlwaysCreate);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        PurchaseHeader.Validate("Location Code", Location.Code);
        PurchaseHeader.Modify(true);
        if FirstLineHasBin then begin
            LibraryInventory.CreateItem(FirstItem);
            LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, FirstItem."No.", 1);
            PurchaseLine.Validate("Location Code", Location.Code);
            PurchaseLine.Validate("Bin Code", Bin.Code);
            PurchaseLine.Modify(true);
        end;
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 7);
        PurchaseLine.Validate("Location Code", Location.Code);
        PurchaseLine.Modify(true);
        ReleasePurchaseDocument.Run(PurchaseHeader);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, PurchaseHeader."No.");
    end;

    local procedure WarningCount(ResponseJson: JsonObject): Integer
    var
        Token: JsonToken;
    begin
        if not ResponseJson.Get('warnings', Token) then
            exit(0);
        exit(Token.AsArray().Count());
    end;

    local procedure WarningAt(ResponseJson: JsonObject; Index: Integer): JsonObject
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(ResponseJson.Get('warnings', Token), ResponseText(ResponseJson));
        Token.AsArray().Get(Index, Token);
        exit(Token.AsObject());
    end;

    local procedure PreparePurchaseOrder(var Location: Record Location; var Item: Record Item; var PurchaseHeader: Record "Purchase Header"; ReleaseDocument: Boolean; RequirePutAway: Boolean; RequireReceive: Boolean)
    var
        Vendor: Record Vendor;
        PurchaseLine: Record "Purchase Line";
        Bin: Record Bin;
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
        BinMandatory: Boolean;
    begin
        BinMandatory := RequirePutAway and not RequireReceive;
        LibraryWarehouse.CreateLocationWMS(Location, BinMandatory, RequirePutAway, false, RequireReceive, false);
        EnsureInventoryPutAwayNos();
        ShipmentHelper.RegisterCurrentUserAsWarehouseEmployee(Location.Code);
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        PurchaseHeader.Validate("Location Code", Location.Code);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine.Validate("Location Code", Location.Code);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        if BinMandatory then begin
            LibraryWarehouse.CreateBin(Bin, Location.Code, 'PUT', '', '');
            PurchaseLine.Validate("Bin Code", Bin.Code);
        end;
        PurchaseLine.Modify(true);
        if not ReleaseDocument then
            exit;
        ReleasePurchaseDocument.Run(PurchaseHeader);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, PurchaseHeader."No.");
    end;

    local procedure EnsureInventoryPutAwayNos()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        InventorySetup.Get();
        if InventorySetup."Inventory Put-away Nos." = '' then
            InventorySetup.Validate("Inventory Put-away Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        if InventorySetup."Posted Invt. Put-away Nos." = '' then
            InventorySetup.Validate("Posted Invt. Put-away Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        InventorySetup.Modify(true);
    end;

    local procedure PurchaseRequest(SourceNo: Code[20]): Text
    begin
        exit('{"sourceDocument":"Purchase Order","sourceNo":"' + SourceNo + '"}');
    end;

    local procedure CountPutaways(SourceNo: Code[20]): Integer
    var
        ActivityHeader: Record "Warehouse Activity Header";
    begin
        ActivityHeader.SetRange(Type, ActivityHeader.Type::"Invt. Put-away");
        ActivityHeader.SetRange("Source No.", SourceNo);
        exit(ActivityHeader.Count());
    end;

    local procedure Run(RequestText: Text; Subject: Text; var ResponseJson: JsonObject)
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
    begin
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.InventoryPutAway.Create", Subject, RequestText, ResponseJson), 'The response should be JSON.');
    end;

    local procedure FirstPutaway(ResponseJson: JsonObject): JsonObject
    var
        Token: JsonToken;
        Putaways: JsonArray;
    begin
        Assert.IsTrue(ResponseJson.Get('putaways', Token), 'The response should list put-aways.');
        Putaways := Token.AsArray();
        Putaways.Get(0, Token);
        exit(Token.AsObject());
    end;

    local procedure FirstLine(PutawayJson: JsonObject): JsonObject
    var
        Token: JsonToken;
        Lines: JsonArray;
    begin
        Assert.IsTrue(PutawayJson.Get('lines', Token), 'The put-away should list lines.');
        Lines := Token.AsArray();
        Lines.Get(0, Token);
        exit(Token.AsObject());
    end;

    local procedure FirstWarning(ResponseJson: JsonObject): JsonObject
    var
        Token: JsonToken;
        Warnings: JsonArray;
    begin
        Assert.IsTrue(ResponseJson.Get('warnings', Token), 'The response should list warnings.');
        Warnings := Token.AsArray();
        Warnings.Get(0, Token);
        exit(Token.AsObject());
    end;

    local procedure ResponseText(ResponseJson: JsonObject): Text
    var
        Written: Text;
    begin
        ResponseJson.WriteTo(Written);
        exit(Written);
    end;

    local procedure TextValue(Parent: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure IntegerValue(Parent: JsonObject; Name: Text): Integer
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit(-1);
        if not Token.IsValue() then
            exit(-1);
        exit(Token.AsValue().AsInteger());
    end;
}
