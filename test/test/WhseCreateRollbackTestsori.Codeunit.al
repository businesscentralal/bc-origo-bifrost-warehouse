namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Assembly.Document;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Inventory.BOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Activity.History;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using System.Security.User;
using System.TestLibraries.Utilities;

/// <summary>Proves inventory creation rolls back failures after header insertion (#186), and that a lock answers Retryable (#232).</summary>
codeunit 97049 "Whse Create Rollback Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Codeunit;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryAssembly: Codeunit "Library - Assembly";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryWarehouse: Codeunit "Library - Warehouse";

    /// <summary>Pick refuses a post-insert failure without leaving a header.</summary>
    [Test]
    procedure Pick_FailureAfterHeader_RollsBack()
    begin
        VerifyCreate(0, true);
    end;

    /// <summary>Pick retains a successful document and its lines.</summary>
    [Test]
    procedure Pick_Success_KeepsDocument()
    begin
        VerifyCreate(0, false);
    end;

    /// <summary>PutAway refuses a post-insert failure without leaving a header.</summary>
    [Test]
    procedure PutAway_FailureAfterHeader_RollsBack()
    begin
        VerifyCreate(1, true);
    end;

    /// <summary>PutAway retains a successful document and its lines.</summary>
    [Test]
    procedure PutAway_Success_KeepsDocument()
    begin
        VerifyCreate(1, false);
    end;

    /// <summary>MovementLines refuses a post-insert failure without leaving a header.</summary>
    [Test]
    procedure MovementLines_FailureAfterHeader_RollsBack()
    begin
        VerifyCreate(2, true);
    end;

    /// <summary>MovementLines retains a successful document and its lines.</summary>
    [Test]
    procedure MovementLines_Success_KeepsDocument()
    begin
        VerifyCreate(2, false);
    end;

    /// <summary>MovementSource refuses a post-insert failure without leaving a header.</summary>
    [Test]
    procedure MovementSource_FailureAfterHeader_RollsBack()
    begin
        VerifyCreate(3, true);
    end;

    /// <summary>MovementSource retains a successful document and its lines.</summary>
    [Test]
    procedure MovementSource_Success_KeepsDocument()
    begin
        VerifyCreate(3, false);
    end;

    /// <summary>All three contracts promise rollback and keep their help chapters English in both locales.</summary>
    [Test]
    procedure Help_DescribesRollbackInBothLanguages()
    begin
        AssertRollbackHelp("Message Type ori"::"Warehouse.InventoryPick.Create");
        AssertRollbackHelp("Message Type ori"::"Warehouse.InventoryPutAway.Create");
        AssertRollbackHelp("Message Type ori"::"Warehouse.InventoryMovement.Create");
    end;

    /// <summary>#232 AC1: a lock while the pick is created answers Retryable.</summary>
    [Test]
    procedure PickCreate_Lock_IsRetryable()
    var
        Location: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
    begin
        OpenPostingDates();
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Pick.Create", '{"whseShipmentNo":"' + ShipmentHeader."No." + '"}', Database::"Warehouse Activity Header", true);
    end;

    /// <summary>#232 AC1: a lock while the put-away is created answers Retryable.</summary>
    [Test]
    procedure PutawayCreate_Lock_IsRetryable()
    var
        Location: Record Location;
        PostedReceiptHeader: Record "Posted Whse. Receipt Header";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
    begin
        OpenPostingDates();
        JnlHelper.CreatePostedReceipt(Location, PostedReceiptHeader, 5);
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Putaway.Create", '{"postedWhseReceiptNo":"' + PostedReceiptHeader."No." + '"}', Database::"Warehouse Activity Header", true);
    end;

    /// <summary>#232: an error that is not a lock keeps its code and gets no advice to retry.</summary>
    [Test]
    procedure PickCreate_OtherError_IsNotRetryable()
    var
        Location: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        Fault: Codeunit "Whse Create Fault ori";
        Confirmation: Codeunit "Whse Test Confirmation ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
        Response: JsonObject;
    begin
        OpenPostingDates();
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);
        Commit();
        Fault.ArmLock(Database::"Warehouse Activity Header", 'X232 another error.');
        BindSubscription(Fault);
        Assert.IsTrue(Confirmation.RunMessageInLanguage("Message Type ori"::"Warehouse.Pick.Create", '', '{"whseShipmentNo":"' + ShipmentHeader."No." + '"}', Response, 1033), 'The public response must be JSON.');
        UnbindSubscription(Fault);
        Assert.AreEqual('BusinessCentralError', TextValue(Response, 'code'), ResponseText(Response));
        Assert.AreEqual('X232 another error.', TextValue(Response, 'error'), ResponseText(Response));
        Assert.AreEqual('', TextValue(Response, 'nextStep'), ResponseText(Response));
    end;

    /// <summary>#232 AC2: a lock while a pick is registered answers Retryable.</summary>
    [Test]
    procedure PickRegister_Lock_IsRetryable()
    var
        Location: Record Location;
        ShipmentHeader: Record "Warehouse Shipment Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
        Response: JsonObject;
    begin
        OpenPostingDates();
        JnlHelper.CreateReleasedShipment(Location, ShipmentHeader, 5);
        Assert.IsTrue(ShipmentHelper.RunMessage("Message Type ori"::"Warehouse.Pick.Create", ShipmentHeader."No.", '', Response), 'The public response must be JSON.');
        Assert.IsTrue(ShipmentHelper.FindPickForShipment(ShipmentHeader."No.", ActivityHeader), ResponseText(Response));
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Pick.Register", '{"pickNo":"' + ActivityHeader."No." + '"}', Database::"Registered Whse. Activity Hdr.", true);
    end;

    /// <summary>#232 AC2: a lock while a put-away is registered answers Retryable.</summary>
    [Test]
    procedure PutawayRegister_Lock_IsRetryable()
    var
        Location: Record Location;
        PostedReceiptHeader: Record "Posted Whse. Receipt Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        Response: JsonObject;
    begin
        OpenPostingDates();
        JnlHelper.CreatePostedReceipt(Location, PostedReceiptHeader, 5);
        Assert.IsTrue(ReceiptHelper.RunMessage("Message Type ori"::"Warehouse.Putaway.Create", PostedReceiptHeader."No.", '', Response), 'The public response must be JSON.');
        Assert.IsTrue(ReceiptHelper.FindPutawayForPostedReceipt(PostedReceiptHeader."No.", ActivityHeader), ResponseText(Response));
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Putaway.Register", '{"putawayNo":"' + ActivityHeader."No." + '"}', Database::"Registered Whse. Activity Hdr.", true);
    end;

    /// <summary>#232 AC2: a lock while a receipt is previewed or posted answers Retryable.</summary>
    [Test]
    procedure ReceiptPreviewAndPost_Lock_IsRetryable()
    var
        Location: Record Location;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        ReceiptHeader: Record "Warehouse Receipt Header";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
    begin
        OpenPostingDates();
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(ReceiptHeader, PurchaseHeader);
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Receipt.PreviewPost", '{"receiptNo":"' + ReceiptHeader."No." + '"}', Database::"Purch. Rcpt. Header", true);
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Receipt.Post", '{"receiptNo":"' + ReceiptHeader."No." + '"}', Database::"Purch. Rcpt. Header", true);
    end;

    /// <summary>#232 AC2: a lock while a shipment is previewed or posted answers Retryable.</summary>
    [Test]
    procedure ShipmentPreviewAndPost_Lock_IsRetryable()
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
    begin
        OpenPostingDates();
        ShipmentHelper.SetupLocationAndItem(Location, Item, 20);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        ShipmentHelper.CreateWhseShipmentFromSalesOrder(ShipmentHeader, SalesHeader);
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Shipment.PreviewPost", '{"shipmentNo":"' + ShipmentHeader."No." + '"}', Database::"Sales Shipment Header", true);
        ContractAssert.AssertLockIsRetryable("Message Type ori"::"Warehouse.Shipment.Post", '{"shipmentNo":"' + ShipmentHeader."No." + '"}', Database::"Sales Shipment Header", true);
    end;

    /// <summary>#232 AC2: the help declares Retryable once for every type that writes, posts, registers, previews or prints, and for no other.</summary>
    [Test]
    procedure Help_DeclaresRetryableWhereAnswered()
    var
        ContractAssert: Codeunit "Whse Contract Assert ori";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        MessageType: Enum "Message Type ori";
        Contract: JsonObject;
        Token: JsonToken;
        ErrorToken: JsonToken;
        EffectToken: JsonToken;
        Answering: List of [Text];
        Ordinal: Integer;
        Found: Integer;
        Expected: Integer;
        TypeName: Text;
    begin
        Answering.AddRange('Warehouse.Receipt.PreviewPost', 'Warehouse.Shipment.PreviewPost', 'Warehouse.Document.Print');
        foreach Ordinal in ContractAssert.WarehouseTypes() do begin
            MessageType := Enum::"Message Type ori".FromInteger(Ordinal);
            TypeName := ContractAssert.TypeName(MessageType);
            Clear(Contract);
            ContractMgt.GetContract(MessageType, Contract);
            Contract.Get('effect', EffectToken);
            Expected := 0;
            if (TextValue(EffectToken.AsObject(), 'effect') in ['write', 'irreversible']) or Answering.Contains(TypeName) then
                Expected := 1;
            Found := 0;
            if Contract.Get('errors', Token) then
                foreach ErrorToken in Token.AsArray() do
                    if TextValue(ErrorToken.AsObject(), 'code') = 'Retryable' then begin
                        Found += 1;
                        Assert.AreEqual('Retry the same call after a few seconds; nothing was changed.', TextValue(ErrorToken.AsObject(), 'fix'), TypeName);
                        // Foundation adds the entry of the write types; the entries of this app carry the next step as well.
                        if TextValue(EffectToken.AsObject(), 'effect') <> 'write' then
                            Assert.AreEqual('Retry the same call after a few seconds; nothing was changed.', TextValue(ErrorToken.AsObject(), 'nextStep'), TypeName);
                    end;
            Assert.AreEqual(Expected, Found, 'Retryable entries in the help of ' + TypeName);
        end;
    end;

    local procedure AssertRollbackHelp(MessageType: Enum "Message Type ori")
    var
        Contract: Interface "Msg Contract ori";
        Discovery: Interface "Msg Discovery ori";
        Effect: JsonObject;
        Overview: Text;
        EnglishOverview: Text;
        OriginalLanguage: Integer;
    begin
        Contract := MessageType;
        Discovery := MessageType;
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Assert.IsTrue(Contract.GetEffect(Effect), 'The effect chapter must exist.');
        Assert.IsTrue(TextValue(Effect, 'changes').Contains('header and lines are rolled back'), ResponseText(Effect));
        Assert.IsTrue(Contract.GetOverview(Overview), 'The overview must exist.');
        EnglishOverview := Overview;
        Assert.IsTrue(Overview.Contains('header and lines are rolled back'), Overview);
        Assert.IsTrue(Discovery.GetSelectionDescription().Contains('failed creation leaves no inventory'), 'The catalogue describes rollback.');
        GlobalLanguage(1039);
        Assert.IsTrue(Contract.GetOverview(Overview), 'The Icelandic call must have help.');
        Assert.AreEqual(EnglishOverview, Overview, 'Help chapters stay English.');
        Assert.IsTrue(Discovery.GetSelectionDescription().Contains('verður eftir ef stofnun mistekst'), 'The Icelandic catalogue describes rollback.');
        GlobalLanguage(OriginalLanguage);
    end;

    local procedure VerifyCreate(Kind: Integer; FailCreation: Boolean)
    var
        Location: Record Location;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        AssemblyHeader: Record "Assembly Header";
        FromBin: Record Bin;
        ToBin: Record Bin;
        ExistingHeader: Record "Warehouse Activity Header";
        ActivityHeader: Record "Warehouse Activity Header";
        ActivityLine: Record "Warehouse Activity Line";
        Fault: Codeunit "Whse Create Fault ori";
        Helper: Codeunit "Whse Test Confirmation ori";
        MessageType: Enum "Message Type ori";
        ActivityType: Enum "Warehouse Activity Type";
        Response: JsonObject;
        Request: Text;
        BeforeCount: Integer;
        Attempt: Integer;
    begin
        OpenPostingDates();
        case Kind of
            0:
                begin
                    PrepareSalesOrderOnLocation(Location, Item, SalesHeader, true, true, false);
                    MessageType := MessageType::"Warehouse.InventoryPick.Create";
                    ActivityType := ActivityType::"Invt. Pick";
                    Request := '{"sourceDocument":"Sales Order","sourceNo":"' + SalesHeader."No." + '"}';
                end;
            1:
                begin
                    PreparePurchaseOrder(Location, Item, PurchaseHeader, true, true, false);
                    MessageType := MessageType::"Warehouse.InventoryPutAway.Create";
                    ActivityType := ActivityType::"Invt. Put-away";
                    Request := '{"sourceDocument":"Purchase Order","sourceNo":"' + PurchaseHeader."No." + '"}';
                end;
            2, 3:
                begin
                    PrepareBasicStock(Location, Item, FromBin, ToBin, 5);
                    MessageType := MessageType::"Warehouse.InventoryMovement.Create";
                    ActivityType := ActivityType::"Invt. Movement";
                    if Kind = 2 then
                        Request := '{"locationCode":"' + Location.Code + '","lines":[{"itemNo":"' + Item."No." + '","quantity":1,"fromBin":"' + FromBin.Code + '","toBin":"' + ToBin.Code + '"}]}'
                    else begin
                        PrepareAssembly(Location, Item, ToBin, AssemblyHeader);
                        Request := '{"sourceDocument":"Assembly Consumption","sourceNo":"' + AssemblyHeader."No." + '"}';
                    end;
                end;
        end;
        // An already existing empty document is outside this fix and must survive every call.
        ExistingHeader.Init();
        ExistingHeader.Type := ActivityType;
        ExistingHeader.Insert(true);
        ExistingHeader.Validate("Location Code", Location.Code);
        ExistingHeader.Modify(true);
        ActivityHeader.SetRange(Type, ActivityType);
        BeforeCount := ActivityHeader.Count();
        Commit();

        Fault.Arm(ActivityType, FailCreation);
        BindSubscription(Fault);
        for Attempt := 1 to 2 do begin
            Assert.IsTrue(Helper.RunMessageInLanguage(MessageType, '', Request, Response, GlobalLanguage()), 'The public response must be JSON.');
            if FailCreation then begin
                Assert.AreEqual('Error', TextValue(Response, 'status'), ResponseText(Response));
                Assert.IsTrue(TextValue(Response, 'error').Contains('X186 injected failure'), ResponseText(Response));
                Assert.IsTrue(Fault.FailedAfterInsert(), 'The injected error must occur after the header exists.');
                Assert.AreEqual(BeforeCount, ActivityHeader.Count(), 'A refused call must not leave any header, even without source or location.');
                Assert.IsFalse(ActivityHeader.Get(ActivityType, Fault.InsertedNo()), 'The inserted header must have rolled back.');
                ActivityLine.SetRange("Activity Type", ActivityType);
                ActivityLine.SetRange("No.", Fault.InsertedNo());
                Assert.IsTrue(ActivityLine.IsEmpty(), 'The refused call must not leave lines.');
            end else begin
                Assert.AreEqual('Success', TextValue(Response, 'status'), ResponseText(Response));
                Assert.IsTrue(ActivityHeader.Get(ActivityType, Fault.InsertedNo()), 'The successful header must survive.');
                ActivityLine.SetRange("Activity Type", ActivityType);
                ActivityLine.SetRange("No.", Fault.InsertedNo());
                Assert.IsFalse(ActivityLine.IsEmpty(), 'The successful document must have lines.');
                // Inline movements are intentionally repeatable; source documents return the existing activity.
                if Kind = 2 then
                    Assert.AreEqual(BeforeCount + Attempt, ActivityHeader.Count(), 'Every inline success creates a movement.')
                else
                    Assert.AreEqual(BeforeCount + 1, ActivityHeader.Count(), 'A repeated source call returns the existing activity.');
            end;
            Assert.IsTrue(ExistingHeader.Get(ActivityType, ExistingHeader."No."), 'Existing empty headers are never removed.');
        end;
        UnbindSubscription(Fault);
    end;

    local procedure OpenPostingDates()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        UserSetup: Record "User Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Allow Posting From", 0D);
        GeneralLedgerSetup.Validate("Allow Posting To", 0D);
        GeneralLedgerSetup.Modify(true);
        if UserSetup.Get(UserId()) then begin
            UserSetup.Validate("Allow Posting From", 0D);
            UserSetup.Validate("Allow Posting To", 0D);
            UserSetup.Modify(true);
        end;
    end;

    local procedure PrepareAssembly(var Location: Record Location; Item: Record Item; ToBin: Record Bin; var AssemblyHeader: Record "Assembly Header")
    var
        ParentItem: Record Item;
        AssemblyLine: Record "Assembly Line";
        ReleaseAssembly: Codeunit "Release Assembly Document";
    begin
        Location.Validate("Asm. Consump. Whse. Handling", Location."Asm. Consump. Whse. Handling"::"Inventory Movement");
        Location.Validate("To-Assembly Bin Code", ToBin.Code);
        Location.Modify(true);
        LibraryInventory.CreateItem(ParentItem);
        ParentItem.Rename(CopyStr('X' + ParentItem."No.", 1, MaxStrLen(ParentItem."No.")));
        LibraryAssembly.CreateAssemblyHeader(AssemblyHeader, WorkDate() + 1, ParentItem."No.", Location.Code, 1, '');
        LibraryAssembly.CreateAssemblyLine(AssemblyHeader, AssemblyLine, "BOM Component Type"::Item, Item."No.", Item."Base Unit of Measure", 1, 1, '');
        AssemblyLine.Validate("Location Code", Location.Code);
        AssemblyLine.Validate("Bin Code", ToBin.Code);
        AssemblyLine.Modify(true);
        ReleaseAssembly.Run(AssemblyHeader);
    end;

    local procedure PrepareSalesOrderOnLocation(var Location: Record Location; var Item: Record Item; var SalesHeader: Record "Sales Header"; ReleaseDocument: Boolean; RequirePick: Boolean; RequireShipment: Boolean)
    var
        Customer: Record Customer;
        SalesLine: Record "Sales Line";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
    begin
        LibraryWarehouse.CreateLocationWMS(Location, false, false, RequirePick, false, RequireShipment);
        Location.Rename(CopyStr('X' + Location.Code, 1, MaxStrLen(Location.Code)));
        EnsureInventoryPickNos();
        EnsureWarehouseEmployee(Location.Code);
        LibraryInventory.CreateItem(Item);
        Item.Rename(CopyStr('X' + Item."No.", 1, MaxStrLen(Item."No.")));
        ShipmentHelper.CreatePositiveAdjustment(Item."No.", Location.Code, 5);
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        SalesHeader.Validate("Location Code", Location.Code);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 1);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        if not ReleaseDocument then
            exit;
        ReleaseSalesDocument.Run(SalesHeader);
        SalesHeader.Get(SalesHeader."Document Type"::Order, SalesHeader."No.");
    end;

    local procedure EnsureInventoryPickNos()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        InventorySetup.Get();
        if InventorySetup."Inventory Pick Nos." = '' then
            InventorySetup.Validate("Inventory Pick Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        if InventorySetup."Posted Invt. Pick Nos." = '' then
            InventorySetup.Validate("Posted Invt. Pick Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        InventorySetup.Modify(true);
    end;

    local procedure PreparePurchaseOrder(var Location: Record Location; var Item: Record Item; var PurchaseHeader: Record "Purchase Header"; ReleaseDocument: Boolean; RequirePutAway: Boolean; RequireReceive: Boolean)
    var
        Vendor: Record Vendor;
        PurchaseLine: Record "Purchase Line";
        Bin: Record Bin;
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
        BinMandatory: Boolean;
    begin
        BinMandatory := RequirePutAway and not RequireReceive;
        LibraryWarehouse.CreateLocationWMS(Location, BinMandatory, RequirePutAway, false, RequireReceive, false);
        Location.Rename(CopyStr('X' + Location.Code, 1, MaxStrLen(Location.Code)));
        EnsureInventoryPutAwayNos();
        EnsureWarehouseEmployee(Location.Code);
        LibraryInventory.CreateItem(Item);
        Item.Rename(CopyStr('X' + Item."No.", 1, MaxStrLen(Item."No.")));
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        PurchaseHeader.Validate("Location Code", Location.Code);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine.Validate("Location Code", Location.Code);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        if BinMandatory then begin
            LibraryWarehouse.CreateBin(Bin, Location.Code, 'XPUT', '', '');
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

    local procedure PrepareBasicStock(var Location: Record Location; var Item: Record Item; var FromBin: Record Bin; var ToBin: Record Bin; Quantity: Decimal)
    begin
        EnsureInventoryMovementNos();
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        Location.Rename(CopyStr('X' + Location.Code, 1, MaxStrLen(Location.Code)));
        EnsureWarehouseEmployee(Location.Code);
        LibraryWarehouse.CreateBin(FromBin, Location.Code, 'XFROM-01', '', '');
        LibraryWarehouse.CreateBin(ToBin, Location.Code, 'XTO-01', '', '');
        LibraryInventory.CreateItem(Item);
        Item.Rename(CopyStr('X' + Item."No.", 1, MaxStrLen(Item."No.")));
        PostAdjustment(Item."No.", Location.Code, FromBin.Code, Quantity);
    end;

    local procedure EnsureInventoryMovementNos()
    var
        InventorySetup: Record "Inventory Setup";
        SeriesCode: Code[20];
    begin
        InventorySetup.Get();
        SeriesCode := LibraryUtility.GetGlobalNoSeriesCode();
        if InventorySetup."Internal Movement Nos." = '' then
            InventorySetup.Validate("Internal Movement Nos.", SeriesCode);
        if InventorySetup."Inventory Movement Nos." = '' then
            InventorySetup.Validate("Inventory Movement Nos.", SeriesCode);
        if InventorySetup."Registered Invt. Movement Nos." = '' then
            InventorySetup.Validate("Registered Invt. Movement Nos.", SeriesCode);
        InventorySetup.Modify(true);
    end;

    local procedure EnsureWarehouseEmployee(LocationCode: Code[10])
    var
        WarehouseEmployee: Record "Warehouse Employee";
        UserCode: Code[50];
    begin
        UserCode := CopyStr(UserId(), 1, MaxStrLen(UserCode));
        if UserCode = '' then
            exit;
        if WarehouseEmployee.Get(UserCode, LocationCode) then
            exit;
        WarehouseEmployee.Init();
        WarehouseEmployee."User ID" := UserCode;
        WarehouseEmployee."Location Code" := LocationCode;
        WarehouseEmployee.Default := false;
        WarehouseEmployee.Insert(true);
    end;

    local procedure PostAdjustment(ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
        ItemJournalTemplate: Record "Item Journal Template";
        ItemJournalBatch: Record "Item Journal Batch";
    begin
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplate, ItemJournalTemplate.Type::Item);
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type::Item, ItemJournalTemplate.Name);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name, "Item Ledger Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Validate("Bin Code", BinCode);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalTemplate.Name, ItemJournalBatch.Name);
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

}
