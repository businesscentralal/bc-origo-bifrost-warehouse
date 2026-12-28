namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Worksheet;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// "Nothing to handle" answers PreconditionFailed with a next step that works through Bifrost (#181), in English and Icelandic.
/// </summary>
codeunit 97070 "Whse Nothing Handled Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        Helper: Codeunit "Whse Shipment Test Helper ori";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
        ContractAssert: Codeunit "Whse Contract Assert ori";

    /// <summary>Lines already on a pick: the next step reads the open pick.</summary>
    [Test]
    procedure PickCreate_LinesAlreadyOnPick_NamesActivityGet()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        WhseShipmentHeader: Record "Warehouse Shipment Header";
        ResponseJson: JsonObject;
        RequestText: Text;
    begin
        Helper.SetupPickLocationAndItem(Location, Item, 100);
        Helper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        Helper.CreateWhseShipmentFromSalesOrder(WhseShipmentHeader, SalesHeader);
        RequestText := '{"whseShipmentNo":"' + WhseShipmentHeader."No." + '"}';
        Run(Enum::"Message Type ori"::"Warehouse.Pick.Create", RequestText, 1033, ResponseJson);
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));

        Run(Enum::"Message Type ori"::"Warehouse.Pick.Create", RequestText, 1033, ResponseJson);

        AssertRefusal(ResponseJson, 'Business Central found nothing to pick for warehouse shipment ' + WhseShipmentHeader."No." + '.',
            'Read the open pick with Warehouse.Activity.Get (activityType Pick, whseDocumentNo ' + WhseShipmentHeader."No." + ').');
        ContractAssert.AssertAnswerDeclared(Enum::"Message Type ori"::"Warehouse.Pick.Create", ResponseJson);

        Run(Enum::"Message Type ori"::"Warehouse.Pick.Create", RequestText, 1039, ResponseJson);

        AssertRefusal(ResponseJson, 'Business Central fann ekkert til að tína fyrir vöruhúsaafhendingu ' + WhseShipmentHeader."No." + '.',
            'Lestu opnu tínsluna með Warehouse.Activity.Get (activityType Pick, whseDocumentNo ' + WhseShipmentHeader."No." + ').');
    end;

    /// <summary>No stock and no pick: the next step reads the availability.</summary>
    [Test]
    procedure PickCreate_NoStock_NamesAvailabilityGet()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        WhseShipmentHeader: Record "Warehouse Shipment Header";
        ResponseJson: JsonObject;
        RequestText: Text;
    begin
        Helper.SetupPickLocationAndItem(Location, Item, 0);
        Helper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        Helper.CreateWhseShipmentFromSalesOrder(WhseShipmentHeader, SalesHeader);
        RequestText := '{"whseShipmentNo":"' + WhseShipmentHeader."No." + '"}';

        Run(Enum::"Message Type ori"::"Warehouse.Pick.Create", RequestText, 1033, ResponseJson);

        AssertRefusal(ResponseJson, 'Business Central found nothing to pick for warehouse shipment ' + WhseShipmentHeader."No." + '.',
            'Check the stock of the items with Warehouse.Availability.Get (locationCode, itemNo).');
        ContractAssert.AssertAnswerDeclared(Enum::"Message Type ori"::"Warehouse.Pick.Create", ResponseJson);

        Run(Enum::"Message Type ori"::"Warehouse.Pick.Create", RequestText, 1039, ResponseJson);

        AssertRefusal(ResponseJson, 'Business Central fann ekkert til að tína fyrir vöruhúsaafhendingu ' + WhseShipmentHeader."No." + '.',
            'Athugaðu birgðir varanna með Warehouse.Availability.Get (locationCode, itemNo).');
    end;

    /// <summary>The whole bin content is already on a movement: the next step reads the bin content.</summary>
    [Test]
    procedure MovementCreate_NothingToMove_NamesBinContentGet()
    var
        Location: Record Location;
        Item: Record Item;
        Zone: Record Zone;
        FromBin: Record Bin;
        ToBin: Record Bin;
        ResponseJson: JsonObject;
        RequestText: Text;
    begin
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        EnsureDefaultEmployee(Location.Code);
        EnsureMovementWorksheetTemplate();
        LibraryInventory.CreateItem(Item);
        JnlHelper.StockDirectedPickBin(Location, Item."No.", 5);
        LibraryWarehouse.FindZone(Zone, Location.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(FromBin, Location.Code, Zone.Code, 1);
        LibraryWarehouse.FindBin(ToBin, Location.Code, Zone.Code, 2);
        RequestText := '{"locationCode":"' + Location.Code + '","lines":[{"itemNo":"' + Item."No." + '","quantity":5,"fromBin":"' + FromBin.Code + '","toBin":"' + ToBin.Code + '"}]}';
        Run(Enum::"Message Type ori"::"Warehouse.Movement.Create", RequestText, 1033, ResponseJson);
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));

        Run(Enum::"Message Type ori"::"Warehouse.Movement.Create", RequestText, 1033, ResponseJson);

        AssertRefusal(ResponseJson, 'Business Central found nothing to move at location ' + Location.Code + '.',
            'Check the bin content with Warehouse.BinContent.Get (locationCode ' + Location.Code + ').');
        ContractAssert.AssertAnswerDeclared(Enum::"Message Type ori"::"Warehouse.Movement.Create", ResponseJson);

        Run(Enum::"Message Type ori"::"Warehouse.Movement.Create", RequestText, 1039, ResponseJson);

        AssertRefusal(ResponseJson, 'Business Central fann ekkert til að færa á staðsetningu ' + Location.Code + '.',
            'Athugaðu hólfainnihaldið með Warehouse.BinContent.Get (locationCode ' + Location.Code + ').');
    end;

    /// <summary>A fully registered put-away: the next step reads the registered put-away.</summary>
    [Test]
    procedure PutawayCreate_FullyPutAway_NamesRegisteredActivityGet()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        WhseReceiptHeader: Record "Warehouse Receipt Header";
        PostedWhseReceiptHeader: Record "Posted Whse. Receipt Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
        RequestText: Text;
    begin
        ReceiptHelper.SetupAutoPutawayLocationAndItem(Location, Item, 0);
        ReceiptHelper.RegisterCurrentUserAsWarehouseEmployee(Location.Code);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(WhseReceiptHeader, PurchaseHeader);
        ReceiptHelper.PostWhseReceipt(WhseReceiptHeader, PostedWhseReceiptHeader);
        Assert.IsTrue(ReceiptHelper.FindPutawayForPostedReceipt(PostedWhseReceiptHeader."No.", WarehouseActivityHeader), 'Posting should create the put-away.');
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);
        RequestText := '{"postedWhseReceiptNo":"' + PostedWhseReceiptHeader."No." + '"}';

        Run(Enum::"Message Type ori"::"Warehouse.Putaway.Create", RequestText, 1033, ResponseJson);

        AssertRefusal(ResponseJson, 'Everything on posted warehouse receipt ' + PostedWhseReceiptHeader."No." + ' is already put away.',
            'Read the registered put-away with Warehouse.RegisteredActivity.Get (activityType PutAway, sourceNo ' + PurchaseHeader."No." + ').');
        ContractAssert.AssertAnswerDeclared(Enum::"Message Type ori"::"Warehouse.Putaway.Create", ResponseJson);

        Run(Enum::"Message Type ori"::"Warehouse.Putaway.Create", RequestText, 1039, ResponseJson);

        AssertRefusal(ResponseJson, 'Öllu á bókaðri vöruhúsamóttöku ' + PostedWhseReceiptHeader."No." + ' hefur þegar verið gengið frá.',
            'Lestu skráða fráganginn með Warehouse.RegisteredActivity.Get (activityType PutAway, sourceNo ' + PurchaseHeader."No." + ').');
    end;

    local procedure Run(MessageType: Enum "Message Type ori"; RequestText: Text; LanguageId: Integer; var ResponseJson: JsonObject)
    begin
        Clear(ResponseJson);
        Assert.IsTrue(ReceiptHelper.RunMessageInLanguage(MessageType, '', RequestText, ResponseJson, LanguageId), 'The response should be JSON.');
    end;

    local procedure AssertRefusal(ResponseJson: JsonObject; ExpectedError: Text; ExpectedNextStep: Text)
    begin
        Assert.AreEqual('PreconditionFailed', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedError, TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedNextStep, TextValue(ResponseJson, 'nextStep'), ResponseText(ResponseJson));
    end;

    local procedure EnsureDefaultEmployee(LocationCode: Code[10])
    var
        WarehouseEmployee: Record "Warehouse Employee";
        UserCode: Code[50];
    begin
        UserCode := CopyStr(UserId(), 1, MaxStrLen(UserCode));
        WarehouseEmployee.SetRange("User ID", UserCode);
        WarehouseEmployee.SetRange(Default, true);
        WarehouseEmployee.ModifyAll(Default, false);
        WarehouseEmployee.Init();
        WarehouseEmployee."User ID" := UserCode;
        WarehouseEmployee."Location Code" := LocationCode;
        WarehouseEmployee.Default := true;
        WarehouseEmployee.Insert(true);
    end;

    local procedure EnsureMovementWorksheetTemplate()
    var
        WorksheetTemplate: Record "Whse. Worksheet Template";
    begin
        WorksheetTemplate.SetRange(Type, WorksheetTemplate.Type::Movement);
        if not WorksheetTemplate.IsEmpty() then
            exit;
        WorksheetTemplate.Init();
        WorksheetTemplate.Name := 'MOVEMENT';
        WorksheetTemplate.Validate(Type, WorksheetTemplate.Type::Movement);
        WorksheetTemplate.Insert(true);
    end;

    local procedure ResponseText(ResponseJson: JsonObject) Written: Text
    begin
        ResponseJson.WriteTo(Written);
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
}
