namespace Origo.Bifrost.Warehouse;

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.InternalDocument;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Worksheet;
using Origo.Bifrost;

/// <summary>
/// Refuses generic Data.Records.Set against warehouse tables that have a dedicated message type.
/// Reads via Data.Records.Get stay allowed. Force does not reopen these blocks.
/// While Foundation setup mode is active for the calling, approved session source, Bin and Bin Content Default are open,
/// because they are master data of a take-over (#196). Documents, journals, worksheet lines and quantities stay closed.
/// </summary>
codeunit 10078458 "Whse Data Restrict ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsTableWriteRestrictedForDataRecords', '', false, false)]
    local procedure RestrictWarehouseDocumentTablesFromWrite(TableNo: Integer; var IsRestricted: Boolean)
    begin
        if IsWarehouseDocumentTable(TableNo) then
            if not IsOpenedBySetupMode(TableNo) then
                IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsFieldWriteRestrictedForDataRecords', '', false, false)]
    local procedure RestrictDefaultBinFieldFromWrite(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    var
        BinContent: Record "Bin Content";
    begin
        if (TableNo = Database::"Bin Content") and (FieldNo = BinContent.FieldNo(Default)) then
            if not IsOpenedBySetupMode(TableNo) then
                IsRestricted := true;
        if IsMovementCreateField(TableNo, FieldNo) or IsWorksheetQtyToHandleField(TableNo, FieldNo) or IsActivityQuantityField(TableNo, FieldNo) or IsActivityBinField(TableNo, FieldNo) or IsActivityZoneField(TableNo, FieldNo) or IsInventoryPickTrackingField(TableNo, FieldNo) or IsInventoryPutAwayExpirationField(TableNo, FieldNo) or IsActivityPackageField(TableNo, FieldNo) or IsPhysInventoryField(TableNo, FieldNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnGetDedicatedMessageTypeHintForWrite', '', false, false)]
    local procedure HintBinTableWrite(TableNo: Integer; var Hint: Text)
    begin
        if TableNo = Database::Bin then
            Hint := 'Warehouse.Bin.Create, Warehouse.Bin.Get';
        // The activity line stays wholly write-restricted. Foundation answers that table block before a field hint,
        // so the generic write names every dedicated activity type. The field hint below stays the precise pointer.
        if TableNo = Database::"Warehouse Activity Line" then
            Hint := 'Warehouse.Pick.Register, Warehouse.Putaway.Register, Warehouse.Movement.Register, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post, Warehouse.InventoryMovement.Create, Warehouse.InventoryMovement.Register, Warehouse.ActivityLine.Split, Warehouse.ActivityLine.ChangeBin, Warehouse.ActivityLine.SetQtyToHandle, Warehouse.ActivityLine.AssignTracking';
        // The warehouse journal line stays wholly write-restricted (#48, #49); the Qty. (Phys. Inventory) field hint below is the precise pointer.
        if TableNo = Database::"Warehouse Journal Line" then
            Hint := 'Warehouse.Journal.Create, Warehouse.Journal.Register, Warehouse.PhysInventory.Calculate, Warehouse.PhysInventory.Register';
        // Internal put-aways and picks are written only through their create types (#106).
        if TableNo in [Database::"Whse. Internal Put-away Header", Database::"Whse. Internal Put-away Line"] then
            Hint := 'Warehouse.InternalPutaway.Create';
        if TableNo in [Database::"Whse. Internal Pick Header", Database::"Whse. Internal Pick Line"] then
            Hint := 'Warehouse.InternalPick.Create';
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnGetDedicatedMessageTypeHintForField', '', false, false)]
    local procedure HintDefaultBinField(TableNo: Integer; FieldNo: Integer; var Hint: Text)
    var
        BinContent: Record "Bin Content";
    begin
        if (TableNo = Database::"Bin Content") and (FieldNo = BinContent.FieldNo(Default)) then
            Hint := 'Warehouse.DefaultBin.Set';
        if IsMovementCreateField(TableNo, FieldNo) then
            Hint := 'Warehouse.BinReplenishment.Calculate, Warehouse.Movement.Create';
        if IsWorksheetQtyToHandleField(TableNo, FieldNo) then
            Hint := 'Warehouse.BinReplenishment.Calculate, Warehouse.Movement.Create, Warehouse.Worksheet.GetDocuments, Warehouse.Worksheet.CreateActivities';
        if IsActivityQuantityField(TableNo, FieldNo) then
            Hint := 'Warehouse.ActivityLine.SetQtyToHandle, Warehouse.ActivityLine.Split, Warehouse.Movement.Register, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post, Warehouse.InventoryMovement.Create, Warehouse.InventoryMovement.Register';
        if IsActivityBinField(TableNo, FieldNo) then
            Hint := 'Warehouse.ActivityLine.ChangeBin, Warehouse.Movement.Register, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post, Warehouse.InventoryMovement.Create, Warehouse.InventoryMovement.Register';
        if IsActivityZoneField(TableNo, FieldNo) then
            Hint := 'Warehouse.ActivityLine.ChangeBin, Warehouse.Movement.Register';
        if IsInventoryPickTrackingField(TableNo, FieldNo) then
            Hint := 'Warehouse.ActivityLine.AssignTracking, Warehouse.InventoryPick.Create, Warehouse.InventoryPick.Post, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post';
        if IsInventoryPutAwayExpirationField(TableNo, FieldNo) then
            Hint := 'Warehouse.ActivityLine.AssignTracking, Warehouse.InventoryPutAway.Create, Warehouse.InventoryPutAway.Post';
        if IsActivityPackageField(TableNo, FieldNo) then
            Hint := 'Warehouse.ActivityLine.AssignTracking';
        if IsPhysInventoryField(TableNo, FieldNo) then
            Hint := 'Warehouse.PhysInventory.Calculate, Warehouse.PhysInventory.Register';
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsFieldWriteRestrictedForDataRecords', '', false, false)]
    local procedure RestrictDocumentFlowFieldsFromWrite(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    begin
        // Shipment status and the receipt and shipment quantities belong to the release, reopen and post types (#53, #54).
        if IsShipmentStatusField(TableNo, FieldNo) or IsReceiptQuantityField(TableNo, FieldNo) or IsShipmentQuantityField(TableNo, FieldNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnGetDedicatedMessageTypeHintForWrite', '', false, false)]
    local procedure HintDocumentFlowTableWrite(TableNo: Integer; var Hint: Text)
    begin
        // These tables stay wholly write-restricted, so the table hint names the dedicated types that change them.
        case TableNo of
            Database::"Warehouse Shipment Header":
                Hint := 'Warehouse.Document.Update, Warehouse.Shipment.Release, Warehouse.Shipment.Reopen, Warehouse.Shipment.GetSourceDocuments';
            Database::"Warehouse Receipt Line":
                Hint := 'Warehouse.Document.Update, Warehouse.Receipt.Post, Warehouse.Receipt.GetSourceDocuments, Warehouse.Receipt.CalculateCrossDock';
            Database::"Warehouse Shipment Line":
                Hint := 'Warehouse.Document.Update, Warehouse.Shipment.Post, Warehouse.Shipment.GetSourceDocuments';
            Database::"Warehouse Receipt Header":
                Hint := 'Warehouse.Document.Update, Warehouse.Receipt.Post, Warehouse.Receipt.GetSourceDocuments, Warehouse.Receipt.CalculateCrossDock';
            Database::"Warehouse Activity Header":
                Hint := 'Warehouse.Activity.Assign, Warehouse.Pick.Register, Warehouse.Putaway.Register, Warehouse.Movement.Register';
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnGetDedicatedMessageTypeHintForField', '', false, false)]
    local procedure HintDocumentFlowField(TableNo: Integer; FieldNo: Integer; var Hint: Text)
    var
        ReceiptLine: Record "Warehouse Receipt Line";
    begin
        if (TableNo = Database::"Warehouse Receipt Line") and (FieldNo in [ReceiptLine.FieldNo("Qty. to Cross-Dock"), ReceiptLine.FieldNo("Qty. to Cross-Dock (Base)")]) then
            Hint := 'Warehouse.Receipt.CalculateCrossDock';
        if IsShipmentStatusField(TableNo, FieldNo) then
            Hint := 'Warehouse.Shipment.Release, Warehouse.Shipment.Reopen';
        if IsReceiptQuantityField(TableNo, FieldNo) then
            Hint := 'Warehouse.Receipt.Post';
        if IsShipmentQuantityField(TableNo, FieldNo) then
            Hint := 'Warehouse.Shipment.Post';
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Bifrost Setup Mode ori", OnCollectSetupModeScope, '', false, false)]
    local procedure AppendSetupModeScope(var ScopeText: TextBuilder)
    var
        ScopeTxt: Label 'Bifrost Warehouse: setup mode also opens Data.Records.Set writes for bins and for the Default field of bin content. At a location with directed put-away and pick, create new bins with Warehouse.Bin.Create; new bin content cannot be added there with Data.Records.Set. Warehouse documents, warehouse journals, warehouse worksheet lines and quantity fields stay closed. Explicit Field Access rows and Business Central permissions still apply.', Comment = 'is-IS=Bifrost Warehouse: uppsetningarhamur opnar einnig skrif með Data.Records.Set fyrir hólf og reitinn Sjálfgefið í innihaldi hólfs. Á staðsetningu með beinum frágangi og tínslu eru ný hólf stofnuð með Warehouse.Bin.Create; þar er ekki hægt að bæta við nýju innihaldi hólfs með Data.Records.Set. Vöruhúsaskjöl, vöruhúsabækur, línur í vöruhúsavinnublaði og magnreitir eru áfram lokuð. Skráðar línur reitaaðgangs og heimildir Business Central gilda áfram.';
    begin
        ScopeText.AppendLine(ScopeTxt);
    end;

    // Only the public facade decides: the approved source of the running message inside the active setup window.
    local procedure IsOpenedBySetupMode(TableNo: Integer): Boolean
    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
    begin
        if not (TableNo in [Database::Bin, Database::"Bin Content"]) then
            exit(false);
        exit(SetupMode.IsActive());
    end;

    local procedure IsShipmentStatusField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ShipmentHeader: Record "Warehouse Shipment Header";
    begin
        exit((TableNo = Database::"Warehouse Shipment Header") and (FieldNo = ShipmentHeader.FieldNo(Status)));
    end;

    local procedure IsReceiptQuantityField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ReceiptLine: Record "Warehouse Receipt Line";
    begin
        exit((TableNo = Database::"Warehouse Receipt Line") and (FieldNo = ReceiptLine.FieldNo("Qty. to Receive")));
    end;

    local procedure IsShipmentQuantityField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ShipmentLine: Record "Warehouse Shipment Line";
    begin
        exit((TableNo = Database::"Warehouse Shipment Line") and (FieldNo = ShipmentLine.FieldNo("Qty. to Ship")));
    end;

    local procedure IsMovementCreateField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        WorksheetLine: Record "Whse. Worksheet Line";
    begin
        if TableNo <> Database::"Whse. Worksheet Line" then
            exit(false);
        exit(FieldNo in [
            WorksheetLine.FieldNo("From Bin Code"),
            WorksheetLine.FieldNo("To Bin Code")]);
    end;

    local procedure IsWorksheetQtyToHandleField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        WorksheetLine: Record "Whse. Worksheet Line";
    begin
        if TableNo <> Database::"Whse. Worksheet Line" then
            exit(false);
        exit(FieldNo = WorksheetLine.FieldNo("Qty. to Handle"));
    end;

    local procedure IsActivityQuantityField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        if TableNo <> Database::"Warehouse Activity Line" then
            exit(false);
        exit(FieldNo = ActivityLine.FieldNo("Qty. to Handle"));
    end;

    local procedure IsActivityBinField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        if TableNo <> Database::"Warehouse Activity Line" then
            exit(false);
        exit(FieldNo = ActivityLine.FieldNo("Bin Code"));
    end;

    local procedure IsActivityPackageField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        if TableNo <> Database::"Warehouse Activity Line" then
            exit(false);
        exit(FieldNo = ActivityLine.FieldNo("Package No."));
    end;

    local procedure IsPhysInventoryField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        JournalLine: Record "Warehouse Journal Line";
    begin
        if TableNo <> Database::"Warehouse Journal Line" then
            exit(false);
        exit(FieldNo = JournalLine.FieldNo("Qty. (Phys. Inventory)"));
    end;

    local procedure IsActivityZoneField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        if TableNo <> Database::"Warehouse Activity Line" then
            exit(false);
        exit(FieldNo = ActivityLine.FieldNo("Zone Code"));
    end;

    local procedure IsInventoryPickTrackingField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        if TableNo <> Database::"Warehouse Activity Line" then
            exit(false);
        exit(FieldNo in [
            ActivityLine.FieldNo("Lot No."),
            ActivityLine.FieldNo("Serial No.")]);
    end;

    local procedure IsInventoryPutAwayExpirationField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        if TableNo <> Database::"Warehouse Activity Line" then
            exit(false);
        exit(FieldNo = ActivityLine.FieldNo("Expiration Date"));
    end;

    local procedure IsWarehouseDocumentTable(TableNo: Integer): Boolean
    begin
        exit(TableNo in [
            Database::"Warehouse Shipment Header",
            Database::"Warehouse Shipment Line",
            Database::"Warehouse Receipt Header",
            Database::"Warehouse Receipt Line",
            Database::"Warehouse Activity Header",
            Database::"Warehouse Activity Line",
            Database::"Warehouse Journal Line",
            Database::"Whse. Internal Put-away Header",
            Database::"Whse. Internal Put-away Line",
            Database::"Whse. Internal Pick Header",
            Database::"Whse. Internal Pick Line",
            Database::Bin]);
    end;
}
