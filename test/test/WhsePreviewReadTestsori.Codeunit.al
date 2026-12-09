namespace Origo.Bifrost.Warehouse.Test;

using Origo.Bifrost;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using System.TestLibraries.Utilities;

/// <summary>Story #147: posting previews are chargeable outbound reads in both dispatcher languages.</summary>
codeunit 97039 "Whse Preview Read Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";

    /// <summary>Both public help endpoints catalogue previews as Outbound; detail retains read effect and charging.</summary>
    [Test]
    procedure AC1_HelpCataloguesEnglishAndIcelandic()
    begin
        AssertCatalogue('Warehouse.Receipt.PreviewPost', 1033);
        AssertCatalogue('Warehouse.Receipt.PreviewPost', 1039);
        AssertCatalogue('Warehouse.Shipment.PreviewPost', 1033);
        AssertCatalogue('Warehouse.Shipment.PreviewPost', 1039);
    end;

    /// <summary>A postable receipt previews through the dispatcher in both languages without consuming or posting it.</summary>
    [Test]
    procedure AC2_ReceiptReadDoesNotPersist()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        Header: Record "Warehouse Receipt Header";
        Line: Record "Warehouse Receipt Line";
        PostedHeader: Record "Posted Whse. Receipt Header";
        ItemEntry: Record "Item Ledger Entry";
        Response: JsonObject;
        PostedCount: Integer;
        ItemEntryCount: Integer;
        QuantityBefore: Decimal;
        LanguageId: Integer;
    begin
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(Header, PurchaseHeader);
        Line.SetRange("No.", Header."No.");
        Line.FindFirst();
        QuantityBefore := Line."Qty. to Receive";
        PostedCount := PostedHeader.Count();
        ItemEntryCount := ItemEntry.Count();
        foreach LanguageId in Languages() do begin
            Response := Run(Enum::"Message Type ori"::"Warehouse.Receipt.PreviewPost", Header."No.", '{}', LanguageId);
            AssertPreview(Response);
            Response := Run(Enum::"Message Type ori"::"Warehouse.Receipt.PreviewPost", Header."No.", '{"lines":[{"lineNo":' + Format(Line."Line No.", 0, 9) + ',"qtyToReceive":0}]}', LanguageId);
            Assert.AreEqual('NothingToPreview', TextOf(Response, 'code'), 'Zero quantity produces no entries.');
            Assert.IsTrue(Header.Get(Header."No."), 'The receipt is still open.');
            Line.FindFirst();
            Assert.AreEqual(QuantityBefore, Line."Qty. to Receive", 'Preview must preserve receipt quantities.');
            Assert.AreEqual(PostedCount, PostedHeader.Count(), 'No posted receipt is persisted.');
            Assert.AreEqual(ItemEntryCount, ItemEntry.Count(), 'No item ledger entry is persisted.');
        end;
    end;

    /// <summary>A postable shipment previews through the dispatcher in both languages without consuming or posting it.</summary>
    [Test]
    procedure AC2_ShipmentReadDoesNotPersist()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        Header: Record "Warehouse Shipment Header";
        Line: Record "Warehouse Shipment Line";
        PostedHeader: Record "Posted Whse. Shipment Header";
        ItemEntry: Record "Item Ledger Entry";
        Response: JsonObject;
        PostedCount: Integer;
        ItemEntryCount: Integer;
        QuantityBefore: Decimal;
        LanguageId: Integer;
    begin
        ShipmentHelper.SetupLocationAndItem(Location, Item, 100);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        ShipmentHelper.CreateWhseShipmentFromSalesOrder(Header, SalesHeader);
        Line.SetRange("No.", Header."No.");
        Line.FindFirst();
        QuantityBefore := Line."Qty. to Ship";
        PostedCount := PostedHeader.Count();
        ItemEntryCount := ItemEntry.Count();
        foreach LanguageId in Languages() do begin
            Response := Run(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", Header."No.", '{}', LanguageId);
            AssertPreview(Response);
            Response := Run(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", Header."No.", '{"lines":[{"lineNo":' + Format(Line."Line No.", 0, 9) + ',"qtyToShip":0}]}', LanguageId);
            Assert.AreEqual('NothingToPreview', TextOf(Response, 'code'), 'Zero quantity produces no entries.');
            Assert.IsTrue(Header.Get(Header."No."), 'The shipment is still open.');
            Line.FindFirst();
            Assert.AreEqual(QuantityBefore, Line."Qty. to Ship", 'Preview must preserve shipment quantities.');
            Assert.AreEqual(PostedCount, PostedHeader.Count(), 'No posted shipment is persisted.');
            Assert.AreEqual(ItemEntryCount, ItemEntry.Count(), 'No item ledger entry is persisted.');
        end;
    end;

    /// <summary>Missing identifiers remain errors in the outbound read path in both languages.</summary>
    [Test]
    procedure AC3_MissingIdentifiersAreRefused()
    var
        LanguageId: Integer;
    begin
        foreach LanguageId in Languages() do begin
            Assert.AreEqual('Error', TextOf(Run(Enum::"Message Type ori"::"Warehouse.Receipt.PreviewPost", '', '{}', LanguageId), 'status'), 'Receipt identifier is required.');
            Assert.AreEqual('Error', TextOf(Run(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", '', '{}', LanguageId), 'status'), 'Shipment identifier is required.');
        end;
    end;

    local procedure AssertCatalogue(TypeName: Text; LanguageId: Integer)
    var
        Response: JsonObject;
        Row: JsonObject;
        Effect: JsonObject;
        Token: JsonToken;
    begin
        Response := Run(Enum::"Message Type ori"::"Help.MessageTypes.Get", TypeName, '{}', LanguageId);
        Row := FirstRow(Response);
        Assert.AreEqual(TypeName, TextOf(Row, 'name'), 'The selected preview is catalogued.');
        Assert.AreEqual('Outbound', TextOf(Row, 'messageDirection'), 'Catalogue direction is Outbound.');
        Response := Run(Enum::"Message Type ori"::"Help.Implementation.Get", TypeName, '{"chapters":["effect","overview"]}', LanguageId);
        Row := FirstRow(Response);
        Assert.AreEqual('Outbound', TextOf(Row, 'messageDirection'), 'Implementation direction is Outbound.');
        Row.Get('chargeable', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Feature app previews stay chargeable.');
        Row.Get('effect', Token);
        Effect := Token.AsObject();
        Assert.AreEqual('read', TextOf(Effect, 'effect'), 'Preview effect stays read.');
        Assert.IsTrue(TextOf(Row, 'overview').Contains('outbound read path'), 'Help explains the caller migration.');
    end;

    local procedure AssertPreview(Response: JsonObject)
    var
        Token: JsonToken;
    begin
        Assert.AreEqual('Success', TextOf(Response, 'status'), 'The outbound preview succeeds.');
        Response.Get('rollback', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Posting is rolled back.');
        Response.Get('entryCount', Token);
        Assert.IsTrue(Token.AsValue().AsInteger() > 0, 'The preview captures entries.');
    end;

    local procedure Run(MessageType: Enum "Message Type ori"; Subject: Text; Payload: Text; LanguageId: Integer): JsonObject
    var
        Response: JsonObject;
    begin
        Assert.IsTrue(ReceiptHelper.RunMessageInLanguage(MessageType, Subject, Payload, Response, LanguageId), 'Dispatcher returns JSON.');
        exit(Response);
    end;

    local procedure FirstRow(Response: JsonObject): JsonObject
    var
        Token: JsonToken;
        Rows: JsonArray;
    begin
        Assert.IsTrue(Response.Get('result', Token), 'Help returns result.');
        Rows := Token.AsArray();
        Assert.AreEqual(1, Rows.Count(), 'Exactly one type is selected.');
        Rows.Get(0, Token);
        exit(Token.AsObject());
    end;

    local procedure TextOf(Value: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Value.Get(PropertyName, Token), PropertyName + ' is present.');
        exit(Token.AsValue().AsText());
    end;

    local procedure Languages() Result: List of [Integer]
    begin
        Result.Add(1033);
        Result.Add(1039);
    end;
}
