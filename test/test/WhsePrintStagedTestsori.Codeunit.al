namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Setup;
using Origo.Bifrost;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>Verifies that a staged Warehouse.Document.Print keeps No. Printed, for a user with activity write access (#170).</summary>
codeunit 97076 "Whse Print Staged Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        SeedExternalNoTok: Label 'XWH170-SEED', Locked = true;

    /// <summary>#170: a staged pick print leaves No. Printed at 2 and the staged file is cleaned up.</summary>
    [Test]
    procedure Scenario_170_StagedPickCounterKept()
    var
        ActivityHeader: Record "Warehouse Activity Header";
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        GoneBlob: Codeunit "Temp Blob";
        Response: JsonObject;
        StagingId: Guid;
        PickNo: Code[20];
    begin
        // Story #170, clarification 3 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        PickNo := CreateActivity();
        SelectReport();
        Print('{"documentType":"pick","documentNo":"' + PickNo + '","output":"staged"}', Response);
        ClearTestSelections();
        Assert.AreEqual('Success', TextOf(Response, 'status'), TextOf(Response, 'error'));
        Assert.AreNotEqual('', TextOf(Response, 'stagingId'), 'A staging id is returned.');
        ActivityHeader.Get("Warehouse Activity Type"::Pick, PickNo);
        Assert.AreEqual(2, ActivityHeader."No. Printed", 'No. Printed is as before.');
        Evaluate(StagingId, TextOf(Response, 'stagingId'));
        Assert.IsTrue(BlobStaging.Take(StagingId, TempBlob), 'The staged file is taken.');
        Assert.IsFalse(BlobStaging.Take(StagingId, GoneBlob), 'The staged file is gone.');
    end;

    local procedure CreateActivity(): Code[20]
    var
        ActivityHeader: Record "Warehouse Activity Header";
        TestData: Codeunit "Whse Test Data ori";
        ActivityNo: Code[20];
    begin
        ActivityNo := CopyStr('XWH170' + CopyStr(Format(CreateGuid(), 0, 3), 1, 10), 1, 20);
        TestData.CreateActivityHeader("Warehouse Activity Type"::Pick, ActivityNo, '', '');
        ActivityHeader.Get("Warehouse Activity Type"::Pick, ActivityNo);
        ActivityHeader."External Document No." := SeedExternalNoTok;
        ActivityHeader."No. Printed" := 2;
        ActivityHeader.Modify(false);
        exit(ActivityNo);
    end;

    local procedure SelectReport()
    var
        ReportSelection: Record "Report Selection Warehouse";
    begin
        ClearTestSelections();
        ReportSelection.Init();
        ReportSelection.Usage := ReportSelection.Usage::Pick;
        ReportSelection.Sequence := '0';
        ReportSelection."Report ID" := 5752;
        ReportSelection.Insert(false);
    end;

    local procedure ClearTestSelections()
    var
        ReportSelection: Record "Report Selection Warehouse";
    begin
        ReportSelection.SetRange(Sequence, '0');
        ReportSelection.DeleteAll(false);
    end;

    local procedure Print(RequestText: Text; var Response: JsonObject)
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseContentType: Text[100];
        ResponseText: Text;
        ResponseTime: Duration;
        EmptyTask: Guid;
        MessageId: Guid;
    begin
        Clear(Response);
        RequestContent.AddText(RequestText);
        Commit();
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Warehouse.Document.Print", "Message Version ori"::"1.0", '',
            'XWAREHOUSE170', 'application/json', RequestContent, EmptyTask, 1033, MessageId,
            ResponseContent, ResponseContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1, ResponseContent.Length());
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Dispatcher returns JSON: ' + ResponseText);
    end;

    local procedure TextOf(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(PropertyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;
}
