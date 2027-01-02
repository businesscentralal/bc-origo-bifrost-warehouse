namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Worksheet;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// Refusals that name the parameter and the next step, in English and Icelandic: a SystemId that is not a GUID (#230), a whole
/// number outside the range (#240), an assigned user that is no warehouse employee and an unknown worksheet (#241), text for
/// a boolean (#242) and a registration with nothing to handle (#244).
/// </summary>
codeunit 97069 "Whse Refusal Step Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        UnknownUserTok: Label 'W230NONE', Locked = true;

    /// <summary>#230: every type that looks a document up by SystemId answers a next step for all three keys.</summary>
    [Test]
    procedure SystemIdNotGuid_LookupTypes_NameNextStep()
    var
        KeyName: Text;
        Keys: List of [Text];
        MessageType: Enum "Message Type ori";
        MessageTypes: List of [Enum "Message Type ori"];
    begin
        MessageTypes.Add("Message Type ori"::"Warehouse.Activity.Get");
        MessageTypes.Add("Message Type ori"::"Warehouse.Pick.Create");
        MessageTypes.Add("Message Type ori"::"Warehouse.Pick.Register");
        MessageTypes.Add("Message Type ori"::"Warehouse.Putaway.Create");
        MessageTypes.Add("Message Type ori"::"Warehouse.Putaway.Register");
        MessageTypes.Add("Message Type ori"::"Warehouse.Receipt.Post");
        MessageTypes.Add("Message Type ori"::"Warehouse.Receipt.PreviewPost");
        MessageTypes.Add("Message Type ori"::"Warehouse.Shipment.Post");
        MessageTypes.Add("Message Type ori"::"Warehouse.Shipment.PreviewPost");
        MessageTypes.Add("Message Type ori"::"Warehouse.Shipment.Release");
        MessageTypes.Add("Message Type ori"::"Warehouse.Shipment.Reopen");
        Keys.AddRange('systemId', 'recordSystemId', 'id');
        foreach MessageType in MessageTypes do
            foreach KeyName in Keys do
                AssertGuidRefusal(MessageType, '{"' + KeyName + '":"not-a-guid"}', KeyName);
        AssertGuidRefusal("Message Type ori"::"Warehouse.Document.Print", '{"documentType":"pick","systemId":"not-a-guid"}', 'systemId');
    end;

    /// <summary>#230: the types with their own SystemId reader answer a next step too.</summary>
    [Test]
    procedure SystemIdNotGuid_OtherTypes_NameNextStep()
    var
        RequestText: Text;
        MessageType: Enum "Message Type ori";
        MessageTypes: List of [Enum "Message Type ori"];
    begin
        MessageTypes.Add("Message Type ori"::"Warehouse.ActivityLine.Split");
        MessageTypes.Add("Message Type ori"::"Warehouse.InventoryMovement.Register");
        MessageTypes.Add("Message Type ori"::"Warehouse.InventoryPick.Post");
        MessageTypes.Add("Message Type ori"::"Warehouse.InventoryPutAway.Post");
        MessageTypes.Add("Message Type ori"::"Warehouse.Movement.Register");
        MessageTypes.Add("Message Type ori"::"Warehouse.Receipt.CalculateCrossDock");
        MessageTypes.Add("Message Type ori"::"Warehouse.Receipt.GetSourceDocuments");
        MessageTypes.Add("Message Type ori"::"Warehouse.Shipment.GetSourceDocuments");
        RequestText := '{"systemId":"not-a-guid"}';
        foreach MessageType in MessageTypes do
            AssertOwnGuidRefusal(MessageType, RequestText);
        AssertOwnGuidRefusal("Message Type ori"::"Warehouse.InventoryPick.Create", '{"sourceDocument":"Sales Order","systemId":"not-a-guid"}');
        AssertOwnGuidRefusal("Message Type ori"::"Warehouse.InventoryPutAway.Create", '{"sourceDocument":"Purchase Order","systemId":"not-a-guid"}');
        AssertOwnGuidRefusal("Message Type ori"::"Warehouse.InventoryMovement.Create", '{"sourceDocument":"Assembly Consumption","systemId":"not-a-guid"}');
        AssertOwnGuidRefusal("Message Type ori"::"Warehouse.Document.Get", '{"documentType":"receipt","systemId":"not-a-guid"}');
        AssertOwnGuidRefusal("Message Type ori"::"Warehouse.Document.Update", '{"documentType":"receipt","systemId":"not-a-guid","header":{"assignedUserId":""}}');
    end;

    /// <summary>#240: a line number outside the range is refused by every type that works on an activity.</summary>
    [Test]
    procedure LineNoOutOfRange_ActivityTypes_NameParameter()
    var
        Location: Record Location;
        Item: Record Item;
        ActivityNo: Code[20];
    begin
        LibraryWarehouse.CreateLocationWMS(Location, false, true, true, true, true);
        JnlHelper.CreateItem(Item);
        ActivityNo := JnlHelper.CreateRawActivity("Warehouse Activity Type"::Movement, Enum::"Warehouse Action Type"::Take, Location.Code, Item."No.", '', '', 5);
        AssertRange("Message Type ori"::"Warehouse.ActivityLine.Split", '{"activityNo":"' + ActivityNo + '","lineNo":%1}', 'lineNo');
        AssertRange("Message Type ori"::"Warehouse.ActivityLine.ChangeBin", '{"activityNo":"' + ActivityNo + '","lineNo":%1,"binCode":"X"}', 'lineNo');
        AssertRange("Message Type ori"::"Warehouse.ActivityLine.SetQtyToHandle", '{"activityNo":"' + ActivityNo + '","lines":[{"lineNo":%1,"qtyToHandle":1}]}', 'lines[0].lineNo');
        AssertRange("Message Type ori"::"Warehouse.ActivityLine.AssignTracking", '{"activityNo":"' + ActivityNo + '","entries":[{"lineNo":%1,"lotNo":"L","quantity":1}]}', 'entries[0].lineNo');
        AssertRange("Message Type ori"::"Warehouse.Movement.Register", '{"movementNo":"' + ActivityNo + '","lines":[{"lineNo":%1,"qtyToHandle":1}]}', 'lines[0].lineNo');
        ActivityNo := JnlHelper.CreateRawActivity("Warehouse Activity Type"::"Invt. Movement", Enum::"Warehouse Action Type"::Take, Location.Code, Item."No.", '', '', 5);
        AssertRange("Message Type ori"::"Warehouse.InventoryMovement.Register", '{"movementNo":"' + ActivityNo + '","lines":[{"lineNo":%1,"qtyToHandle":1}]}', 'lines[0].lineNo');
        ActivityNo := JnlHelper.CreateRawActivity("Warehouse Activity Type"::"Invt. Pick", Enum::"Warehouse Action Type"::Take, Location.Code, Item."No.", '', '', 5);
        AssertRange("Message Type ori"::"Warehouse.InventoryPick.Post", '{"pickNo":"' + ActivityNo + '","lines":[{"lineNo":%1,"qtyToHandle":1}]}', 'lines[0].lineNo');
        ActivityNo := JnlHelper.CreateRawActivity("Warehouse Activity Type"::"Invt. Put-away", Enum::"Warehouse Action Type"::Place, Location.Code, Item."No.", '', '', 5);
        AssertRange("Message Type ori"::"Warehouse.InventoryPutAway.Post", '{"putawayNo":"' + ActivityNo + '","lines":[{"lineNo":%1,"qtyToHandle":1}]}', 'lines[0].lineNo');
    end;

    /// <summary>#240: a line number outside the range is refused by the receipt, shipment and document types.</summary>
    [Test]
    procedure LineNoOutOfRange_DocumentTypes_NameParameter()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ReceiptHeader: Record "Warehouse Receipt Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
    begin
        ReceiptHelper.SetupReceivePutawayLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(ReceiptHeader, PurchaseHeader);
        AssertRange("Message Type ori"::"Warehouse.Receipt.Post", '{"receiptNo":"' + ReceiptHeader."No." + '","lines":[{"lineNo":%1,"qtyToReceive":1}]}', 'lines[0].lineNo');
        AssertRange("Message Type ori"::"Warehouse.Receipt.PreviewPost", '{"receiptNo":"' + ReceiptHeader."No." + '","lines":[{"lineNo":%1,"qtyToReceive":1}]}', 'lines[0].lineNo');
        AssertRange("Message Type ori"::"Warehouse.Document.Update", '{"documentType":"receipt","documentNo":"' + ReceiptHeader."No." + '","lines":[{"lineNo":%1,"binCode":"X"}]}', 'lines[0].lineNo');
        AssertRange("Message Type ori"::"Warehouse.Document.Get", '{"documentType":"receipt","sourceType":%1}', 'sourceType');
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);
        AssertRange("Message Type ori"::"Warehouse.Shipment.Post", '{"shipmentNo":"' + ShipmentHeader."No." + '","lines":[{"lineNo":%1,"qtyToShip":1}]}', 'lines[0].lineNo');
        AssertRange("Message Type ori"::"Warehouse.Shipment.PreviewPost", '{"shipmentNo":"' + ShipmentHeader."No." + '","lines":[{"lineNo":%1,"qtyToShip":1}]}', 'lines[0].lineNo');
    end;

    /// <summary>#240: a whole number outside the range is refused by the journal, worksheet and bin types.</summary>
    [Test]
    procedure NumberOutOfRange_JournalWorksheetAndBin_NameParameter()
    var
        Location: Record Location;
        JournalBatch: Record "Warehouse Journal Batch";
        JournalLine: Record "Warehouse Journal Line";
        WorksheetName: Record "Whse. Worksheet Name";
        WorksheetLine: Record "Whse. Worksheet Line";
        Bin: Record Bin;
        BinCode: Code[20];
    begin
        JnlHelper.CreateDirectedLocation(Location);
        JnlHelper.CreateWhseJournalBatch("Warehouse Journal Template Type"::"Physical Inventory", Location.Code, JournalBatch);
        JournalLine."Journal Template Name" := JournalBatch."Journal Template Name";
        JournalLine."Journal Batch Name" := JournalBatch.Name;
        JournalLine."Location Code" := Location.Code;
        JournalLine."Line No." := 10000;
        JournalLine."Item No." := 'W230';
        JournalLine.Insert(false);
        AssertRange("Message Type ori"::"Warehouse.PhysInventory.Register", '{"journalTemplateName":"' + JournalBatch."Journal Template Name" + '","journalBatchName":"' + JournalBatch.Name + '","locationCode":"' + Location.Code + '","lines":[{"lineNo":%1,"qtyPhysInventory":1}]}', 'lines[0].lineNo');
        JnlHelper.CreateWorksheetName("Warehouse Worksheet Template Type"::Pick, Location.Code, WorksheetName);
        WorksheetLine."Worksheet Template Name" := WorksheetName."Worksheet Template Name";
        WorksheetLine.Name := WorksheetName.Name;
        WorksheetLine."Location Code" := Location.Code;
        WorksheetLine."Line No." := 10000;
        WorksheetLine.Insert(false);
        AssertRange("Message Type ori"::"Warehouse.Worksheet.CreateActivities", JnlHelper.WorksheetRequest('pick', WorksheetName, ',"lines":[{"lineNo":%1,"qtyToHandle":1}]'), 'lines[0].lineNo');
        BinCode := JnlHelper.NewCode();
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        AssertRange("Message Type ori"::"Warehouse.Bin.Create", '{"locationCode":"' + Location.Code + '","bins":[{"code":"' + BinCode + '","ranking":%1}]}', 'bins[0].ranking');
        Assert.IsFalse(Bin.Get(Location.Code, BinCode), 'No bin is created.');
    end;

    /// <summary>#240: the largest whole number is read, one more is refused.</summary>
    [Test]
    procedure IntegerRange_Boundary_IsRead()
    var
        ResponseJson: JsonObject;
    begin
        Run("Message Type ori"::"Warehouse.Document.Get", '{"documentType":"receipt","sourceType":2147483647}', 1033, ResponseJson);
        Assert.AreEqual('Success', JnlHelper.TextValue(ResponseJson, 'status'), JnlHelper.ResponseText(ResponseJson));
        Run("Message Type ori"::"Warehouse.Document.Get", '{"documentType":"receipt","sourceType":2147483648}', 1033, ResponseJson);
        Assert.AreEqual('Parameter sourceType is outside the range of whole numbers that Business Central accepts.', JnlHelper.TextValue(ResponseJson, 'error'), JnlHelper.ResponseText(ResponseJson));
        Run("Message Type ori"::"Warehouse.Document.Get", '{"documentType":"receipt","sourceType":1.5}', 1033, ResponseJson);
        Assert.AreEqual('Parameter sourceType must be an integer.', JnlHelper.TextValue(ResponseJson, 'error'), JnlHelper.ResponseText(ResponseJson));
    end;

    /// <summary>#241: Pick.Create refuses the user before it creates a pick; a warehouse employee then gets the pick.</summary>
    [Test]
    procedure PickCreate_UnknownUser_LeavesNoPick()
    var
        Location: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
    begin
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);

        AssertUserRefusal("Message Type ori"::"Warehouse.Pick.Create", '{"whseShipmentNo":"' + ShipmentHeader."No." + '","assignedUserId":"' + UnknownUserTok + '"}', Location.Code);

        Assert.IsFalse(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), 'No pick exists after the refusal.');
        Run("Message Type ori"::"Warehouse.Pick.Create", '{"whseShipmentNo":"' + ShipmentHeader."No." + '","assignedUserId":"' + JsonText(ShipmentHelper.RegisterCurrentUserAsWarehouseEmployee(Location.Code)) + '"}', 1033, ResponseJson);
        Assert.AreEqual('Success', JnlHelper.TextValue(ResponseJson, 'status'), JnlHelper.ResponseText(ResponseJson));
    end;

    /// <summary>#241: a warehouse employee of another location is refused too.</summary>
    [Test]
    procedure PickCreate_EmployeeOfOtherLocation_LeavesNoPick()
    var
        Location: Record Location;
        OtherLocation: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
        AssignedUserId: Code[50];
    begin
        LibraryWarehouse.CreateLocationWMS(OtherLocation, false, false, true, false, true);
        AssignedUserId := ShipmentHelper.RegisterCurrentUserAsWarehouseEmployee(OtherLocation.Code);
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);

        Run("Message Type ori"::"Warehouse.Pick.Create", '{"whseShipmentNo":"' + ShipmentHeader."No." + '","assignedUserId":"' + JsonText(AssignedUserId) + '"}', 1033, ResponseJson);

        Assert.AreEqual('RecordNotFound', JnlHelper.TextValue(ResponseJson, 'code'), JnlHelper.ResponseText(ResponseJson));
        Assert.AreEqual('assignedUserId', JnlHelper.TextValue(ResponseJson, 'parameter'), JnlHelper.ResponseText(ResponseJson));
        Assert.IsFalse(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), 'No pick exists after the refusal.');
    end;

    /// <summary>#241: a caller who cannot read the warehouse employees is told which right is missing and no pick is created.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PickCreate_WithoutEmployeeRead_NamesMissingRight()
    var
        Location: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
    begin
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);
        Commit();
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Full ori');
        LibraryLowerPermissions.AddPermissionSet('Whse Gate Test ori');
        LibraryLowerPermissions.AddPermissionSet('Whse DocRead Tst ori');
        LibraryLowerPermissions.AddPermissionSet('Whse LineWr Tst ori');

        ReceiptHelper.RunMessageInLanguage("Message Type ori"::"Warehouse.Pick.Create", '', '{"whseShipmentNo":"' + ShipmentHeader."No." + '","assignedUserId":"' + UnknownUserTok + '"}', ResponseJson, 1033);

        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('SUPER');
        Assert.AreEqual('PermissionDenied', JnlHelper.TextValue(ResponseJson, 'code'), JnlHelper.ResponseText(ResponseJson));
        Assert.AreEqual('assignedUserId', JnlHelper.TextValue(ResponseJson, 'parameter'), JnlHelper.ResponseText(ResponseJson));
        Assert.AreEqual('You do not have permission to assign a warehouse employee. Missing: read on Warehouse Employee.', JnlHelper.TextValue(ResponseJson, 'error'), JnlHelper.ResponseText(ResponseJson));
        ContractAssert.AssertAnswerDeclared("Message Type ori"::"Warehouse.Pick.Create", ResponseJson);
        Assert.IsFalse(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), 'No pick exists after the refusal.');
    end;

    /// <summary>#241 and #242: Putaway.Create refuses the user and a text option before it creates a put-away.</summary>
    [Test]
    procedure PutawayCreate_UnknownUserOrTextOption_LeavesNoPutaway()
    var
        Location: Record Location;
        PostedReceiptHeader: Record "Posted Whse. Receipt Header";
        ActivityHeader: Record "Warehouse Activity Header";
        KeyText: Text;
    begin
        CreatePostedReceiptWithoutPutaway(Location, PostedReceiptHeader);
        KeyText := '{"postedWhseReceiptNo":"' + PostedReceiptHeader."No." + '"';

        AssertUserRefusal("Message Type ori"::"Warehouse.Putaway.Create", KeyText + ',"assignedUserId":"' + UnknownUserTok + '"}', Location.Code);
        AssertOptionRefusals("Message Type ori"::"Warehouse.Putaway.Create", KeyText);

        Assert.IsFalse(ReceiptHelper.FindPutawayForPostedReceipt(PostedReceiptHeader."No.", ActivityHeader), 'No put-away exists after the refusals.');
    end;

    /// <summary>#242: Pick.Create refuses every value but true, false and null in the two options; null and false create the pick.</summary>
    [Test]
    procedure PickCreate_TextOption_LeavesNoPick()
    var
        Location: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
        KeyText: Text;
    begin
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);
        KeyText := '{"whseShipmentNo":"' + ShipmentHeader."No." + '"';

        AssertOptionRefusals("Message Type ori"::"Warehouse.Pick.Create", KeyText);

        Assert.IsFalse(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), 'No pick exists after the refusals.');
        Run("Message Type ori"::"Warehouse.Pick.Create", KeyText + ',"setBreakbulkFilter":null,"doNotFillQtyToHandle":false}', 1033, ResponseJson);
        Assert.AreEqual('Success', JnlHelper.TextValue(ResponseJson, 'status'), JnlHelper.ResponseText(ResponseJson));
    end;

    /// <summary>#241: Receipt.Create checks the user for every source before the first receipt is created.</summary>
    [Test]
    procedure ReceiptCreate_UnknownUser_LeavesNoReceipt()
    var
        Location: Record Location;
        Item: Record Item;
        FirstOrder: Record "Purchase Header";
        SecondOrder: Record "Purchase Header";
        SecondLocation: Record Location;
        ReceiptLine: Record "Warehouse Receipt Line";
        ResponseJson: JsonObject;
        AssignedUserId: Code[50];
        RequestText: Text;
    begin
        ReceiptHelper.SetupReceivePutawayLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReceiveLocation(SecondLocation);
        ReceiptHelper.CreateReleasedPurchaseOrder(FirstOrder, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateReleasedPurchaseOrder(SecondOrder, Item."No.", SecondLocation.Code, 5);
        RequestText := '{"sourceDocuments":[{"sourceType":"PurchaseOrder","documentNo":"' + FirstOrder."No." + '"},{"sourceType":"PurchaseOrder","documentNo":"' + SecondOrder."No." + '"}],"assignedUserId":"%1"}';

        AssertUserRefusal("Message Type ori"::"Warehouse.Receipt.Create", StrSubstNo(RequestText, UnknownUserTok), Location.Code);
        // An employee of the first location only is refused for the second source, before the first receipt is created.
        AssignedUserId := ReceiptHelper.RegisterCurrentUserAsWarehouseEmployee(Location.Code);
        Run("Message Type ori"::"Warehouse.Receipt.Create", StrSubstNo(RequestText, JsonText(AssignedUserId)), 1033, ResponseJson);
        Assert.AreEqual('RecordNotFound', JnlHelper.TextValue(ResponseJson, 'code'), JnlHelper.ResponseText(ResponseJson));

        ReceiptLine.SetFilter("Source No.", '%1|%2', FirstOrder."No.", SecondOrder."No.");
        Assert.RecordIsEmpty(ReceiptLine);
        ReceiptHelper.RegisterCurrentUserAsWarehouseEmployee(SecondLocation.Code);
        Run("Message Type ori"::"Warehouse.Receipt.Create", StrSubstNo(RequestText, JsonText(AssignedUserId)), 1033, ResponseJson);
        Assert.AreEqual('Success', JnlHelper.TextValue(ResponseJson, 'status'), JnlHelper.ResponseText(ResponseJson));
    end;

    /// <summary>#241: Shipment.Create refuses the user before a shipment is created.</summary>
    [Test]
    procedure ShipmentCreate_UnknownUser_LeavesNoShipment()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ShipmentLine: Record "Warehouse Shipment Line";
    begin
        ShipmentHelper.SetupPickLocationAndItem(Location, Item, 10);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);

        AssertUserRefusal("Message Type ori"::"Warehouse.Shipment.Create", '{"sourceDocuments":[{"sourceType":"SalesOrder","documentNo":"' + SalesHeader."No." + '"}],"assignedUserId":"' + UnknownUserTok + '"}', Location.Code);

        ShipmentLine.SetRange("Source No.", SalesHeader."No.");
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    /// <summary>#241: a transfer order is checked at the location that ships and at the location that receives.</summary>
    [Test]
    procedure TransferOrder_UnknownUser_IsCheckedAtItsLocation()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        ShipmentLine: Record "Warehouse Shipment Line";
    begin
        ReceiptHelper.SetupLocationAndItem(ToLocation, Item, 0);
        ReceiptHelper.CreateShipmentLocation(FromLocation);
        ReceiptHelper.CreateInTransitLocation(InTransitLocation);
        ReceiptHelper.CreatePositiveAdjustment(Item."No.", FromLocation.Code, 10);
        ReceiptHelper.CreateReleasedTransferOrder(TransferHeader, Item."No.", FromLocation.Code, ToLocation.Code, InTransitLocation.Code, 5);

        AssertUserRefusal("Message Type ori"::"Warehouse.Shipment.Create", '{"sourceDocuments":[{"sourceType":"TransferOrder","documentNo":"' + TransferHeader."No." + '"}],"assignedUserId":"' + UnknownUserTok + '"}', FromLocation.Code);

        ShipmentLine.SetRange("Source No.", TransferHeader."No.");
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    /// <summary>#241: Movement.Create without lines refuses a worksheet that does not exist and creates no worksheet.</summary>
    [Test]
    procedure MovementCreate_UnknownWorksheet_NamesParameter()
    var
        Location: Record Location;
        WorksheetTemplate: Record "Whse. Worksheet Template";
        WorksheetName: Record "Whse. Worksheet Name";
        RequestText: Text;
    begin
        JnlHelper.CreateDirectedLocation(Location);
        JnlHelper.EnsureMovementWorksheetTemplate();
        WorksheetTemplate.SetRange(Type, WorksheetTemplate.Type::Movement);
        WorksheetTemplate.FindFirst();
        RequestText := '{"locationCode":"' + Location.Code + '","worksheetTemplateName":"' + WorksheetTemplate.Name + '","worksheetName":"W230NONE"}';

        AssertRefusal("Message Type ori"::"Warehouse.Movement.Create", RequestText, 'RecordNotFound', 'worksheetName',
            'Movement worksheet W230NONE was not found at location ' + Location.Code + '.',
            'Færslublað W230NONE fannst ekki á staðsetningu ' + Location.Code + '.',
            'Check the worksheet names of the location with Data.Records.Get on table Whse. Worksheet Name, or send lines.',
            'Athugaðu blaðaheiti staðsetningarinnar með Data.Records.Get á töflunni Whse. Worksheet Name, eða sendu línur.');

        WorksheetName.SetRange("Location Code", Location.Code);
        Assert.RecordIsEmpty(WorksheetName);
    end;

    /// <summary>#244: Pick.Register names the next step when every line has zero to handle, and keeps the pick.</summary>
    [Test]
    procedure PickRegister_NothingToHandle_NamesNextStep()
    var
        Location: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
    begin
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);
        Run("Message Type ori"::"Warehouse.Pick.Create", '{"whseShipmentNo":"' + ShipmentHeader."No." + '"}', 1033, ResponseJson);
        Assert.IsTrue(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), JnlHelper.ResponseText(ResponseJson));
        ClearQtyToHandle(ActivityHeader);

        AssertRefusal("Message Type ori"::"Warehouse.Pick.Register", '{"pickNo":"' + ActivityHeader."No." + '"}', 'PreconditionFailed', 'qtyToHandle',
            'Warehouse pick ' + ActivityHeader."No." + ' has zero quantity to handle on every line.',
            'Vöruhúsatínsla ' + ActivityHeader."No." + ' er með núllmagn til meðhöndlunar á hverri línu.',
            'Set Qty. to Handle on at least one pick line.',
            'Settu magn til meðhöndlunar á að minnsta kosti eina tínslulínu.');

        ActivityHeader.SetRecFilter();
        Assert.RecordIsNotEmpty(ActivityHeader);
    end;

    /// <summary>#244: Putaway.Register names the next step when every line has zero to handle, and keeps the put-away.</summary>
    [Test]
    procedure PutawayRegister_NothingToHandle_NamesNextStep()
    var
        Location: Record Location;
        PostedReceiptHeader: Record "Posted Whse. Receipt Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ResponseJson: JsonObject;
    begin
        CreatePostedReceiptWithoutPutaway(Location, PostedReceiptHeader);
        Run("Message Type ori"::"Warehouse.Putaway.Create", '{"postedWhseReceiptNo":"' + PostedReceiptHeader."No." + '"}', 1033, ResponseJson);
        Assert.IsTrue(ReceiptHelper.FindPutawayForPostedReceipt(PostedReceiptHeader."No.", ActivityHeader), JnlHelper.ResponseText(ResponseJson));
        ClearQtyToHandle(ActivityHeader);

        AssertRefusal("Message Type ori"::"Warehouse.Putaway.Register", '{"putawayNo":"' + ActivityHeader."No." + '"}', 'PreconditionFailed', 'qtyToHandle',
            'Warehouse put-away ' + ActivityHeader."No." + ' has zero quantity to handle on every line.',
            'Vöruhúsafrágangur ' + ActivityHeader."No." + ' er með núllmagn til meðhöndlunar á hverri línu.',
            'Set Qty. to Handle on at least one put-away line.',
            'Settu magn til meðhöndlunar á að minnsta kosti eina frágangslínu.');

        ActivityHeader.SetRecFilter();
        Assert.RecordIsNotEmpty(ActivityHeader);
    end;

    local procedure CreatePostedReceiptWithoutPutaway(var Location: Record Location; var PostedReceiptHeader: Record "Posted Whse. Receipt Header")
    var
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ReceiptHeader: Record "Warehouse Receipt Header";
    begin
        ReceiptHelper.SetupReceivePutawayLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(ReceiptHeader, PurchaseHeader);
        ReceiptHelper.PostWhseReceipt(ReceiptHeader, PostedReceiptHeader);
    end;

    local procedure JsonText(Value: Text): Text
    begin
        exit(Value.Replace('\', '\\'));
    end;

    local procedure ClearQtyToHandle(ActivityHeader: Record "Warehouse Activity Header")
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        ActivityLine.SetRange("Activity Type", ActivityHeader.Type);
        ActivityLine.SetRange("No.", ActivityHeader."No.");
        ActivityLine.ModifyAll("Qty. to Handle", 0);
        ActivityLine.ModifyAll("Qty. to Handle (Base)", 0);
    end;

    local procedure AssertGuidRefusal(MessageType: Enum "Message Type ori"; RequestText: Text; KeyName: Text)
    begin
        AssertRefusal(MessageType, RequestText, 'InvalidParameterFormat', KeyName,
            '"not-a-guid" is not a valid GUID (from ' + KeyName + ').', '"not-a-guid" er ekki gilt GUID (úr ' + KeyName + ').',
            'Send the SystemId as a GUID, or send the number in a number key.', 'Sendu SystemId sem GUID eða sendu númerið í lykli fyrir númer.');
    end;

    local procedure AssertOwnGuidRefusal(MessageType: Enum "Message Type ori"; RequestText: Text)
    var
        ResponseJson: JsonObject;
        EnglishNextStep: Text;
    begin
        Run(MessageType, RequestText, 1033, ResponseJson);
        AssertHead(MessageType, ResponseJson, 'InvalidParameterFormat', 'systemId');
        EnglishNextStep := JnlHelper.TextValue(ResponseJson, 'nextStep');
        Assert.AreNotEqual('', EnglishNextStep, JnlHelper.ResponseText(ResponseJson));
        Run(MessageType, RequestText, 1039, ResponseJson);
        AssertHead(MessageType, ResponseJson, 'InvalidParameterFormat', 'systemId');
        Assert.AreNotEqual('', JnlHelper.TextValue(ResponseJson, 'nextStep'), JnlHelper.ResponseText(ResponseJson));
        Assert.AreNotEqual(EnglishNextStep, JnlHelper.TextValue(ResponseJson, 'nextStep'), 'The next step is translated. ' + JnlHelper.ResponseText(ResponseJson));
    end;

    local procedure AssertRange(MessageType: Enum "Message Type ori"; RequestPattern: Text; ParameterName: Text)
    var
        KeyName: Text;
        Number: Text;
        Numbers: List of [Text];
    begin
        KeyName := ParameterName.Substring(ParameterName.LastIndexOf('.') + 1);
        Numbers.AddRange('99999999999', '-99999999999', '99999999999999999999999999999999999999999');
        foreach Number in Numbers do
            AssertRefusal(MessageType, RequestPattern.Replace('%1', Number), 'InvalidParameterFormat', ParameterName,
                'Parameter ' + KeyName + ' is outside the range of whole numbers that Business Central accepts.',
                'Viðfangið ' + KeyName + ' er utan þess bils heiltalna sem Business Central tekur við.',
                'Send a whole number from -2147483647 to 2147483647.', 'Sendu heiltölu frá -2147483647 til 2147483647.');
    end;

    local procedure AssertUserRefusal(MessageType: Enum "Message Type ori"; RequestText: Text; LocationCode: Code[10])
    begin
        AssertRefusal(MessageType, RequestText, 'RecordNotFound', 'assignedUserId',
            'User ' + UnknownUserTok + ' is not a warehouse employee of location ' + LocationCode + '.',
            'Notandi ' + UnknownUserTok + ' er ekki vöruhússtarfsmaður staðsetningar ' + LocationCode + '.',
            'Send a warehouse employee of the location, or omit assignedUserId.', 'Sendu vöruhússtarfsmann staðsetningarinnar, eða slepptu assignedUserId.');
    end;

    local procedure AssertOptionRefusals(MessageType: Enum "Message Type ori"; KeyText: Text)
    var
        KeyName: Text;
        Value: Text;
        Keys: List of [Text];
        Values: List of [Text];
    begin
        Keys.AddRange('setBreakbulkFilter', 'doNotFillQtyToHandle');
        Values.AddRange('"x"', '"true"', '""', '1', '[]', '{}');
        foreach KeyName in Keys do
            foreach Value in Values do
                AssertRefusal(MessageType, KeyText + ',"' + KeyName + '":' + Value + '}', 'InvalidParameterFormat', KeyName,
                    'Parameter ' + KeyName + ' must be true or false.', 'Viðfangið ' + KeyName + ' verður að vera true eða false.',
                    'Send true or false.', 'Sendu true eða false.');
    end;

    local procedure AssertRefusal(MessageType: Enum "Message Type ori"; RequestText: Text; ExpectedCode: Text; ParameterName: Text; EnglishError: Text; IcelandicError: Text; EnglishNextStep: Text; IcelandicNextStep: Text)
    var
        ResponseJson: JsonObject;
    begin
        Run(MessageType, RequestText, 1033, ResponseJson);
        AssertHead(MessageType, ResponseJson, ExpectedCode, ParameterName);
        Assert.AreEqual(EnglishError, JnlHelper.TextValue(ResponseJson, 'error'), JnlHelper.ResponseText(ResponseJson));
        Assert.AreEqual(EnglishNextStep, JnlHelper.TextValue(ResponseJson, 'nextStep'), JnlHelper.ResponseText(ResponseJson));
        ContractAssert.AssertAnswerDeclared(MessageType, ResponseJson);
        Run(MessageType, RequestText, 1039, ResponseJson);
        AssertHead(MessageType, ResponseJson, ExpectedCode, ParameterName);
        Assert.AreEqual(IcelandicError, JnlHelper.TextValue(ResponseJson, 'error'), JnlHelper.ResponseText(ResponseJson));
        Assert.AreEqual(IcelandicNextStep, JnlHelper.TextValue(ResponseJson, 'nextStep'), JnlHelper.ResponseText(ResponseJson));
    end;

    local procedure AssertHead(MessageType: Enum "Message Type ori"; ResponseJson: JsonObject; ExpectedCode: Text; ParameterName: Text)
    begin
        Assert.AreEqual(ExpectedCode, JnlHelper.TextValue(ResponseJson, 'code'), ContractAssert.TypeName(MessageType) + ': ' + JnlHelper.ResponseText(ResponseJson));
        Assert.AreEqual(ParameterName, JnlHelper.TextValue(ResponseJson, 'parameter'), ContractAssert.TypeName(MessageType) + ': ' + JnlHelper.ResponseText(ResponseJson));
    end;

    local procedure Run(MessageType: Enum "Message Type ori"; RequestText: Text; LanguageId: Integer; var ResponseJson: JsonObject)
    begin
        Clear(ResponseJson);
        Assert.IsTrue(ReceiptHelper.RunMessageInLanguage(MessageType, '', RequestText, ResponseJson, LanguageId), 'The response should be JSON.');
    end;
}
