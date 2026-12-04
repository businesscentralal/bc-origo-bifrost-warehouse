namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Document;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Issue #137: locationCode checks routed source requests rather than sales/purchase headers.</summary>
codeunit 97037 "Whse Source Location Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";

    /// <summary>Issue #137 AC01_PurchaseBlankHeader: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC01_PurchaseBlankHeader()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckPurchase(0, 0, false, true);
    end;

    /// <summary>Issue #137 AC01_PurchaseDifferentHeader: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC01_PurchaseDifferentHeader()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckPurchase(1, 0, false, true);
    end;

    /// <summary>Issue #137 AC02_PurchaseMismatch: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC02_PurchaseMismatch()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckPurchase(0, 0, true, false);
    end;

    /// <summary>Issue #137 AC02_PurchaseMixedLocations: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC02_PurchaseMixedLocations()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckPurchase(0, 1, false, false);
    end;

    /// <summary>Issue #137 AC02_PurchaseNonRoutedLine: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC02_PurchaseNonRoutedLine()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckPurchase(0, 2, false, true);
    end;

    /// <summary>Issue #137 AC03_SalesBlankHeader: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC03_SalesBlankHeader()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckSales(false, 0, false, false, true);
    end;

    /// <summary>Issue #137 AC03_SalesDifferentHeader: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC03_SalesDifferentHeader()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckSales(false, 1, false, false, true);
    end;

    /// <summary>Issue #137 AC03_SalesMismatch: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC03_SalesMismatch()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckSales(false, 0, false, true, false);
    end;

    /// <summary>Issue #137 AC03_SalesMixedLocations: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC03_SalesMixedLocations()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckSales(false, 0, true, false, false);
    end;

    /// <summary>Issue #137 AC01_SalesReturnBlankHeader: verify the public message flow and persisted warehouse lines.</summary>
    [Test]
    procedure AC01_SalesReturnBlankHeader()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckSales(true, 0, false, false, true);
    end;

    /// <summary>AC01: a non-routed header and line do not hide the actual routed purchase line.</summary>
    [Test]
    procedure AC01_PurchaseNonRoutedHeader()
    begin
        // Issue #137 | Time: WorkDate only through BC libraries | Risk: isolated demo fixtures.
        CheckPurchase(1, 2, false, true);
    end;

    local procedure CheckPurchase(HeaderMode: Integer; ExtraLineMode: Integer; WrongFilter: Boolean; ExpectSuccess: Boolean)
    var
        Location: Record Location;
        OtherLocation: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Warehouse Receipt Line";
        ReleasePurchase: Codeunit "Release Purchase Document";
        Response: JsonObject;
        FilterCode: Code[10];
    begin
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        LibraryWarehouse.CreateLocationWMS(OtherLocation, false, false, false, ExtraLineMode <> 2, false);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        if HeaderMode = 1 then begin
            PurchaseHeader.Validate("Location Code", OtherLocation.Code);
            PurchaseHeader.Modify(true);
        end;
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 5);
        PurchaseLine.Validate("Location Code", Location.Code);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        if ExtraLineMode <> 0 then begin
            LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 2);
            PurchaseLine.Validate("Location Code", OtherLocation.Code);
            PurchaseLine.Validate("Direct Unit Cost", 100);
            PurchaseLine.Modify(true);
        end;
        ReleasePurchase.Run(PurchaseHeader);
        FilterCode := Location.Code;
        if WrongFilter then
            FilterCode := OtherLocation.Code;
        Send("Message Type ori"::"Warehouse.Receipt.Create", 'PurchaseOrder', PurchaseHeader."No.", FilterCode, Response);
        AssertStatus(Response, ExpectSuccess);
        ReceiptLine.SetRange("Source Type", Database::"Purchase Line");
        ReceiptLine.SetRange("Source Subtype", PurchaseHeader."Document Type".AsInteger());
        ReceiptLine.SetRange("Source No.", PurchaseHeader."No.");
        if ExpectSuccess then begin
            Assert.AreEqual(1, ReceiptLine.Count(), 'Only the routed purchase line is received.');
            ReceiptLine.FindFirst();
            Assert.AreEqual(Location.Code, ReceiptLine."Location Code", 'The source line location must be preserved.');
            Assert.AreEqual(5, ReceiptLine.Quantity, 'The source quantity must be preserved.');
        end else
            Assert.IsTrue(ReceiptLine.IsEmpty(), 'A mismatch must be refused before any receipt lines are created.');
    end;

    local procedure CheckSales(IsReturn: Boolean; HeaderMode: Integer; MixedLocations: Boolean; WrongFilter: Boolean; ExpectSuccess: Boolean)
    var
        Location: Record Location;
        OtherLocation: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReceiptLine: Record "Warehouse Receipt Line";
        ShipmentLine: Record "Warehouse Shipment Line";
        ReleaseSales: Codeunit "Release Sales Document";
        Response: JsonObject;
        FilterCode: Code[10];
    begin
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        if not IsReturn then begin
            Location.Validate("Require Receive", false);
            Location.Validate("Require Shipment", true);
            Location.Modify(true);
        end;
        LibraryWarehouse.CreateLocationWMS(OtherLocation, false, false, false, IsReturn, not IsReturn);
        if IsReturn then
            LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Return Order", '')
        else
            LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        if HeaderMode = 1 then begin
            SalesHeader.Validate("Location Code", OtherLocation.Code);
            SalesHeader.Modify(true);
        end;
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 5);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        if MixedLocations then begin
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 2);
            SalesLine.Validate("Location Code", OtherLocation.Code);
            SalesLine.Validate("Unit Price", 100);
            SalesLine.Modify(true);
        end;
        ReleaseSales.Run(SalesHeader);
        FilterCode := Location.Code;
        if WrongFilter then
            FilterCode := OtherLocation.Code;
        if IsReturn then
            Send("Message Type ori"::"Warehouse.Receipt.Create", 'SalesReturnOrder', SalesHeader."No.", FilterCode, Response)
        else
            Send("Message Type ori"::"Warehouse.Shipment.Create", 'SalesOrder', SalesHeader."No.", FilterCode, Response);
        AssertStatus(Response, ExpectSuccess);
        if IsReturn then begin
            ReceiptLine.SetRange("Source Type", Database::"Sales Line");
            ReceiptLine.SetRange("Source Subtype", SalesHeader."Document Type".AsInteger());
            ReceiptLine.SetRange("Source No.", SalesHeader."No.");
            Assert.AreEqual(1, ReceiptLine.Count(), 'The return line must create one receipt line.');
            ReceiptLine.FindFirst();
            Assert.AreEqual(Location.Code, ReceiptLine."Location Code", 'Return line location is preserved.');
        end else begin
            ShipmentLine.SetRange("Source Type", Database::"Sales Line");
            ShipmentLine.SetRange("Source Subtype", SalesHeader."Document Type".AsInteger());
            ShipmentLine.SetRange("Source No.", SalesHeader."No.");
            if ExpectSuccess then begin
                Assert.AreEqual(1, ShipmentLine.Count(), 'One shipment line must be created.');
                ShipmentLine.FindFirst();
                Assert.AreEqual(Location.Code, ShipmentLine."Location Code", 'Sales line location is preserved.');
            end else
                Assert.IsTrue(ShipmentLine.IsEmpty(), 'A mismatch must be refused before any shipment lines are created.');
        end;
    end;

    local procedure Send(MessageType: Enum "Message Type ori"; SourceType: Text; DocumentNo: Code[20]; LocationCode: Code[10]; var Response: JsonObject)
    begin
        Assert.IsTrue(ShipmentHelper.RunMessage(MessageType, '', '{"sourceDocuments":[{"sourceType":"' + SourceType + '","documentNo":"' + DocumentNo + '"}],"locationCode":"' + LocationCode + '"}', Response), 'Public dispatcher must return JSON.');
    end;

    local procedure AssertStatus(Response: JsonObject; ExpectSuccess: Boolean)
    var
        Token: JsonToken;
        ResponseText: Text;
    begin
        Response.WriteTo(ResponseText);
        Assert.IsTrue(Response.Get('status', Token), ResponseText);
        if ExpectSuccess then
            Assert.AreEqual('Success', Token.AsValue().AsText(), ResponseText)
        else
            Assert.AreEqual('Error', Token.AsValue().AsText(), ResponseText);
    end;
}
