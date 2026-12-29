namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>#183: physical inventory calculation on a batch with a number series.</summary>
codeunit 97079 "Whse Series Count Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Helper: Codeunit "Whse Jnl Test Helper ori";

    /// <summary>#183: without documentNo the lines get the next number of the series, a second call on a batch with lines works and the batch registers.</summary>
    [Test]
    procedure Calculate_SeriesBatchTwice_WritesNextNumberAndRegisters()
    var
        Location: Record Location;
        Item: Record Item;
        Item2: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        JournalLine: Record "Warehouse Journal Line";
        ResponseJson: JsonObject;
        NextNo: Code[20];
        LineNo: Integer;
        LineNo2: Integer;
    begin
        NextNo := SeriesFixture(Location, Item, Bin, JournalBatch);
        Helper.CreateItem(Item2);
        Helper.StockBin(Bin, Item2."No.", 2);

        ResponseJson := Send(Request(JournalBatch, ',"itemNo":"' + Item."No." + '"'));
        Helper.AssertSuccess(ResponseJson);
        Assert.AreEqual(NextNo, Helper.TextValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'whseDocumentNo'), 'First call.');
        LineNo := Helper.IntegerValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'lineNo');

        ResponseJson := Send(Request(JournalBatch, ',"itemNo":"' + Item2."No." + '"'));
        Helper.AssertSuccess(ResponseJson);
        Assert.AreEqual(NextNo, Helper.TextValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'whseDocumentNo'), 'Second call.');
        LineNo2 := Helper.IntegerValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'lineNo');

        Helper.AssertSuccess(Helper.RunType(Enum::"Message Type ori"::"Warehouse.PhysInventory.Register", '', Request(JournalBatch, ',"lines":[{"lineNo":' + Format(LineNo, 0, 9) + ',"qtyPhysInventory":4},{"lineNo":' + Format(LineNo2, 0, 9) + ',"qtyPhysInventory":2}]')));
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        JournalLine.SetFilter("Item No.", '<>%1', '');
        Assert.RecordIsEmpty(JournalLine);
    end;

    /// <summary>#183: a number the series batch cannot register is refused with the expected number and nothing is written; the next number itself is accepted.</summary>
    [Test]
    procedure Calculate_SeriesBatchOtherNumber_RefusedAndNothingWritten()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        RequestText: Text;
        NextNo: Code[20];
    begin
        NextNo := SeriesFixture(Location, Item, Bin, JournalBatch);
        RequestText := Request(JournalBatch, ',"itemNo":"' + Item."No." + '","documentNo":"M18CNT"');

        ResponseJson := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.PhysInventory.Calculate", '', RequestText, 1033);

        Helper.ExpectError(ResponseJson, 'InvalidParameter', 'Leave documentNo out; the next number of the batch number series is used.');
        Assert.AreEqual('documentNo', Helper.TextValue(ResponseJson, 'parameter'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(NextNo, Helper.TextValue(ResponseJson, 'expected'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(0, LineCount(JournalBatch), 'Nothing is written.');
        ResponseJson := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.PhysInventory.Calculate", '', RequestText, 1039);
        Helper.ExpectError(ResponseJson, 'InvalidParameter', 'Slepptu documentNo; næsta númer í númeraröð keyrslunnar er notað.');

        Helper.AssertSuccess(Send(Request(JournalBatch, ',"itemNo":"' + Item."No." + '","documentNo":"' + LowerCase(NextNo) + '"')));
        Assert.AreEqual(1, LineCount(JournalBatch), 'The next number is accepted.');
    end;

    /// <summary>#183: lines with another number in a series batch are PreconditionFailed and nothing is added.</summary>
    [Test]
    procedure Calculate_SeriesBatchWithOtherLines_PreconditionFailed()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        NextNo: Code[20];
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.StockBin(Bin, Item."No.", 5);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::"Physical Inventory", Location.Code, JournalBatch);
        Helper.AssertSuccess(Send(Request(JournalBatch, ',"itemNo":"' + Item."No." + '","documentNo":"OLD-1"')));
        NextNo := Helper.AddBatchNoSeries(JournalBatch);

        ResponseJson := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.PhysInventory.Calculate", '', Request(JournalBatch, ',"itemNo":"' + Item."No." + '"'), 1033);

        Helper.ExpectError(ResponseJson, 'PreconditionFailed', 'Register or delete the lines in the batch first.');
        Assert.AreEqual(NextNo, Helper.TextValue(ResponseJson, 'expected'), Helper.ResponseText(ResponseJson));
        Assert.IsTrue(Helper.ResponseText(ResponseJson).Contains(JournalBatch.Name), 'The batch is named. ' + Helper.ResponseText(ResponseJson));
        Assert.AreEqual(1, LineCount(JournalBatch), 'Nothing is added.');
    end;

    local procedure SeriesFixture(var Location: Record Location; var Item: Record Item; var Bin: Record Bin; var JournalBatch: Record "Warehouse Journal Batch"): Code[20]
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.StockBin(Bin, Item."No.", 5);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::"Physical Inventory", Location.Code, JournalBatch);
        exit(Helper.AddBatchNoSeries(JournalBatch));
    end;

    local procedure LineCount(JournalBatch: Record "Warehouse Journal Batch"): Integer
    var
        JournalLine: Record "Warehouse Journal Line";
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        JournalLine.SetRange("Location Code", JournalBatch."Location Code");
        JournalLine.SetFilter("Item No.", '<>%1', '');
        exit(JournalLine.Count());
    end;

    local procedure Send(RequestText: Text): JsonObject
    begin
        exit(Helper.RunType(Enum::"Message Type ori"::"Warehouse.PhysInventory.Calculate", '', RequestText));
    end;

    local procedure Request(JournalBatch: Record "Warehouse Journal Batch"; Extra: Text): Text
    begin
        exit('{"journalTemplateName":"' + JournalBatch."Journal Template Name" + '","journalBatchName":"' + JournalBatch.Name + '","locationCode":"' + JournalBatch."Location Code" + '"' + Extra + '}');
    end;
}
