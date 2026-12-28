namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests Warehouse.PhysInventory.Calculate (#49): calculated lines, refusals and the permission path.
/// </summary>
codeunit 97053 "Whse PhysInvt Calc Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Helper: Codeunit "Whse Jnl Test Helper ori";

    /// <summary>AC01: the calculation answers one line per bin content with the calculated quantity.</summary>
    [Test]
    procedure Calculate_StockedBin_AnswersCalculatedLine()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        LineJson: JsonObject;
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.StockBin(Bin, Item."No.", 5);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::"Physical Inventory", Location.Code, JournalBatch);

        ResponseJson := Send(Request(JournalBatch, ',"itemNo":"' + Item."No." + '","documentNo":"COUNT-01","registeringDate":"2026-10-19"'));

        Helper.AssertSuccess(ResponseJson);
        Assert.AreEqual(1, Helper.IntegerValue(ResponseJson, 'lineCount'), Helper.ResponseText(ResponseJson));
        LineJson := Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0);
        Assert.AreEqual(Item."No.", Helper.TextValue(LineJson, 'itemNo'), 'Item.');
        Assert.AreEqual(Bin.Code, Helper.TextValue(LineJson, 'binCode'), 'Bin.');
        Assert.AreEqual(5, Helper.DecimalValue(LineJson, 'qtyCalculated'), 'Calculated quantity.');
        Assert.AreEqual('COUNT-01', Helper.TextValue(LineJson, 'whseDocumentNo'), 'Document number.');
        Assert.AreEqual('2026-10-19', Helper.TextValue(LineJson, 'registeringDate'), 'Registering date.');
    end;

    /// <summary>Edge: nothing to count answers success with an empty list.</summary>
    [Test]
    procedure Calculate_NothingToCount_AnswersEmptyList()
    var
        Location: Record Location;
        Item: Record Item;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::"Physical Inventory", Location.Code, JournalBatch);

        ResponseJson := Send(Request(JournalBatch, ',"itemNo":"' + Item."No." + '","documentNo":"COUNT-02"'));

        Helper.AssertSuccess(ResponseJson);
        Assert.AreEqual(0, Helper.IntegerValue(ResponseJson, 'lineCount'), 'Nothing to count writes no line.');
    end;

    /// <summary>AC03: a basic location is PreconditionFailed with the Inventory.PhysInventory next step.</summary>
    [Test]
    procedure Calculate_BasicLocation_PreconditionFailed()
    var
        Location: Record Location;
    begin
        Helper.CreateBasicLocation(Location);

        Helper.ExpectError(Send('{"journalTemplateName":"PHYS","journalBatchName":"DEFAULT","locationCode":"' + Location.Code + '","documentNo":"X"}'), 'PreconditionFailed', 'Use Inventory.PhysInventory.* for basic locations.');
    end;

    /// <summary>AC05: unknown batch, missing documentNo, wrong template type, bad date and unknown key.</summary>
    [Test]
    procedure Calculate_Refusals_AnswerCodesWithNextStep()
    var
        Location: Record Location;
        JournalBatch: Record "Warehouse Journal Batch";
        ItemBatch: Record "Warehouse Journal Batch";
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::"Physical Inventory", Location.Code, JournalBatch);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, ItemBatch);

        Helper.ExpectError(Send('{"journalTemplateName":"' + JournalBatch."Journal Template Name" + '","journalBatchName":"NOBATCH","locationCode":"' + Location.Code + '","documentNo":"X"}'), 'RecordNotFound', 'Create the batch first.');
        Helper.ExpectError(Send(Request(JournalBatch, '')), 'MissingParameter', 'Send documentNo, or give the batch a number series.');
        Helper.ExpectError(Send(Request(ItemBatch, ',"documentNo":"X"')), 'InvalidParameter', 'Use a physical inventory template, or Warehouse.Journal.Create for item and reclassification journals.');
        Helper.ExpectError(Send(Request(JournalBatch, ',"documentNo":"X","registeringDate":"19.10.2026"')), 'InvalidParameterFormat', 'Resend registeringDate as 2026-10-19.');
        Helper.ExpectError(Send(Request(JournalBatch, ',"documentNo":"X","registeringDate":"2026/10/19"')), 'InvalidParameterFormat', 'Send the date as YYYY-MM-DD.');
        Helper.ExpectError(Send(Request(JournalBatch, ',"documentNo":"X","shelf":"A"')), 'UnknownParameter', '');
        Helper.ExpectError(Send(Request(JournalBatch, ',"documentNo":"X","itemNo":"NO-SUCH-ITEM"')), 'RecordNotFound', '');
        Helper.ExpectError(Helper.RunType(Enum::"Message Type ori"::"Warehouse.PhysInventory.Calculate", 'OTHERLOC', Request(JournalBatch, ',"documentNo":"X"')), 'ConflictingIdentifiers', '');
    end;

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

    /// <summary>AC07: without journal write permission the type is disabled and answers PermissionDenied.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Calculate_WithoutPermission_ReturnsPermissionDenied()
    var
        TempArgument: Record "Message Argument ori" temporary;
        CalcImpl: Codeunit "Whse PhysInvt Calc Impl ori";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        MessageTypeInterface: Interface "Msg Interface ori";
    begin
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse NoRead Test ori');
        MessageTypeInterface := Enum::"Message Type ori"::"Warehouse.PhysInventory.Calculate";
        Assert.IsFalse(MessageTypeInterface.IsEnabled(), 'Calculate must be disabled without journal write permission.');
        TempArgument.Init();
        TempArgument.Version := "Message Version ori"::"1.0";
        TempArgument.Insert(true);
        CalcImpl.ExecuteBifrostTask(TempArgument);
        Helper.ExpectError(TempArgument.GetResponseJson(), 'PermissionDenied', 'Ask an administrator to assign BIFROST Whse - Full ori.');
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
