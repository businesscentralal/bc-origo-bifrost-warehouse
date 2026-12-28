namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Ledger;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// #178: the warehouse journal registrations ask for expectedCount when the location is sent in data,
/// and every irreversible warehouse type declares a target Foundation can read.
/// </summary>
codeunit 97097 "Whse Confirm Target Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Helper: Codeunit "Whse Jnl Test Helper ori";

    /// <summary>AC1-AC3: Warehouse.Journal.Register with the location in data.</summary>
    [Test]
    procedure JournalRegister_LocationInData_AsksForTheCount()
    begin
        VerifyJournalRegister(false);
    end;

    /// <summary>AC3: Warehouse.Journal.Register with the location as the subject.</summary>
    [Test]
    procedure JournalRegister_LocationAsSubject_AsksForTheCount()
    begin
        VerifyJournalRegister(true);
    end;

    /// <summary>AC1-AC3: Warehouse.PhysInventory.Register with the location in data.</summary>
    [Test]
    procedure PhysInventoryRegister_LocationInData_AsksForTheCount()
    begin
        VerifyPhysInventoryRegister(false);
    end;

    /// <summary>AC3: Warehouse.PhysInventory.Register with the location as the subject.</summary>
    [Test]
    procedure PhysInventoryRegister_LocationAsSubject_AsksForTheCount()
    begin
        VerifyPhysInventoryRegister(true);
    end;

    /// <summary>Every irreversible type of this app declares a target from which Foundation can read an identifier.</summary>
    [Test]
    procedure IrreversibleTypes_HaveAReadableTarget()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        MessageType: Enum "Message Type ori";
        Contract: JsonObject;
        Ordinal: Integer;
        Checked: Integer;
    begin
        // The app's object range: the types Bifrost Warehouse adds to the enum.
        foreach Ordinal in Enum::"Message Type ori".Ordinals() do
            if (Ordinal >= 10078385) and (Ordinal <= 10078484) then begin
                MessageType := Enum::"Message Type ori".FromInteger(Ordinal);
                Clear(Contract);
                if ContractMgt.GetContract(MessageType, Contract) then
                    if IsIrreversible(Contract) then begin
                        AssertReadableTarget(Contract, Format(MessageType));
                        Checked += 1;
                    end;
            end;
        // The ten posting and registering types. A new one raises the number; it must never drop to zero unnoticed.
        Assert.IsTrue(Checked >= 10, 'The irreversible warehouse types must be found. Found: ' + Format(Checked));
    end;

    local procedure VerifyJournalRegister(LocationAsSubject: Boolean)
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        RequestText: Text;
        Subject: Text;
    begin
        RequireConfirmation();
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, JournalBatch);
        Helper.AssertSuccess(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', '{' + BatchKeys(JournalBatch, false) + ',"lines":[{"itemNo":"' + Item."No." + '","binCode":"' + Bin.Code + '","quantity":5}]}'));
        RequestText := BatchKeys(JournalBatch, LocationAsSubject);
        if LocationAsSubject then
            Subject := Location.Code;

        VerifyConfirmation(Enum::"Message Type ori"::"Warehouse.Journal.Register", Subject, RequestText, JournalBatch, Item."No.");
    end;

    local procedure VerifyPhysInventoryRegister(LocationAsSubject: Boolean)
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        RequestText: Text;
        Subject: Text;
    begin
        RequireConfirmation();
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.StockBin(Bin, Item."No.", 5);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::"Physical Inventory", Location.Code, JournalBatch);
        Helper.AssertSuccess(Helper.RunType(Enum::"Message Type ori"::"Warehouse.PhysInventory.Calculate", '', '{' + BatchKeys(JournalBatch, false) + ',"itemNo":"' + Item."No." + '","documentNo":"COUNT-178"}'));
        RequestText := BatchKeys(JournalBatch, LocationAsSubject);
        if LocationAsSubject then
            Subject := Location.Code;

        VerifyConfirmation(Enum::"Message Type ori"::"Warehouse.PhysInventory.Register", Subject, RequestText, JournalBatch, Item."No.");
    end;

    local procedure VerifyConfirmation(MessageType: Enum "Message Type ori"; Subject: Text; Keys: Text; JournalBatch: Record "Warehouse Journal Batch"; ItemNo: Code[20])
    var
        JournalLine: Record "Warehouse Journal Line";
        WarehouseEntry: Record "Warehouse Entry";
        ResponseJson: JsonObject;
        LineCount: Integer;
        EntryCount: Integer;
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        JournalLine.SetRange("Item No.", ItemNo);
        WarehouseEntry.SetRange("Item No.", ItemNo);
        LineCount := JournalLine.Count();
        EntryCount := WarehouseEntry.Count();
        Assert.AreEqual(1, LineCount, 'The fixture has one journal line.');

        ResponseJson := Send(MessageType, Subject, '{' + Keys + '}');
        Helper.ExpectError(ResponseJson, 'ConfirmationRequired', '');
        Assert.AreEqual(1, Helper.IntegerValue(ResponseJson, 'expected'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(LineCount, JournalLine.Count(), 'A preview registers nothing.');
        Assert.AreEqual(EntryCount, WarehouseEntry.Count(), 'A preview writes no warehouse entry.');

        Helper.ExpectError(Send(MessageType, Subject, '{' + Keys + ',"expectedCount":2}'), 'ConfirmationMismatch', '');
        Assert.AreEqual(LineCount, JournalLine.Count(), 'A mismatch registers nothing.');
        Assert.AreEqual(EntryCount, WarehouseEntry.Count(), 'A mismatch writes no warehouse entry.');

        Helper.AssertSuccess(Send(MessageType, Subject, '{' + Keys + ',"expectedCount":1}'));
        Assert.IsTrue(JournalLine.IsEmpty(), 'The confirmed call registers and deletes the line.');
    end;

    /// <summary>One dispatch exactly as sent: no automatic confirmation.</summary>
    local procedure Send(MessageType: Enum "Message Type ori"; Subject: Text; RequestText: Text) ResponseJson: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseContentType: Text[100];
        ResponseText: Text;
    begin
        RequestContent.AddText(RequestText);
        Dispatcher.Execute(MessageType, Enum::"Message Version ori"::"1.0", CopyStr(Subject, 1, 250),
            'Bifrost Warehouse Tests', 'text/json', RequestContent, ResponseContent, ResponseContentType, false);
        ResponseContent.GetSubText(ResponseText, 1, ResponseContent.Length());
        Assert.IsTrue(ResponseJson.ReadFrom(ResponseText), 'The response should be JSON.');
    end;

    local procedure BatchKeys(JournalBatch: Record "Warehouse Journal Batch"; WithoutLocation: Boolean): Text
    var
        Keys: Text;
    begin
        Keys := '"journalTemplateName":"' + JournalBatch."Journal Template Name" + '","journalBatchName":"' + JournalBatch.Name + '"';
        if not WithoutLocation then
            Keys += ',"locationCode":"' + JournalBatch."Location Code" + '"';
        exit(Keys);
    end;

    /// <summary>Turns the company's confirmation requirement on. Test isolation puts the old value back.</summary>
    local procedure RequireConfirmation()
    var
        SetupRef: RecordRef;
        RequireRef: FieldRef;
    begin
        // The field is internal to Foundation, so it is reached by number: 36 = Require Irreversible Confirm.
        SetupRef.Open(Database::"Setup ori");
        if SetupRef.FindFirst() then begin
            RequireRef := SetupRef.Field(36);
            Assert.AreEqual('Require Irreversible Confirm', RequireRef.Name(), 'Field 36 must still be the confirmation requirement.');
            RequireRef.Value(true);
            SetupRef.Modify(false);
        end;
        SetupRef.Close();
    end;

    local procedure IsIrreversible(Contract: JsonObject): Boolean
    var
        Effect: JsonToken;
        Kind: JsonToken;
    begin
        if not Contract.Get('effect', Effect) then
            exit(false);
        if not Effect.AsObject().Get('effect', Kind) then
            exit(false);
        exit(Kind.AsValue().AsText() = 'irreversible');
    end;

    // Mirrors Foundation's "Default Confirm ori": the target source is split on commas and each "data." part
    // is looked up as one key of the request. Any other shape is silently skipped there.
    local procedure AssertReadableTarget(Contract: JsonObject; TypeName: Text)
    var
        Targets: JsonToken;
        Target: JsonToken;
        Source: JsonToken;
        Path: Text;
        DataKeys: Integer;
    begin
        Assert.IsTrue(Contract.Get('target', Targets), TypeName + ' declares a target.');
        foreach Target in Targets.AsArray() do begin
            Assert.IsTrue(Target.AsObject().Get('source', Source), TypeName + ' target has a source.');
            foreach Path in Source.AsValue().AsText().Split(',') do begin
                Path := Path.Trim();
                if Path <> 'subject' then begin
                    Assert.IsTrue(Path.StartsWith('data.'), TypeName + ' target part is not subject or data.<key>: ' + Path);
                    Assert.IsTrue(IsSingleKey(CopyStr(Path, 6)), TypeName + ' target part is not one request key: ' + Path);
                    DataKeys += 1;
                end;
            end;
        end;
        Assert.IsTrue(DataKeys > 0, TypeName + ' target names no data key.');
    end;

    local procedure IsSingleKey(Name: Text): Boolean
    begin
        exit((Name <> '') and (DelChr(Name, '=', 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789') = ''));
    end;
}
