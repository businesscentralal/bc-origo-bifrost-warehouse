namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;

/// <summary>Manually bound failure injection after inventory activity header insertion (#186).</summary>
codeunit 97010 "Whse Create Fault ori"
{
    EventSubscriberInstance = Manual;

    var
        ActivityType: Enum "Warehouse Activity Type";
        HeaderNo: Code[20];
        FailCreation: Boolean;
        DidFail: Boolean;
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
