namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>
/// Tests the staged input and output of Warehouse.Bin.Create (#198) through the public dispatcher.
/// </summary>
codeunit 97068 "Whse Bin Staged Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        FailInsertCode: Code[20];
        FailAfterConsume: Boolean;
        InjectedErr: Label 'X198 injected failure.', Locked = true;

    /// <summary>AC1, AC2, AC4: 1,000 records in one call with fields the array does not offer; the file is used once.</summary>
    [Test]
    procedure Staged_ThousandBins_CreatesAllAndUsesTheFile()
    var
        Location: Record Location;
        Bin: Record Bin;
        WarehouseClass: Record "Warehouse Class";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
        Number: Integer;
    begin
        CreateBasicLocation(Location);
        LibraryWarehouse.CreateWarehouseClass(WarehouseClass);
        for Number := 1 to 1000 do begin
            Fields := BinFields('s-' + Format(Number, 0, 9));
            Fields.Add('MaximumWeight', 125.5);
            Fields.Add('WarehouseClassCode', WarehouseClass.Code);
            AddRecord(Records, Fields);
        end;
        StagingId := Stage(Records);

        Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), Written(ResponseJson));
        Assert.AreEqual('1000', TextValue(ResponseJson, 'count'), 'Every record is counted.');
        Assert.AreEqual('true', TextValue(ResponseJson, 'stagingConsumed'), 'The file is reported used.');
        Assert.AreEqual(1000, ArrayCount(ResponseJson, 'bins'), 'Inline output lists every bin.');
        Bin.SetRange("Location Code", Location.Code);
        Assert.AreEqual(1000, Bin.Count(), 'Every bin is written.');
        Assert.IsTrue(Bin.Get(Location.Code, 'S-1000'), 'The code is stored in upper case.');
        Assert.AreEqual(125.5, Bin."Maximum Weight", 'A field the array does not offer is set.');
        Assert.AreEqual(WarehouseClass.Code, Bin."Warehouse Class Code", 'The warehouse class is set.');
        Assert.IsTrue(Bin.Empty, 'A new bin stays empty.');
        Assert.IsFalse(IsStaged(StagingId), 'The staged file is gone.');

        Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);
        Assert.AreEqual('RecordNotFound', TextValue(ResponseJson, 'code'), 'A second call with the same id is refused.');
    end;

    /// <summary>output = staged works with both inputs; empty = true is accepted in a record.</summary>
    [Test]
    procedure Staged_Output_ReturnsNewFileInsteadOfBins()
    var
        Location: Record Location;
        Bin: Record Bin;
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
        OutputId: Text;
    begin
        CreateBasicLocation(Location);
        Fields := BinFields('A-1');
        Fields.Add('Empty', true);
        Fields.Add('Dedicated', false);
        Fields.Add('BlockMovement', 'Inbound');
        AddRecord(Records, Fields);
        StagingId := Stage(Records);

        Run(Location.Code, ',"stagingId":"' + StagingId + '","output":"STAGED"', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), Written(ResponseJson));
        Assert.IsFalse(ResponseJson.Contains('bins'), 'The bins are not inline.');
        Assert.AreEqual('true', TextValue(ResponseJson, 'staged'), 'staged is reported.');
        Assert.AreEqual('true', TextValue(ResponseJson, 'stagingConsumed'), 'The input file is used.');
        OutputId := TextValue(ResponseJson, 'stagingId');
        Assert.AreNotEqual(StagingId, OutputId, 'A new file is made.');
        AssertOutputFile(OutputId, 'A-1');
        Assert.IsTrue(Bin.Get(Location.Code, 'A-1'), 'The bin exists.');
        Assert.AreEqual(Bin."Block Movement"::Inbound, Bin."Block Movement", 'Block is set.');

        Run(Location.Code, ',"bins":[{"code":"B-1"}],"output":"staged"', ResponseJson);
        Assert.AreEqual('true', TextValue(ResponseJson, 'staged'), Written(ResponseJson));
        Assert.IsFalse(ResponseJson.Contains('bins'), 'The bins are not inline.');
        Assert.IsFalse(ResponseJson.Contains('stagingConsumed'), 'No file was used.');
        AssertOutputFile(TextValue(ResponseJson, 'stagingId'), 'B-1');

        Run(Location.Code, ',"bins":[{"code":"C-1"}],"output":"Inline"', ResponseJson);
        Assert.AreEqual(1, ArrayCount(ResponseJson, 'bins'), Written(ResponseJson));

        Run(Location.Code, ',"bins":[{"code":"D-1"}],"output":"file"', ResponseJson);
        Assert.AreEqual('InvalidParameter', TextValue(ResponseJson, 'code'), 'Another output value is refused.');
        Assert.AreEqual('output', TextValue(ResponseJson, 'parameter'), 'The refusal names output.');
        Assert.IsFalse(Bin.Get(Location.Code, 'D-1'), 'Nothing is written.');
    end;

    /// <summary>AC5 and missing or unusable input.</summary>
    [Test]
    procedure Staged_InputRefusals()
    var
        Location: Record Location;
        Bin: Record Bin;
        ResponseJson: JsonObject;
        Records: JsonArray;
        StagingId: Text;
    begin
        CreateBasicLocation(Location);
        AddRecord(Records, BinFields('A-1'));
        StagingId := Stage(Records);

        Run(Location.Code, ',"stagingId":"' + StagingId + '","bins":[]', ResponseJson);
        Assert.AreEqual('InvalidParameter', TextValue(ResponseJson, 'code'), Written(ResponseJson));
        Assert.AreEqual('stagingId', TextValue(ResponseJson, 'parameter'), 'The conflict names stagingId.');
        Assert.IsTrue(TextValue(ResponseJson, 'nextStep').Contains('bins'), 'The next step names bins.');
        Assert.IsFalse(Written(ResponseJson).Contains('lines'), 'The refusal never names lines.');

        Run(Location.Code, ',"stagingId":"' + StagingId + '","bins":[{"code":"B-1"}]', ResponseJson);
        Assert.AreEqual('InvalidParameter', TextValue(ResponseJson, 'code'), Written(ResponseJson));

        Run(Location.Code, '', ResponseJson);
        Assert.AreEqual('MissingParameter', TextValue(ResponseJson, 'code'), Written(ResponseJson));
        Assert.AreEqual('bins', TextValue(ResponseJson, 'parameter'), 'The missing input is named bins.');
        Assert.IsTrue(Written(ResponseJson).Contains('stagingId'), Written(ResponseJson));

        Run(Location.Code, ',"stagingId":""', ResponseJson);
        Assert.AreEqual('InvalidParameterFormat', TextValue(ResponseJson, 'code'), Written(ResponseJson));

        Run(Location.Code, ',"stagingId":"not-a-guid"', ResponseJson);
        Assert.AreEqual('InvalidParameterFormat', TextValue(ResponseJson, 'code'), Written(ResponseJson));

        Run(Location.Code, ',"stagingId":"' + LowerCase(Format(CreateGuid(), 0, 4)) + '"', ResponseJson);
        Assert.AreEqual('RecordNotFound', TextValue(ResponseJson, 'code'), Written(ResponseJson));

        Bin.SetRange("Location Code", Location.Code);
        Assert.AreEqual(0, Bin.Count(), 'Nothing is written.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');
    end;

    /// <summary>AC3: every check of the array runs on staged records, and nothing is written.</summary>
    [Test]
    procedure Staged_AppChecks_NameRecordAndField()
    var
        Location: Record Location;
        Bin: Record Bin;
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        BadCode: JsonObject;
        StagingId: Text;
    begin
        CreateBasicLocation(Location);
        Run(Location.Code, ',"bins":[{"code":"OLD"}]', ResponseJson);
        AddRecord(Records, BinFields('A-1'));
        AddRecord(Records, BinFields(' a-1 '));
        Clear(Fields);
        Fields.Add('Code', '  ');
        AddRecord(Records, Fields);
        AddRecord(Records, BinFields('old'));
        Fields := BinFields('A-5');
        Fields.Add('Empty', false);
        AddRecord(Records, Fields);
        Fields := BinFields('A-6');
        Fields.Add('ZoneCode', 'Z');
        AddRecord(Records, Fields);
        Fields := BinFields('A-7');
        Fields.Add('BinTypeCode', 'T');
        AddRecord(Records, Fields);
        Fields := BinFields('A-8');
        Fields.Add('LocationCode', Location.Code);
        AddRecord(Records, Fields);
        Fields := BinFields('A-9');
        Fields.Add('NoSuchField', 1);
        AddRecord(Records, Fields);
        // An unreadable code is one fault: Foundation reports it, the app's checks skip it.
        Clear(Fields);
        Fields.Add('Code', BadCode);
        AddRecord(Records, Fields);
        StagingId := Stage(Records);

        Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);

        Assert.AreEqual('InvalidLine', TextValue(ResponseJson, 'code'), Written(ResponseJson));
        Assert.AreEqual(9, ArrayCount(ResponseJson, 'errors'), Written(ResponseJson));
        AssertProblem(ResponseJson, 'stagingId[2].fields.Code', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[3].fields.Code', 'MissingParameter');
        AssertProblem(ResponseJson, 'stagingId[4].fields.Code', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[5].fields.Empty', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[6].fields.ZoneCode', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[7].fields.BinTypeCode', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[8].fields.LocationCode', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[9].fields.NoSuchField', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[10].fields.Code', 'InvalidParameterFormat');
        Bin.SetRange("Location Code", Location.Code);
        Assert.AreEqual(1, Bin.Count(), 'Only the earlier bin exists.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');

        // One problem alone keeps its own code.
        Clear(Records);
        AddRecord(Records, BinFields('N-1'));
        AddRecord(Records, BinFields('N-2'));
        AddRecord(Records, BinFields('OLD'));
        StagingId := Stage(Records);
        Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);
        Assert.AreEqual('InvalidParameter', TextValue(ResponseJson, 'code'), Written(ResponseJson));
        Assert.AreEqual('stagingId[3].fields.Code', TextValue(ResponseJson, 'parameter'), Written(ResponseJson));
        Assert.AreEqual(1, Bin.Count(), 'A bad last record writes nothing.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');
    end;

    /// <summary>A directed location keeps the zone's values unless the record sends them, and checks zone and bin type.</summary>
    [Test]
    procedure Staged_DirectedLocation_ZoneValuesAndChecks()
    var
        Location: Record Location;
        Bin: Record Bin;
        BinType: Record "Bin Type";
        Zone: Record Zone;
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
    begin
        CreateBasicLocation(Location);
        Location."Directed Put-away and Pick" := true;
        Location.Modify(false);
        BinType.SetRange(Pick, true);
        BinType.FindFirst();
        LibraryWarehouse.CreateZone(Zone, 'Z198', Location.Code, BinType.Code, '', '', 75, false);
        Fields := BinFields('D-1');
        Fields.Add('ZoneCode', Zone.Code);
        Fields.Add('BinTypeCode', BinType.Code);
        AddRecord(Records, Fields);
        Clear(Fields);
        // The order of the record must not let the zone overwrite the ranking.
        Fields.Add('BinRanking', 0);
        Fields.Add('Code', 'D-2');
        Fields.Add('BinTypeCode', BinType.Code);
        Fields.Add('ZoneCode', Zone.Code);
        AddRecord(Records, Fields);
        StagingId := Stage(Records);

        Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);

        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), Written(ResponseJson));
        Bin.Get(Location.Code, 'D-1');
        Assert.AreEqual(75, Bin."Bin Ranking", 'A ranking left out keeps the ranking of the zone.');
        Bin.Get(Location.Code, 'D-2');
        Assert.AreEqual(0, Bin."Bin Ranking", 'A ranking sent as 0 is written.');

        Clear(Records);
        Fields := BinFields('D-3');
        Fields.Add('ZoneCode', Zone.Code);
        AddRecord(Records, Fields);
        AddRecord(Records, BinFields('D-4'));
        Fields := BinFields('D-5');
        Fields.Add('ZoneCode', 'NOZONE');
        Fields.Add('BinTypeCode', 'NOTYPE');
        AddRecord(Records, Fields);
        StagingId := Stage(Records);
        Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);
        Assert.AreEqual('InvalidLine', TextValue(ResponseJson, 'code'), Written(ResponseJson));
        Assert.AreEqual(4, ArrayCount(ResponseJson, 'errors'), Written(ResponseJson));
        AssertProblem(ResponseJson, 'stagingId[1].fields.BinTypeCode', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[2].fields.ZoneCode', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[3].fields.ZoneCode', 'InvalidParameter');
        AssertProblem(ResponseJson, 'stagingId[3].fields.BinTypeCode', 'InvalidParameter');
        Bin.SetRange("Location Code", Location.Code);
        Assert.AreEqual(2, Bin.Count(), 'Nothing more is written.');
    end;

    /// <summary>AC3: a Business Central error on a later record names it, and bins and file come back.</summary>
    [Test]
    procedure Staged_PlatformError_RollsBack()
    var
        Location: Record Location;
        Bin: Record Bin;
        Faults: Codeunit "Whse Bin Staged Tests ori";
        ResponseJson: JsonObject;
        Records: JsonArray;
        Fields: JsonObject;
        StagingId: Text;
        Request: Text;
    begin
        CreateBasicLocation(Location);
        AddRecord(Records, BinFields('A-1'));
        Fields := BinFields('A-2');
        Fields.Add('WarehouseClassCode', 'NOCLASS');
        AddRecord(Records, Fields);
        StagingId := Stage(Records);
        Bin.SetRange("Location Code", Location.Code);

        // The error reaches the caller. On the API path the dispatcher answers it with stagingId[n].fields.<jsonName>.
        asserterror Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);
        Assert.IsTrue(GetLastErrorText().Contains('NOCLASS'), GetLastErrorText());
        Assert.AreEqual(0, Bin.Count(), 'Nothing is written.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');

        // An error of the insert itself, on a later record, in both transaction modes.
        Clear(Records);
        AddRecord(Records, BinFields('A-1'));
        AddRecord(Records, BinFields('A-2'));
        StagingId := Stage(Records);
        Faults.FailOnInsert('A-2');
        BindSubscription(Faults);
        asserterror Run(Location.Code, ',"stagingId":"' + StagingId + '"', ResponseJson);
        Assert.IsTrue(GetLastErrorText().Contains('X198'), GetLastErrorText());
        Assert.AreEqual(0, Bin.Count(), 'Nothing is written.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');

        Request := '{"locationCode":"' + Location.Code + '","stagingId":"' + StagingId + '"}';
        asserterror RunOmitCommit(Request, ResponseJson);
        Assert.IsTrue(GetLastErrorText().Contains('X198'), GetLastErrorText());
        Assert.AreEqual(0, Bin.Count(), 'Nothing is written.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');
        UnbindSubscription(Faults);
    end;

    /// <summary>AC3: an error after the file was used brings back the file and removes the bins.</summary>
    [Test]
    procedure Staged_ErrorAfterConsume_KeepsTheFile()
    var
        Location: Record Location;
        Bin: Record Bin;
        Faults: Codeunit "Whse Bin Staged Tests ori";
        ResponseJson: JsonObject;
        Records: JsonArray;
        StagingId: Text;
    begin
        CreateBasicLocation(Location);
        AddRecord(Records, BinFields('A-1'));
        StagingId := Stage(Records);
        Faults.FailWhenConsumed();
        BindSubscription(Faults);

        asserterror Run(Location.Code, ',"stagingId":"' + StagingId + '","output":"staged"', ResponseJson);
        UnbindSubscription(Faults);

        Assert.IsTrue(GetLastErrorText().Contains('X198'), GetLastErrorText());
        Bin.SetRange("Location Code", Location.Code);
        Assert.AreEqual(0, Bin.Count(), 'Nothing is written.');
        Assert.IsTrue(IsStaged(StagingId), 'The staged file remains.');
    end;

    /// <summary>AC6: without bin write permission the staged call is refused like the array call.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Staged_WithoutPermission_ReturnsPermissionDenied()
    var
        TempArgument: Record "Message Argument ori" temporary;
        CreateImpl: Codeunit "Whse Bin Create Impl ori";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ResponseJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Version := "Message Version ori"::"1.0";
        TempArgument.Insert(true);
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse NoRead Test ori');
        LibraryLowerPermissions.AddPermissionSet('Whse Gate Test ori');

        CreateImpl.ExecuteBifrostTask(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('PermissionDenied', TextValue(ResponseJson, 'code'), 'The denial is the same as for the array.');
    end;

    /// <summary>AC8: the help names bins where the shared text says lines, and documents staged input and output.</summary>
    [Test]
    procedure Staged_Help_NamesBins()
    var
        CreateImpl: Codeunit "Whse Bin Create Impl ori";
        Parameters: JsonArray;
        Errors: JsonArray;
        Response: JsonObject;
        ParametersText: Text;
        ErrorsText: Text;
        ResponseText: Text;
        Notes: Text;
        Token: JsonToken;
        Value: JsonToken;
        BinsRequired: Text;
    begin
        CreateImpl.GetParameters(Parameters);
        CreateImpl.GetErrors(Errors);
        CreateImpl.GetResponse(Response);
        CreateImpl.GetNotes(Notes);
        Parameters.WriteTo(ParametersText);
        Errors.WriteTo(ErrorsText);
        Response.WriteTo(ResponseText);
        foreach Token in Parameters do
            if Token.AsObject().Get('name', Value) then
                if Value.AsValue().AsText() = 'bins' then
                    if Token.AsObject().Get('required', Value) then
                        BinsRequired := Format(Value.AsValue().AsBoolean());
        Assert.AreEqual(Format(false), BinsRequired, 'bins is not required.');
        Assert.IsTrue(ParametersText.Contains('Cannot be sent with bins.'), ParametersText);
        Assert.IsTrue(ParametersText.Contains('"output"'), ParametersText);
        Assert.IsTrue(ErrorsText.Contains('stagingId cannot be sent with bins.'), ErrorsText);
        Assert.IsTrue(ErrorsText.Contains('Send bins or stagingId'), ErrorsText);
        Assert.IsFalse(ParametersText.Contains('with lines') or ParametersText.Contains('Send lines'), ParametersText);
        Assert.IsFalse(ErrorsText.Contains('with lines') or ErrorsText.Contains('Send lines') or ErrorsText.Contains('and lines') or ErrorsText.Contains('when lines'), ErrorsText);
        Assert.IsTrue(ResponseText.Contains('stagingConsumed') and ResponseText.Contains('"staged"'), ResponseText);
        Assert.IsTrue(Notes.Contains('stagingId[n].fields.<jsonName>') and Notes.Contains('BinRanking'), Notes);
    end;

    /// <summary>Arms the failure of one bin insert.</summary>
    /// <param name="BinCode">The bin that fails.</param>
    internal procedure FailOnInsert(BinCode: Code[20])
    begin
        FailInsertCode := BinCode;
    end;

    /// <summary>Arms the failure after the staged file was used.</summary>
    internal procedure FailWhenConsumed()
    begin
        FailAfterConsume := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::Bin, 'OnBeforeInsertEvent', '', false, false)]
    local procedure FailBinInsert(var Rec: Record Bin)
    begin
        if (FailInsertCode <> '') and (Rec.Code = FailInsertCode) then
            Error(InjectedErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse Bin Create Impl ori", 'OnAfterConsumeStagedBins', '', false, false)]
    local procedure FailAfterTheFileWasUsed()
    begin
        if FailAfterConsume then
            Error(InjectedErr);
    end;

    local procedure CreateBasicLocation(var Location: Record Location)
    begin
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
    end;

    local procedure BinFields(BinCode: Text) Fields: JsonObject
    begin
        Fields.Add('Code', BinCode);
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
        exit(LowerCase(Format(BlobStaging.Create(InStr, 'bins.json', 'application/json', 'Whse Bin Staged Tests'), 0, 4)));
    end;

    local procedure IsStaged(StagingId: Text): Boolean
    var
        BlobStaging: Codeunit "Blob Staging ori";
        Id: Guid;
    begin
        Evaluate(Id, StagingId);
        exit(BlobStaging.Exists(Id));
    end;

    local procedure AssertOutputFile(StagingId: Text; BinCode: Text)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Content: JsonArray;
        Token: JsonToken;
        InStr: InStream;
        Id: Guid;
        ContentType: Text;
        FileName: Text;
    begin
        Evaluate(Id, StagingId);
        Assert.IsTrue(BlobStaging.Take(Id, TempBlob, ContentType, FileName), 'The output file exists.');
        Assert.AreEqual('warehouse-bins.json', FileName, 'File name.');
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        Assert.IsTrue(Content.ReadFrom(InStr), 'A JSON array.');
        Assert.AreEqual(1, Content.Count(), 'One bin.');
        Content.Get(0, Token);
        Assert.AreEqual(BinCode, TextValue(Token.AsObject(), 'code'), 'The file holds the same bin objects as the inline answer.');
        Assert.IsTrue(Token.AsObject().Contains('binTypeCode'), 'The bin object is complete.');
    end;

    local procedure Run(LocationCode: Code[10]; Tail: Text; var ResponseJson: JsonObject)
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
    begin
        Clear(ResponseJson);
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Bin.Create", '', '{"locationCode":"' + LocationCode + '"' + Tail + '}', ResponseJson, false), 'The response should be JSON.');
    end;

    local procedure RunOmitCommit(Request: Text; var ResponseJson: JsonObject)
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
    begin
        Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Bin.Create", '', Request, ResponseJson, true);
    end;

    local procedure AssertProblem(ResponseJson: JsonObject; ParameterName: Text; Code: Text)
    var
        Errors: JsonToken;
        Token: JsonToken;
    begin
        Assert.IsTrue(ResponseJson.Get('errors', Errors), Written(ResponseJson));
        foreach Token in Errors.AsArray() do
            if TextValue(Token.AsObject(), 'parameter') = ParameterName then begin
                Assert.AreEqual(Code, TextValue(Token.AsObject(), 'code'), ParameterName);
                exit;
            end;
        Assert.Fail('No problem for ' + ParameterName + ' in ' + Written(ResponseJson));
    end;

    local procedure ArrayCount(Parent: JsonObject; Name: Text): Integer
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit(-1);
        exit(Token.AsArray().Count());
    end;

    local procedure Written(Json: JsonObject) Result: Text
    begin
        Json.WriteTo(Result);
        Result := CopyStr(Result, 1, 2000);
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
