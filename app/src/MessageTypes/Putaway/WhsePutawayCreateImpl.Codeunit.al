namespace Origo.Bifrost.Warehouse;

/// <summary>
/// Implementation of the Warehouse.Putaway.Create message type.
/// Wraps BC's "Whse.-Source - Create Document" report (7305) to generate a Warehouse Activity
/// Header (Type = Put-away) from a Posted Whse. Receipt. After creation the optional
/// `assignedUserId` and `sortingMethod` are applied to the activity header (subject to
/// write-restrictions on those fields).
///
/// The actual report invocation is delegated to "Whse Putaway Create Proc. ori" via Codeunit.Run
/// so report-time errors are caught and returned as Error responses without rolling back the
/// outer message-task transaction.
/// </summary>

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.History;

using Origo.Bifrost;

codeunit 10078415 "Whse Putaway Create Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;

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
        Clear(ReadTables);
        WriteTables.Add(Database::"Warehouse Activity Header");
        WriteTables.Add(Database::"Warehouse Activity Line");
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
    procedure GetFilterTableNo() FilterTableId: Integer
    begin
        exit(Database::"Posted Whse. Receipt Header");
    end;

    procedure GetDescription() Description: Text[250]
    var
        DescriptionLbl: Label 'Creates a warehouse put-away from a posted warehouse receipt, or returns the open put-away that already exists for it.', Comment = 'is-IS=Stofnar vöruhúsafrágang úr bókaðri vöruhúsamóttöku, eða skilar opna frágangnum sem er þegar til fyrir hana. Leitarorð: stofna frágang, ganga frá vörum, frágangur, setja vörur í hillur, geyma mótteknar vörur.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'create put-away, put away, putaway, shelve the goods, store received goods', Comment = 'is-IS=stofna frágang, ganga frá vörum, frágangur, setja vörur í hillur, geyma mótteknar vörur';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Creates or returns a Warehouse Put-away from a posted receipt; use Warehouse.Putaway.Register after the goods are put away.', Comment = 'is-IS=Stofnar eða skilar frágangi úr bókaðri móttöku; notaðu Warehouse.Putaway.Register eftir að gengið hefur verið frá vörunum.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('guid');
        Forms.Add('document no.');
        Envelope := Parts.RecordEnvelope(Forms, 'The Posted Warehouse Receipt from which the put-away is created: its SystemId or No.', false);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'guid', 'The SystemId of the Posted Whse. Receipt Header.'));
        Target.Add(ContractMgt.TargetEntry('subject', 'document no.', 'The No. of the Posted Whse. Receipt Header.'));
        Target.Add(ContractMgt.TargetEntry('data.systemId, data.recordSystemId, data.id, data.postedWhseReceiptNo, data.receiptNo, data.no', 'guid or document no.', 'The identifier keys accepted for the Posted Whse. Receipt Header. Every supplied identifier is tried; conflicting identifiers are refused.'));
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.AddActivityParameters(Parameters, true);
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('postedWhseReceiptNo', 'string', 'Source Posted Warehouse Receipt number.'));
        Fields.Add(ContractMgt.ResponseField('postedWhseReceiptSystemId', 'string', 'Source Posted Warehouse Receipt SystemId.'));
        Fields.Add(ContractMgt.ResponseField('putawayNo', 'string', 'Created or returned Warehouse Put-away number.'));
        Fields.Add(ContractMgt.ResponseField('putawaySystemId', 'string', 'Warehouse Put-away SystemId.'));
        Fields.Add(ContractMgt.ResponseField('locationCode', 'string', 'Warehouse location code.'));
        Fields.Add(ContractMgt.ResponseField('assignedUserId', 'string', 'Assigned user.'));
        Fields.Add(ContractMgt.ResponseField('sortingMethod', 'string', 'Sorting method.'));
        Fields.Add(ContractMgt.ResponseField('alreadyExisted', 'boolean', 'True when BC had already created the open put-away.'));
        Fields.Add(ContractMgt.ResponseField('totalPutawayLines', 'integer', 'Number of put-away lines.'));
        Fields.Add(ContractMgt.ResponseField('totalQtyToHandle', 'number', 'Total quantity to handle.'));
        Fields.Add(ContractMgt.ResponseField('message', 'string', 'Human-readable result.'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        ParameterTok: Label '<parameter>', Locked = true;
    begin
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot create a warehouse put-away: write permission on warehouse activity headers and lines is missing.', Parts.HelpRightsNextStep());
        Parts.AddLookupErrors(Errors, 'Posted Whse. Receipt Header', 'systemId, recordSystemId, id, postedWhseReceiptNo, receiptNo, no');
        Parts.AddActivityOptionErrors(Errors);
        Parts.AddComplexValueErrors(Errors, 'assignedUserId or sortingMethod', 'setBreakbulkFilter or doNotFillQtyToHandle');
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Business Central created no put-away for the posted receipt and none is open: there is nothing to put away, the location does not require put-away, or every line is already put away.', NoPutawayCreatedNextStep());
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Everything on the posted receipt is already put away.', FullyPutAwayNextStep(ParameterTok));
        Parts.AddBusinessCentralError(Errors, 'missing warehouse setup, no quantities to put away or a validation failure');
        Parts.AddAssignedUserErrors(Errors, 'put-away');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.WriteEffect(Effect, 'Creates or returns Warehouse Activity Header and Line records of type Put-away and applies optional activity fields. Business Central commits each put-away it creates, so the put-away is not rolled back with the caller''s transaction.', 'BIFROST Full ori', false);
        // Returning an already-created open put-away makes a repeated call safe.
        Effect.Replace('idempotent', true);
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
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Receipt.Post', 'Use it first when the Warehouse Receipt has not been posted.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Putaway.Register', 'Use it after the goods are put away to register the activity.'));
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.InboundWorkflow(Workflow);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(ContractMgt.Example(
            'Create the put-away for posted warehouse receipt PWR000001',
            '{"postedWhseReceiptNo":"PWR000001"}',
            '{"status":"Success","postedWhseReceiptNo":"PWR000001","postedWhseReceiptSystemId":"6f1c1d2e-0000-0000-0000-000000000021","putawayNo":"PA000001","putawaySystemId":"6f1c1d2e-0000-0000-0000-000000000022","locationCode":"WHITE","assignedUserId":"","sortingMethod":"None","alreadyExisted":false,"totalPutawayLines":2,"totalQtyToHandle":10,"message":"Warehouse Put-away PA000001 created from Posted Receipt PWR000001 with 2 lines."}'));
        Examples.Add(ContractMgt.Example(
            'Call again for the same receipt and assign the put-away to a user',
            '{"postedWhseReceiptNo":"PWR000001","assignedUserId":"JOHN"}',
            '{"status":"Success","postedWhseReceiptNo":"PWR000001","postedWhseReceiptSystemId":"6f1c1d2e-0000-0000-0000-000000000021","putawayNo":"PA000001","putawaySystemId":"6f1c1d2e-0000-0000-0000-000000000022","locationCode":"WHITE","assignedUserId":"JOHN","sortingMethod":"None","alreadyExisted":true,"totalPutawayLines":2,"totalQtyToHandle":10,"message":"Warehouse Put-away PA000001 already existed for Posted Receipt PWR000001 (auto-created at receipt posting) and was returned with 2 lines."}'));
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Irreversibly creates a Warehouse Put-away from a Posted Warehouse Receipt (Business Central commits the new put-away), or returns an already-created open put-away.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The call is safe to repeat. If an open put-away already exists for the posted receipt it is returned with alreadyExisted true instead of creating a second one. ' +
            'On a location that requires put-away and does not use the put-away worksheet, Business Central creates the put-away when the receipt is posted, so this call usually just returns it. ' +
            'The put-away returned is the latest one that has lines for this posted receipt. ' +
            'The posted receipt is found from subject or from any of the identifier keys; identifiers that point at different receipts are refused. ' +
            'assignedUserId and sortingMethod are applied after the put-away is found or created, also when it already existed. assignedUserId is upper-cased and sortingMethod is matched without regard to case. An unknown sortingMethod is refused with its valid values in expected, and a field an administrator has closed to writes is refused with PermissionDenied; both are checked before anything is created. ' +
            'assignedUserId must be a warehouse employee at the location of the put-away; anyone else is refused with RecordNotFound before anything is created. ' +
            'setBreakbulkFilter and doNotFillQtyToHandle can only be false or left out; true is refused, and so is any value that is not a boolean. ' +
            'If everything on the posted receipt is already put away and registered, the answer is PreconditionFailed and the nextStep names Warehouse.RegisteredActivity.Get. ' +
            'If no put-away exists and Business Central creates none, the answer is PreconditionFailed; check that the location requires put-away and that the receipt has quantity not yet put away. If the report itself fails and no put-away exists, the answer is BusinessCentralError with its text. ' +
            'Business Central commits each put-away it creates. Post the receipt first with Warehouse.Receipt.Post, and register the put-away with Warehouse.Putaway.Register once the goods are placed.';
        exit(true);
    end;

    procedure GetMessageDirection() MessageDirection: Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        PostedWhseReceiptHeader: Record "Posted Whse. Receipt Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        Context: Codeunit "Whse Write Context ori";
        RequestValueReader: Codeunit "Request Value Reader ori";
        AssignedUser: Codeunit "Whse Assigned User ori";
        Parts: Codeunit "Whse Contract Parts ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        SortingMethodText: Text;
        AssignedUserIdValue: Code[50];
        SortingMethodValue: Enum "Whse. Activity Sorting Method";
        SetBreakbulkFilter: Boolean;
        DoNotFillQtyToHandle: Boolean;
        Present: Boolean;
        HasAssignedUserId: Boolean;
        HasSortingMethod: Boolean;
        PutawayWasCreated: Boolean;
        AlreadyExisted: Boolean;
        ReportErrorText: Text;
        FieldWriteRestrictedErr: Label 'Field %1 is restricted for write on table %2.', Comment = '%1 = field caption, %2 = table caption, is-IS=Ekki er heimilt að skrifa í reitinn %1 í töflunni %2.';
        UnsupportedOptionErr: Label '%1 = true is not supported by this API version. Only the BC defaults (false) are honoured.', Comment = '%1 = option name, is-IS=%1 = true er ekki stutt í þessari útgáfu API. Aðeins sjálfgefin gildi BC (false) eru notuð.';
        SourceNo: Code[20];
        FullyPutAwayLbl: Label 'Everything on posted warehouse receipt %1 is already put away.', Comment = '%1 = posted receipt no., is-IS=Öllu á bókaðri vöruhúsamóttöku %1 hefur þegar verið gengið frá.';
        DeniedLbl: Label 'You do not have permission to create a warehouse put-away.', Comment = 'is-IS=Þú hefur ekki heimild til að stofna vöruhúsafrágang.';
    begin
        if not IsEnabled() then begin
            RespondDenied(Argument, DeniedLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not WhseRecordLookup.TryReadIdentifiers(Argument, 'systemId=guid,recordSystemId=guid,id=guid,postedWhseReceiptNo=no,receiptNo=no,no=no', RequestJson) then
            exit;

        if not FindPostedWhseReceiptHeader(Argument, PostedWhseReceiptHeader) then
            exit;

        Context.RefuseComplexText(RequestJson, 'assignedUserId', Argument);
        Context.RefuseComplexText(RequestJson, 'sortingMethod', Argument);
        Context.ReadBoolean(RequestJson, 'setBreakbulkFilter', Argument, SetBreakbulkFilter, Present, 'setBreakbulkFilter');
        Context.ReadBoolean(RequestJson, 'doNotFillQtyToHandle', Argument, DoNotFillQtyToHandle, Present, 'doNotFillQtyToHandle');
        if Context.RespondCollectedErrors(Argument) then
            exit;

        // Optional assignedUserId — written to Warehouse Activity Header after creation; honour write restriction.
        AssignedUserIdValue := ReadCode50(RequestJson, 'assignedUserId');
        HasAssignedUserId := AssignedUserIdValue <> '';
        if HasAssignedUserId then
            if RequestValueReader.IsFieldWriteRestricted(Database::"Warehouse Activity Header", WarehouseActivityHeader.FieldNo("Assigned User ID")) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, StrSubstNo(FieldWriteRestrictedErr, WarehouseActivityHeader.FieldCaption("Assigned User ID"), WarehouseActivityHeader.TableCaption()), 'assignedUserId', '', '', Parts.ClosedFieldNextStep());
                exit;
            end;

        // Optional sortingMethod — written to Warehouse Activity Header after creation; honour write restriction.
        SortingMethodText := ReadString(RequestJson, 'sortingMethod');
        if SortingMethodText <> '' then begin
            if not TryParseSortingMethod(SortingMethodText, SortingMethodValue) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, BuildInvalidSortingMethodErr(SortingMethodText), 'sortingMethod', CopyStr(SortingMethodText, 1, 80), SortingMethodNames(), Parts.SortingMethodNextStep());
                exit;
            end;
            if RequestValueReader.IsFieldWriteRestricted(Database::"Warehouse Activity Header", WarehouseActivityHeader.FieldNo("Sorting Method")) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, StrSubstNo(FieldWriteRestrictedErr, WarehouseActivityHeader.FieldCaption("Sorting Method"), WarehouseActivityHeader.TableCaption()), 'sortingMethod', '', '', Parts.ClosedFieldNextStep());
                exit;
            end;
            HasSortingMethod := true;
        end;

        // setBreakbulkFilter / doNotFillQtyToHandle are request-page-only options of the Create Document report.
        // We accept the defaults silently; non-default values are rejected to avoid silent loss.
        if SetBreakbulkFilter then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedOptionErr, 'setBreakbulkFilter'), 'setBreakbulkFilter', 'true', 'false', Parts.UnsupportedOptionNextStep());
            exit;
        end;
        if DoNotFillQtyToHandle then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedOptionErr, 'doNotFillQtyToHandle'), 'doNotFillQtyToHandle', 'true', 'false', Parts.UnsupportedOptionNextStep());
            exit;
        end;

        // Once everything is registered there is no open put-away left and report 7305 only raises an error.
        if not FindCreatedPutaway(PostedWhseReceiptHeader."No.", WarehouseActivityHeader) then
            if IsFullyPutAway(PostedWhseReceiptHeader."No.", SourceNo) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(FullyPutAwayLbl, PostedWhseReceiptHeader."No."), '', '', '', FullyPutAwayNextStep(SourceNo));
                exit;
            end;

        // Business Central commits the put-away before the user is assigned, so the user is checked first (#241).
        if HasAssignedUserId then
            if not AssignedUser.CheckLocation(Argument, AssignedUserIdValue, PostedWhseReceiptHeader."Location Code") then
                exit;

        // Delegate the report invocation to an isolated codeunit so report-time errors are
        // caught here without aborting the outer message-task transaction.
        // Codeunit.Run with a return value is illegal inside the Omit Commit write transaction (#18).
        if Argument."Omit Commit" then begin
            if not FindCreatedPutaway(PostedWhseReceiptHeader."No.", WarehouseActivityHeader) then begin
                Codeunit.Run(Codeunit::"Whse Putaway Create Proc. ori", PostedWhseReceiptHeader);
                PutawayWasCreated := true;
            end;
        end else begin
            PutawayWasCreated := Codeunit.Run(Codeunit::"Whse Putaway Create Proc. ori", PostedWhseReceiptHeader);
            ReportErrorText := GetLastErrorText();
        end;

        // Locate the put-away for this Posted Whse. Receipt. A put-away may already exist even
        // when the report failed: on a Require Put-away location that is NOT a "Use Put-away
        // Worksheet" location, BC auto-creates the put-away while posting the receipt (base app
        // codeunit 5760 "Whse.-Post Receipt" — ShouldCreatePutAway = Require Put-away AND NOT
        // Use Put-away Worksheet). Report 7305 then raises "There is nothing to handle." Rather
        // than surface that cryptic error, treat an already-existing open put-away as an
        // idempotent success and return it (flagged via "alreadyExisted").
        if not FindCreatedPutaway(PostedWhseReceiptHeader."No.", WarehouseActivityHeader) then begin
            if PutawayWasCreated then
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoPutawayCreatedErr(), PostedWhseReceiptHeader."No."), '', '', '', NoPutawayCreatedNextStep())
            else
                Argument.RespondWithError("Bifrost Error Code ori"::BusinessCentralError, ReportErrorText, '', '', '', '');
            exit;
        end;
        AlreadyExisted := not PutawayWasCreated;

        if HasAssignedUserId then begin
            WarehouseActivityHeader.Validate("Assigned User ID", AssignedUserIdValue);
            WarehouseActivityHeader.Modify(true);
        end;
        if HasSortingMethod then begin
            WarehouseActivityHeader.Validate("Sorting Method", SortingMethodValue);
            WarehouseActivityHeader.Modify(true);
        end;

        BuildResponse(PostedWhseReceiptHeader, WarehouseActivityHeader, AlreadyExisted, ResponseJson);
        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure FindPostedWhseReceiptHeader(var Argument: Record "Message Argument ori"; var PostedWhseReceiptHeader: Record "Posted Whse. Receipt Header"): Boolean
    var
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        FoundSystemId: Guid;
    begin
        // Every identifier sent is tried; the shared lookup answers missing, not found and conflicts.
        if not WhseRecordLookup.FindRecord(Argument, Database::"Posted Whse. Receipt Header", 'guid|no', 'systemId=guid,recordSystemId=guid,id=guid,postedWhseReceiptNo=no,receiptNo=no,no=no', FoundSystemId) then
            exit(false);
        exit(PostedWhseReceiptHeader.GetBySystemId(FoundSystemId));
    end;

    local procedure FindCreatedPutaway(PostedWhseReceiptNo: Code[20]; var WarehouseActivityHeader: Record "Warehouse Activity Header"): Boolean
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        // Put-away activity lines reference the source Posted Whse. Receipt via
        // "Whse. Document Type" = Receipt and "Whse. Document No.".
        WarehouseActivityLine.SetLoadFields("No.");
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::"Put-away");
        WarehouseActivityLine.SetRange("Whse. Document Type", WarehouseActivityLine."Whse. Document Type"::Receipt);
        WarehouseActivityLine.SetRange("Whse. Document No.", PostedWhseReceiptNo);
        WarehouseActivityLine.SetCurrentKey("No.");
        if not WarehouseActivityLine.FindLast() then
            exit(false);
        WarehouseActivityHeader.SetRange(Type, WarehouseActivityHeader.Type::"Put-away");
        WarehouseActivityHeader.SetRange("No.", WarehouseActivityLine."No.");
        exit(WarehouseActivityHeader.FindFirst());
    end;

    local procedure IsFullyPutAway(PostedWhseReceiptNo: Code[20]; var SourceNo: Code[20]): Boolean
    var
        PostedWhseReceiptLine: Record "Posted Whse. Receipt Line";
    begin
        PostedWhseReceiptLine.SetLoadFields("Source No.", "Qty. (Base)", "Qty. Put Away (Base)");
        PostedWhseReceiptLine.SetRange("No.", PostedWhseReceiptNo);
        if not PostedWhseReceiptLine.FindSet() then
            exit(false);
        SourceNo := PostedWhseReceiptLine."Source No.";
        repeat
            if PostedWhseReceiptLine."Qty. Put Away (Base)" < PostedWhseReceiptLine."Qty. (Base)" then
                exit(false);
        until PostedWhseReceiptLine.Next() = 0;
        exit(true);
    end;

    local procedure FullyPutAwayNextStep(SourceNo: Text): Text
    var
        NextStepLbl: Label 'Read the registered put-away with Warehouse.RegisteredActivity.Get (activityType PutAway, sourceNo %1).', Comment = '%1 = source document no., is-IS=Lestu skráða fráganginn með Warehouse.RegisteredActivity.Get (activityType PutAway, sourceNo %1).';
    begin
        exit(StrSubstNo(NextStepLbl, SourceNo));
    end;

    local procedure BuildResponse(PostedWhseReceiptHeader: Record "Posted Whse. Receipt Header"; WarehouseActivityHeader: Record "Warehouse Activity Header"; AlreadyExisted: Boolean; var ResponseJson: JsonObject)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
        TotalQtyToHandle: Decimal;
        TotalLines: Integer;
        CreatedMsg: Label 'Warehouse Put-away %1 created from Posted Receipt %2 with %3 lines.', Comment = '%1 = put-away no., %2 = posted receipt no., %3 = line count', Locked = true;
        ExistingMsg: Label 'Warehouse Put-away %1 already existed for Posted Receipt %2 (auto-created at receipt posting) and was returned with %3 lines.', Comment = '%1 = put-away no., %2 = posted receipt no., %3 = line count', Locked = true;
    begin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::"Put-away");
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        TotalLines := WarehouseActivityLine.Count();
        WarehouseActivityLine.CalcSums("Qty. to Handle");
        TotalQtyToHandle := WarehouseActivityLine."Qty. to Handle";

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('postedWhseReceiptNo', PostedWhseReceiptHeader."No.");
        ResponseJson.Add('postedWhseReceiptSystemId', Format(PostedWhseReceiptHeader.SystemId, 0, 4));
        ResponseJson.Add('putawayNo', WarehouseActivityHeader."No.");
        ResponseJson.Add('putawaySystemId', Format(WarehouseActivityHeader.SystemId, 0, 4));
        ResponseJson.Add('locationCode', WarehouseActivityHeader."Location Code");
        ResponseJson.Add('assignedUserId', WarehouseActivityHeader."Assigned User ID");
        ResponseJson.Add('sortingMethod', SortingMethodName(WarehouseActivityHeader."Sorting Method"));
        ResponseJson.Add('alreadyExisted', AlreadyExisted);
        ResponseJson.Add('totalPutawayLines', TotalLines);
        ResponseJson.Add('totalQtyToHandle', TotalQtyToHandle);
        if AlreadyExisted then
            ResponseJson.Add('message', StrSubstNo(ExistingMsg, WarehouseActivityHeader."No.", PostedWhseReceiptHeader."No.", TotalLines))
        else
            ResponseJson.Add('message', StrSubstNo(CreatedMsg, WarehouseActivityHeader."No.", PostedWhseReceiptHeader."No.", TotalLines));
    end;

    local procedure SortingMethodName(SortingMethod: Enum "Whse. Activity Sorting Method") Name: Text
    var
        Names: List of [Text];
        Ordinals: List of [Integer];
        Index: Integer;
        DefaultNameTok: Label 'None', Locked = true;
    begin
        Names := Enum::"Whse. Activity Sorting Method".Names();
        Ordinals := Enum::"Whse. Activity Sorting Method".Ordinals();
        Index := Ordinals.IndexOf(SortingMethod.AsInteger());
        if Index = 0 then
            exit(DefaultNameTok);
        Name := Names.Get(Index);
        if DelChr(Name, '=', ' ') = '' then
            exit(DefaultNameTok);
    end;

    local procedure TryParseSortingMethod(SortingMethodText: Text; var SortingMethodValue: Enum "Whse. Activity Sorting Method"): Boolean
    var
        Names: List of [Text];
        Ordinals: List of [Integer];
        Index: Integer;
    begin
        Names := Enum::"Whse. Activity Sorting Method".Names();
        Ordinals := Enum::"Whse. Activity Sorting Method".Ordinals();
        Index := IndexOfCaseInsensitive(Names, SortingMethodText);
        if Index = 0 then
            exit(false);
        SortingMethodValue := Enum::"Whse. Activity Sorting Method".FromInteger(Ordinals.Get(Index));
        exit(true);
    end;

    local procedure IndexOfCaseInsensitive(Names: List of [Text]; Value: Text): Integer
    var
        Idx: Integer;
        Comparand: Text;
    begin
        Comparand := UpperCase(Value);
        for Idx := 1 to Names.Count() do
            if UpperCase(Names.Get(Idx)) = Comparand then
                exit(Idx);
        exit(0);
    end;

    local procedure BuildInvalidSortingMethodErr(SortingMethodText: Text) ErrMessage: Text
    var
        Names: List of [Text];
        Idx: Integer;
        Builder: TextBuilder;
        InvalidErr: Label 'sortingMethod ''%1'' is not valid. Expected one of: %2.', Comment = '%1 = supplied value, %2 = comma list of valid values, is-IS=sortingMethod ''%1'' er ekki gilt. Væntanlegt er eitt af: %2.';
    begin
        Names := Enum::"Whse. Activity Sorting Method".Names();
        for Idx := 1 to Names.Count() do begin
            if Idx > 1 then
                Builder.Append(', ');
            Builder.Append(Names.Get(Idx));
        end;
        ErrMessage := StrSubstNo(InvalidErr, SortingMethodText, Builder.ToText());
    end;

    local procedure SortingMethodNames(): Text
    var
        Names: List of [Text];
        Idx: Integer;
        Builder: TextBuilder;
    begin
        Names := Enum::"Whse. Activity Sorting Method".Names();
        for Idx := 1 to Names.Count() do begin
            if Idx > 1 then
                Builder.Append(', ');
            Builder.Append(Names.Get(Idx));
        end;
        exit(Builder.ToText());
    end;

    local procedure NoPutawayCreatedNextStep(): Text
    var
        NextStepLbl: Label 'Check that the location requires put-away and that the posted receipt has lines that are not yet put away.', Comment = 'is-IS=Athugaðu að staðsetningin krefjist frágangs og að bókaða móttakan hafi línur sem ekki hefur enn verið gengið frá.';
    begin
        exit(NextStepLbl);
    end;

    local procedure NoPutawayCreatedErr() Result: Text
    var
        Err: Label 'No Warehouse Put-away was created for Posted Whse. Receipt %1. There may be nothing to put away, the location may not require put-away, or all lines may already be completely put away.', Comment = '%1 = posted receipt no., is-IS=Enginn vöruhúsafrágangur var stofnaður fyrir bókaða vöruhúsamóttöku %1. Hugsanlega er ekkert til frágangs, birgðageymslan krefst ekki frágangs eða allar línur eru þegar fullfrágengnar.';
    begin
        Result := Err;
    end;

    local procedure ReadString(JObject: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if JObject.Get(PropertyName, Token) then
            if not Token.AsValue().IsNull() then
                exit(Token.AsValue().AsText());
        exit('');
    end;

    local procedure ReadCode50(JObject: JsonObject; PropertyName: Text): Code[50]
    begin
        exit(CopyStr(UpperCase(ReadString(JObject, PropertyName)), 1, 50));
    end;


}
