namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Purchases.History;
using Microsoft.Sales.History;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Activity.History;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.InternalDocument;

/// <summary>Manually bound failure injection: after inventory activity header insertion (#186), or a lock error on a table write (#232).</summary>
codeunit 97010 "Whse Create Fault ori"
{
    EventSubscriberInstance = Manual;

    var
        ActivityType: Enum "Warehouse Activity Type";
        HeaderNo: Code[20];
        FailCreation: Boolean;
        DidFail: Boolean;
        LockedTableNo: Integer;
        LockText: Text;
        InjectedErr: Label 'X186 injected failure after inventory header insertion.', Locked = true;

    /// <summary>Limits observation to the activity under test and optionally injects an error.</summary>
    /// <param name="NewActivityType">Activity type under test.</param>
    /// <param name="NewFailCreation">Whether to refuse creation.</param>
    internal procedure Arm(NewActivityType: Enum "Warehouse Activity Type"; NewFailCreation: Boolean)
    begin
        ActivityType := NewActivityType;
        FailCreation := NewFailCreation;
        Clear(HeaderNo);
        DidFail := false;
    end;

    /// <summary>Raises the text of a platform lock or deadlock at the next write to a table (#232).</summary>
    /// <param name="NewLockedTableNo">The table another session holds.</param>
    /// <param name="NewLockText">The complete platform error text.</param>
    internal procedure ArmLock(NewLockedTableNo: Integer; NewLockText: Text)
    begin
        LockedTableNo := NewLockedTableNo;
        LockText := NewLockText;
        DidFail := false;
    end;

    /// <summary>Returns whether the lock error was raised.</summary>
    /// <returns>True after the locked table was written.</returns>
    internal procedure LockRaised(): Boolean
    begin
        exit(DidFail);
    end;

    /// <summary>Returns the inserted header number, including after transaction rollback.</summary>
    /// <returns>The header number.</returns>
    internal procedure InsertedNo(): Code[20]
    begin
        exit(HeaderNo);
    end;

    /// <summary>Returns whether the deliberate error was raised after a persisted header was read.</summary>
    /// <returns>True after the injection point was reached.</returns>
    internal procedure FailedAfterInsert(): Boolean
    begin
        exit(DidFail);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Warehouse Activity Header", 'OnAfterInsertEvent', '', false, false)]
    local procedure ObserveHeader(var Rec: Record "Warehouse Activity Header"; RunTrigger: Boolean)
    begin
        if (not Rec.IsTemporary()) and (Rec.Type = ActivityType) then
            HeaderNo := Rec."No.";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Inventory Pick/Movement", 'OnBeforeMakeWarehouseActivityLine', '', false, false)]
    local procedure FailPickOrMovement()
    begin
        FailAfterInsert();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Inventory Put-away", 'OnInsertWhseActivLineOnBeforeCommit', '', false, false)]
    local procedure ObservePutAway(var WhseActivHeader: Record "Warehouse Activity Header")
    begin
        // This event is before the standard COMMIT; inject at the following line event instead.
        if WhseActivHeader.Type = ActivityType then
            HeaderNo := WhseActivHeader."No.";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Inventory Put-away", 'OnBeforeInsertWhseActivLine', '', false, false)]
    local procedure FailPutAway()
    begin
        FailAfterInsert();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Warehouse Activity Header", 'OnAfterInsertEvent', '', false, false)]
    local procedure LockActivityHeaderInsert(var Rec: Record "Warehouse Activity Header"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Warehouse Activity Header");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Warehouse Activity Header", 'OnAfterModifyEvent', '', false, false)]
    local procedure LockActivityHeaderModify(var Rec: Record "Warehouse Activity Header"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Warehouse Activity Header");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Registered Whse. Activity Hdr.", 'OnAfterInsertEvent', '', false, false)]
    local procedure LockRegisteredHeaderInsert(var Rec: Record "Registered Whse. Activity Hdr."; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Registered Whse. Activity Hdr.");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Rcpt. Header", 'OnAfterInsertEvent', '', false, false)]
    local procedure LockPurchaseReceiptInsert(var Rec: Record "Purch. Rcpt. Header"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Purch. Rcpt. Header");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Shipment Header", 'OnAfterInsertEvent', '', false, false)]
    local procedure LockSalesShipmentInsert(var Rec: Record "Sales Shipment Header"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Sales Shipment Header");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Warehouse Receipt Header", 'OnAfterModifyEvent', '', false, false)]
    local procedure LockReceiptHeaderModify(var Rec: Record "Warehouse Receipt Header"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Warehouse Receipt Header");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Warehouse Receipt Line", 'OnAfterModifyEvent', '', false, false)]
    local procedure LockReceiptLineModify(var Rec: Record "Warehouse Receipt Line"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Warehouse Receipt Line");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Whse. Internal Pick Header", 'OnAfterInsertEvent', '', false, false)]
    local procedure LockInternalPickInsert(var Rec: Record "Whse. Internal Pick Header"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Whse. Internal Pick Header");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Whse. Internal Put-away Header", 'OnAfterInsertEvent', '', false, false)]
    local procedure LockInternalPutAwayInsert(var Rec: Record "Whse. Internal Put-away Header"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            RaiseLock(Database::"Whse. Internal Put-away Header");
    end;

    local procedure RaiseLock(TableNo: Integer)
    begin
        if (LockText = '') or (TableNo <> LockedTableNo) then
            exit;
        DidFail := true;
        Error(LockText);
    end;

    local procedure FailAfterInsert()
    var
        Header: Record "Warehouse Activity Header";
    begin
        if not FailCreation then
            exit;
        if HeaderNo = '' then
            exit;
        Header.Get(ActivityType, HeaderNo);
        DidFail := true;
        Error(InjectedErr);
    end;
}
