namespace Origo.Bifrost.Warehouse;

/// <summary>
/// Implementation of the Warehouse.Pick.Create message type.
/// Wraps Business Central's Create Pick flow (report "Whse.-Shipment - Create Pick") to generate a
/// Warehouse Activity Header (Type = Pick) from a Warehouse Shipment. After creation the
/// optional `assignedUserId` and `sortingMethod` are applied to the activity header (subject
/// to write-restrictions on those fields).
///
/// The actual report invocation is delegated to "Whse Pick Create Process ori" via Codeunit.Run
/// so report-time errors are caught and returned as Error responses without rolling back the
/// outer message-task transaction.
/// </summary>

using Microsoft.Assembly.Document;
using Microsoft.Manufacturing.Document;
using Microsoft.Projects.Project.Job;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Request;

using Origo.Bifrost;

codeunit 10078412 "Whse Pick Create Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;

    trigger OnRun()
    var
        Context: Codeunit "Whse Write Context ori";
        Payload: JsonObject;
        Result: JsonObject;
        MissingPayloadErr: Label 'The pick create payload was empty.', Comment = 'is-IS=Gögnin til að stofna tínslu voru tóm.';
    begin
        // Only the production, assembly and project sources run here (#111); a shipment runs "Whse Pick Create Process ori".
        if not Context.TryGetPayload(Payload) then
            Error(MissingPayloadErr);
        CreateOrderPick(Payload, Result);
        Context.SetResult(Result);
    end;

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
        exit(Database::"Warehouse Shipment Header");
    end;

    procedure GetDescription() Description: Text[250]
    var
        DescriptionLbl: Label 'Creates a warehouse pick from a released warehouse shipment, the same as the Create Pick action on the shipment.', Comment = 'is-IS=Stofnar vöruhúsatínslu úr útgefinni vöruhúsaafhendingu, eins og aðgerðin Stofna tínslu á afhendingunni. Leitarorð: stofna tínslu, tínslulisti, tína, tína vörur, tínsla fyrir afhendingu, tína vörueiningar, tína í pöntun, tínslulisti fyrir pöntun.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'create pick, pick list, picking, pick the goods, pick for shipment, pick the items, pick for the order, picking list', Comment = 'is-IS=stofna tínslu, tínslulisti, tína, tína vörur, tínsla fyrir afhendingu, tína vörueiningar, tína í pöntun, tínslulisti fyrir pöntun';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Creates a Warehouse Pick from an existing shipment; use Warehouse.Pick.Register after quantities are picked.', Comment = 'is-IS=Stofnar tínslu úr fyrirliggjandi afhendingu; notaðu Warehouse.Pick.Register eftir að vörur hafa verið tíndar.';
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
        Envelope := Parts.RecordEnvelope(Forms, 'The Warehouse Shipment from which the pick is created: its SystemId or No.', false);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'guid', 'The SystemId of the Warehouse Shipment Header.'));
        Target.Add(ContractMgt.TargetEntry('subject', 'document no.', 'The No. of the Warehouse Shipment Header.'));
        Target.Add(ContractMgt.TargetEntry('data.systemId, data.recordSystemId, data.id, data.whseShipmentNo, data.shipmentNo, data.no', 'guid or document no.', 'The identifier keys accepted for the Warehouse Shipment Header. Every supplied identifier is tried; conflicting identifiers are refused.'));
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.AddActivityParameters(Parameters, true);
        Parameters.Add(ContractMgt.Parameter('sourceType', 'string', false, 'shipment (default), productionOrder, assemblyOrder or project. Leave it out to pick from a warehouse shipment as before.'));
        Parameters.Add(ContractMgt.Parameter('sourceNo', 'string', false, 'Released production order, assembly order or project number. Required when sourceType is not shipment.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('whseShipmentNo', 'string', 'Source Warehouse Shipment number. Empty when sourceType names an order or project.'));
        Fields.Add(ContractMgt.ResponseField('sourceType', 'string', 'productionOrder, assemblyOrder or project. Present only when sourceType was sent.'));
        Fields.Add(ContractMgt.ResponseField('sourceNo', 'string', 'Order or project number. Present only when sourceType was sent.'));
        Fields.Add(ContractMgt.ResponseField('pickNo', 'string', 'Created Warehouse Pick number.'));
        Fields.Add(ContractMgt.ResponseField('pickSystemId', 'string', 'Created Warehouse Pick SystemId.'));
        Fields.Add(ContractMgt.ResponseField('locationCode', 'string', 'Warehouse location code.'));
        Fields.Add(ContractMgt.ResponseField('assignedUserId', 'string', 'Assigned user.'));
        Fields.Add(ContractMgt.ResponseField('sortingMethod', 'string', 'Sorting method.'));
        Fields.Add(ContractMgt.ResponseField('totalPickLines', 'integer', 'Number of pick lines.'));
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
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot create a warehouse pick: write permission on warehouse activity headers and lines is missing.', Parts.HelpRightsNextStep());
        Parts.AddLookupErrors(Errors, 'Warehouse Shipment Header', 'systemId, recordSystemId, id, whseShipmentNo, shipmentNo, no');
        Parts.AddActivityOptionErrors(Errors);
        Parts.AddComplexValueErrors(Errors, 'assignedUserId or sortingMethod', 'setBreakbulkFilter or doNotFillQtyToHandle');
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Business Central created no pick for the shipment: there is nothing to pick, the location does not require pick, or the lines are already on a pick.', NoPickCreatedNextStep());
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Business Central finds nothing to pick and a pick already exists for the shipment or order.', PickExistsNextStep(ParameterTok));
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Business Central finds nothing to pick and no pick exists for the shipment or order.', NoStockNextStep());
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'sourceType names an order or project and Business Central created no pick or refused it with its own text: the order is not released, the location does not set its consumption warehouse handling to Warehouse Pick, or nothing is left to pick.', OrderNoPickNextStep());
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'sourceType is not shipment, productionOrder, assemblyOrder or project.', SourceTypeNextStep());
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::MissingParameter, 'sourceType names an order or project and sourceNo is missing, or sourceNo was sent without sourceType.', SourceNoNextStep());
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'sourceType names an order or project and no order or project has that sourceNo.', OrderNotFoundNextStep());
        Parts.AddBusinessCentralError(Errors, 'missing warehouse setup, no quantities to pick or a validation failure');
        Parts.AddAssignedUserErrors(Errors, 'pick');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.WriteEffect(Effect, 'Creates a warehouse pick with its lines and applies the optional activity fields. Outside Omit Commit the pick is created and committed in its own transaction, so it is not rolled back with the caller''s transaction.', 'BIFROST Full ori', false);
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
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Shipment.Create', 'Use it first when the Warehouse Shipment does not exist.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Pick.Register', 'Use it after picking to register the created pick.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Worksheet.GetDocuments', 'Use it, with Warehouse.Worksheet.CreateActivities, to plan picks for several orders in a pick worksheet.'));
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.OutboundWorkflow(Workflow);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(ContractMgt.Example(
            'Create the pick for warehouse shipment SH000001',
            '{"whseShipmentNo":"SH000001"}',
            '{"status":"Success","whseShipmentNo":"SH000001","pickNo":"PI000001","pickSystemId":"6f1c1d2e-0000-0000-0000-000000000011","locationCode":"WHITE","assignedUserId":"","sortingMethod":"None","totalPickLines":2,"totalQtyToHandle":5,"message":"Warehouse Pick PI000001 created from Shipment SH000001 with 2 lines."}'));
        Examples.Add(ContractMgt.Example(
            'Create the pick and assign it to a user',
            '{"whseShipmentNo":"SH000001","assignedUserId":"JOHN","sortingMethod":"Item"}',
            '{"status":"Success","whseShipmentNo":"SH000001","pickNo":"PI000001","pickSystemId":"6f1c1d2e-0000-0000-0000-000000000011","locationCode":"WHITE","assignedUserId":"JOHN","sortingMethod":"Item","totalPickLines":2,"totalQtyToHandle":5,"message":"Warehouse Pick PI000001 created from Shipment SH000001 with 2 lines."}'));
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Irreversibly creates a warehouse pick from an existing warehouse shipment, or with sourceType from a released production order, assembly order or project, the same as the Create Pick action (committed in its own transaction), and applies the optional activity fields.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The call does the same as the Create Pick action on the warehouse shipment. A shipment without lines is refused with BusinessCentralError. ' +
            'The shipment is found from subject or from any of the identifier keys; identifiers that point at different shipments are refused. ' +
            'The pick returned is the latest pick that has lines for this shipment. If Business Central creates nothing and the shipment has no pick at all, the answer is PreconditionFailed; check that the shipment is released, that its location requires pick and that there is quantity left to pick. ' +
            'If Business Central finds nothing to pick, the answer is PreconditionFailed for a shipment and for an order or project: the nextStep names Warehouse.Activity.Get when a pick already exists and Warehouse.Availability.Get when none does. ' +
            'assignedUserId and sortingMethod are applied to the pick after it is created. assignedUserId is upper-cased and sortingMethod is matched without regard to case. An unknown sortingMethod is refused with its valid values in expected, and a field an administrator has closed to writes is refused with PermissionDenied; both are checked before the pick is created. ' +
            'assignedUserId must be a warehouse employee at the location of the pick, and at every pick location of an order or project; anyone else is refused with RecordNotFound before anything is created. ' +
            'setBreakbulkFilter and doNotFillQtyToHandle can only be false or left out; true is refused, and so is any value that is not a boolean. ' +
            'Outside Omit Commit the pick is created and committed in its own transaction, so a later problem does not remove it. ' +
            'totalQtyToHandle is the quantity to handle that Business Central filled on the pick lines. Register the pick with Warehouse.Pick.Register once the goods are picked. ' +
            'sourceType productionOrder, assemblyOrder or project picks the components of a released production order, the lines of a released assembly order or the item planning lines of a project, the same as the Create Warehouse Pick action on that order; no pick worksheet is needed. Send sourceNo with it and no shipment identifier or subject. ' +
            'The location must set Prod. Consump. Whse. Handling, Asm. Consump. Whse. Handling or Job Consump. Whse. Handling to Warehouse Pick. Only a pick created by this call is returned; when Business Central creates none, the call is refused with PreconditionFailed. ' +
            'The answer then also carries sourceType and sourceNo, and whseShipmentNo is empty. Without sourceType the call and its answer are unchanged.';
        exit(true);
    end;

    procedure GetMessageDirection() MessageDirection: Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        WhseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        NothingHandled: Codeunit "Whse Nothing Handled ori";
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
        IsOrderSource: Boolean;
        SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project;
        SourceNo: Code[20];
        FieldWriteRestrictedErr: Label 'Field %1 is restricted for write on table %2.', Comment = '%1 = field caption, %2 = table caption, is-IS=Ekki er heimilt að skrifa í reitinn %1 í töflunni %2.';
        UnsupportedOptionErr: Label '%1 = true is not supported by this API version. Only the BC defaults (false) are honoured.', Comment = '%1 = option name, is-IS=%1 = true er ekki stutt í þessari útgáfu API. Aðeins sjálfgefin gildi BC (false) eru notuð.';
        NothingOnShipmentLbl: Label 'Business Central found nothing to pick for warehouse shipment %1.', Comment = '%1 = shipment no., is-IS=Business Central fann ekkert til að tína fyrir vöruhúsaafhendingu %1.';
        DeniedLbl: Label 'You do not have permission to create a warehouse pick.', Comment = 'is-IS=Þú hefur ekki heimild til að stofna vöruhúsatínslu.';
        RunSucceeded: Boolean;
    begin
        if not IsEnabled() then begin
            RespondDenied(Argument, DeniedLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not WhseRecordLookup.TryReadIdentifiers(Argument, 'systemId=guid,recordSystemId=guid,id=guid,whseShipmentNo=no,shipmentNo=no,no=no', RequestJson) then
            exit;

        if not ReadSource(Argument, RequestJson, SourceType, SourceNo) then
            exit;
        IsOrderSource := SourceType <> SourceType::Shipment;
        if not IsOrderSource then
            if not FindWhseShipmentHeader(Argument, WhseShipmentHeader) then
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

        // setBreakbulkFilter / doNotFillQtyToHandle are request-page-only options of the Create Pick report.
        // We accept the defaults silently; non-default values are rejected to avoid silent loss.
        if SetBreakbulkFilter then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedOptionErr, 'setBreakbulkFilter'), 'setBreakbulkFilter', 'true', 'false', Parts.UnsupportedOptionNextStep());
            exit;
        end;
        if DoNotFillQtyToHandle then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedOptionErr, 'doNotFillQtyToHandle'), 'doNotFillQtyToHandle', 'true', 'false', Parts.UnsupportedOptionNextStep());
            exit;
        end;

        if IsOrderSource then begin
            ExecuteOrderPick(Argument, SourceType, SourceNo, HasAssignedUserId, AssignedUserIdValue, HasSortingMethod, SortingMethodValue);
            exit;
        end;

        // Business Central commits the pick before the user is assigned, so the user is checked first (#241).
        if HasAssignedUserId then
            if not AssignedUser.CheckLocation(Argument, AssignedUserIdValue, WhseShipmentHeader."Location Code") then
                exit;

        // Delegate the report invocation to an isolated codeunit so report-time errors are
        // caught here without aborting the outer message-task transaction.
        if Argument."Omit Commit" then
            Codeunit.Run(Codeunit::"Whse Pick Create Process ori", WhseShipmentHeader)
        else begin
            BindSubscription(NothingHandled);
            RunSucceeded := Codeunit.Run(Codeunit::"Whse Pick Create Process ori", WhseShipmentHeader);
            UnbindSubscription(NothingHandled);
            if not RunSucceeded then begin
                if NothingHandled.WasNothingHandled() then
                    RespondNothingToPick(Argument, "Warehouse Activity Document Type"::Shipment, WhseShipmentHeader."No.", StrSubstNo(NothingOnShipmentLbl, WhseShipmentHeader."No."), '')
                else
                    Argument.RespondWithError("Bifrost Error Code ori"::BusinessCentralError, GetLastErrorText(), '', '', '', '');
                exit;
            end;
        end;

        // Locate the activity header that was created. Match the latest pick whose source line
        // points at this Warehouse Shipment.
        if not FindCreatedPick(WhseShipmentHeader."No.", WarehouseActivityHeader) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoPickCreatedErr(), WhseShipmentHeader."No."), '', '', '', NoPickCreatedNextStep());
            exit;
        end;

        if HasAssignedUserId then begin
            WarehouseActivityHeader.Validate("Assigned User ID", AssignedUserIdValue);
            WarehouseActivityHeader.Modify(true);
        end;
        if HasSortingMethod then begin
            WarehouseActivityHeader.Validate("Sorting Method", SortingMethodValue);
            WarehouseActivityHeader.Modify(true);
        end;

        BuildResponse(WhseShipmentHeader, WarehouseActivityHeader, ResponseJson);
        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure ReadSource(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; var SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project; var SourceNo: Code[20]): Boolean
    var
        Token: JsonToken;
        SourceTypeText: Text;
        SourceNoText: Text;
        ShipmentKey: Text;
        HasSourceType: Boolean;
        HasSourceNo: Boolean;
        SourceTypeLbl: Label 'sourceType %1 is not supported.', Comment = '%1 = sent value, is-IS=sourceType %1 er ekki stutt.';
        SourceNoMissingLbl: Label 'sourceNo is required when sourceType is %1.', Comment = '%1 = source type, is-IS=sourceNo er nauðsynlegt þegar sourceType er %1.';
        SourceTypeMissingLbl: Label 'sourceNo needs sourceType.', Comment = 'is-IS=sourceNo krefst sourceType.';
        ConflictLbl: Label 'sourceType %1 cannot be combined with the shipment identifier %2.', Comment = '%1 = source type, %2 = key, is-IS=Ekki er hægt að sameina sourceType %1 og afhendingarauðkennið %2.';
        FormatLbl: Label 'Parameter "%1" must be a JSON string.', Comment = '%1 = key, is-IS=Viðfangið "%1" verður að vera JSON-strengur.';
        FormatNextStepLbl: Label 'Send the value as a JSON string.', Comment = 'is-IS=Sendu gildið sem JSON-streng.';
    begin
        SourceType := SourceType::Shipment;
        Clear(SourceNo);
        HasSourceType := RequestJson.Get('sourceType', Token);
        if HasSourceType then begin
            if not (Token.IsValue() and IsJsonString(Token)) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, 'sourceType'), 'sourceType', '', 'string', FormatNextStepLbl);
                exit(false);
            end;
            SourceTypeText := Token.AsValue().AsText();
        end;
        HasSourceNo := RequestJson.Get('sourceNo', Token);
        if HasSourceNo then begin
            if not (Token.IsValue() and IsJsonString(Token)) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, 'sourceNo'), 'sourceNo', '', 'string', FormatNextStepLbl);
                exit(false);
            end;
            SourceNoText := DelChr(Token.AsValue().AsText(), '<>', ' ');
        end;
        if not HasSourceType then begin
            if HasSourceNo then begin
                Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, SourceTypeMissingLbl, 'sourceType', '', '', SourceTypeNextStep());
                exit(false);
            end;
            exit(true);
        end;
        case LowerCase(DelChr(SourceTypeText, '=', ' ')) of
            'shipment':
                SourceType := SourceType::Shipment;
            'productionorder':
                SourceType := SourceType::ProductionOrder;
            'assemblyorder':
                SourceType := SourceType::AssemblyOrder;
            'project':
                SourceType := SourceType::Project;
            else begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(SourceTypeLbl, CopyStr(SourceTypeText, 1, 80)), 'sourceType', CopyStr(SourceTypeText, 1, 80), 'shipment, productionOrder, assemblyOrder, project', SourceTypeNextStep());
                exit(false);
            end;
        end;
        if SourceType = SourceType::Shipment then begin
            if HasSourceNo then begin
                Argument.RespondWithError("Bifrost Error Code ori"::ConflictingIdentifiers, StrSubstNo(ConflictLbl, 'shipment', 'sourceNo'), 'sourceNo', CopyStr(SourceNoText, 1, 80), '', ConflictNextStep());
                exit(false);
            end;
            exit(true);
        end;
        foreach ShipmentKey in ShipmentKeys() do
            if RequestJson.Contains(ShipmentKey) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::ConflictingIdentifiers, StrSubstNo(ConflictLbl, SourceTypeName(SourceType), ShipmentKey), ShipmentKey, '', '', ConflictNextStep());
                exit(false);
            end;
        if DelChr(Argument.Subject, '<>', ' ') <> '' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::ConflictingIdentifiers, StrSubstNo(ConflictLbl, SourceTypeName(SourceType), 'subject'), 'subject', CopyStr(Argument.Subject, 1, 80), '', ConflictNextStep());
            exit(false);
        end;
        if SourceNoText = '' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(SourceNoMissingLbl, SourceTypeName(SourceType)), 'sourceNo', '', '', SourceNoNextStep());
            exit(false);
        end;
        if StrLen(SourceNoText) > MaxStrLen(SourceNo) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, 'sourceNo'), 'sourceNo', CopyStr(SourceNoText, 1, 80), 'code[20]', OrderNotFoundNextStep());
            exit(false);
        end;
        SourceNo := CopyStr(UpperCase(SourceNoText), 1, MaxStrLen(SourceNo));
        exit(true);
    end;

    local procedure ShipmentKeys() Keys: List of [Text]
    begin
        Keys.Add('systemId');
        Keys.Add('recordSystemId');
        Keys.Add('id');
        Keys.Add('whseShipmentNo');
        Keys.Add('shipmentNo');
        Keys.Add('no');
    end;

    local procedure IsJsonString(Token: JsonToken): Boolean
    var
        Written: Text;
    begin
        Token.WriteTo(Written);
        exit(CopyStr(Written, 1, 1) = '"');
    end;

    local procedure ExecuteOrderPick(var Argument: Record "Message Argument ori"; SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project; SourceNo: Code[20]; HasAssignedUserId: Boolean; AssignedUserIdValue: Code[50]; HasSortingMethod: Boolean; SortingMethodValue: Enum "Whse. Activity Sorting Method")
    var
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        Context: Codeunit "Whse Write Context ori";
        AssignedUser: Codeunit "Whse Assigned User ori";
        NothingHandled: Codeunit "Whse Nothing Handled ori";
        Payload: JsonObject;
        Result: JsonObject;
        ResponseJson: JsonObject;
        PickNo: Code[20];
        RunSucceeded: Boolean;
        NothingOnOrderLbl: Label 'Business Central found nothing to pick for %1 %2.', Comment = '%1 = source type, %2 = number, is-IS=Business Central fann ekkert til að tína fyrir %1 %2.';
        NoPickLbl: Label 'Business Central created no warehouse pick for %1 %2.', Comment = '%1 = source type, %2 = number, is-IS=Business Central stofnaði enga vöruhúsatínslu fyrir %1 %2.';
    begin
        if not CheckOrderSource(Argument, SourceType, SourceNo) then
            exit;
        if HasAssignedUserId then
            if not AssignedUser.CheckOrder(Argument, AssignedUserIdValue, ActivityDocumentType(SourceType), SourceNo) then
                exit;
        Context.Reset();
        Payload.Add('sourceType', SourceType);
        Payload.Add('sourceNo', SourceNo);
        Context.SetPayload(Payload);
        // Codeunit.Run with a return value is illegal inside the Omit Commit write transaction (#18).
        if Argument."Omit Commit" then
            Codeunit.Run(Codeunit::"Whse Pick Create Impl ori")
        else begin
            BindSubscription(NothingHandled);
            RunSucceeded := Codeunit.Run(Codeunit::"Whse Pick Create Impl ori");
            UnbindSubscription(NothingHandled);
            if not RunSucceeded then begin
                Context.Reset();
                // "Nothing to handle" gets an own text; any other refusal of the order keeps the text of Business Central.
                if NothingHandled.WasNothingHandled() then
                    RespondNothingToPick(Argument, ActivityDocumentType(SourceType), SourceNo, StrSubstNo(NothingOnOrderLbl, SourceTypeName(SourceType), SourceNo), 'sourceNo')
                else
                    Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, GetLastErrorText(), 'sourceNo', SourceNo, '', OrderNoPickNextStep());
                exit;
            end;
        end;
        if Context.TryGetResult(Result) then
            PickNo := CopyStr(TextValue(Result, 'pickNo'), 1, MaxStrLen(PickNo));
        Context.Reset();
        if PickNo = '' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoPickLbl, SourceTypeName(SourceType), SourceNo), 'sourceNo', SourceNo, '', OrderNoPickNextStep());
            exit;
        end;
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, PickNo);
        if HasAssignedUserId then begin
            WarehouseActivityHeader.Validate("Assigned User ID", AssignedUserIdValue);
            WarehouseActivityHeader.Modify(true);
        end;
        if HasSortingMethod then begin
            WarehouseActivityHeader.Validate("Sorting Method", SortingMethodValue);
            WarehouseActivityHeader.Modify(true);
        end;
        BuildOrderResponse(SourceType, SourceNo, WarehouseActivityHeader, ResponseJson);
        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure CheckOrderSource(var Argument: Record "Message Argument ori"; SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project; SourceNo: Code[20]): Boolean
    var
        ProductionOrder: Record "Production Order";
        AssemblyHeader: Record "Assembly Header";
        Job: Record Job;
        NotFoundLbl: Label 'No %1 %2 was found.', Comment = '%1 = source type, %2 = number, is-IS=Ekkert %1 %2 fannst.';
        NotReleasedLbl: Label '%1 %2 is not released.', Comment = '%1 = source type, %2 = number, is-IS=%1 %2 er ekki staðfest.';
        NotReleasedNextStepLbl: Label 'Release the order first, then send the request again.', Comment = 'is-IS=Staðfestu pöntunina fyrst og sendu svo beiðnina aftur.';
    begin
        case SourceType of
            SourceType::ProductionOrder:
                begin
                    if ProductionOrder.Get(ProductionOrder.Status::Released, SourceNo) then
                        exit(true);
                    ProductionOrder.SetRange("No.", SourceNo);
                    if not ProductionOrder.IsEmpty() then begin
                        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NotReleasedLbl, SourceTypeName(SourceType), SourceNo), 'sourceNo', SourceNo, '', NotReleasedNextStepLbl);
                        exit(false);
                    end;
                end;
            SourceType::AssemblyOrder:
                if AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, SourceNo) then begin
                    if AssemblyHeader.Status = AssemblyHeader.Status::Released then
                        exit(true);
                    Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NotReleasedLbl, SourceTypeName(SourceType), SourceNo), 'sourceNo', SourceNo, '', NotReleasedNextStepLbl);
                    exit(false);
                end;
            SourceType::Project:
                if Job.Get(SourceNo) then
                    exit(true);
        end;
        Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, SourceTypeName(SourceType), SourceNo), 'sourceNo', SourceNo, '', OrderNotFoundNextStep());
        exit(false);
    end;

    local procedure RespondNothingToPick(var Argument: Record "Message Argument ori"; DocumentType: Enum "Warehouse Activity Document Type"; DocumentNo: Code[20]; ErrorText: Text; ParameterName: Text)
    var
        Picks: List of [Code[20]];
        NextStep: Text;
        ParameterValue: Text;
    begin
        CollectPicks(DocumentType, DocumentNo, Picks);
        if Picks.Count() > 0 then
            NextStep := PickExistsNextStep(DocumentNo)
        else
            NextStep := NoStockNextStep();
        if ParameterName <> '' then
            ParameterValue := DocumentNo;
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, ErrorText, CopyStr(ParameterName, 1, 80), CopyStr(ParameterValue, 1, 80), '', NextStep);
    end;

    local procedure PickExistsNextStep(DocumentNo: Text): Text
    var
        NextStepLbl: Label 'Read the open pick with Warehouse.Activity.Get (activityType Pick, whseDocumentNo %1).', Comment = '%1 = shipment or order no., is-IS=Lestu opnu tínsluna með Warehouse.Activity.Get (activityType Pick, whseDocumentNo %1).';
    begin
        exit(StrSubstNo(NextStepLbl, DocumentNo));
    end;

    local procedure NoStockNextStep(): Text
    var
        NextStepLbl: Label 'Check the stock of the items with Warehouse.Availability.Get (locationCode, itemNo).', Comment = 'is-IS=Athugaðu birgðir varanna með Warehouse.Availability.Get (locationCode, itemNo).';
    begin
        exit(NextStepLbl);
    end;

    local procedure CreateOrderPick(Payload: JsonObject; var Result: JsonObject)
    var
        ProductionOrder: Record "Production Order";
        AssemblyHeader: Record "Assembly Header";
        Job: Record Job;
        WhseSourceCreateDocument: Report "Whse.-Source - Create Document";
        AssemblyLineManagement: Codeunit "Assembly Line Management";
        ExistingPicks: List of [Code[20]];
        SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project;
        SourceNo: Code[20];
        DocumentType: Enum "Warehouse Activity Document Type";
        Token: JsonToken;
    begin
        Payload.Get('sourceType', Token);
        SourceType := Token.AsValue().AsInteger();
        SourceNo := CopyStr(TextValue(Payload, 'sourceNo'), 1, MaxStrLen(SourceNo));
        DocumentType := ActivityDocumentType(SourceType);
        CollectPicks(DocumentType, SourceNo, ExistingPicks);
        case SourceType of
            SourceType::ProductionOrder:
                begin
                    ProductionOrder.Get(ProductionOrder.Status::Released, SourceNo);
                    ProductionOrder.SetHideValidationDialog(true);
                    ProductionOrder.CreatePick(CopyStr(UserId(), 1, 50), 0, false, false, false);
                end;
            SourceType::AssemblyOrder:
                begin
                    // Assembly Header.CreatePick always shows its result message; run its steps without the message.
                    AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, SourceNo);
                    AssemblyLineManagement.CreateWhseItemTrkgForAsmLines(AssemblyHeader);
                    AssemblyHeader.TestField(Status, AssemblyHeader.Status::Released);
                    WhseSourceCreateDocument.SetAssemblyOrder(AssemblyHeader);
                    WhseSourceCreateDocument.SetHideValidationDialog(true);
                    WhseSourceCreateDocument.Initialize(CopyStr(UserId(), 1, 50), "Whse. Activity Sorting Method"::None, false, false, false);
                    WhseSourceCreateDocument.UseRequestPage(false);
                    WhseSourceCreateDocument.RunModal();
                end;
            SourceType::Project:
                begin
                    // Job.CreateWarehousePick always opens the request page of report 7305; run the report without it.
                    Job.Get(SourceNo);
                    Job.TestField(Status, Job.Status::Open);
                    WhseSourceCreateDocument.SetJob(Job);
                    WhseSourceCreateDocument.SetHideValidationDialog(true);
                    WhseSourceCreateDocument.Initialize(CopyStr(UserId(), 1, 50), "Whse. Activity Sorting Method"::None, false, false, false);
                    WhseSourceCreateDocument.UseRequestPage(false);
                    WhseSourceCreateDocument.RunModal();
                end;
        end;
        Result.Add('pickNo', NewPickNo(DocumentType, SourceNo, ExistingPicks));
    end;

    local procedure CollectPicks(DocumentType: Enum "Warehouse Activity Document Type"; SourceNo: Code[20]; var Picks: List of [Code[20]])
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Whse. Document Type", DocumentType);
        WarehouseActivityLine.SetRange("Whse. Document No.", SourceNo);
        if WarehouseActivityLine.FindSet() then
            repeat
                if not Picks.Contains(WarehouseActivityLine."No.") then
                    Picks.Add(WarehouseActivityLine."No.");
            until WarehouseActivityLine.Next() = 0;
    end;

    local procedure NewPickNo(DocumentType: Enum "Warehouse Activity Document Type"; SourceNo: Code[20]; ExistingPicks: List of [Code[20]]): Text
    var
        AfterPicks: List of [Code[20]];
        PickNo: Code[20];
        NewestNo: Code[20];
    begin
        // Only a pick this call created is returned, never an older pick for the same order.
        NewestNo := '';
        CollectPicks(DocumentType, SourceNo, AfterPicks);
        foreach PickNo in AfterPicks do
            if not ExistingPicks.Contains(PickNo) then
                if PickNo > NewestNo then
                    NewestNo := PickNo;
        exit(NewestNo);
    end;

    local procedure ActivityDocumentType(SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project): Enum "Warehouse Activity Document Type"
    begin
        case SourceType of
            SourceType::ProductionOrder:
                exit("Warehouse Activity Document Type"::Production);
            SourceType::AssemblyOrder:
                exit("Warehouse Activity Document Type"::Assembly);
            SourceType::Project:
                exit("Warehouse Activity Document Type"::Job);
        end;
        exit("Warehouse Activity Document Type"::Shipment);
    end;

    local procedure SourceTypeName(SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project): Text
    begin
        case SourceType of
            SourceType::ProductionOrder:
                exit('productionOrder');
            SourceType::AssemblyOrder:
                exit('assemblyOrder');
            SourceType::Project:
                exit('project');
        end;
        exit('shipment');
    end;

    local procedure BuildOrderResponse(SourceType: Option Shipment,ProductionOrder,AssemblyOrder,Project; SourceNo: Code[20]; WarehouseActivityHeader: Record "Warehouse Activity Header"; var ResponseJson: JsonObject)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
        TotalLines: Integer;
        SuccessMsg: Label 'Warehouse Pick %1 created from %2 %3 with %4 lines.', Comment = '%1 = pick no., %2 = source type, %3 = number, %4 = line count', Locked = true;
    begin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        TotalLines := WarehouseActivityLine.Count();
        WarehouseActivityLine.CalcSums("Qty. to Handle");
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('whseShipmentNo', '');
        ResponseJson.Add('sourceType', SourceTypeName(SourceType));
        ResponseJson.Add('sourceNo', SourceNo);
        ResponseJson.Add('pickNo', WarehouseActivityHeader."No.");
        ResponseJson.Add('pickSystemId', Format(WarehouseActivityHeader.SystemId, 0, 4));
        ResponseJson.Add('locationCode', WarehouseActivityHeader."Location Code");
        ResponseJson.Add('assignedUserId', WarehouseActivityHeader."Assigned User ID");
        ResponseJson.Add('sortingMethod', SortingMethodName(WarehouseActivityHeader."Sorting Method"));
        ResponseJson.Add('totalPickLines', TotalLines);
        ResponseJson.Add('totalQtyToHandle', WarehouseActivityLine."Qty. to Handle");
        ResponseJson.Add('message', StrSubstNo(SuccessMsg, WarehouseActivityHeader."No.", SourceTypeName(SourceType), SourceNo, TotalLines));
    end;

    local procedure TextValue(Parent: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure OrderNoPickNextStep(): Text
    var
        NextStepLbl: Label 'Release the order, set Prod. Consump. Whse. Handling, Asm. Consump. Whse. Handling or Job Consump. Whse. Handling on the location to Warehouse Pick and check that quantity is left to pick; or use Warehouse.Worksheet.GetDocuments and Warehouse.Worksheet.CreateActivities.', Comment = 'is-IS=Staðfestu pöntunina, stilltu Prod. Consump. Whse. Handling, Asm. Consump. Whse. Handling eða Job Consump. Whse. Handling á staðsetningunni á Warehouse Pick og athugaðu að magn sé eftir til tínslu; eða notaðu Warehouse.Worksheet.GetDocuments og Warehouse.Worksheet.CreateActivities.';
    begin
        exit(NextStepLbl);
    end;

    local procedure SourceTypeNextStep(): Text
    var
        NextStepLbl: Label 'Send sourceType shipment, productionOrder, assemblyOrder or project.', Comment = 'is-IS=Sendu sourceType shipment, productionOrder, assemblyOrder eða project.';
    begin
        exit(NextStepLbl);
    end;

    local procedure SourceNoNextStep(): Text
    var
        NextStepLbl: Label 'Send sourceNo with the order or project number.', Comment = 'is-IS=Sendu sourceNo með númeri pöntunarinnar eða verksins.';
    begin
        exit(NextStepLbl);
    end;

    local procedure ConflictNextStep(): Text
    var
        NextStepLbl: Label 'Send either a shipment identifier or sourceType with sourceNo, not both.', Comment = 'is-IS=Sendu annaðhvort afhendingarauðkenni eða sourceType með sourceNo, ekki hvort tveggja.';
    begin
        exit(NextStepLbl);
    end;

    local procedure OrderNotFoundNextStep(): Text
    var
        NextStepLbl: Label 'Check sourceType and sourceNo.', Comment = 'is-IS=Athugaðu sourceType og sourceNo.';
    begin
        exit(NextStepLbl);
    end;

    local procedure FindWhseShipmentHeader(var Argument: Record "Message Argument ori"; var WhseShipmentHeader: Record "Warehouse Shipment Header"): Boolean
    var
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        FoundSystemId: Guid;
    begin
        // Every identifier sent is tried; the shared lookup answers missing, not found and conflicts.
        if not WhseRecordLookup.FindRecord(Argument, Database::"Warehouse Shipment Header", 'guid|no', 'systemId=guid,recordSystemId=guid,id=guid,whseShipmentNo=no,shipmentNo=no,no=no', FoundSystemId) then
            exit(false);
        exit(WhseShipmentHeader.GetBySystemId(FoundSystemId));
    end;

    local procedure FindCreatedPick(WhseShipmentNo: Code[20]; var WarehouseActivityHeader: Record "Warehouse Activity Header"): Boolean
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        // The activity line "Whse. Document No." points back to the source Warehouse Shipment "No.".
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Whse. Document Type", WarehouseActivityLine."Whse. Document Type"::Shipment);
        WarehouseActivityLine.SetRange("Whse. Document No.", WhseShipmentNo);
        WarehouseActivityLine.SetCurrentKey("No.");
        if not WarehouseActivityLine.FindLast() then
            exit(false);
        WarehouseActivityHeader.SetRange(Type, WarehouseActivityHeader.Type::Pick);
        WarehouseActivityHeader.SetRange("No.", WarehouseActivityLine."No.");
        exit(WarehouseActivityHeader.FindFirst());
    end;

    local procedure BuildResponse(WhseShipmentHeader: Record "Warehouse Shipment Header"; WarehouseActivityHeader: Record "Warehouse Activity Header"; var ResponseJson: JsonObject)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
        TotalQtyToHandle: Decimal;
        TotalLines: Integer;
        SuccessMsg: Label 'Warehouse Pick %1 created from Shipment %2 with %3 lines.', Comment = '%1 = pick no., %2 = shipment no., %3 = line count', Locked = true;
    begin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        TotalLines := WarehouseActivityLine.Count();
        WarehouseActivityLine.CalcSums("Qty. to Handle");
        TotalQtyToHandle := WarehouseActivityLine."Qty. to Handle";

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('whseShipmentNo', WhseShipmentHeader."No.");
        ResponseJson.Add('pickNo', WarehouseActivityHeader."No.");
        ResponseJson.Add('pickSystemId', Format(WarehouseActivityHeader.SystemId, 0, 4));
        ResponseJson.Add('locationCode', WarehouseActivityHeader."Location Code");
        ResponseJson.Add('assignedUserId', WarehouseActivityHeader."Assigned User ID");
        ResponseJson.Add('sortingMethod', SortingMethodName(WarehouseActivityHeader."Sorting Method"));
        ResponseJson.Add('totalPickLines', TotalLines);
        ResponseJson.Add('totalQtyToHandle', TotalQtyToHandle);
        ResponseJson.Add('message', StrSubstNo(SuccessMsg, WarehouseActivityHeader."No.", WhseShipmentHeader."No.", TotalLines));
    end;

    local procedure SortingMethodName(SortingMethod: Enum "Whse. Activity Sorting Method") Name: Text
    var
        Names: List of [Text];
        Ordinals: List of [Integer];
        Index: Integer;
        DefaultNameTok: Label 'None', Locked = true;
    begin
        // The first ordinal of "Whse. Activity Sorting Method" has a blank/whitespace caption
        // in some BC builds. Normalise that to "None" so JSON consumers never see a single space.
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

    local procedure NoPickCreatedNextStep(): Text
    var
        NextStepLbl: Label 'Check that the shipment is released, that its location requires pick, and that its lines are not already on a pick.', Comment = 'is-IS=Athugaðu að afhendingin sé útgefin, að staðsetning hennar krefjist tínslu og að línur hennar séu ekki þegar á tínslu.';
    begin
        exit(NextStepLbl);
    end;

    local procedure NoPickCreatedErr() Result: Text
    var
        Err: Label 'No Warehouse Pick was created for Warehouse Shipment %1. There may be nothing to pick, the shipment may not require a pick, or the pick may already exist.', Comment = '%1 = shipment no., is-IS=Engin vöruhúsatínsla var stofnuð fyrir vöruhúsaafhendingu %1. Hugsanlega er ekkert til tínslu, afhendingin krefst ekki tínslu eða tínsla er þegar til.';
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
