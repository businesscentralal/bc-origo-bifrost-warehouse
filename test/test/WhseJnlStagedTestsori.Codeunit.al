namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Foundation.AuditCodes;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Tracking;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Tracking;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>
/// Tests the staged input and output of Warehouse.Journal.Create (#197) through the public dispatcher.
/// </summary>
codeunit 97064 "Whse Jnl Staged Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        Helper: Codeunit "Whse Jnl Test Helper ori";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        FailDescription: Text;
        FailAfterConsume: Boolean;
        InjectedErr: Label 'X197 injected failure.', Locked = true;

    /// <summary>AC1, AC2, AC4: 1,000 records in one call with fields the array does not offer; the file is used once.</summary>
    [Test]
    procedure Staged_ThousandLines_CreatesAllAndUsesTheFile()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        ReasonCode: Record "Reason Code";
        JournalBatch: Record "Warehouse Journal Batch";
        JournalLine: Record "Warehouse Journal Line";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
        Number: Integer;
    begin
        CreateItemBatch(Location, Item, Bin, JournalBatch);
        CreateReasonCode(ReasonCode);
        for Number := 1 to 1000 do begin
            Fields := ItemFields(Item."No.", Bin.Code, 1);
            Fields.Add('ReasonCode', ReasonCode.Code);
            Fields.Add('Description', 'Row ' + Format(Number, 0, 9));
            AddRecord(Records, Fields);
        end;
        StagingId := Stage(Records);

        ResponseJson := Send(JournalBatch, ',"registeringDate":"2027-01-15","stagingId":"' + StagingId + '"');

        Helper.AssertSuccess(ResponseJson);
        Assert.IsTrue(Helper.BooleanValue(ResponseJson, 'stagingConsumed'), 'The file is reported used.');
        Assert.IsFalse(ResponseJson.Contains('staged') or ResponseJson.Contains('stagingId'), 'Inline output makes no new file.');
        Assert.AreEqual(1000, Helper.ArrayValue(ResponseJson, 'lineNos').Count(), 'Every record has a line number.');
        Assert.AreEqual(1000, Helper.ArrayValue(ResponseJson, 'lines').Count(), 'Inline output lists every line.');
        FilterBatch(JournalLine, JournalBatch);
        Assert.AreEqual(1000, JournalLine.Count(), 'Every line is written.');
        JournalLine.SetRange("Reason Code", ReasonCode.Code);
        JournalLine.SetRange("Registering Date", 20270115D);
        Assert.AreEqual(1000, JournalLine.Count(), 'A field the array does not offer is set, and the date comes from the request.');
        JournalLine.FindLast();
        Assert.AreEqual('Row 1000', JournalLine.Description, 'The description comes from the record.');
        Assert.AreEqual(Bin.Code, JournalLine."To Bin Code", 'The bin receives the quantity.');
        Assert.IsFalse(IsStaged(StagingId), 'The staged file is gone.');

        ResponseJson := Send(JournalBatch, ',"stagingId":"' + StagingId + '"');
        Helper.ExpectError(ResponseJson, 'RecordNotFound', '');
        FilterBatch(JournalLine, JournalBatch);
        Assert.AreEqual(1000, JournalLine.Count(), 'The second call adds no line.');
    end;

    /// <summary>AC9: item journal lines and their tracking lines are the same on both paths, also for -1 of a serial number.</summary>
    [Test]
    procedure Staged_ItemJournal_EqualsLines()
    var
        Location: Record Location;
        Bin: Record Bin;
        PlainItem: Record Item;
        LotItem: Record Item;
        SerialItem: Record Item;
        PackageItem: Record Item;
        ItemVariant: Record "Item Variant";
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        StockBatch: Record "Warehouse Journal Batch";
        LinesBatch: Record "Warehouse Journal Batch";
        StagedBatch: Record "Warehouse Journal Batch";
        JournalLine: Record "Warehouse Journal Line";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        LinesText: Text;
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.CreateItem(PlainItem);
        LibraryInventory.CreateItemVariant(ItemVariant, PlainItem."No.");
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, PlainItem."No.", 6);
        CreateTrackedItem(LotItem, false, true, false);
        CreateTrackedItem(SerialItem, true, false, false);
        CreateTrackedItem(PackageItem, false, false, true);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, StockBatch);
        Helper.AssertSuccess(Send(StockBatch, ',"lines":[' +
            ItemLine(SerialItem."No.", Bin.Code, '1', ',"serialNo":"SN-1"') + ',' +
            ItemLine(PlainItem."No.", Bin.Code, '5', ',"unitOfMeasureCode":"' + ItemUnitOfMeasure.Code + '"') + ',' +
            ItemLine(LotItem."No.", Bin.Code, '9', ',"lotNo":"LOT-1","expirationDate":"2028-05-31"') + ']'));
        Helper.AssertSuccess(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Journal.Register", '', '{' + BatchKeys(StockBatch) + '}'));

        LinesText := ',"lines":[' +
            ItemLine(LotItem."No.", Bin.Code, '4', ',"lotNo":"LOT-2","expirationDate":"2028-06-30"') + ',' +
            ItemLine(SerialItem."No.", Bin.Code, '1', ',"serialNo":"SN-2","expirationDate":"2028-07-31"') + ',' +
            ItemLine(PackageItem."No.", Bin.Code, '3', ',"packageNo":"PK-1"') + ',' +
            ItemLine(SerialItem."No.", Bin.Code, '-1', ',"serialNo":"SN-1"') + ',' +
            ItemLine(PlainItem."No.", Bin.Code, '-2', ',"unitOfMeasureCode":"' + ItemUnitOfMeasure.Code + '","zoneCode":"' + Bin."Zone Code" + '"') + ',' +
            ItemLine(PlainItem."No.", Bin.Code, '7', ',"variantCode":"' + ItemVariant.Code + '"') + ',' +
            ItemLine(LotItem."No.", Bin.Code, '2', ',"lotNo":"LOT-1","expirationDate":"2029-01-31"') + ']';

        Fields := ItemFields(LotItem."No.", Bin.Code, 4);
        Fields.Add('LotNo_', 'lot-2');
        Fields.Add('ExpirationDate', '2028-06-30');
        AddRecord(Records, Fields);
        Fields := ItemFields(SerialItem."No.", Bin.Code, 1);
        Fields.Add('ExpirationDate', '2028-07-31');
        Fields.Add('SerialNo_', 'SN-2');
        AddRecord(Records, Fields);
        Fields := ItemFields(PackageItem."No.", Bin.Code, 3);
        Fields.Add('PackageNo_', 'PK-1');
        AddRecord(Records, Fields);
        // The order of the record must not matter.
        Clear(Fields);
        Fields.Add('SerialNo_', 'SN-1');
        Fields.Add('Quantity', -1);
        Fields.Add('BinCode', Bin.Code);
        Fields.Add('ItemNo_', SerialItem."No.");
        AddRecord(Records, Fields);
        // Empty values count as not sent.
        Fields := ItemFields(PlainItem."No.", Bin.Code, -2);
        Fields.Add('ZoneCode', Bin."Zone Code");
        Fields.Add('UnitofMeasureCode', ItemUnitOfMeasure.Code);
        Fields.Add('FromZoneCode', '');
        Fields.Add('FromBinCode', '');
        Fields.Add('ToZoneCode', '');
        Fields.Add('ToBinCode', '');
        Fields.Add('LotNo_', '');
        AddRecord(Records, Fields);
        Fields := ItemFields(PlainItem."No.", Bin.Code, 7);
        Fields.Add('VariantCode', ItemVariant.Code);
        Fields.Add('FromBinCode', '');
        Fields.Add('ToBinCode', '');
        Fields.Add('ZoneCode', '');
        AddRecord(Records, Fields);
        // An existing lot with another expiration date.
        Fields := ItemFields(LotItem."No.", Bin.Code, 2);
        Fields.Add('LotNo_', 'LOT-1');
        Fields.Add('ExpirationDate', '2029-01-31');
        AddRecord(Records, Fields);

        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, LinesBatch);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, StagedBatch);
        Helper.AssertSuccess(Send(LinesBatch, LinesText));
        ResponseJson := Send(StagedBatch, ',"stagingId":"' + Stage(Records) + '"');

        Helper.AssertSuccess(ResponseJson);
        AssertSameLines(LinesBatch, StagedBatch, 7, 5);
        Assert.AreEqual('LOT-2', Helper.TextValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'lotNo'), 'The answer names the lot.');
        // The compared lines claim the same stock, so they go before the staged lines are registered.
        FilterBatch(JournalLine, LinesBatch);
        JournalLine.DeleteAll(true);
        Helper.AssertSuccess(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Journal.Register", '', '{' + BatchKeys(StagedBatch) + '}'));
    end;

    /// <summary>AC9: reclassification lines and their tracking lines are the same on both paths.</summary>
    [Test]
    procedure Staged_Reclassification_EqualsLines()
    var
        Location: Record Location;
        FromBin: Record Bin;
        ToBin: Record Bin;
        LotItem: Record Item;
        SerialItem: Record Item;
        PackageItem: Record Item;
        StockBatch: Record "Warehouse Journal Batch";
        LinesBatch: Record "Warehouse Journal Batch";
        StagedBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.FindPickBin(Location.Code, 1, FromBin);
        Helper.FindPickBin(Location.Code, 2, ToBin);
        CreateTrackedItem(LotItem, false, true, false);
        CreateTrackedItem(SerialItem, true, false, false);
        CreateTrackedItem(PackageItem, false, false, true);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, StockBatch);
        Helper.AssertSuccess(Send(StockBatch, ',"lines":[' +
            ItemLine(LotItem."No.", FromBin.Code, '9', ',"lotNo":"LOT-1","expirationDate":"2028-05-31"') + ',' +
            ItemLine(SerialItem."No.", FromBin.Code, '1', ',"serialNo":"SN-1"') + ',' +
            ItemLine(PackageItem."No.", FromBin.Code, '6', ',"packageNo":"PK-1"') + ']'));
        Helper.AssertSuccess(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Journal.Register", '', '{' + BatchKeys(StockBatch) + '}'));
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Reclassification, Location.Code, LinesBatch);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Reclassification, Location.Code, StagedBatch);

        Fields := ReclassFields(LotItem."No.", FromBin.Code, ToBin.Code, 3);
        Fields.Add('LotNo_', 'LOT-1');
        Fields.Add('ExpirationDate', '2028-05-31');
        Fields.Add('FromZoneCode', LowerCase(FromBin."Zone Code"));
        Fields.Add('ToZoneCode', ToBin."Zone Code");
        AddRecord(Records, Fields);
        Fields := ReclassFields(SerialItem."No.", FromBin.Code, ToBin.Code, 1);
        Fields.Add('SerialNo_', 'SN-1');
        Fields.Add('ZoneCode', '');
        Fields.Add('BinCode', '');
        AddRecord(Records, Fields);
        Fields := ReclassFields(PackageItem."No.", FromBin.Code, ToBin.Code, 2);
        Fields.Add('PackageNo_', 'PK-1');
        AddRecord(Records, Fields);

        Helper.AssertSuccess(Send(LinesBatch, ',"lines":[' +
            ReclassLine(LotItem."No.", FromBin.Code, ToBin.Code, '3', ',"lotNo":"LOT-1","expirationDate":"2028-05-31"') + ',' +
            ReclassLine(SerialItem."No.", FromBin.Code, ToBin.Code, '1', ',"serialNo":"SN-1"') + ',' +
            ReclassLine(PackageItem."No.", FromBin.Code, ToBin.Code, '2', ',"packageNo":"PK-1"') + ']'));
        ResponseJson := Send(StagedBatch, ',"stagingId":"' + Stage(Records) + '"');

        Helper.AssertSuccess(ResponseJson);
        AssertSameLines(LinesBatch, StagedBatch, 3, 3);
    end;

    /// <summary>Clarifications 1 and 2: the refused fields are named one by one, in both languages; the file remains.</summary>
    [Test]
    procedure Staged_RefusedFields_AreNamed()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
        FieldName: Text;
        TextFields: Text;
        NumberFields: Text;
    begin
        CreateItemBatch(Location, Item, Bin, JournalBatch);
        TextFields := 'Whse_DocumentNo_,SourceNo_,SourceCode,RegisteringNo_Series,FromBinTypeCode,UserID,PhysInvtCountingPeriodCode,NewLotNo_,NewSerialNo_,NewPackageNo_';
        NumberFields := 'Qty_Base,Qty_Absolute,Qty_AbsoluteBase,Qty_Calculated,Qty_CalculatedBase,Qty_Phys_InventoryBase,Qty_perUnitofMeasure,Qty_RoundingPrecision,Qty_RoundingPrecisionBase,SourceType,SourceLineNo_,SourceSublineNo_,Cubage,Weight';
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 1));
        Fields := ItemFields(Item."No.", Bin.Code, 1);
        foreach FieldName in TextFields.Split(',') do
            Fields.Add(FieldName, 'X');
        foreach FieldName in NumberFields.Split(',') do
            Fields.Add(FieldName, 1);
        Fields.Add('RegisteringDate', '2027-01-15');
        Fields.Add('NewExpirationDate', '2027-01-15');
        Fields.Add('WarrantyDate', '2027-01-15');
        Fields.Add('EntryType', 'Movement');
        Fields.Add('Phys_Inventory', false);
        Fields.Add('SourceSubtype', '1');
        Fields.Add('SourceDocument', 'S. Order');
        Fields.Add('PhysInvtCountingPeriodType', 'Item');
        AddRecord(Records, Fields);
        StagingId := Stage(Records);

        ResponseJson := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', Request(JournalBatch, ',"stagingId":"' + StagingId + '"'), 1039);

        Assert.AreEqual('InvalidLine', Helper.TextValue(ResponseJson, 'code'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(32, Helper.ArrayValue(ResponseJson, 'errors').Count(), Helper.ErrorList(ResponseJson));
        foreach FieldName in (TextFields + ',' + NumberFields + ',RegisteringDate,NewExpirationDate,WarrantyDate,EntryType,Phys_Inventory,SourceSubtype,SourceDocument,PhysInvtCountingPeriodType').Split(',') do
            AssertProblem(ResponseJson, 'stagingId[2].fields.' + FieldName, 'InvalidParameter');
        Assert.AreEqual('Weight', CopyStr(Helper.ErrorFor(ResponseJson, 'stagingId[2].fields.Weight'), StrLen('Business Central fyllir sjálft út ') + 1, 6), Helper.ErrorFor(ResponseJson, 'stagingId[2].fields.Weight'));
        AssertNothingWritten(JournalBatch, StagingId);

        // One problem alone keeps its own code and next step.
        Clear(Records);
        Fields := ItemFields(Item."No.", Bin.Code, 1);
        Fields.Add('RegisteringDate', '2027-01-15');
        AddRecord(Records, Fields);
        AssertSingle(JournalBatch, Records, 1033, 'stagingId[1].fields.RegisteringDate', 'InvalidParameter', 'Remove the field from the record and send registeringDate in the request.');
        AssertSingle(JournalBatch, Records, 1039, 'stagingId[1].fields.RegisteringDate', 'InvalidParameter', 'Fjarlægðu reitinn úr færslunni og sendu registeringDate í beiðninni.');
        Clear(Records);
        Fields := ItemFields(Item."No.", Bin.Code, 1);
        Fields.Add('UnitofMeasureCode', '');
        AddRecord(Records, Fields);
        AssertSingle(JournalBatch, Records, 1033, 'stagingId[1].fields.UnitofMeasureCode', 'InvalidParameter', 'Leave UnitofMeasureCode out to use the base unit of measure, or send a unit of measure of the item.');
        Clear(Records);
        Fields := ItemFields(Item."No.", Bin.Code, 1);
        Fields.Add('Qty_Phys_Inventory', 1);
        AddRecord(Records, Fields);
        AssertSingle(JournalBatch, Records, 1033, 'stagingId[1].fields.Qty_Phys_Inventory', 'PermissionDenied', '');
        foreach FieldName in ('JournalTemplateName,JournalBatchName,LocationCode').Split(',') do begin
            Clear(Records);
            Fields := ItemFields(Item."No.", Bin.Code, 1);
            Fields.Add(FieldName, 'X');
            AddRecord(Records, Fields);
            AssertSingle(JournalBatch, Records, 1033, 'stagingId[1].fields.' + FieldName, 'InvalidParameter', '');
        end;
        Clear(Records);
        Fields := ItemFields(Item."No.", Bin.Code, 1);
        Fields.Add('LineNo_', 5);
        AddRecord(Records, Fields);
        AssertSingle(JournalBatch, Records, 1033, 'stagingId[1].fields.LineNo_', 'InvalidParameter', '');
    end;

    /// <summary>AC3 and scope 5: every check of lines runs on the records of an item journal, before anything is written.</summary>
    [Test]
    procedure Staged_ItemJournalChecks_NameRecordAndField()
    var
        Location: Record Location;
        Item: Record Item;
        SerialItem: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
    begin
        CreateItemBatch(Location, Item, Bin, JournalBatch);
        CreateTrackedItem(SerialItem, true, false, false);
        Helper.RegisterWarehouseStock(Bin, Item."No.", 5);
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 1));
        Clear(Fields);
        AddRecord(Records, Fields);
        AddRecord(Records, ItemFields('NOITEM', Bin.Code, 1));
        AddRecord(Records, ItemFields(Item."No.", 'NOBIN', 1));
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 0));
        AddFieldRecord(Records, ItemFields(Item."No.", Bin.Code, 1), 'VariantCode', 'NOVAR');
        AddFieldRecord(Records, ItemFields(Item."No.", Bin.Code, 1), 'UnitofMeasureCode', 'NOUOM');
        AddFieldRecord(Records, ItemFields(Item."No.", Bin.Code, 1), 'ZoneCode', 'NOZONE');
        AddFieldRecord(Records, ItemFields(Item."No.", Bin.Code, 1), 'PackageNo_', 'P1');
        AddFieldRecord(Records, ItemFields(SerialItem."No.", Bin.Code, 2), 'SerialNo_', 'S1');
        Fields := ItemFields(Item."No.", Bin.Code, 1);
        Fields.Add('FromBinCode', 'F');
        Fields.Add('ToBinCode', 'T');
        Fields.Add('FromZoneCode', 'FZ');
        Fields.Add('ToZoneCode', 'TZ');
        AddRecord(Records, Fields);
        // Bin content is summed over the file: 5 on hand, 3 and 3 asked for.
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, -3));
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, -3));
        StagingId := Stage(Records);

        ResponseJson := Send(JournalBatch, ',"stagingId":"' + StagingId + '"');

        Assert.AreEqual('InvalidLine', Helper.TextValue(ResponseJson, 'code'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(
            'stagingId[2].fields.ItemNo_:MissingParameter,stagingId[2].fields.Quantity:MissingParameter,stagingId[2].fields.BinCode:MissingParameter,' +
            'stagingId[3].fields.ItemNo_:RecordNotFound,stagingId[4].fields.BinCode:RecordNotFound,stagingId[5].fields.Quantity:InvalidParameter,' +
            'stagingId[6].fields.VariantCode:RecordNotFound,stagingId[7].fields.UnitofMeasureCode:RecordNotFound,stagingId[8].fields.ZoneCode:ConflictingIdentifiers,' +
            'stagingId[9].fields.PackageNo_:InvalidLine,stagingId[10].fields.SerialNo_:InvalidLine,stagingId[11].fields.FromBinCode:InvalidParameter,' +
            'stagingId[11].fields.ToBinCode:InvalidParameter,stagingId[11].fields.FromZoneCode:InvalidParameter,stagingId[11].fields.ToZoneCode:InvalidParameter,' +
            'stagingId[13].fields.Quantity:InvalidLine', Helper.ErrorList(ResponseJson), 'Every problem names its record and field.');
        AssertNothingWritten(JournalBatch, StagingId);

        // A bad last record alone, in both languages.
        Clear(Records);
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 1));
        AddRecord(Records, ItemFields(Item."No.", '', 1));
        AssertSingle(JournalBatch, Records, 1033, 'stagingId[2].fields.BinCode', 'MissingParameter', 'Send ItemNo_, Quantity and BinCode (item journal) or FromBinCode and ToBinCode (reclassification journal) in every record.');
        AssertSingle(JournalBatch, Records, 1039, 'stagingId[2].fields.BinCode', 'MissingParameter', 'Sendu ItemNo_, Quantity og BinCode (birgðabók) eða FromBinCode og ToBinCode (endurflokkunarbók) í hverri færslu.');

        // Foundation's check comes first: a value that cannot be read gives one error and the app checks do not run.
        Clear(Records);
        AddFieldRecord(Records, ItemFields('NOITEM', Bin.Code, 1), 'ExpirationDate', 'tomorrow');
        AssertSingle(JournalBatch, Records, 1033, 'stagingId[1].fields.ExpirationDate', 'InvalidParameterFormat', '');
    end;

    /// <summary>Scope 5: the checks of a reclassification journal, zones included.</summary>
    [Test]
    procedure Staged_ReclassificationChecks_NameRecordAndField()
    var
        Location: Record Location;
        Item: Record Item;
        FromBin: Record Bin;
        ToBin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, FromBin);
        Helper.FindPickBin(Location.Code, 2, ToBin);
        Helper.RegisterWarehouseStock(FromBin, Item."No.", 5);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Reclassification, Location.Code, JournalBatch);
        Fields := ReclassFields(Item."No.", FromBin.Code, ToBin.Code, -1);
        Fields.Add('BinCode', 'B');
        Fields.Add('ZoneCode', 'Z');
        AddRecord(Records, Fields);
        Clear(Fields);
        Fields.Add('ItemNo_', Item."No.");
        Fields.Add('Quantity', 1);
        AddRecord(Records, Fields);
        AddFieldRecord(Records, ReclassFields(Item."No.", FromBin.Code, ToBin.Code, 1), 'FromZoneCode', 'NOZONE');
        AddFieldRecord(Records, ReclassFields(Item."No.", FromBin.Code, ToBin.Code, 1), 'ToZoneCode', 'NOZONE');
        AddRecord(Records, ReclassFields(Item."No.", FromBin.Code, ToBin.Code, 6));
        StagingId := Stage(Records);

        ResponseJson := Send(JournalBatch, ',"stagingId":"' + StagingId + '"');

        Assert.AreEqual(
            'stagingId[1].fields.BinCode:InvalidParameter,stagingId[1].fields.ZoneCode:InvalidParameter,stagingId[1].fields.Quantity:InvalidParameter,' +
            'stagingId[2].fields.FromBinCode:MissingParameter,stagingId[2].fields.ToBinCode:MissingParameter,' +
            'stagingId[3].fields.FromZoneCode:ConflictingIdentifiers,stagingId[4].fields.ToZoneCode:ConflictingIdentifiers,stagingId[5].fields.Quantity:InvalidLine',
            Helper.ErrorList(ResponseJson), Helper.ResponseText(ResponseJson));
        AssertNothingWritten(JournalBatch, StagingId);

        Clear(Records);
        AddFieldRecord(Records, ReclassFields(Item."No.", FromBin.Code, ToBin.Code, 1), 'ToZoneCode', 'NOZONE');
        AssertSingle(JournalBatch, Records, 1033, 'stagingId[1].fields.ToZoneCode', 'ConflictingIdentifiers', 'Send a zone that holds the bin, or leave ToZoneCode out.');
        AssertSingle(JournalBatch, Records, 1039, 'stagingId[1].fields.ToZoneCode', 'ConflictingIdentifiers', 'Sendu svæði sem inniheldur hólfið, eða slepptu ToZoneCode.');
    end;

    /// <summary>AC5 and clarification 5: conflicting, missing and unusable input; batch problems come before the file.</summary>
    [Test]
    procedure Staged_InputRefusals()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        Records: JsonArray;
        EmptyRecords: JsonArray;
        StagingId: Text;
        Tail: Text;
    begin
        CreateItemBatch(Location, Item, Bin, JournalBatch);
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 1));
        StagingId := Stage(Records);

        foreach Tail in ('[]|[' + ItemLine(Item."No.", Bin.Code, '1', '') + ']').Split('|') do begin
            ResponseJson := Send(JournalBatch, ',"stagingId":"' + StagingId + '","lines":' + Tail);
            Helper.ExpectError(ResponseJson, 'InvalidParameter', '');
            Assert.AreEqual('stagingId', Helper.TextValue(ResponseJson, 'parameter'), 'The conflict names stagingId.');
        end;
        ResponseJson := Send(JournalBatch, '');
        Helper.ExpectError(ResponseJson, 'MissingParameter', 'Send either lines with at least one line or stagingId.');
        Assert.AreEqual('lines', Helper.TextValue(ResponseJson, 'parameter'), 'The missing input is named lines.');
        ResponseJson := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', Request(JournalBatch, ''), 1039);
        Helper.ExpectError(ResponseJson, 'MissingParameter', 'Sendu annaðhvort lines með að minnsta kosti einni línu eða stagingId.');
        Helper.ExpectError(Send(JournalBatch, ',"lines":[]'), 'MissingParameter', 'Send at least one line.');
        Helper.ExpectError(Send(JournalBatch, ',"stagingId":""'), 'InvalidParameterFormat', '');
        Helper.ExpectError(Send(JournalBatch, ',"stagingId":null'), 'InvalidParameterFormat', '');
        Helper.ExpectError(Send(JournalBatch, ',"stagingId":"not-a-guid"'), 'InvalidParameterFormat', '');
        Helper.ExpectError(Send(JournalBatch, ',"stagingId":"' + LowerCase(Format(CreateGuid(), 0, 4)) + '"'), 'RecordNotFound', '');
        Helper.ExpectError(Send(JournalBatch, ',"stagingId":"' + Stage(EmptyRecords) + '"'), 'InvalidParameter', '');
        ResponseJson := Send(JournalBatch, ',"stagingId":"' + StagingId + '","output":"file"');
        Helper.ExpectError(ResponseJson, 'InvalidParameter', '');
        Assert.AreEqual('output', Helper.TextValue(ResponseJson, 'parameter'), 'The refusal names output.');

        AssertNothingWritten(JournalBatch, StagingId);
        JournalBatch.Name := 'NOBATCH';
        ResponseJson := Send(JournalBatch, ',"stagingId":"not-a-guid"');
        Helper.ExpectError(ResponseJson, 'RecordNotFound', '');
        Assert.AreEqual('journalBatchName', Helper.TextValue(ResponseJson, 'parameter'), 'The batch is answered before the file is read.');
    end;

    /// <summary>output = staged works with both inputs, in any letter case, and holds the inline lines.</summary>
    [Test]
    procedure Staged_Output_ReturnsNewFileInsteadOfLines()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        Records: JsonArray;
        StagingId: Text;
    begin
        CreateItemBatch(Location, Item, Bin, JournalBatch);
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 3));
        StagingId := Stage(Records);

        ResponseJson := Send(JournalBatch, ',"documentNo":"D1","stagingId":"' + StagingId + '","output":"STAGED"');

        Helper.AssertSuccess(ResponseJson);
        Assert.IsFalse(ResponseJson.Contains('lines'), 'The lines are not inline.');
        Assert.IsTrue(Helper.BooleanValue(ResponseJson, 'staged'), 'staged is reported.');
        Assert.IsTrue(Helper.BooleanValue(ResponseJson, 'stagingConsumed'), 'The input file is used.');
        Assert.AreEqual(1, Helper.ArrayValue(ResponseJson, 'lineNos').Count(), 'The line numbers stay in the answer.');
        Assert.AreNotEqual(StagingId, Helper.TextValue(ResponseJson, 'stagingId'), 'A new file is made.');
        AssertOutputFile(Helper.TextValue(ResponseJson, 'stagingId'), Item."No.", 3);

        ResponseJson := Send(JournalBatch, ',"documentNo":"D1","lines":[' + ItemLine(Item."No.", Bin.Code, '4', '') + '],"output":"staged"');
        Helper.AssertSuccess(ResponseJson);
        Assert.IsFalse(ResponseJson.Contains('lines') or ResponseJson.Contains('stagingConsumed'), Helper.ResponseText(ResponseJson));
        AssertOutputFile(Helper.TextValue(ResponseJson, 'stagingId'), Item."No.", 4);

        ResponseJson := Send(JournalBatch, ',"documentNo":"D1","lines":[' + ItemLine(Item."No.", Bin.Code, '5', '') + '],"output":"Inline"');
        Assert.AreEqual(1, Helper.ArrayValue(ResponseJson, 'lines').Count(), Helper.ResponseText(ResponseJson));
        Assert.IsFalse(ResponseJson.Contains('staged'), 'Inline output makes no file.');
    end;

    /// <summary>AC3: a Business Central error on a later record names record and field in both languages; lines, tracking and file come back.</summary>
    [Test]
    procedure Staged_PlatformError_RollsBack()
    var
        Location: Record Location;
        Item: Record Item;
        LotItem: Record Item;
        Bin: Record Bin;
        BlockedBin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        Faults: Codeunit "Whse Jnl Staged Tests ori";
        Records: JsonArray;
        Fields: JsonObject;
    begin
        CreateItemBatch(Location, Item, Bin, JournalBatch);
        CreateTrackedItem(LotItem, false, true, false);
        Helper.FindPickBin(Location.Code, 2, BlockedBin);
        BlockedBin."Block Movement" := BlockedBin."Block Movement"::Inbound;
        BlockedBin.Modify(false);
        AddFieldRecord(Records, ItemFields(LotItem."No.", Bin.Code, 1), 'LotNo_', 'LOT-1');
        AddRecord(Records, ItemFields(Item."No.", BlockedBin.Code, 1));
        AssertProcessed(JournalBatch, Records, 1033, 'stagingId[2].fields.BinCode');
        AssertProcessed(JournalBatch, Records, 1039, 'stagingId[2].fields.BinCode');

        Clear(Records);
        AddFieldRecord(Records, ItemFields(LotItem."No.", Bin.Code, 1), 'LotNo_', 'LOT-1');
        AddFieldRecord(Records, ItemFields(Item."No.", Bin.Code, 1), 'ReasonCode', 'NOREASON');
        AssertProcessed(JournalBatch, Records, 1033, 'stagingId[2].fields.ReasonCode');
        AssertProcessed(JournalBatch, Records, 1039, 'stagingId[2].fields.ReasonCode');

        // An error of the insert itself, and one after the file was used.
        Clear(Records);
        AddFieldRecord(Records, ItemFields(LotItem."No.", Bin.Code, 1), 'LotNo_', 'LOT-1');
        Fields := ItemFields(Item."No.", Bin.Code, 1);
        Fields.Add('Description', 'X197');
        AddRecord(Records, Fields);
        Faults.FailOnInsert('X197');
        BindSubscription(Faults);
        AssertProcessed(JournalBatch, Records, 1033, 'stagingId[2]');
        AssertRaised(JournalBatch, Records);
        Faults.FailOnInsert('');
        Faults.FailWhenConsumed();
        AssertProcessed(JournalBatch, Records, 1033, '');
        AssertRaised(JournalBatch, Records);
        UnbindSubscription(Faults);
    end;

    /// <summary>Clarification 4: the document number check of the batch runs for staged records too.</summary>
    [Test]
    procedure Staged_BatchNumberSeries_IsChecked()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        JournalLine: Record "Warehouse Journal Line";
        Records: JsonArray;
        StagingId: Text;
        NextNo: Code[20];
    begin
        CreateItemBatch(Location, Item, Bin, JournalBatch);
        NextNo := Helper.AddBatchNoSeries(JournalBatch);
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 1));
        AddRecord(Records, ItemFields(Item."No.", Bin.Code, 2));
        StagingId := Stage(Records);

        Helper.ExpectError(Send(JournalBatch, ',"documentNo":"OTHER","stagingId":"' + StagingId + '"'), 'InvalidParameter', 'Leave documentNo out; the next number of the batch number series is used.');
        AssertNothingWritten(JournalBatch, StagingId);

        Helper.AssertSuccess(Send(JournalBatch, ',"stagingId":"' + StagingId + '"'));
        FilterBatch(JournalLine, JournalBatch);
        JournalLine.SetRange("Whse. Document No.", NextNo);
        Assert.AreEqual(2, JournalLine.Count(), 'Every line carries the next number of the series.');
    end;

    /// <summary>AC6: without write permission the staged call is refused like the array call, and the file remains.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Staged_WithoutPermission_RefusedLikeLines()
    var
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        StagedResponse: JsonObject;
        LinesResponse: JsonObject;
        Records: JsonArray;
        StagingId: Text;
    begin
        LibraryLowerPermissions.SetOutsideO365Scope();
        AddRecord(Records, ItemFields('ITEM', 'BIN', 1));
        StagingId := Stage(Records);
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse NoRead Test ori');

        StagedResponse := ExecuteDirect('{"journalTemplateName":"T","journalBatchName":"B","locationCode":"L","stagingId":"' + StagingId + '"}');
        LinesResponse := ExecuteDirect('{"journalTemplateName":"T","journalBatchName":"B","locationCode":"L","lines":[{"itemNo":"ITEM","binCode":"BIN","quantity":1}]}');

        LibraryLowerPermissions.SetOutsideO365Scope();
        Helper.ExpectError(StagedResponse, 'PermissionDenied', 'Ask an administrator to give you a permission set with these rights.');
        Assert.AreEqual(Helper.ResponseText(LinesResponse), Helper.ResponseText(StagedResponse), 'Both inputs get the same denial.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');
    end;

    /// <summary>AC8: help documents the optional input, the refused fields and the new answer fields.</summary>
    [Test]
    procedure Staged_Help_DocumentsStagedInput()
    var
        CreateImpl: Codeunit "Whse Journal Create Impl ori";
        Parameters: JsonArray;
        Errors: JsonArray;
        Examples: JsonArray;
        Response: JsonObject;
        Token: JsonToken;
        Names: List of [Text];
        ErrorsText: Text;
        ResponseText: Text;
        ExamplesText: Text;
        Notes: Text;
    begin
        CreateImpl.GetParameters(Parameters);
        CreateImpl.GetErrors(Errors);
        CreateImpl.GetResponse(Response);
        CreateImpl.GetExamples(Examples);
        CreateImpl.GetNotes(Notes);
        Errors.WriteTo(ErrorsText);
        Response.WriteTo(ResponseText);
        Examples.WriteTo(ExamplesText);
        foreach Token in Parameters do begin
            Names.Add(Helper.TextValue(Token.AsObject(), 'name'));
            if Helper.TextValue(Token.AsObject(), 'name') = 'lines' then
                Assert.IsFalse(Helper.BooleanValue(Token.AsObject(), 'required'), 'lines is optional.');
        end;
        Assert.IsTrue(Names.Contains('stagingId') and Names.Contains('output'), 'Both new parameters are declared.');
        Assert.IsTrue(ErrorsText.Contains('stagingId cannot be sent with lines.'), ErrorsText);
        Assert.IsTrue(ResponseText.Contains('stagingConsumed') and ResponseText.Contains('"staged"'), ResponseText);
        Assert.IsTrue(ExamplesText.Contains('ReasonCode'), ExamplesText);
        Assert.IsTrue(Notes.Contains('Whse_DocumentNo_') and Notes.Contains('NewLotNo_') and Notes.Contains('stagingId[n].fields.<jsonName>'), Notes);
    end;

    /// <summary>Arms the failure of one line insert.</summary>
    /// <param name="NewDescription">The description of the line that fails; empty disarms it.</param>
    internal procedure FailOnInsert(NewDescription: Text)
    begin
        FailDescription := NewDescription;
    end;

    /// <summary>Arms the failure after the staged file was used.</summary>
    internal procedure FailWhenConsumed()
    begin
        FailAfterConsume := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Warehouse Journal Line", 'OnBeforeInsertEvent', '', false, false)]
    local procedure FailLineInsert(var Rec: Record "Warehouse Journal Line")
    begin
        if (FailDescription <> '') and (Rec.Description = FailDescription) then
            Error(InjectedErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse Journal Create Impl ori", 'OnAfterConsumeStagedLines', '', false, false)]
    local procedure FailAfterTheFileWasUsed()
    begin
        if FailAfterConsume then
            Error(InjectedErr);
    end;

    local procedure CreateItemBatch(var Location: Record Location; var Item: Record Item; var Bin: Record Bin; var JournalBatch: Record "Warehouse Journal Batch")
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, JournalBatch);
    end;

    local procedure CreateReasonCode(var ReasonCode: Record "Reason Code")
    begin
        ReasonCode.Code := Helper.NewCode();
        ReasonCode.Insert(true);
    end;

    local procedure CreateTrackedItem(var Item: Record Item; Serial: Boolean; Lot: Boolean; Package: Boolean)
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, Serial, Lot, Package);
        ItemTrackingCode."SN Warehouse Tracking" := Serial;
        ItemTrackingCode."Lot Warehouse Tracking" := Lot;
        ItemTrackingCode."Package Warehouse Tracking" := Package;
        ItemTrackingCode."Use Expiration Dates" := true;
        ItemTrackingCode.Modify(true);
        LibraryItemTracking.CreateItemWithItemTrackingCode(Item, ItemTrackingCode);
    end;

    local procedure ItemFields(ItemNo: Text; BinCode: Text; Quantity: Decimal) Fields: JsonObject
    begin
        Fields.Add('ItemNo_', ItemNo);
        Fields.Add('BinCode', BinCode);
        Fields.Add('Quantity', Quantity);
    end;

    local procedure ReclassFields(ItemNo: Text; FromBinCode: Text; ToBinCode: Text; Quantity: Decimal) Fields: JsonObject
    begin
        Fields.Add('ItemNo_', ItemNo);
        Fields.Add('FromBinCode', FromBinCode);
        Fields.Add('ToBinCode', ToBinCode);
        Fields.Add('Quantity', Quantity);
    end;

    local procedure ItemLine(ItemNo: Text; BinCode: Text; Quantity: Text; Extra: Text): Text
    begin
        exit('{"itemNo":"' + ItemNo + '","binCode":"' + BinCode + '","quantity":' + Quantity + Extra + '}');
    end;

    local procedure ReclassLine(ItemNo: Text; FromBinCode: Text; ToBinCode: Text; Quantity: Text; Extra: Text): Text
    begin
        exit('{"itemNo":"' + ItemNo + '","fromBin":"' + FromBinCode + '","toBin":"' + ToBinCode + '","quantity":' + Quantity + Extra + '}');
    end;

    local procedure AddFieldRecord(var Records: JsonArray; Fields: JsonObject; FieldName: Text; Value: Text)
    begin
        Fields.Add(FieldName, Value);
        AddRecord(Records, Fields);
    end;

    local procedure AddRecord(var Records: JsonArray; Fields: JsonObject)
    var
        Entry: JsonObject;
    begin
        Entry.Add('fields', Fields.Clone().AsObject());
        Records.Add(Entry);
    end;

    local procedure Stage(Records: JsonArray): Text
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
        ContentText: Text;
    begin
        Records.WriteTo(ContentText);
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(ContentText);
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        exit(LowerCase(Format(BlobStaging.Create(InStr, 'lines.json', 'application/json', 'Whse Jnl Staged Tests'), 0, 4)));
    end;

    local procedure IsStaged(StagingId: Text): Boolean
    var
        BlobStaging: Codeunit "Blob Staging ori";
        Id: Guid;
    begin
        Evaluate(Id, StagingId);
        exit(BlobStaging.Exists(Id));
    end;

    local procedure BatchKeys(JournalBatch: Record "Warehouse Journal Batch"): Text
    begin
        exit('"journalTemplateName":"' + JournalBatch."Journal Template Name" + '","journalBatchName":"' + JournalBatch.Name + '","locationCode":"' + JournalBatch."Location Code" + '"');
    end;

    local procedure Request(JournalBatch: Record "Warehouse Journal Batch"; Tail: Text): Text
    begin
        exit('{' + BatchKeys(JournalBatch) + Tail + '}');
    end;

    local procedure Send(JournalBatch: Record "Warehouse Journal Batch"; Tail: Text): JsonObject
    begin
        exit(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', Request(JournalBatch, Tail)));
    end;

    local procedure ExecuteDirect(RequestText: Text): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        CreateImpl: Codeunit "Whse Journal Create Impl ori";
        RequestJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Version := "Message Version ori"::"1.0";
        TempArgument.Insert(true);
        RequestJson.ReadFrom(RequestText);
        TempArgument.SetRequestJson(RequestJson);
        CreateImpl.ExecuteBifrostTask(TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure FilterBatch(var JournalLine: Record "Warehouse Journal Line"; JournalBatch: Record "Warehouse Journal Batch")
    begin
        JournalLine.Reset();
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        JournalLine.SetRange("Location Code", JournalBatch."Location Code");
    end;

    local procedure FilterTracking(var TrackingLine: Record "Whse. Item Tracking Line"; JournalBatch: Record "Warehouse Journal Batch")
    begin
        TrackingLine.Reset();
        TrackingLine.SetRange("Source Type", Database::"Warehouse Journal Line");
        TrackingLine.SetRange("Source ID", JournalBatch.Name);
        TrackingLine.SetRange("Source Batch Name", JournalBatch."Journal Template Name");
        TrackingLine.SetRange("Location Code", JournalBatch."Location Code");
    end;

    local procedure AssertNothingWritten(JournalBatch: Record "Warehouse Journal Batch"; StagingId: Text)
    var
        JournalLine: Record "Warehouse Journal Line";
        TrackingLine: Record "Whse. Item Tracking Line";
    begin
        FilterBatch(JournalLine, JournalBatch);
        Assert.AreEqual(0, JournalLine.Count(), 'No journal line is written.');
        FilterTracking(TrackingLine, JournalBatch);
        Assert.AreEqual(0, TrackingLine.Count(), 'No tracking line is written.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');
    end;

    local procedure AssertSingle(JournalBatch: Record "Warehouse Journal Batch"; Records: JsonArray; LanguageId: Integer; ParameterName: Text; Code: Text; NextStep: Text)
    var
        ResponseJson: JsonObject;
        StagingId: Text;
    begin
        StagingId := Stage(Records);
        ResponseJson := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', Request(JournalBatch, ',"stagingId":"' + StagingId + '"'), LanguageId);
        Assert.AreEqual(Code, Helper.TextValue(ResponseJson, 'code'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(ParameterName, Helper.TextValue(ResponseJson, 'parameter'), Helper.ResponseText(ResponseJson));
        if NextStep <> '' then
            Assert.AreEqual(NextStep, Helper.TextValue(ResponseJson, 'nextStep'), Helper.ResponseText(ResponseJson));
        AssertNothingWritten(JournalBatch, StagingId);
    end;

    // An error raised by the write is answered by Foundation's error handler, as on the API: Run Task on the Messages page.
    local procedure AssertProcessed(JournalBatch: Record "Warehouse Journal Batch"; Records: JsonArray; LanguageId: Integer; ParameterName: Text)
    var
        ResponseJson: JsonObject;
        StagingId: Text;
    begin
        StagingId := Stage(Records);
        ResponseJson := RunTask(Request(JournalBatch, ',"stagingId":"' + StagingId + '","output":"staged"'), LanguageId);
        Assert.AreEqual('BusinessCentralError', Helper.TextValue(ResponseJson, 'code'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(ParameterName, Helper.TextValue(ResponseJson, 'parameter'), Helper.ResponseText(ResponseJson));
        AssertNothingWritten(JournalBatch, StagingId);
    end;

    local procedure RunTask(RequestText: Text; LanguageId: Integer) ResponseJson: JsonObject
    var
        TempBlob: Codeunit "Temp Blob";
        MessageRef: RecordRef;
        Messages: TestPage "Messages ori";
        OutStr: OutStream;
        InStr: InStream;
        MessageId: Guid;
    begin
        // The message table is internal to Foundation; the page and its Run Task action are not.
        MessageId := CreateGuid();
        MessageRef.Open(10077897);
        MessageRef.Field(1).Value(MessageId);
        MessageRef.Field(2).Value("Message Version ori"::"1.0");
        MessageRef.Field(3).Value("Message Type ori"::"Warehouse.Journal.Create");
        MessageRef.Field(4).Value('Bifrost Warehouse Tests');
        MessageRef.Field(11).Value('text/json');
        MessageRef.Field(12).Value(LanguageId);
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.Write(RequestText);
        TempBlob.ToRecordRef(MessageRef, 8);
        MessageRef.Insert(true);
        Commit();
        Messages.OpenView();
        Messages.GoToKey(MessageId);
        Messages.RunTaskAction.Invoke();
        Messages.Close();
        MessageRef.Field(1).SetRange(MessageId);
        MessageRef.FindFirst();
        Clear(TempBlob);
        TempBlob.FromRecordRef(MessageRef, 9);
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        ResponseJson.ReadFrom(InStr);
    end;

    // Omit Commit: the error reaches the caller, whose transaction is rolled back.
    local procedure AssertRaised(JournalBatch: Record "Warehouse Journal Batch"; Records: JsonArray)
    var
        StagingId: Text;
    begin
        StagingId := Stage(Records);
        asserterror Send(JournalBatch, ',"stagingId":"' + StagingId + '"');
        Assert.IsTrue(GetLastErrorText().Contains(InjectedErr), GetLastErrorText());
        AssertNothingWritten(JournalBatch, StagingId);
    end;

    local procedure AssertProblem(ResponseJson: JsonObject; ParameterName: Text; Code: Text)
    begin
        Assert.IsTrue((',' + Helper.ErrorList(ResponseJson) + ',').Contains(',' + ParameterName + ':' + Code + ','), ParameterName + ' in ' + Helper.ErrorList(ResponseJson));
    end;

    local procedure AssertOutputFile(StagingId: Text; ItemNo: Text; Quantity: Decimal)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Content: JsonArray;
        InStr: InStream;
        Id: Guid;
        ContentType: Text;
        FileName: Text;
    begin
        Evaluate(Id, StagingId);
        Assert.IsTrue(BlobStaging.Take(Id, TempBlob, ContentType, FileName), 'The output file exists.');
        Assert.AreEqual('warehouse-journal-lines.json', FileName, 'File name.');
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        Assert.IsTrue(Content.ReadFrom(InStr), 'A JSON array.');
        Assert.AreEqual(1, Content.Count(), 'One line.');
        Assert.AreEqual(ItemNo, Helper.TextValue(Helper.ItemAt(Content, 0), 'itemNo'), 'The file holds the inline line objects.');
        Assert.AreEqual(Quantity, Helper.DecimalValue(Helper.ItemAt(Content, 0), 'quantity'), 'The quantity is in the file.');
        Assert.IsTrue(Helper.ItemAt(Content, 0).Contains('registeringDate'), 'The line object is complete.');
    end;

    // Compares every field but the batch, for the journal lines and their tracking lines.
    local procedure AssertSameLines(LinesBatch: Record "Warehouse Journal Batch"; StagedBatch: Record "Warehouse Journal Batch"; NoOfLines: Integer; NoOfTrackingLines: Integer)
    var
        ExpectedLine: Record "Warehouse Journal Line";
        ActualLine: Record "Warehouse Journal Line";
        ExpectedTracking: Record "Whse. Item Tracking Line";
        ActualTracking: Record "Whse. Item Tracking Line";
        ExpectedRef: RecordRef;
        ActualRef: RecordRef;
        Skipped: List of [Integer];
    begin
        FilterBatch(ExpectedLine, LinesBatch);
        FilterBatch(ActualLine, StagedBatch);
        Assert.AreEqual(NoOfLines, ExpectedLine.Count(), 'Lines of the lines path.');
        Assert.AreEqual(NoOfLines, ActualLine.Count(), 'Lines of the staged path.');
        Skipped.Add(ExpectedLine.FieldNo("Journal Template Name"));
        Skipped.Add(ExpectedLine.FieldNo("Journal Batch Name"));
        ExpectedRef.GetTable(ExpectedLine);
        ActualRef.GetTable(ActualLine);
        AssertSameRecords(ExpectedRef, ActualRef, Skipped);
        ExpectedRef.Close();
        ActualRef.Close();

        FilterTracking(ExpectedTracking, LinesBatch);
        FilterTracking(ActualTracking, StagedBatch);
        ExpectedTracking.SetCurrentKey("Entry No.");
        ActualTracking.SetCurrentKey("Entry No.");
        Assert.AreEqual(NoOfTrackingLines, ExpectedTracking.Count(), 'Tracking lines of the lines path.');
        Assert.AreEqual(NoOfTrackingLines, ActualTracking.Count(), 'Tracking lines of the staged path.');
        Clear(Skipped);
        Skipped.Add(ExpectedTracking.FieldNo("Entry No."));
        Skipped.Add(ExpectedTracking.FieldNo("Source ID"));
        Skipped.Add(ExpectedTracking.FieldNo("Source Batch Name"));
        ExpectedRef.GetTable(ExpectedTracking);
        ActualRef.GetTable(ActualTracking);
        AssertSameRecords(ExpectedRef, ActualRef, Skipped);
    end;

    local procedure AssertSameRecords(var ExpectedRef: RecordRef; var ActualRef: RecordRef; Skipped: List of [Integer])
    var
        ExpectedField: FieldRef;
        FieldIndex: Integer;
        RecordNo: Integer;
    begin
        ExpectedRef.FindSet();
        ActualRef.FindSet();
        repeat
            RecordNo += 1;
            for FieldIndex := 1 to ExpectedRef.FieldCount() do begin
                ExpectedField := ExpectedRef.FieldIndex(FieldIndex);
                if (ExpectedField.Class = FieldClass::Normal) and (ExpectedField.Number() < 2000000000) and not Skipped.Contains(ExpectedField.Number()) then
                    Assert.AreEqual(Format(ExpectedField.Value(), 0, 9), Format(ActualRef.Field(ExpectedField.Number()).Value(), 0, 9), ExpectedRef.Name() + ' ' + Format(RecordNo) + ': ' + ExpectedField.Name());
            end;
        until (ExpectedRef.Next() = 0) or (ActualRef.Next() = 0);
    end;
}
