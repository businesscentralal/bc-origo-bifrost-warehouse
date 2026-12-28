namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Warehouse.InternalDocument;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Worksheet;
using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// Proves generic data-record writes are refused for warehouse document tables, reads stay allowed, and other tables are left open.
/// In Foundation setup mode Bin and Bin Content Default open for an approved source and everything else stays closed (#196).
/// </summary>
codeunit 97026 "Whse Write Restrict Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        SourceTok: Label 'Bifrost Warehouse Tests', Locked = true;

    /// <summary>Generic writes to the warehouse document tables owned by this app are refused.</summary>
    [Test]
    procedure GenericWrite_WarehouseDocumentTables_IsRefused()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert(true);

        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Shipment Header", false), 'Warehouse Shipment Header');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Shipment Line", false), 'Warehouse Shipment Line');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Receipt Header", false), 'Warehouse Receipt Header');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Receipt Line", false), 'Warehouse Receipt Line');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Activity Header", false), 'Warehouse Activity Header');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Activity Line", false), 'Warehouse Activity Line');
    end;

    /// <summary>A table outside the warehouse document set is not write-restricted by this subscriber.</summary>
    [Test]
    procedure GenericWrite_NonWarehouseTable_IsNotRestricted()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert(true);

        Assert.IsFalse(TempArgument.IsTableWriteRestrictedForDataRecords(Database::Item, false), 'Item must not be restricted by the warehouse subscriber.');
    end;

    /// <summary>Generic reads of the warehouse document tables stay allowed.</summary>
    [Test]
    procedure GenericRead_WarehouseDocumentTables_StaysAllowed()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert(true);

        Assert.IsFalse(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Warehouse Shipment Header"), 'Warehouse Shipment Header');
        Assert.IsFalse(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Warehouse Shipment Line"), 'Warehouse Shipment Line');
        Assert.IsFalse(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Warehouse Receipt Header"), 'Warehouse Receipt Header');
        Assert.IsFalse(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Warehouse Receipt Line"), 'Warehouse Receipt Line');
        Assert.IsFalse(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Warehouse Activity Header"), 'Warehouse Activity Header');
        Assert.IsFalse(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Warehouse Activity Line"), 'Warehouse Activity Line');
    end;

    /// <summary>Bin writes are refused, including a forced call, and the hint names the bin message types.</summary>
    [Test]
    procedure GenericWrite_Bin_IsRefusedAndHinted()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert(true);

        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::Bin, false), 'Bin must be write-restricted.');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::Bin, true), 'Force must not reopen Bin.');
        Assert.IsFalse(TempArgument.IsTableReadRestrictedForDataRecords(Database::Bin), 'Bin reads stay allowed.');
        Assert.AreEqual('Warehouse.Bin.Create, Warehouse.Bin.Get', TempArgument.GetDedicatedMessageTypeHintForWrite(Database::Bin), 'Bin write hint.');
        AssertGenericSetRefused('Bin', '{"tableName":"Bin","force":true,"data":[{"primaryKey":{"Location Code":"LOC","Code":"A-01"},"fields":{"Description":"Nope"}}]}', 'Warehouse.Bin.Create, Warehouse.Bin.Get');
    end;

    /// <summary>A generic write of Bin Content Default is refused, including force, and the hint names Warehouse.DefaultBin.Set.</summary>
    [Test]
    procedure GenericWrite_BinContentDefault_IsRefusedAndHinted()
    var
        BinContent: Record "Bin Content";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert(true);

        Assert.AreEqual('Warehouse.DefaultBin.Set', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Bin Content", BinContent.FieldNo(Default)), 'Default field hint.');
        AssertGenericSetRefused('Bin Content', '{"tableName":"Bin Content","force":true,"data":[{"primaryKey":{"Location Code":"LOC","Bin Code":"A-01","Item No.":"ITEM","Variant Code":"","Unit of Measure Code":"PCS"},"fields":{"Default":true}}]}', 'Warehouse.DefaultBin.Set');
    end;

    /// <summary>Movement worksheet quantity and bin fields point at bin replenishment and movement create.</summary>
    [Test]
    procedure GenericWrite_MovementWorksheetFields_IsRefusedAndHinted()
    var
        WorksheetLine: Record "Whse. Worksheet Line";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert(true);

        Assert.AreEqual('Warehouse.BinReplenishment.Calculate, Warehouse.Movement.Create', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Whse. Worksheet Line", WorksheetLine.FieldNo("From Bin Code")), 'From Bin Code hint.');
        Assert.AreEqual('Warehouse.BinReplenishment.Calculate, Warehouse.Movement.Create', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Whse. Worksheet Line", WorksheetLine.FieldNo("To Bin Code")), 'To Bin Code hint.');
        Assert.AreEqual('Warehouse.BinReplenishment.Calculate, Warehouse.Movement.Create, Warehouse.Worksheet.GetDocuments, Warehouse.Worksheet.CreateActivities', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Whse. Worksheet Line", WorksheetLine.FieldNo("Qty. to Handle")), 'Qty. to Handle hint.');
        AssertGenericSetRefused('Whse. Worksheet Line', '{"tableName":"Whse. Worksheet Line","force":true,"data":[{"primaryKey":{"Worksheet Template Name":"MOVE","Name":"DEFAULT","Location Code":"LOC","Line No.":10000},"fields":{"From Bin Code":"A-01"}}]}', 'Warehouse.BinReplenishment.Calculate, Warehouse.Movement.Create');
    end;

    /// <summary>Activity quantity, bin, zone, lot, serial and expiration point at the activity line types first, then at the activity types that write them.</summary>
    [Test]
    procedure GenericWrite_MovementActivityFields_IsHinted()
    var
        ActivityLine: Record "Warehouse Activity Line";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert(true);

        Assert.AreEqual('Warehouse.ActivityLine.SetQtyToHandle, Warehouse.ActivityLine.Split, Warehouse.Movement.Register, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post, Warehouse.InventoryMovement.Create, Warehouse.InventoryMovement.Register', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Warehouse Activity Line", ActivityLine.FieldNo("Qty. to Handle")), 'Qty. to Handle hint.');
        Assert.AreEqual('Warehouse.ActivityLine.ChangeBin, Warehouse.Movement.Register, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post, Warehouse.InventoryMovement.Create, Warehouse.InventoryMovement.Register', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Warehouse Activity Line", ActivityLine.FieldNo("Bin Code")), 'Bin Code hint.');
        Assert.AreEqual('Warehouse.ActivityLine.ChangeBin, Warehouse.Movement.Register', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Warehouse Activity Line", ActivityLine.FieldNo("Zone Code")), 'Zone Code hint.');
        Assert.AreEqual('Warehouse.ActivityLine.AssignTracking, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Warehouse Activity Line", ActivityLine.FieldNo("Lot No.")), 'Lot No. hint.');
        Assert.AreEqual('Warehouse.ActivityLine.AssignTracking, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Warehouse Activity Line", ActivityLine.FieldNo("Serial No.")), 'Serial No. hint.');
        Assert.AreEqual('Warehouse.ActivityLine.AssignTracking, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post', TempArgument.GetDedicatedMessageTypeHintForField(Database::"Warehouse Activity Line", ActivityLine.FieldNo("Expiration Date")), 'Expiration Date hint.');
        Assert.AreEqual('Warehouse.Pick.Register, Warehouse.Putaway.Register, Warehouse.Movement.Register, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post, Warehouse.InventoryMovement.Create, Warehouse.InventoryMovement.Register, Warehouse.ActivityLine.Split, Warehouse.ActivityLine.ChangeBin, Warehouse.ActivityLine.SetQtyToHandle, Warehouse.ActivityLine.AssignTracking', TempArgument.GetDedicatedMessageTypeHintForWrite(Database::"Warehouse Activity Line"), 'Activity line write hint.');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Activity Line", true), 'The activity line table stays closed, including force.');
        AssertGenericSetRefused('Warehouse Activity Line', '{"tableName":"Warehouse Activity Line","force":true,"data":[{"primaryKey":{"Activity Type":"Invt. Put-away","No.":"IPU","Line No.":10000},"fields":{"Expiration Date":"2026-10-16"}}]}', 'Warehouse.Pick.Register, Warehouse.Putaway.Register, Warehouse.Movement.Register, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post, Warehouse.InventoryMovement.Create, Warehouse.InventoryMovement.Register, Warehouse.ActivityLine.Split, Warehouse.ActivityLine.ChangeBin, Warehouse.ActivityLine.SetQtyToHandle, Warehouse.ActivityLine.AssignTracking');
    end;

    /// <summary>#196 AC1: in setup mode an approved source inserts and updates a bin and sets a default bin, without a hint in the answer.</summary>
    [Test]
    procedure SetupMode_ApprovedSource_WritesBinAndDefaultBin()
    var
        Location: Record Location;
        Bin: Record Bin;
        BinContent: Record "Bin Content";
        Item: Record Item;
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryInventory: Codeunit "Library - Inventory";
    begin
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        LibraryInventory.CreateItem(Item);
        StartApprovedWindow();

        AssertWritten('Bin', BinRequest(Location.Code, 'S-01', 'Setup bin'));
        Assert.IsTrue(Bin.Get(Location.Code, 'S-01'), 'The bin must be inserted.');
        Assert.AreEqual('Setup bin', Bin.Description, 'Inserted description.');
        AssertWritten('Bin', BinRequest(Location.Code, 'S-01', 'Changed bin'));
        Bin.Get(Location.Code, 'S-01');
        Assert.AreEqual('Changed bin', Bin.Description, 'The bin must be updated.');
        AssertWritten('Bin Content', DefaultBinRequest(Location.Code, 'S-01', Item, true));
        Assert.IsTrue(BinContent.Get(Location.Code, 'S-01', Item."No.", '', Item."Base Unit of Measure"), 'The bin content must be inserted.');
        Assert.IsTrue(BinContent.Default, 'Default must be set.');
        AssertWritten('Bin Content', DefaultBinRequest(Location.Code, 'S-01', Item, false));
        BinContent.Get(Location.Code, 'S-01', Item."No.", '', Item."Base Unit of Measure");
        Assert.IsFalse(BinContent.Default, 'Default must be updated.');
        EndWindow();
    end;

    /// <summary>#196 AC1: at a directed put-away and pick location an existing bin and existing bin content are updated; Business Central still refuses a new bin without a zone.</summary>
    [Test]
    procedure SetupMode_DirectedLocation_UpdatesExistingBinAndContent()
    var
        Location: Record Location;
        Zone: Record Zone;
        Bin: Record Bin;
        BinContent: Record "Bin Content";
        Item: Record Item;
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryInventory: Codeunit "Library - Inventory";
        ResponseJson: JsonObject;
    begin
        Initialize();
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.FindZone(Zone, Location.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, Location.Code, Zone.Code, 1);
        LibraryWarehouse.CreateBinContent(BinContent, Location.Code, Zone.Code, Bin.Code, Item."No.", '', Item."Base Unit of Measure");
        StartApprovedWindow();

        AssertWritten('Bin', BinRequest(Location.Code, Bin.Code, 'Directed bin'));
        Bin.Get(Location.Code, Bin.Code);
        Assert.AreEqual('Directed bin', Bin.Description, 'The directed bin must be updated.');
        AssertWritten('Bin Content', DefaultBinRequest(Location.Code, Bin.Code, Item, true));
        BinContent.Get(Location.Code, Bin.Code, Item."No.", '', Item."Base Unit of Measure");
        Assert.IsTrue(BinContent.Default, 'Default must be set at the directed location.');

        RunSetAsCaller('Bin', BinRequest(Location.Code, 'S-NOZONE', 'No zone'), ResponseJson);
        Assert.AreEqual('Error', TextValue(ResponseJson, 'status'), 'Business Central validation still applies.');
        Assert.AreNotEqual('PermissionDenied', TextValue(ResponseJson, 'code'), 'The guard is not what refuses the new bin.');
        Assert.IsFalse(Bin.Get(Location.Code, 'S-NOZONE'), 'No bin without a zone.');
        EndWindow();
    end;

    /// <summary>#196 AC2: without a window, with a source never approved, approved before the window only, and with an expired window the same calls are refused as before.</summary>
    [Test]
    procedure SetupMode_NotActiveForTheCall_IsRefusedAsBefore()
    var
        Location: Record Location;
        Item: Record Item;
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryInventory: Codeunit "Library - Inventory";
    begin
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        LibraryInventory.CreateItem(Item);
        CreateBin(Location.Code, 'S-OLD');

        AssertBinWritesRefused(Location.Code, Item, 'without setup mode');

        StartWindow();
        AssertBinWritesRefused(Location.Code, Item, 'source never approved');
        EndWindow();

        ApproveSource();
        StartWindow();
        AssertBinWritesRefused(Location.Code, Item, 'source approved before the window');
        EndWindow();

        StartApprovedWindow();
        ExpireWindow();
        AssertBinWritesRefused(Location.Code, Item, 'expired window');
        EndWindow();
    end;

    /// <summary>#196 AC3: every warehouse document, journal and internal document table stays closed in setup mode.</summary>
    [Test]
    procedure SetupMode_DocumentAndJournalTables_StayClosed()
    var
        TempArgument: Record "Message Argument ori" temporary;
        TableNos: List of [Integer];
        TableNo: Integer;
    begin
        Initialize();
        TempArgument.Init();
        TempArgument.Insert(true);
        TableNos.AddRange(
            Database::"Warehouse Shipment Header", Database::"Warehouse Shipment Line",
            Database::"Warehouse Receipt Header", Database::"Warehouse Receipt Line",
            Database::"Warehouse Activity Header", Database::"Warehouse Activity Line",
            Database::"Warehouse Journal Line",
            Database::"Whse. Internal Put-away Header", Database::"Whse. Internal Put-away Line",
            Database::"Whse. Internal Pick Header", Database::"Whse. Internal Pick Line");
        StartApprovedWindow();

        foreach TableNo in TableNos do
            AssertGenericSetRefused(
                TableName(TableNo), '{"tableName":"' + TableName(TableNo) + '","force":true,"data":[{"primaryKey":{},"fields":{}}]}',
                TempArgument.GetDedicatedMessageTypeHintForWrite(TableNo));
        EndWindow();
    end;

    /// <summary>#196 AC3: the worksheet line quantity and bins stay closed to Data.Records.Set in setup mode.</summary>
    [Test]
    procedure SetupMode_WorksheetLineFields_StayClosed()
    var
        WorksheetLine: Record "Whse. Worksheet Line";
        TempArgument: Record "Message Argument ori" temporary;
        FieldName: Text;
        FieldNos: List of [Integer];
        FieldNo: Integer;
        Index: Integer;
    begin
        Initialize();
        TempArgument.Init();
        TempArgument.Insert(true);
        FieldNos.AddRange(WorksheetLine.FieldNo("From Bin Code"), WorksheetLine.FieldNo("To Bin Code"), WorksheetLine.FieldNo("Qty. to Handle"));
        StartApprovedWindow();

        for Index := 1 to FieldNos.Count() do begin
            FieldNo := FieldNos.Get(Index);
            case Index of
                1:
                    FieldName := 'From Bin Code';
                2:
                    FieldName := 'To Bin Code';
                else
                    FieldName := 'Qty. to Handle';
            end;
            AssertGenericSetRefused(
                'Whse. Worksheet Line', '{"tableName":"Whse. Worksheet Line","force":true,"data":[{"primaryKey":{"Worksheet Template Name":"MOVE","Name":"DEFAULT","Location Code":"LOC","Line No.":10000},"fields":{"' + FieldName + '":"1"}}]}',
                TempArgument.GetDedicatedMessageTypeHintForField(Database::"Whse. Worksheet Line", FieldNo));
        end;
        EndWindow();
    end;

    /// <summary>#196 AC3: in setup mode only Bin and Bin Content Default read as writable; every other guarded field stays write-restricted.</summary>
    [Test]
    procedure SetupMode_GuardedFields_StayWriteRestricted()
    var
        BinContent: Record "Bin Content";
        WorksheetLine: Record "Whse. Worksheet Line";
        ActivityLine: Record "Warehouse Activity Line";
        JournalLine: Record "Warehouse Journal Line";
        ShipmentHeader: Record "Warehouse Shipment Header";
        ShipmentLine: Record "Warehouse Shipment Line";
        ReceiptLine: Record "Warehouse Receipt Line";
    begin
        Initialize();
        AssertWriteRestricted('Bin Content', BinContent.FieldNo(Default), true);
        StartApprovedWindow();

        AssertWriteRestricted('Bin Content', BinContent.FieldNo(Default), false);
        AssertWriteRestricted('Whse. Worksheet Line', WorksheetLine.FieldNo("From Bin Code"), true);
        AssertWriteRestricted('Whse. Worksheet Line', WorksheetLine.FieldNo("To Bin Code"), true);
        AssertWriteRestricted('Whse. Worksheet Line', WorksheetLine.FieldNo("Qty. to Handle"), true);
        AssertWriteRestricted('Warehouse Activity Line', ActivityLine.FieldNo("Qty. to Handle"), true);
        AssertWriteRestricted('Warehouse Activity Line', ActivityLine.FieldNo("Bin Code"), true);
        AssertWriteRestricted('Warehouse Activity Line', ActivityLine.FieldNo("Zone Code"), true);
        AssertWriteRestricted('Warehouse Activity Line', ActivityLine.FieldNo("Lot No."), true);
        AssertWriteRestricted('Warehouse Activity Line', ActivityLine.FieldNo("Serial No."), true);
        AssertWriteRestricted('Warehouse Activity Line', ActivityLine.FieldNo("Package No."), true);
        AssertWriteRestricted('Warehouse Activity Line', ActivityLine.FieldNo("Expiration Date"), true);
        AssertWriteRestricted('Warehouse Journal Line', JournalLine.FieldNo("Qty. (Phys. Inventory)"), true);
        AssertWriteRestricted('Warehouse Shipment Header', ShipmentHeader.FieldNo(Status), true);
        AssertWriteRestricted('Warehouse Shipment Line', ShipmentLine.FieldNo("Qty. to Ship"), true);
        AssertWriteRestricted('Warehouse Receipt Line', ReceiptLine.FieldNo("Qty. to Receive"), true);
        EndWindow();
    end;

    /// <summary>#196: an explicit Field Access row of type Write or Both still closes Bin and Bin Content Default in setup mode.</summary>
    [Test]
    procedure SetupMode_ExplicitFieldAccess_StillCloses()
    var
        Location: Record Location;
        Bin: Record Bin;
        BinContent: Record "Bin Content";
        Item: Record Item;
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryInventory: Codeunit "Library - Inventory";
        ResponseJson: JsonObject;
        RestrictionTypes: List of [Integer];
        RestrictionType: Integer;
    begin
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        LibraryInventory.CreateItem(Item);
        CreateBin(Location.Code, 'S-OLD');
        // Restriction Type ori: 0 = Both, 2 = Write.
        RestrictionTypes.AddRange(2, 0);
        StartApprovedWindow();

        foreach RestrictionType in RestrictionTypes do begin
            AddFieldAccess(Database::Bin, 0, RestrictionType);
            AddFieldAccess(Database::"Bin Content", BinContent.FieldNo(Default), RestrictionType);

            RunSet('Bin', BinRequest(Location.Code, 'S-NEW', 'Closed'), ResponseJson);
            Assert.AreEqual('PermissionDenied', TextValue(ResponseJson, 'code'), 'A Field Access row closes Bin.');
            Assert.IsFalse(Bin.Get(Location.Code, 'S-NEW'), 'Nothing is written.');
            RunSet('Bin Content', DefaultBinRequest(Location.Code, 'S-OLD', Item, true), ResponseJson);
            Assert.AreEqual('PermissionDenied', TextValue(ResponseJson, 'code'), 'A Field Access row closes Default.');
            Assert.IsFalse(BinContent.Get(Location.Code, 'S-OLD', Item."No.", '', Item."Base Unit of Measure"), 'Nothing is written.');
            DeleteFieldAccess();
        end;
        EndWindow();
    end;

    /// <summary>#196: setup mode gives no Business Central right; a user with only the Foundation permission set writes no bin.</summary>
    [Test]
    procedure SetupMode_UserWithoutBinRights_IsRefused()
    var
        Location: Record Location;
        Bin: Record Bin;
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ResponseJson: JsonObject;
        ErrorsToken: JsonToken;
        ErrorToken: JsonToken;
        ExpectedParameters: List of [Text];
    begin
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        StartApprovedWindow();
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Full ori');

        Assert.IsFalse(Bin.WritePermission(), 'The caller has no Bin write right.');
        RunSetAsCaller('Bin', BinRequest(Location.Code, 'S-01', 'No right'), ResponseJson);

        LibraryLowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual('Error', TextValue(ResponseJson, 'status'), 'The write must be refused.');
        // Without the Bin right, field discovery hides its fields before an insert is attempted.
        Assert.AreEqual('MultipleErrors', TextValue(ResponseJson, 'code'), 'The inaccessible fields must be refused.');
        Assert.IsTrue(ResponseJson.Get('errors', ErrorsToken), 'The refusal lists the inaccessible fields.');
        ExpectedParameters.Add('data[0].primaryKey.LocationCode');
        ExpectedParameters.Add('data[0].primaryKey.Code');
        ExpectedParameters.Add('data[0].fields.Description');
        Assert.AreEqual(ExpectedParameters.Count(), ErrorsToken.AsArray().Count(), 'Every requested field is refused.');
        foreach ErrorToken in ErrorsToken.AsArray() do begin
            Assert.AreEqual('InvalidParameter', TextValue(ErrorToken.AsObject(), 'code'), 'Field discovery refuses an inaccessible field.');
            Assert.IsTrue(ExpectedParameters.Remove(TextValue(ErrorToken.AsObject(), 'parameter')), 'The refusal names a distinct requested field.');
        end;
        Assert.AreEqual(0, ExpectedParameters.Count(), 'All requested fields were refused.');
        Assert.IsFalse(Bin.Get(Location.Code, 'S-01'), 'Nothing is written.');
        EndWindow();
    end;

    /// <summary>#196 AC4: wizard step 1 lists what this app opens in setup mode, in English and Icelandic.</summary>
    [Test]
    procedure SetupMode_ScopeText_ListsTheWarehouseTables()
    var
        Wizard: TestPage "Setup Mode Wizard ori";
        ScopeText: Text;
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();

        GlobalLanguage(1033);
        Wizard.OpenEdit();
        ScopeText := Wizard.SetupWritableTables.Value();
        Wizard.Close();
        Assert.IsTrue(ScopeText.Contains('Bifrost Warehouse: setup mode also opens Data.Records.Set writes for bins and for the Default field of bin content.'), ScopeText);
        Assert.IsTrue(ScopeText.Contains('At a location with directed put-away and pick, create new bins with Warehouse.Bin.Create; new bin content cannot be added there with Data.Records.Set.'), ScopeText);

        GlobalLanguage(1039);
        Wizard.OpenEdit();
        ScopeText := Wizard.SetupWritableTables.Value();
        Wizard.Close();
        GlobalLanguage(SavedLanguage);
        Assert.IsTrue(ScopeText.Contains('Bifrost Warehouse: uppsetningarhamur opnar einnig skrif með Data.Records.Set fyrir hólf'), ScopeText);
        Assert.IsTrue(ScopeText.Contains('Á staðsetningu með beinum frágangi og tínslu eru ný hólf stofnuð með Warehouse.Bin.Create; þar er ekki hægt að bæta við nýju innihaldi hólfs með Data.Records.Set.'), ScopeText);
    end;

    // Each test starts without a window, approval or Field Access row; a test that failed half way leaves them behind.
    local procedure Initialize()
    var
        ApprovedSource: RecordRef;
    begin
        EndWindow();
        // Approved Session Source ori is internal to Foundation: 1 = User Security ID, 2 = Source.
        ApprovedSource.Open(10078327);
        ApprovedSource.Field(1).SetRange(UserSecurityId());
        ApprovedSource.Field(2).SetRange(SourceTok);
        ApprovedSource.DeleteAll(false);
        DeleteFieldAccess();
        Commit();
    end;

    local procedure StartWindow()
    var
        Wizard: TestPage "Setup Mode Wizard ori";
    begin
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        Wizard.Finish.Invoke();
    end;

    local procedure StartApprovedWindow()
    begin
        StartWindow();
        ApproveSource();
    end;

    local procedure EndWindow()
    var
        Wizard: TestPage "Setup Mode Wizard ori";
    begin
        Wizard.OpenEdit();
        if Wizard.EndSetupMode.Enabled() then
            Wizard.EndSetupMode.Invoke()
        else
            Wizard.Close();
    end;

    // Setup ori field 41 = Setup Mode Until.
    local procedure ExpireWindow()
    var
        Setup: RecordRef;
    begin
        Setup.Open(10077901);
        Setup.FindFirst();
        Setup.Field(41).Value(CurrentDateTime() - 1000);
        Setup.Modify(false);
        Commit();
    end;

    // Session.Source.Approve as the source itself; where approval is manual, the user confirms on Foundation's approval page.
    local procedure ApproveSource()
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
        ApprovedSource: RecordRef;
        SourceRecord: Variant;
        ApprovalPage: TestPage "Session Source Approvals ori";
        ResponseJson: JsonObject;
    begin
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Session.Source.Approve", '', '{}', ResponseJson), 'Session.Source.Approve should return JSON.');
        if TextValue(ResponseJson, 'approvalStatus') <> 'Pending' then
            exit;
        ApprovedSource.Open(10078327);
        ApprovedSource.Field(1).SetRange(UserSecurityId());
        ApprovedSource.Field(2).SetRange(SourceTok);
        ApprovedSource.FindFirst();
        SourceRecord := ApprovedSource;
        ApprovalPage.Trap();
        Page.Run(Page::"Session Source Approvals ori", SourceRecord);
        ApprovalPage.ApprovalAcceptedField.SetValue(true);
        ApprovalPage.ApproveSource.Invoke();
        Commit();
    end;

    // Field Access ori (10077889): 1 = User, 2 = Table No., 3 = Field No. (0 = the table), 10 = Restriction Type.
    local procedure AddFieldAccess(TableNo: Integer; FieldNo: Integer; RestrictionType: Integer)
    var
        FieldAccess: RecordRef;
    begin
        FieldAccess.Open(10077889);
        FieldAccess.Init();
        FieldAccess.Field(1).Value(UserSecurityId());
        FieldAccess.Field(2).Value(TableNo);
        FieldAccess.Field(3).Value(FieldNo);
        FieldAccess.Field(10).Value(RestrictionType);
        FieldAccess.Insert(false);
        Commit();
    end;

    local procedure DeleteFieldAccess()
    var
        FieldAccess: RecordRef;
    begin
        FieldAccess.Open(10077889);
        FieldAccess.Field(1).SetRange(UserSecurityId());
        FieldAccess.Field(2).SetFilter('%1|%2', Database::Bin, Database::"Bin Content");
        FieldAccess.DeleteAll(false);
        Commit();
    end;

    local procedure CreateBin(LocationCode: Code[10]; BinCode: Code[20])
    var
        Bin: Record Bin;
    begin
        Bin.Init();
        Bin."Location Code" := LocationCode;
        Bin.Code := BinCode;
        Bin.Insert(true);
    end;

    local procedure BinRequest(LocationCode: Code[10]; BinCode: Code[20]; Description: Text): Text
    begin
        exit('{"tableName":"Bin","data":[{"primaryKey":{"LocationCode":"' + LocationCode + '","Code":"' + BinCode + '"},"fields":{"Description":"' + Description + '"}}]}');
    end;

    local procedure DefaultBinRequest(LocationCode: Code[10]; BinCode: Code[20]; Item: Record Item; IsDefault: Boolean): Text
    begin
        exit('{"tableName":"Bin Content","data":[{"primaryKey":{"LocationCode":"' + LocationCode + '","BinCode":"' + BinCode + '","ItemNo_":"' + Item."No." + '","VariantCode":"","UnitofMeasureCode":"' + Item."Base Unit of Measure" + '"},"fields":{"Default":' + Format(IsDefault, 0, 9) + '}}]}');
    end;

    local procedure RunSet(Subject: Text; RequestText: Text; var ResponseJson: JsonObject)
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
    begin
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Data.Records.Set", Subject, RequestText, ResponseJson), 'Data.Records.Set should return JSON.');
    end;

    // A queued message answers a Business Central error as JSON, as it does for a caller.
    local procedure RunSetAsCaller(Subject: Text; RequestText: Text; var ResponseJson: JsonObject)
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
    begin
        Assert.IsTrue(Helper.RunMessageInLanguage(Enum::"Message Type ori"::"Data.Records.Set", Subject, RequestText, ResponseJson, GlobalLanguage()), 'Data.Records.Set should return JSON.');
    end;

    local procedure AssertWritten(Subject: Text; RequestText: Text)
    var
        ResponseJson: JsonObject;
        ResponseText: Text;
    begin
        RunSet(Subject, RequestText, ResponseJson);
        ResponseJson.WriteTo(ResponseText);
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText);
        Assert.IsFalse(ResponseJson.Contains('nextStep'), ResponseText);
        Assert.IsFalse(ResponseText.Contains('Warehouse.'), 'A successful answer carries no message type hint: ' + ResponseText);
    end;

    local procedure AssertBinWritesRefused(LocationCode: Code[10]; Item: Record Item; State: Text)
    var
        Bin: Record Bin;
        BinContent: Record "Bin Content";
    begin
        AssertGenericSetRefused('Bin', BinRequest(LocationCode, 'S-NEW', State), 'Warehouse.Bin.Create, Warehouse.Bin.Get');
        Assert.IsFalse(Bin.Get(LocationCode, 'S-NEW'), 'No insert: ' + State);
        AssertGenericSetRefused('Bin', BinRequest(LocationCode, 'S-OLD', State), 'Warehouse.Bin.Create, Warehouse.Bin.Get');
        Bin.Get(LocationCode, 'S-OLD');
        Assert.AreEqual('', Bin.Description, 'No update: ' + State);
        AssertGenericSetRefused('Bin Content', DefaultBinRequest(LocationCode, 'S-OLD', Item, true), 'Warehouse.DefaultBin.Set');
        Assert.IsFalse(BinContent.Get(LocationCode, 'S-OLD', Item."No.", '', Item."Base Unit of Measure"), 'No bin content: ' + State);
    end;

    local procedure AssertWriteRestricted(TableNameText: Text; FieldNo: Integer; Expected: Boolean)
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
        ResponseJson: JsonObject;
        ResultToken: JsonToken;
        ValueToken: JsonToken;
        ResponseText: Text;
    begin
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Help.Fields.Get", TableNameText, '{"fieldNumbers":[' + Format(FieldNo, 0, 9) + ']}', ResponseJson), 'Help.Fields.Get should return JSON.');
        ResponseJson.WriteTo(ResponseText);
        Assert.IsTrue(ResponseJson.Get('result', ResultToken), ResponseText);
        Assert.IsTrue(ResultToken.AsArray().Get(0, ResultToken), ResponseText);
        Assert.IsTrue(ResultToken.AsObject().Get('writeRestricted', ValueToken), ResponseText);
        Assert.AreEqual(Expected, ValueToken.AsValue().AsBoolean(), ResponseText);
    end;

    local procedure TableName(TableNo: Integer): Text
    var
        RecRef: RecordRef;
    begin
        RecRef.Open(TableNo);
        exit(RecRef.Name());
    end;

    local procedure AssertGenericSetRefused(Subject: Text; RequestText: Text; ExpectedHint: Text)
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
        ResponseJson: JsonObject;
        ResponseText: Text;
    begin
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Data.Records.Set", Subject, RequestText, ResponseJson), 'Data.Records.Set should return JSON.');
        ResponseJson.WriteTo(ResponseText);
        Assert.AreEqual('Error', TextValue(ResponseJson, 'status'), ResponseText);
        Assert.AreEqual('PermissionDenied', TextValue(ResponseJson, 'code'), ResponseText);
        Assert.AreEqual(ExpectedHint, TextValue(ResponseJson, 'nextStep'), ResponseText);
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
