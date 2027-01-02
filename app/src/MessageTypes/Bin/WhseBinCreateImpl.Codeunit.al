namespace Origo.Bifrost.Warehouse;

using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;

/// <summary>
/// Implements Warehouse.Bin.Create. Bins are validated and then inserted inside Codeunit.Run.
/// Empty is not written: Business Central initializes it and keeps it non-editable.
/// </summary>
codeunit 10078419 "Whse Bin Create Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;

    var
        // State the isolated run takes over from the checking instance (#198).
        TempStagedArgument: Record "Message Argument ori" temporary;
        StagedLines: Codeunit "Staged Lines ori";
        ResultJson: JsonObject;
        NoOfStagedRecords: Integer;
        StagedInput: Boolean;
        StagedOutput: Boolean;
        // State of the check of one staged record; all blank on the array path.
        CheckedRecordNo: Integer;
        SkipZone: Boolean;
        SkipBinType: Boolean;
        CodeKeyTok: Label 'Code', Locked = true;
        ZoneCodeKeyTok: Label 'ZoneCode', Locked = true;
        BinTypeCodeKeyTok: Label 'BinTypeCode', Locked = true;
        EmptyKeyTok: Label 'Empty', Locked = true;
        StagingIdKeyTok: Label 'stagingId', Locked = true;
        BinsKeyTok: Label 'bins', Locked = true;
        MessageTypeTok: Label 'Warehouse.Bin.Create', Locked = true;
        StagedFileNameTok: Label 'warehouse-bins.json', Locked = true;

    trigger OnRun()
    var
        Context: Codeunit "Whse Write Context ori";
        Payload: JsonObject;
        Bins: JsonArray;
        BinToken: JsonToken;
        MissingPayloadErr: Label 'The bin create payload was empty.', Comment = 'is-IS=Gögnin til að stofna hólf voru tóm.';
    begin
        if not Context.TryGetPayload(Payload) then
            Error(MissingPayloadErr);
        Clear(ResultJson);
        if StagedInput then begin
            InsertStagedBins(Payload);
            exit;
        end;
        if not Payload.Get('bins', BinToken) then
            Error(MissingPayloadErr);
        Bins := BinToken.AsArray();
        foreach BinToken in Bins do
            InsertBin(Payload, BinToken.AsObject());
        BuildResult(Payload, CreatedCodes(Bins));
    end;

    /// <summary>Returns whether the caller can create bins.</summary>
    /// <returns>True when the caller can write Bin and read Location.</returns>
    procedure IsEnabled(): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        WriteTables: List of [Integer];
        ReadTables: List of [Integer];
    begin
        RequiredRights(WriteTables, ReadTables);
        exit(Parts.HasRights(WriteTables, ReadTables));
    end;

    local procedure RequiredRights(var WriteTables: List of [Integer]; var ReadTables: List of [Integer])
    begin
        WriteTables.Add(Database::Bin);
        ReadTables.Add(Database::Location);
    end;

    local procedure RespondDenied(var Argument: Record "Message Argument ori"; DeniedText: Text)
    var
        Parts: Codeunit "Whse Contract Parts ori";
        WriteTables: List of [Integer];
        ReadTables: List of [Integer];
    begin
        RequiredRights(WriteTables, ReadTables);
        Parts.RespondMissingRights(Argument, DeniedText, '', WriteTables, ReadTables);
    end;

    /// <summary>Returns the table this message type filters.</summary>
    /// <returns>The Bin table.</returns>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::Bin);
    end;

    /// <summary>Returns a short description of Warehouse.Bin.Create.</summary>
    /// <returns>Description of this message type.</returns>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Creates one or more bins at a bin-mandatory location.', Comment = 'is-IS=Stofnar eitt eða fleiri hólf á staðsetningu þar sem hólf eru skyld. Leitarorð: stofna hólf, nýtt hólf, uppsetning hólfs, bæta við hólfi, vöruhúsahólf, hólf staðsetningar.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'create bin, new bin, bin setup, add bin, warehouse bin, location bin', Comment = 'is-IS=stofna hólf, nýtt hólf, uppsetning hólfs, bæta við hólfi, vöruhúsahólf, hólf staðsetningar';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Writes bins through field validation. A failed bin writes nothing. Use Warehouse.Bin.Get to read bins afterwards.', Comment = 'is-IS=Skrifar hólf með sannprófun reita. Hólf sem mistekst skrifar ekkert. Notaðu Warehouse.Bin.Get til að lesa hólf á eftir.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('location code');
        Envelope := Parts.RecordEnvelope(Forms, 'Optional. A location code selects the same location as locationCode. Do not send a different location in both places.', true);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'location code', 'The location that receives the bins.'));
        Target.Add(ContractMgt.TargetEntry('data.locationCode', 'location code', 'The location that receives the bins.'));
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        BinsParameter: JsonObject;
        BinChildren: JsonArray;
    begin
        Parameters.Add(ContractMgt.Parameter('locationCode', 'string', true, 'Location code. Required when subject is empty.'));
        BinChildren.Add(ContractMgt.Parameter('code', 'string', true, 'Bin code, at most 20 characters, unique at the location and within the request. It is stored in upper case.'));
        BinChildren.Add(ContractMgt.Parameter('description', 'string', false, 'Bin description, at most 100 characters.'));
        BinChildren.Add(ContractMgt.Parameter('zoneCode', 'string', false, 'Zone code, at most 10 characters. Required on a directed location and refused on a basic location.'));
        BinChildren.Add(ContractMgt.Parameter('binTypeCode', 'string', false, 'Bin type code, at most 10 characters. Required on a directed location and refused on a basic location.'));
        BinChildren.Add(ContractMgt.Parameter('ranking', 'integer', false, 'Bin ranking. Defaults to 0.'));
        BinChildren.Add(ContractMgt.Parameter('blockMovement', 'string', false, 'Blank, Inbound, Outbound or All.'));
        BinChildren.Add(ContractMgt.Parameter('dedicated', 'boolean', false, 'Whether the bin is dedicated. Defaults to false.'));
        BinChildren.Add(ContractMgt.Parameter('empty', 'boolean', false, 'Must be omitted or true. A new bin stays empty until stock is posted.'));
        BinsParameter := ContractMgt.Parameter('bins', 'array', false, 'One or more bins to create. All are created, or none. Exactly one of bins and stagingId is required.');
        BinsParameter.Add('children', BinChildren);
        Parameters.Add(BinsParameter);
        AddStagedParameters(Parameters);
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Fields: JsonArray;
        BinFields: JsonArray;
        Bins: JsonObject;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('count', 'integer', 'Number of bins created.'));
        BinFields.Add(ContractMgt.ResponseField('locationCode', 'string', 'Location code.'));
        BinFields.Add(ContractMgt.ResponseField('code', 'string', 'Bin code.'));
        BinFields.Add(ContractMgt.ResponseField('description', 'string', 'Bin description.'));
        BinFields.Add(ContractMgt.ResponseField('zoneCode', 'string', 'Zone code.'));
        BinFields.Add(ContractMgt.ResponseField('binTypeCode', 'string', 'Bin type code.'));
        BinFields.Add(ContractMgt.ResponseField('ranking', 'integer', 'Bin ranking.'));
        BinFields.Add(ContractMgt.ResponseField('blockMovement', 'string', 'Blank, Inbound, Outbound or All.'));
        BinFields.Add(ContractMgt.ResponseField('dedicated', 'boolean', 'Whether the bin is dedicated.'));
        BinFields.Add(ContractMgt.ResponseField('empty', 'boolean', 'Whether Business Central marks the bin empty.'));
        Bins.Add('name', 'bins');
        Bins.Add('type', 'array');
        Bins.Add('description', 'The bins that were created. Left out with output staged.');
        Bins.Add('children', BinFields);
        Fields.Add(Bins);
        StagedLines.AddResponseFields(Fields);
        Fields.Add(ContractMgt.ResponseField('stagingConsumed', 'boolean', 'With stagingId: true, the staged file was used in the same transaction as the new bins.'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Entry: JsonObject;
        BinMandatoryWhenLbl: Label 'The location does not have Bin Mandatory turned on.', Comment = 'is-IS=Staðsetningin er ekki með kveikt á skyldunotkun hólfa.';
        BinMandatoryNextStepLbl: Label 'Turn on Bin Mandatory on the location first.', Comment = 'is-IS=Kveiktu fyrst á skyldunotkun hólfa á staðsetningunni.';
        DuplicateWhenLbl: Label 'The bin code already exists at the location.', Comment = 'is-IS=Hólfakóðinn er þegar til á staðsetningunni.';
        DuplicateNextStepLbl: Label 'Read Warehouse.Bin.Get or choose another code.', Comment = 'is-IS=Lestu Warehouse.Bin.Get eða veldu annan kóða.';
        ZoneWhenLbl: Label 'zoneCode or binTypeCode was sent for a basic location, or the code is unknown.', Comment = 'is-IS=zoneCode eða binTypeCode var sent fyrir einfalda staðsetningu, eða kóðinn er óþekktur.';
        ZoneNextStepLbl: Label 'Leave them blank for basic warehouse locations. On a directed location, use a zone that exists at the location and a bin type that exists.', Comment = 'is-IS=Skildu þau eftir tóm fyrir einfaldar vöruhúsastaðsetningar. Á beinu vöruhúsi skaltu nota svæði sem er til á staðsetningunni og hólfategund sem er til.';
        DirectedWhenLbl: Label 'A directed location needs both zoneCode and binTypeCode.', Comment = 'is-IS=Beint vöruhús þarf bæði zoneCode og binTypeCode.';
        DirectedNextStepLbl: Label 'Send zoneCode and binTypeCode for a directed location.', Comment = 'is-IS=Sendu zoneCode og binTypeCode fyrir beint vöruhús.';
        BlockWhenLbl: Label 'blockMovement is not blank, Inbound, Outbound or All.', Comment = 'is-IS=blockMovement er ekki autt, Inbound, Outbound eða All.';
        BlockNextStepLbl: Label 'Use Inbound, Outbound, All, or leave it blank.', Comment = 'is-IS=Notaðu Inbound, Outbound, All, eða skildu það eftir autt.';
        EmptyWhenLbl: Label 'empty was sent as false.', Comment = 'is-IS=empty var sent sem false.';
        EmptyNextStepLbl: Label 'Leave empty out or send true. Business Central keeps a new bin empty until stock is posted.', Comment = 'is-IS=Slepptu empty eða sendu true. Business Central heldur nýju hólfi tómu þar til birgðir eru bókaðar.';
        MissingWhenLbl: Label 'locationCode is missing, or there is no bin to create: neither bins nor stagingId was sent, or bins is empty.', Locked = true;
        MissingHelpLbl: Label 'Send locationCode, and either bins with at least one bin or stagingId.', Locked = true;
        FormatWhenLbl: Label 'A value has the wrong JSON type or is too long.', Comment = 'is-IS=Gildi er af rangri JSON-gerð eða of langt.';
        FormatNextStepLbl: Label 'Send text for codes, an integer for ranking, and true or false for dedicated and empty.', Comment = 'is-IS=Sendu texta fyrir kóða, heiltölu fyrir ranking og true eða false fyrir dedicated og empty.';
        UnknownWhenLbl: Label 'The request contains a key this type does not accept.', Comment = 'is-IS=Beiðnin inniheldur lykil sem þessi gerð tekur ekki við.';
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
        NotFoundWhenLbl: Label 'The location does not exist.', Comment = 'is-IS=Staðsetningin er ekki til.';
        NotFoundNextStepLbl: Label 'Check the location with the location setup, or read Warehouse.Bin.Get.', Comment = 'is-IS=Athugaðu staðsetninguna í uppsetningu staðsetningar, eða lestu Warehouse.Bin.Get.';
        ConflictWhenLbl: Label 'subject and locationCode name different locations.', Comment = 'is-IS=subject og locationCode nefna mismunandi staðsetningar.';
        ConflictNextStepLbl: Label 'Send one location: subject or locationCode.', Comment = 'is-IS=Sendu eina staðsetningu: subject eða locationCode.';
        DeniedWhenLbl: Label 'The caller cannot write bins.', Comment = 'is-IS=Sá sem kallar getur ekki skrifað hólf.';
        ManyWhenLbl: Label 'More than one bin failed validation.', Comment = 'is-IS=Fleiri en eitt hólf féll á sannprófun.';
        ManyNextStepLbl: Label 'Correct every listed bin and send the request again. Nothing was written.', Comment = 'is-IS=Leiðréttu hvert skráð hólf og sendu beiðnina aftur. Ekkert var skrifað.';
        PlatformWhenLbl: Label 'Business Central rejected the bin.', Comment = 'is-IS=Business Central hafnaði hólfinu.';
        PlatformNextStepLbl: Label 'Read the returned text and correct the bin or the location setup.', Comment = 'is-IS=Lestu textann sem kom til baka og leiðréttu hólfið eða uppsetningu staðsetningar.';
    begin
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, BinMandatoryWhenLbl, BinMandatoryNextStepLbl);
        Entry.Add('nextStep', BinMandatoryNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, DuplicateWhenLbl, DuplicateNextStepLbl);
        Entry.Add('nextStep', DuplicateNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, ZoneWhenLbl, ZoneNextStepLbl);
        Entry.Add('nextStep', ZoneNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, DirectedWhenLbl, DirectedNextStepLbl);
        Entry.Add('nextStep', DirectedNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, BlockWhenLbl, BlockNextStepLbl);
        Entry.Add('nextStep', BlockNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, EmptyWhenLbl, EmptyNextStepLbl);
        Entry.Add('nextStep', EmptyNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::MissingParameter, MissingWhenLbl, MissingHelpLbl);
        Entry.Add('nextStep', MissingHelpLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat, FormatWhenLbl, FormatNextStepLbl);
        Entry.Add('nextStep', FormatNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::UnknownParameter, UnknownWhenLbl, UnknownNextStepLbl);
        Entry.Add('nextStep', UnknownNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::RecordNotFound, NotFoundWhenLbl, NotFoundNextStepLbl);
        Entry.Add('nextStep', NotFoundNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::ConflictingIdentifiers, ConflictWhenLbl, ConflictNextStepLbl);
        Entry.Add('nextStep', ConflictNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::PermissionDenied, DeniedWhenLbl, Parts.HelpRightsNextStep());
        Entry.Add('nextStep', Parts.HelpRightsNextStep());
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::MultipleErrors, ManyWhenLbl, ManyNextStepLbl);
        Entry.Add('nextStep', ManyNextStepLbl);
        Errors.Add(Entry);
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry("Bifrost Error Code ori"::BusinessCentralError, PlatformWhenLbl, PlatformNextStepLbl);
        Entry.Add('nextStep', PlatformNextStepLbl);
        Errors.Add(Entry);
        AddStagedErrors(Errors);
        Parts.AddIntegerRangeError(Errors, 'ranking');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.WriteEffect(Effect, 'Creates bins at a location. The same call is not idempotent: a second call with the same code is refused.', 'BIFROST Full ori', false);
        exit(true);
    end;

    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    procedure GetRelated(var Related: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Bin.Get', 'Use it to read the bins after they are created.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.DefaultBin.Set', 'Use it to mark one of the bins as the default for an item.'));
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Bin.Get', 'Optional: read the bins the location already has, to avoid duplicate codes.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Bin.Create', 'Create the bins at the bin-mandatory location.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Bin.Get', 'Read the bins back to confirm them.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.DefaultBin.Set', 'Make one of the new bins the default bin of an item.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(ContractMgt.Example(
            'Create the bins of a staged file (each record is {"fields":{"Code":"A-01","Description":"Aisle A"}})',
            '{"locationCode":"MAIN","stagingId":"3f2b6c1e-8d4a-4c55-9a0e-2b7f1d9c6a10","output":"staged"}',
            '{"status":"Success","count":1000,"staged":true,"stagingId":"7a1d0f43-5b2e-4e8a-bf31-0c9d2e4a8b57","stagingConsumed":true}'));
        Examples.Add(ContractMgt.Example(
            'Create two bins',
            '{"locationCode":"MAIN","bins":[{"code":"A-01","description":"Aisle A"},{"code":"A-02","description":"Aisle A end","ranking":10,"dedicated":true}]}',
            '{"status":"Success","count":2,"bins":[{"locationCode":"MAIN","code":"A-01","description":"Aisle A","zoneCode":"","binTypeCode":"","ranking":0,"blockMovement":"","dedicated":false,"empty":true},{"locationCode":"MAIN","code":"A-02","description":"Aisle A end","zoneCode":"","binTypeCode":"","ranking":10,"blockMovement":"","dedicated":true,"empty":true}]}'));
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    var
        OverviewLbl: Label 'Creates bins at a bin-mandatory location, from the bins array or from a staged file (stagingId). One failure writes none of the bins.', Locked = true;
    begin
        Overview := OverviewLbl;
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The location must exist and have Bin Mandatory turned on. Bin Mandatory is not changed by this type. ' +
            'Every bin is checked before anything is written, and the request is refused with all the problems listed (MultipleErrors) when any bin fails; the bins are then written together, and if Business Central rejects one of them none is kept. ' +
            'A code that already exists at the location, or appears twice in the request, is refused. Bin codes are stored in upper case, so a-01 and A-01 are the same bin. The answer returns the codes as stored. ' +
            'Basic location: zoneCode and binTypeCode must be left out or blank. Directed put-away and pick location: both are required, the zone must exist at the location and the bin type must exist. ' +
            'blockMovement is blank, Inbound, Outbound or All, in any letter case. empty can only be omitted or true; a new bin is always empty until stock is posted, so true is accepted and changes nothing. Empty text and null values are treated as not sent. ' +
            'A key that is not a bin field is refused as UnknownParameter, and the parameter names the bin by position, for example bins[1].code. ' +
            'Calling the same request again is refused because the codes now exist. Default bins for items are set separately with Warehouse.DefaultBin.Set. The caller needs BIFROST Full ori. ' +
            'Staged file: the fields of a record are named as in Business Central (Code, Description, ZoneCode, BinTypeCode, BinRanking, BlockMovement, Dedicated, Empty, MaximumWeight, WarehouseClassCode and every other writable Bin field). Code is required and unique in the file; LocationCode comes from the request and is refused in a record. ZoneCode, BinTypeCode, BinRanking, BlockMovement and Dedicated are applied first, in that order. ' +
            'A staged record writes only the fields it sends: on a directed location BinRanking and the other values Business Central copies from the zone stay when they are left out, while the bins array writes ranking 0 when ranking is left out. ' +
            'Refusals of the bins array name bins[n], n from 0, and several problems answer MultipleErrors. Refusals of a staged record name stagingId[n].fields.<jsonName>, n from 1, and several problems answer InvalidLine; problems in the request itself are answered before the file is read. A refused call can be sent again with the same file. ' +
            StagedLines.GetNotes();
        exit(true);
    end;

    /// <summary>Returns the inbound direction of this message type.</summary>
    /// <returns>Inbound.</returns>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    /// <summary>Validates the requested bins and inserts them together, or writes nothing.</summary>
    /// <param name="Argument">The request and response message argument.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        Context: Codeunit "Whse Write Context ori";
        Runner: Codeunit "Whse Bin Create Impl ori";
        RequestJson: JsonObject;
        Payload: JsonObject;
        LocationCode: Code[10];
        DeniedLbl: Label 'You do not have permission to create bins.', Comment = 'is-IS=Þú hefur ekki heimild til að stofna hólf.';
        ProblemsLbl: Label 'Nothing was written.', Comment = 'is-IS=Ekkert var skrifað.';
    begin
        Context.Reset();
        if not IsEnabled() then begin
            RespondDenied(Argument, DeniedLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not WhseRecordLookup.TryReadIdentifiers(Argument, '', RequestJson) then
            exit;
        RefuseUnknownKeys(RequestJson, Argument);
        if not TryResolveLocation(RequestJson, Argument, LocationCode) then
            LocationCode := '';
        StagedInput := StagedLines.HasStagingId(RequestJson);
        if StagedInput then
            ReadStagedRequest(RequestJson, Argument, LocationCode, Payload)
        else
            ReadBins(RequestJson, Argument, LocationCode, Payload);
        if not StagedLines.ReadOutput(RequestJson, StagedOutput, Argument) then
            exit;
        if Argument.HasCollectedErrors() then begin
            Context.Reset();
            Argument.RespondWithCollectedErrors("Bifrost Error Code ori"::MultipleErrors, ProblemsLbl);
            exit;
        end;
        if StagedInput then
            if not CheckStagedBins(RequestJson, Argument, LocationCode) then
                exit;
        Context.SetPayload(Payload);
        // The isolated run is this instance's copy of the checked state; the staged file is not read again.
        Runner.SetRun(StagedLines, NoOfStagedRecords, StagedInput, StagedOutput, Argument);
        // Codeunit.Run with a return value is illegal inside the Omit Commit write transaction (#18).
        // A staged write is not caught here: the dispatcher rolls it back and names stagingId[n].fields.<jsonName>.
        if StagedInput or Argument."Omit Commit" then
            Runner.Run()
        else
            if not Runner.Run() then begin
                Context.Reset();
                Argument.RespondWithLastError();
                exit;
            end;
        Context.Reset();
        Argument.SetResponseJson(Runner.GetResult());
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    /// <summary>Hands the checked state to the instance that writes the bins.</summary>
    /// <param name="NewStagedLines">The staged-lines instance that loaded and checked the file.</param>
    /// <param name="NewNoOfRecords">Number of staged records.</param>
    /// <param name="NewStagedInput">True when the bins come from a staged file.</param>
    /// <param name="NewStagedOutput">True when the created bins go to a new staged file.</param>
    /// <param name="Argument">The message argument, for errors of the staged-lines codeunit.</param>
    internal procedure SetRun(var NewStagedLines: Codeunit "Staged Lines ori"; NewNoOfRecords: Integer; NewStagedInput: Boolean; NewStagedOutput: Boolean; var Argument: Record "Message Argument ori")
    begin
        StagedLines := NewStagedLines;
        NoOfStagedRecords := NewNoOfRecords;
        StagedInput := NewStagedInput;
        StagedOutput := NewStagedOutput;
        TempStagedArgument := Argument;
    end;

    /// <summary>The response of a successful run.</summary>
    /// <returns>The response.</returns>
    internal procedure GetResult(): JsonObject
    begin
        exit(ResultJson);
    end;

    local procedure ReadBins(RequestJson: JsonObject; var Argument: Record "Message Argument ori"; LocationCode: Code[10]; var Payload: JsonObject)
    var
        Token: JsonToken;
        Bins: JsonArray;
        Planned: JsonArray;
        Seen: List of [Text];
        Index: Integer;
        MissingLbl: Label 'bins must contain at least one bin.', Comment = 'is-IS=bins verður að innihalda að minnsta kosti eitt hólf.';
        MissingNextStepLbl: Label 'Send locationCode and at least one bin.', Comment = 'is-IS=Sendu locationCode og að minnsta kosti eitt hólf.';
        NeitherLbl: Label 'Send bins with at least one bin, or stagingId.', Comment = 'is-IS=Sendu bins með að minnsta kosti einu hólfi, eða stagingId.';
        NeitherNextStepLbl: Label 'Send locationCode, and either bins with at least one bin or stagingId.', Comment = 'is-IS=Sendu locationCode og annaðhvort bins með að minnsta kosti einu hólfi eða stagingId.';
        FormatLbl: Label 'bins must be an array of bin objects.', Comment = 'is-IS=bins verður að vera fylki hólfahluta.';
        FormatNextStepLbl: Label 'Send text for codes, an integer for ranking, and true or false for dedicated and empty.', Comment = 'is-IS=Sendu texta fyrir kóða, heiltölu fyrir ranking og true eða false fyrir dedicated og empty.';
    begin
        Clear(Payload);
        if LocationCode <> '' then
            Payload.Add('locationCode', LocationCode);
        if not EnsureBinMandatory(Argument, LocationCode) then
            LocationCode := '';
        if not RequestJson.Get('bins', Token) then begin
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, NeitherLbl, 'bins', '', '', NeitherNextStepLbl);
            exit;
        end;
        if not Token.IsArray() then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, FormatLbl, 'bins', '', 'array', FormatNextStepLbl);
            exit;
        end;
        Bins := Token.AsArray();
        if Bins.Count() = 0 then begin
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, MissingLbl, 'bins', '', '', MissingNextStepLbl);
            exit;
        end;
        for Index := 0 to Bins.Count() - 1 do begin
            Bins.Get(Index, Token);
            ReadOneBin(Token, Index, Argument, LocationCode, Seen, Planned);
        end;
        Payload.Add('bins', Planned);
    end;

    local procedure ReadOneBin(Token: JsonToken; Index: Integer; var Argument: Record "Message Argument ori"; LocationCode: Code[10]; var Seen: List of [Text]; var Planned: JsonArray)
    var
        BinObject: JsonObject;
        PlannedBin: JsonObject;
        CodeText: Text;
        DescriptionText: Text;
        ZoneCode: Text;
        BinTypeCode: Text;
        BlockText: Text;
        CodePresent: Boolean;
        DescriptionPresent: Boolean;
        ZonePresent: Boolean;
        BinTypePresent: Boolean;
        BlockPresent: Boolean;
        Ranking: Integer;
        RankingPresent: Boolean;
        Dedicated: Boolean;
        DedicatedPresent: Boolean;
        EmptyValue: Boolean;
        EmptyPresent: Boolean;
        FormatLbl: Label 'Each bin must be an object.', Comment = 'is-IS=Hvert hólf verður að vera hlutur.';
        FormatNextStepLbl: Label 'Send text for codes, an integer for ranking, and true or false for dedicated and empty.', Comment = 'is-IS=Sendu texta fyrir kóða, heiltölu fyrir ranking og true eða false fyrir dedicated og empty.';
    begin
        if not Token.IsObject() then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, FormatLbl, BinParameter(Index, 'code'), '', 'object', FormatNextStepLbl);
            exit;
        end;
        BinObject := Token.AsObject();
        RefuseUnknownBinKeys(BinObject, Index, Argument);
        if ReadText(BinObject, 'code', 20, Argument, CodeText, CodePresent, Index) then
            if not CodePresent then
                AddMissingCode(Argument, Index);
        if not ReadText(BinObject, 'description', 100, Argument, DescriptionText, DescriptionPresent, Index) then
            DescriptionPresent := false;
        if not DescriptionPresent then
            DescriptionText := '';
        ReadText(BinObject, 'zoneCode', 10, Argument, ZoneCode, ZonePresent, Index);
        ReadText(BinObject, 'binTypeCode', 10, Argument, BinTypeCode, BinTypePresent, Index);
        if not ReadInteger(BinObject, 'ranking', Argument, Ranking, RankingPresent, Index) then
            RankingPresent := false;
        if not RankingPresent then
            Ranking := 0;
        ReadText(BinObject, 'blockMovement', 20, Argument, BlockText, BlockPresent, Index);
        ReadBoolean(BinObject, 'dedicated', Argument, Dedicated, DedicatedPresent, Index);
        if not DedicatedPresent then
            Dedicated := false;
        if ReadBoolean(BinObject, 'empty', Argument, EmptyValue, EmptyPresent, Index) then
            if EmptyPresent and (not EmptyValue) then
                AddEmptyRefusal(Argument, Index);
        if BlockPresent then
            if not IsBlockMovement(BlockText) then
                AddBlockRefusal(Argument, Index, BlockText);
        if not BlockPresent then
            BlockText := '';
        if LocationCode <> '' then
            ValidateBinAgainstLocation(Argument, LocationCode, CodeText, CodePresent, ZoneCode, ZonePresent, BinTypeCode, BinTypePresent, Seen, Index);
        if CodePresent then
            if not Seen.Contains(UpperCase(CodeText)) then
                Seen.Add(UpperCase(CodeText));
        if not CodePresent then
            exit;
        PlannedBin.Add('code', UpperCase(CodeText));
        PlannedBin.Add('description', DescriptionText);
        PlannedBin.Add('zoneCode', ZoneCode);
        PlannedBin.Add('binTypeCode', BinTypeCode);
        PlannedBin.Add('ranking', Ranking);
        PlannedBin.Add('blockMovement', BlockText);
        PlannedBin.Add('dedicated', Dedicated);
        Planned.Add(PlannedBin);
    end;

    local procedure ValidateBinAgainstLocation(var Argument: Record "Message Argument ori"; LocationCode: Code[10]; CodeText: Text; CodePresent: Boolean; ZoneCode: Text; ZonePresent: Boolean; BinTypeCode: Text; BinTypePresent: Boolean; Seen: List of [Text]; Index: Integer)
    var
        Location: Record Location;
        Bin: Record Bin;
        DuplicateLbl: Label 'Bin %1 already exists at location %2.', Comment = '%1 = bin code, %2 = location, is-IS=Hólf %1 er þegar til á staðsetningu %2.';
        DuplicateNextStepLbl: Label 'Read Warehouse.Bin.Get or choose another code.', Comment = 'is-IS=Lestu Warehouse.Bin.Get eða veldu annan kóða.';
    begin
        Location.SetLoadFields(Code, "Directed Put-away and Pick");
        if not Location.Get(LocationCode) then
            exit;
        if not Location."Directed Put-away and Pick" then
            RefuseZoneOnBasicLocation(Argument, ZoneCode, ZonePresent, BinTypeCode, BinTypePresent, Index)
        else
            ValidateDirectedZoneAndType(Argument, LocationCode, ZoneCode, ZonePresent, BinTypeCode, BinTypePresent, Index);
        if not CodePresent then
            exit;
        if Seen.Contains(UpperCase(CodeText)) then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(DuplicateLbl, CodeText, LocationCode), BinParameter(Index, 'code'), CodeText, '', DuplicateNextStepLbl);
            exit;
        end;
        Bin.SetLoadFields(Code);
        if Bin.Get(LocationCode, CopyStr(UpperCase(CodeText), 1, MaxStrLen(Bin.Code))) then
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(DuplicateLbl, CodeText, LocationCode), BinParameter(Index, 'code'), CodeText, '', DuplicateNextStepLbl);
    end;

    local procedure EnsureBinMandatory(var Argument: Record "Message Argument ori"; LocationCode: Code[10]): Boolean
    var
        Location: Record Location;
        BinMandatoryLbl: Label 'Location %1 does not use bins.', Comment = '%1 = location, is-IS=Staðsetning %1 notar ekki hólf.';
        BinMandatoryNextStepLbl: Label 'Turn on Bin Mandatory on the location first.', Comment = 'is-IS=Kveiktu fyrst á skyldunotkun hólfa á staðsetningunni.';
    begin
        if LocationCode = '' then
            exit(false);
        Location.SetLoadFields("Bin Mandatory");
        if not Location.Get(LocationCode) then
            exit(false);
        if Location."Bin Mandatory" then
            exit(true);
        Argument.AddError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(BinMandatoryLbl, LocationCode), 'locationCode', LocationCode, '', BinMandatoryNextStepLbl);
        exit(false);
    end;

    local procedure TryResolveLocation(RequestJson: JsonObject; var Argument: Record "Message Argument ori"; var LocationCode: Code[10]): Boolean
    var
        Location: Record Location;
        LocationText: Text;
        Present: Boolean;
        SubjectText: Text;
        MissingLbl: Label 'locationCode is required.', Comment = 'is-IS=locationCode er nauðsynlegt.';
        MissingNextStepLbl: Label 'Send locationCode and at least one bin.', Comment = 'is-IS=Sendu locationCode og að minnsta kosti eitt hólf.';
        ConflictLbl: Label 'subject and locationCode name different locations.', Comment = 'is-IS=subject og locationCode nefna mismunandi staðsetningar.';
        ConflictNextStepLbl: Label 'Send one location: subject or locationCode.', Comment = 'is-IS=Sendu eina staðsetningu: subject eða locationCode.';
        NotFoundLbl: Label 'Location %1 was not found.', Comment = '%1 = location code, is-IS=Staðsetning %1 fannst ekki.';
        NotFoundNextStepLbl: Label 'Check the location with the location setup, or read Warehouse.Bin.Get.', Comment = 'is-IS=Athugaðu staðsetninguna í uppsetningu staðsetningar, eða lestu Warehouse.Bin.Get.';
    begin
        Clear(LocationCode);
        SubjectText := DelChr(Argument.Subject, '<>', ' ');
        if not ReadText(RequestJson, 'locationCode', MaxStrLen(Location.Code), Argument, LocationText, Present, -1) then
            exit(false);
        if Present and (SubjectText <> '') and (UpperCase(SubjectText) <> UpperCase(LocationText)) then begin
            Argument.AddError("Bifrost Error Code ori"::ConflictingIdentifiers, ConflictLbl, 'locationCode', LocationText, SubjectText, ConflictNextStepLbl);
            exit(false);
        end;
        if not Present then
            LocationText := SubjectText;
        if LocationText = '' then begin
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, MissingLbl, 'locationCode', '', '', MissingNextStepLbl);
            exit(false);
        end;
        LocationCode := CopyStr(LocationText, 1, MaxStrLen(Location.Code));
        Location.SetLoadFields(Code);
        if Location.Get(LocationCode) then
            exit(true);
        Argument.AddError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, LocationCode), 'locationCode', LocationCode, '', NotFoundNextStepLbl);
        Clear(LocationCode);
        exit(false);
    end;

    local procedure CreatedCodes(BinsJson: JsonArray) Codes: List of [Code[20]]
    var
        Token: JsonToken;
        CodeToken: JsonToken;
        BinCode: Code[20];
    begin
        foreach Token in BinsJson do begin
            Token.AsObject().Get('code', CodeToken);
            BinCode := CopyStr(CodeToken.AsValue().AsText(), 1, MaxStrLen(BinCode));
            Codes.Add(BinCode);
        end;
    end;

    local procedure BuildResult(Payload: JsonObject; Codes: List of [Code[20]])
    var
        Bin: Record Bin;
        Result: JsonArray;
        BinCode: Code[20];
    begin
        foreach BinCode in Codes do begin
            Bin.Get(CopyStr(TextOrEmpty(Payload, 'locationCode'), 1, MaxStrLen(Bin."Location Code")), BinCode);
            Result.Add(CreatedBinJson(Bin));
        end;
        ResultJson.Add('status', 'Success');
        ResultJson.Add('count', Result.Count());
        if StagedInput then begin
            StagedLines.Consume(TempStagedArgument);
            OnAfterConsumeStagedBins();
        end;
        if StagedOutput then
            StagedLines.AddStagedOutput(Result, StagedFileNameTok, MessageTypeTok, ResultJson)
        else
            ResultJson.Add('bins', Result);
        if StagedInput then
            ResultJson.Add('stagingConsumed', true);
    end;

    local procedure ReadStagedRequest(RequestJson: JsonObject; var Argument: Record "Message Argument ori"; LocationCode: Code[10]; var Payload: JsonObject)
    var
        BothLbl: Label 'stagingId cannot be sent with bins.', Comment = 'is-IS=Ekki er hægt að senda stagingId með bins.';
        BothExpectedLbl: Label 'either bins or stagingId', Comment = 'is-IS=annaðhvort bins eða stagingId';
        BothNextStepLbl: Label 'Send bins or stagingId, only one of them.', Comment = 'is-IS=Sendu bins eða stagingId, aðeins annað þeirra.';
    begin
        Clear(Payload);
        if RequestJson.Contains(BinsKeyTok) then
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, BothLbl, StagingIdKeyTok, '', BothExpectedLbl, BothNextStepLbl);
        if LocationCode <> '' then
            Payload.Add('locationCode', LocationCode);
        if not EnsureBinMandatory(Argument, LocationCode) then
            exit;
    end;

    // Every record is checked before the first write: the app's checks of the array, then Foundation's.
    local procedure CheckStagedBins(RequestJson: JsonObject; var Argument: Record "Message Argument ori"; LocationCode: Code[10]): Boolean
    var
        Bin: Record Bin;
        AcceptedKeys: List of [Integer];
        Seen: List of [Text];
        RecordIndex: Integer;
    begin
        if not StagedLines.Load(RequestJson, NoOfStagedRecords, Argument) then
            exit(false);
        for RecordIndex := 1 to NoOfStagedRecords do
            CheckStagedBin(StagedLines.GetRecord(RecordIndex, Argument), RecordIndex, Argument, LocationCode, Seen);
        CheckedRecordNo := 0;
        SkipZone := false;
        SkipBinType := false;
        AcceptedKeys.Add(Bin.FieldNo(Code));
        exit(StagedLines.Precheck(Database::Bin, AcceptedKeys, Argument));
    end;

    // A value that cannot be read is left to Foundation's check, so one fault gives one error.
    local procedure CheckStagedBin(FieldsObject: JsonObject; RecordIndex: Integer; var Argument: Record "Message Argument ori"; LocationCode: Code[10]; var Seen: List of [Text])
    var
        Bin: Record Bin;
        Token: JsonToken;
        CodeText: Text;
        ZoneCode: Text;
        BinTypeCode: Text;
        BinCode: Code[20];
        EmptyValue: Boolean;
        CodeReadable: Boolean;
        CodePresent: Boolean;
    begin
        CheckedRecordNo := RecordIndex;
        CodeReadable := TryReadStagedText(FieldsObject, CodeKeyTok, MaxStrLen(Bin.Code), CodeText);
        CodePresent := CodeReadable and (CodeText <> '');
        if CodePresent then begin
            BinCode := CopyStr(CodeText, 1, MaxStrLen(BinCode));
            CodeText := BinCode;
        end;
        if CodeReadable and (not CodePresent) then
            AddMissingCode(Argument, RecordIndex);
        SkipZone := not TryReadStagedText(FieldsObject, ZoneCodeKeyTok, MaxStrLen(Bin."Zone Code"), ZoneCode);
        SkipBinType := not TryReadStagedText(FieldsObject, BinTypeCodeKeyTok, MaxStrLen(Bin."Bin Type Code"), BinTypeCode);
        if FieldsObject.Get(EmptyKeyTok, Token) then
            if Token.IsValue() then
                if not Token.AsValue().IsNull() then
                    if Evaluate(EmptyValue, Token.AsValue().AsText(), 9) then
                        if not EmptyValue then
                            AddEmptyRefusal(Argument, RecordIndex);
        ValidateBinAgainstLocation(Argument, LocationCode, CodeText, CodePresent, ZoneCode, ZoneCode <> '', BinTypeCode, BinTypeCode <> '', Seen, RecordIndex);
        if CodePresent then
            if not Seen.Contains(UpperCase(CodeText)) then
                Seen.Add(UpperCase(CodeText));
    end;

    local procedure TryReadStagedText(FieldsObject: JsonObject; KeyName: Text; MaxLength: Integer; var Value: Text): Boolean
    var
        Token: JsonToken;
    begin
        Value := '';
        if not FieldsObject.Get(KeyName, Token) then
            exit(true);
        if not Token.IsValue() then
            exit(false);
        if Token.AsValue().IsNull() then
            exit(false);
        Value := DelChr(Token.AsValue().AsText(), '<>', ' ');
        exit(StrLen(Value) <= MaxLength);
    end;

    local procedure InsertStagedBins(Payload: JsonObject)
    var
        Bin: Record Bin;
        RecRef: RecordRef;
        FieldsObject: JsonObject;
        CodeToken: JsonToken;
        ZoneCode: Text;
        FixedOrder: List of [Integer];
        Codes: List of [Code[20]];
        RecordIndex: Integer;
    begin
        FixedOrder.Add(Bin.FieldNo("Zone Code"));
        FixedOrder.Add(Bin.FieldNo("Bin Type Code"));
        FixedOrder.Add(Bin.FieldNo("Bin Ranking"));
        FixedOrder.Add(Bin.FieldNo("Block Movement"));
        FixedOrder.Add(Bin.FieldNo(Dedicated));
        for RecordIndex := 1 to NoOfStagedRecords do begin
            StagedLines.SetRecordContext(RecordIndex, TempStagedArgument);
            FieldsObject := StagedLines.GetRecord(RecordIndex, TempStagedArgument);
            FieldsObject.Get(CodeKeyTok, CodeToken);
            Clear(Bin);
            Bin.Init();
            Bin.Validate("Location Code", CopyStr(TextOrEmpty(Payload, 'locationCode'), 1, MaxStrLen(Bin."Location Code")));
            Bin.Validate(Code, CopyStr(DelChr(CodeToken.AsValue().AsText(), '<>', ' '), 1, MaxStrLen(Bin.Code)));
            // As on the array path, so that the values of the zone are copied: Apply assigns a value before it validates, and the
            // Zone Code trigger then sees no change. The record's own fields are applied afterwards.
            if TryReadStagedText(FieldsObject, ZoneCodeKeyTok, MaxStrLen(Bin."Zone Code"), ZoneCode) then
                if ZoneCode <> '' then
                    Bin.Validate("Zone Code", CopyStr(ZoneCode, 1, MaxStrLen(Bin."Zone Code")));
            RecRef.GetTable(Bin);
            StagedLines.Apply(RecRef, RecordIndex, FixedOrder, TempStagedArgument);
            RecRef.SetTable(Bin);
            RecRef.Close();
            StagedLines.SetRecordContext(RecordIndex, TempStagedArgument);
            Bin.Insert(true);
            Codes.Add(Bin.Code);
        end;
        BuildResult(Payload, Codes);
    end;

    local procedure AddStagedParameters(var Parameters: JsonArray)
    var
        Shared: JsonArray;
        Token: JsonToken;
        DescriptionToken: JsonToken;
        NameToken: JsonToken;
        FixedOrderTok: Label 'ZoneCode, BinTypeCode, BinRanking, BlockMovement, Dedicated', Locked = true;
    begin
        StagedLines.AddParameters(Shared, FixedOrderTok, CodeKeyTok);
        foreach Token in Shared do begin
            Token.AsObject().Get('name', NameToken);
            if NameToken.AsValue().AsText() = StagingIdKeyTok then begin
                Token.AsObject().Get('description', DescriptionToken);
                Token.AsObject().Replace('description', NameBins(DescriptionToken.AsValue().AsText()));
            end;
            Parameters.Add(Token.AsObject());
        end;
    end;

    local procedure AddStagedErrors(var Errors: JsonArray)
    var
        Shared: JsonArray;
        Token: JsonToken;
        ValueToken: JsonToken;
        Entry: JsonObject;
        KeyName: Text;
        Written: Text;
    begin
        StagedLines.AddErrors(Shared);
        foreach Token in Shared do begin
            Entry := Token.AsObject();
            Entry.WriteTo(Written);
            // Only the conflict entry names the array parameter; Foundation calls it lines.
            if Written.Contains('cannot be sent with lines') then
                foreach KeyName in Entry.Keys() do begin
                    Entry.Get(KeyName, ValueToken);
                    if ValueToken.IsValue() then
                        Entry.Replace(KeyName, NameBins(ValueToken.AsValue().AsText()));
                end;
            Errors.Add(Entry);
        end;
    end;

    local procedure NameBins(Text: Text): Text
    begin
        exit(Text.Replace('with lines', 'with bins').Replace('and lines', 'and bins').Replace('when lines', 'when bins').Replace('Send lines', 'Send bins'));
    end;

    [InternalEvent(false)]
    local procedure OnAfterConsumeStagedBins()
    begin
    end;

    local procedure CreatedBinJson(Bin: Record Bin) BinResult: JsonObject
    begin
        BinResult.Add('locationCode', Bin."Location Code");
        BinResult.Add('code', Bin.Code);
        BinResult.Add('description', Bin.Description);
        BinResult.Add('zoneCode', Bin."Zone Code");
        BinResult.Add('binTypeCode', Bin."Bin Type Code");
        BinResult.Add('ranking', Bin."Bin Ranking");
        BinResult.Add('blockMovement', BlockMovementText(Bin));
        BinResult.Add('dedicated', Bin.Dedicated);
        BinResult.Add('empty', Bin.Empty);
    end;

    local procedure BlockMovementText(Bin: Record Bin): Text
    begin
        case Bin."Block Movement" of
            Bin."Block Movement"::Inbound:
                exit('Inbound');
            Bin."Block Movement"::Outbound:
                exit('Outbound');
            Bin."Block Movement"::All:
                exit('All');
            else
                exit('');
        end;
    end;

    local procedure TextOrEmpty(Payload: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if Payload.Get(KeyName, Token) and Token.IsValue() and (not Token.AsValue().IsNull()) then
            exit(Token.AsValue().AsText());
        exit('');
    end;

    local procedure AddEmptyRefusal(var Argument: Record "Message Argument ori"; Index: Integer)
    var
        EmptyLbl: Label 'A new bin cannot be marked not empty.', Comment = 'is-IS=Nýtt hólf er ekki hægt að merkja sem ekki tómt.';
        EmptyNextStepLbl: Label 'Leave empty out or send true. Business Central keeps a new bin empty until stock is posted.', Comment = 'is-IS=Slepptu empty eða sendu true. Business Central heldur nýju hólfi tómu þar til birgðir eru bókaðar.';
    begin
        Argument.AddError("Bifrost Error Code ori"::InvalidParameter, EmptyLbl, BinParameter(Index, 'empty'), 'false', 'true', EmptyNextStepLbl);
    end;

    local procedure AddBlockRefusal(var Argument: Record "Message Argument ori"; Index: Integer; BlockText: Text)
    var
        BlockLbl: Label 'blockMovement %1 is not supported.', Comment = '%1 = value, is-IS=blockMovement %1 er ekki stutt.';
        BlockNextStepLbl: Label 'Use Inbound, Outbound, All, or leave it blank.', Comment = 'is-IS=Notaðu Inbound, Outbound, All, eða skildu það eftir autt.';
    begin
        Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(BlockLbl, BlockText), BinParameter(Index, 'blockMovement'), BlockText, '', BlockNextStepLbl);
    end;

    local procedure IsBlockMovement(BlockText: Text): Boolean
    var
        Folded: Text;
    begin
        Folded := UpperCase(DelChr(BlockText, '<>', ' '));
        exit(Folded in ['', 'INBOUND', 'OUTBOUND', 'ALL']);
    end;

    local procedure AddMissingCode(var Argument: Record "Message Argument ori"; Index: Integer)
    var
        MissingCodeLbl: Label 'Bin code is required.', Comment = 'is-IS=Hólfakóði er nauðsynlegur.';
        MissingNextStepLbl: Label 'Send locationCode and at least one bin.', Comment = 'is-IS=Sendu locationCode og að minnsta kosti eitt hólf.';
    begin
        Argument.AddError("Bifrost Error Code ori"::MissingParameter, MissingCodeLbl, BinParameter(Index, 'code'), '', '', MissingNextStepLbl);
    end;

    local procedure BinParameter(Index: Integer; KeyName: Text): Text
    var
        BinParameterLbl: Label 'bins[%1].%2', Locked = true;
        StagedParameterLbl: Label 'stagingId[%1].fields.%2', Locked = true;
    begin
        // A staged record uses the jsonName of the Bin field, which is the array key with a capital first letter.
        if CheckedRecordNo > 0 then
            exit(StrSubstNo(StagedParameterLbl, CheckedRecordNo, UpperCase(CopyStr(KeyName, 1, 1)) + CopyStr(KeyName, 2)));
        if Index < 0 then
            exit(KeyName);
        exit(StrSubstNo(BinParameterLbl, Index, KeyName));
    end;

    local procedure RefuseZoneOnBasicLocation(var Argument: Record "Message Argument ori"; ZoneCode: Text; ZonePresent: Boolean; BinTypeCode: Text; BinTypePresent: Boolean; Index: Integer)
    var
        BasicLbl: Label 'zoneCode and binTypeCode are only used on a directed location.', Comment = 'is-IS=zoneCode og binTypeCode eru aðeins notuð á beinu vöruhúsi.';
        BasicNextStepLbl: Label 'Leave them blank for basic warehouse locations.', Comment = 'is-IS=Skildu þau eftir tóm fyrir einfaldar vöruhúsastaðsetningar.';
    begin
        if ZonePresent and (ZoneCode <> '') then
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, BasicLbl, BinParameter(Index, 'zoneCode'), ZoneCode, '', BasicNextStepLbl)
        else
            if BinTypePresent and (BinTypeCode <> '') then
                if CheckedRecordNo > 0 then
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameter, BasicLbl, BinParameter(Index, 'binTypeCode'), BinTypeCode, '', BasicNextStepLbl)
                else
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameter, BasicLbl, BinParameter(Index, 'zoneCode'), ZoneCode, '', BasicNextStepLbl);
    end;

    local procedure ValidateDirectedZoneAndType(var Argument: Record "Message Argument ori"; LocationCode: Code[10]; ZoneCode: Text; ZonePresent: Boolean; BinTypeCode: Text; BinTypePresent: Boolean; Index: Integer)
    var
        Zone: Record Zone;
        BinType: Record "Bin Type";
        UnknownZoneNextStepLbl: Label 'Use a zone that exists at the location.', Comment = 'is-IS=Notaðu svæði sem er til á staðsetningunni.';
        UnknownBinTypeNextStepLbl: Label 'Use a bin type that exists.', Comment = 'is-IS=Notaðu hólfategund sem er til.';
        UnknownLbl: Label 'Zone or bin type %1 was not found.', Comment = '%1 = code, is-IS=Svæði eða hólfategund %1 fannst ekki.';
        DirectedLbl: Label 'A directed location needs zoneCode and binTypeCode.', Comment = 'is-IS=Beint vöruhús þarf zoneCode og binTypeCode.';
        DirectedNextStepLbl: Label 'Send zoneCode and binTypeCode for a directed location.', Comment = 'is-IS=Sendu zoneCode og binTypeCode fyrir beint vöruhús.';
        ZoneMissing: Boolean;
        BinTypeMissing: Boolean;
        MissingKey: Text;
    begin
        ZoneMissing := (not SkipZone) and ((not ZonePresent) or (ZoneCode = ''));
        BinTypeMissing := (not SkipBinType) and ((not BinTypePresent) or (BinTypeCode = ''));
        if ZoneMissing or BinTypeMissing then begin
            MissingKey := 'zoneCode';
            if (CheckedRecordNo > 0) and (not ZoneMissing) then
                MissingKey := 'binTypeCode';
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, DirectedLbl, BinParameter(Index, MissingKey), '', '', DirectedNextStepLbl);
            exit;
        end;
        Zone.SetLoadFields(Code);
        if not SkipZone then
            if not Zone.Get(LocationCode, CopyStr(ZoneCode, 1, MaxStrLen(Zone.Code))) then
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnknownLbl, ZoneCode), BinParameter(Index, 'zoneCode'), ZoneCode, '', UnknownZoneNextStepLbl);
        BinType.SetLoadFields(Code);
        if not SkipBinType then
            if not BinType.Get(CopyStr(BinTypeCode, 1, MaxStrLen(BinType.Code))) then
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnknownLbl, BinTypeCode), BinParameter(Index, 'binTypeCode'), BinTypeCode, '', UnknownBinTypeNextStepLbl);
    end;

    local procedure RefuseUnknownKeys(RequestJson: JsonObject; var Argument: Record "Message Argument ori")
    var
        KeyName: Text;
        UnknownLbl: Label 'The key %1 is not a parameter of this message type.', Comment = '%1 = key, is-IS=Lykillinn %1 er ekki viðfang þessarar skilaboðagerðar.';
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        foreach KeyName in RequestJson.Keys() do
            if not (KeyName in ['locationCode', 'bins', 'stagingId', 'output']) then
                Argument.AddError("Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, KeyName, '', UnknownNextStepLbl);
    end;

    local procedure RefuseUnknownBinKeys(BinObject: JsonObject; Index: Integer; var Argument: Record "Message Argument ori")
    var
        KeyName: Text;
        UnknownLbl: Label 'The key %1 is not a parameter of this message type.', Comment = '%1 = key, is-IS=Lykillinn %1 er ekki viðfang þessarar skilaboðagerðar.';
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        foreach KeyName in BinObject.Keys() do
            if not IsBinField(KeyName) then
                Argument.AddError("Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), BinParameter(Index, KeyName), KeyName, '', UnknownNextStepLbl);
    end;

    local procedure IsBinField(KeyName: Text): Boolean
    begin
        exit(KeyName in ['code', 'description', 'zoneCode', 'binTypeCode', 'ranking', 'blockMovement', 'dedicated', 'empty']);
    end;

    local procedure ReadText(SourceJson: JsonObject; KeyName: Text; MaxLength: Integer; var Argument: Record "Message Argument ori"; var Value: Text; var Present: Boolean; Index: Integer): Boolean
    var
        Token: JsonToken;
        ValueText: Text;
        FormatLbl: Label 'Parameter %1 must be text.', Comment = '%1 = parameter, is-IS=Viðfangið %1 verður að vera texti.';
        FormatNextStepLbl: Label 'Send text for codes, an integer for ranking, and true or false for dedicated and empty.', Comment = 'is-IS=Sendu texta fyrir kóða, heiltölu fyrir ranking og true eða false fyrir dedicated og empty.';
        TooLongLbl: Label 'Parameter %1 is longer than %2 characters.', Comment = '%1 = parameter, %2 = maximum, is-IS=Viðfangið %1 er lengra en %2 stafir.';
        TooLongNextStepLbl: Label 'Send a shorter value.', Comment = 'is-IS=Sendu styttra gildi.';
    begin
        Clear(Value);
        Present := false;
        if not SourceJson.Get(KeyName, Token) then
            exit(true);
        if not Token.IsValue() then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, KeyName), BinParameter(Index, KeyName), '', 'text', FormatNextStepLbl);
            exit(false);
        end;
        if Token.AsValue().IsNull() then
            exit(true);
        if ValueKind(Token) <> 'text' then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, KeyName), BinParameter(Index, KeyName), ReceivedText(Token), 'text', FormatNextStepLbl);
            exit(false);
        end;
        ValueText := Token.AsValue().AsText();
        if ValueText = '' then
            exit(true);
        if StrLen(ValueText) > MaxLength then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(TooLongLbl, KeyName, MaxLength), BinParameter(Index, KeyName), CopyStr(ValueText, 1, 80), 'text', TooLongNextStepLbl);
            exit(false);
        end;
        Present := true;
        Value := ValueText;
        exit(true);
    end;

    local procedure ReadBoolean(SourceJson: JsonObject; KeyName: Text; var Argument: Record "Message Argument ori"; var Value: Boolean; var Present: Boolean; Index: Integer): Boolean
    var
        Token: JsonToken;
        FormatLbl: Label 'Parameter %1 must be true or false.', Comment = '%1 = parameter, is-IS=Viðfangið %1 verður að vera true eða false.';
        FormatNextStepLbl: Label 'Send text for codes, an integer for ranking, and true or false for dedicated and empty.', Comment = 'is-IS=Sendu texta fyrir kóða, heiltölu fyrir ranking og true eða false fyrir dedicated og empty.';
    begin
        Clear(Value);
        Present := false;
        if not SourceJson.Get(KeyName, Token) then
            exit(true);
        if Token.IsValue() then
            if Token.AsValue().IsNull() then
                exit(true);
        if ValueKind(Token) <> 'boolean' then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, KeyName), BinParameter(Index, KeyName), ReceivedText(Token), 'boolean', FormatNextStepLbl);
            exit(false);
        end;
        Present := true;
        Value := Token.AsValue().AsBoolean();
        exit(true);
    end;

    local procedure ReadInteger(SourceJson: JsonObject; KeyName: Text; var Argument: Record "Message Argument ori"; var Value: Integer; var Present: Boolean; Index: Integer): Boolean
    var
        Context: Codeunit "Whse Write Context ori";
        Token: JsonToken;
        Number: Decimal;
        FormatLbl: Label 'Parameter %1 must be an integer.', Comment = '%1 = parameter, is-IS=Viðfangið %1 verður að vera heiltala.';
        FormatNextStepLbl: Label 'Send text for codes, an integer for ranking, and true or false for dedicated and empty.', Comment = 'is-IS=Sendu texta fyrir kóða, heiltölu fyrir ranking og true eða false fyrir dedicated og empty.';
    begin
        Clear(Value);
        Present := false;
        if not SourceJson.Get(KeyName, Token) then
            exit(true);
        if Token.IsValue() then
            if Token.AsValue().IsNull() then
                exit(true);
        if ValueKind(Token) <> 'number' then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, KeyName), BinParameter(Index, KeyName), ReceivedText(Token), 'integer', FormatNextStepLbl);
            exit(false);
        end;
        if not Context.IsInIntegerRange(Token, Number) then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, Context.IntegerRangeText(KeyName), BinParameter(Index, KeyName), ReceivedText(Token), 'integer', Context.IntegerRangeNextStep());
            exit(false);
        end;
        if Number <> Round(Number, 1) then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, KeyName), BinParameter(Index, KeyName), ReceivedText(Token), 'integer', FormatNextStepLbl);
            exit(false);
        end;
        Present := true;
        Value := Token.AsValue().AsInteger();
        exit(true);
    end;

    local procedure ReceivedText(Token: JsonToken): Text
    begin
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        if ValueKind(Token) in ['text', 'number', 'boolean'] then
            exit(CopyStr(Token.AsValue().AsText(), 1, 80));
        exit('');
    end;

    local procedure ValueKind(Token: JsonToken): Text
    var
        Written: Text;
    begin
        if not Token.IsValue() then
            exit('complex');
        if Token.AsValue().IsNull() then
            exit('null');
        Token.WriteTo(Written);
        if CopyStr(Written, 1, 1) = '"' then
            exit('text');
        if (Written = 'true') or (Written = 'false') then
            exit('boolean');
        exit('number');
    end;

    local procedure InsertBin(Payload: JsonObject; BinObject: JsonObject)
    var
        Bin: Record Bin;
        LocationToken: JsonToken;
        Token: JsonToken;
    begin
        Bin.Init();
        Payload.Get('locationCode', LocationToken);
        Bin.Validate("Location Code", CopyStr(LocationToken.AsValue().AsText(), 1, MaxStrLen(Bin."Location Code")));
        BinObject.Get('code', Token);
        Bin.Validate(Code, CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(Bin.Code)));
        if BinObject.Get('description', Token) then
            if Token.AsValue().AsText() <> '' then
                Bin.Validate(Description, CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(Bin.Description)));
        if BinObject.Get('zoneCode', Token) then
            if Token.AsValue().AsText() <> '' then
                Bin.Validate("Zone Code", CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(Bin."Zone Code")));
        if BinObject.Get('binTypeCode', Token) then
            if Token.AsValue().AsText() <> '' then
                Bin.Validate("Bin Type Code", CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(Bin."Bin Type Code")));
        if BinObject.Get('ranking', Token) then
            Bin.Validate("Bin Ranking", Token.AsValue().AsInteger());
        if BinObject.Get('blockMovement', Token) then
            ValidateBlockMovement(Bin, Token.AsValue().AsText());
        if BinObject.Get('dedicated', Token) then
            if Token.AsValue().AsBoolean() then
                Bin.Validate(Dedicated, true);
        Bin.Insert(true);
    end;

    local procedure ValidateBlockMovement(var Bin: Record Bin; BlockText: Text)
    begin
        case UpperCase(BlockText) of
            'INBOUND':
                Bin.Validate("Block Movement", Bin."Block Movement"::Inbound);
            'OUTBOUND':
                Bin.Validate("Block Movement", Bin."Block Movement"::Outbound);
            'ALL':
                Bin.Validate("Block Movement", Bin."Block Movement"::All);
            else
                Bin.Validate("Block Movement", Bin."Block Movement"::" ");
        end;
    end;
}
