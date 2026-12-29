namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Tracking;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>#183: warehouse journal lines on a batch with a number series.</summary>
codeunit 97096 "Whse Series Jnl Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Helper: Codeunit "Whse Jnl Test Helper ori";

    /// <summary>#183: on a batch with a number series the lines get the next number, another number is refused, and the batch registers.</summary>
    [Test]
    procedure Create_SeriesBatch_UsesNextNumberAndRefusesOthers()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        ResponseJson: JsonObject;
        LinesText: Text;
        NextNo: Code[20];
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, JournalBatch);
        NextNo := Helper.AddBatchNoSeries(JournalBatch);
        LinesText := '[{"itemNo":"' + Item."No." + '","binCode":"' + Bin.Code + '","quantity":5}]';

        ResponseJson := Helper.RunTypeInLanguage(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', WithDocumentNo(BatchRequest(JournalBatch, LinesText), 'M18DOC'), 1033);
        Helper.ExpectError(ResponseJson, 'InvalidParameter', 'Leave documentNo out; the next number of the batch number series is used.');
        Assert.AreEqual('documentNo', Helper.TextValue(ResponseJson, 'parameter'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual(NextNo, Helper.TextValue(ResponseJson, 'expected'), Helper.ResponseText(ResponseJson));
        AssertNoLines(JournalBatch);

        ResponseJson := Send(BatchRequest(JournalBatch, LinesText));
        Helper.AssertSuccess(ResponseJson);
        Assert.AreEqual(NextNo, Helper.TextValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'whseDocumentNo'), 'First call.');
        ResponseJson := Send(WithDocumentNo(BatchRequest(JournalBatch, LinesText), NextNo));
        Helper.AssertSuccess(ResponseJson);
        Assert.AreEqual(NextNo, Helper.TextValue(Helper.ItemAt(Helper.ArrayValue(ResponseJson, 'lines'), 0), 'whseDocumentNo'), 'Second call with the next number.');
        Helper.AssertSuccess(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Journal.Register", '', BatchKeys(JournalBatch)));
    end;

    /// <summary>#183: a wrong number and older lines with another number are collected together and nothing is added.</summary>
    [Test]
    procedure Create_SeriesBatchWithOtherLines_CollectsBothRefusals()
    var
        Location: Record Location;
        Item: Record Item;
        Bin: Record Bin;
        JournalBatch: Record "Warehouse Journal Batch";
        JournalLine: Record "Warehouse Journal Line";
        ResponseJson: JsonObject;
        LinesText: Text;
    begin
        Helper.CreateDirectedLocation(Location);
        Helper.CreateItem(Item);
        Helper.FindPickBin(Location.Code, 1, Bin);
        Helper.CreateWhseJournalBatch("Warehouse Journal Template Type"::Item, Location.Code, JournalBatch);
        LinesText := '[{"itemNo":"' + Item."No." + '","binCode":"' + Bin.Code + '","quantity":5}]';
        Helper.AssertSuccess(Send(WithDocumentNo(BatchRequest(JournalBatch, LinesText), 'OLD-1')));
        Helper.AddBatchNoSeries(JournalBatch);

        ResponseJson := Send(WithDocumentNo(BatchRequest(JournalBatch, LinesText), 'M18DOC'));

        Assert.AreEqual('MultipleErrors', Helper.TextValue(ResponseJson, 'code'), Helper.ResponseText(ResponseJson));
        Assert.AreEqual('documentNo:InvalidParameter,journalBatchName:PreconditionFailed', Helper.ErrorList(ResponseJson), Helper.ResponseText(ResponseJson));
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.RecordCount(JournalLine, 1);
    end;

    local procedure Send(RequestText: Text): JsonObject
    begin
        exit(Helper.RunType(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', RequestText));
    end;

    local procedure BatchRequest(JournalBatch: Record "Warehouse Journal Batch"; LinesText: Text): Text
    begin
        exit('{"journalTemplateName":"' + JournalBatch."Journal Template Name" + '","journalBatchName":"' + JournalBatch.Name + '","locationCode":"' + JournalBatch."Location Code" + '","lines":' + LinesText + '}');
    end;

    local procedure WithDocumentNo(RequestText: Text; DocumentNo: Text): Text
    begin
        exit('{"documentNo":"' + DocumentNo + '",' + CopyStr(RequestText, 2));
    end;

    local procedure AssertNoLines(JournalBatch: Record "Warehouse Journal Batch")
    var
        JournalLine: Record "Warehouse Journal Line";
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.RecordIsEmpty(JournalLine);
    end;

    local procedure BatchKeys(JournalBatch: Record "Warehouse Journal Batch"): Text
    begin
        exit('{"journalTemplateName":"' + JournalBatch."Journal Template Name" + '","journalBatchName":"' + JournalBatch.Name + '","locationCode":"' + JournalBatch."Location Code" + '"}');
    end;
}
