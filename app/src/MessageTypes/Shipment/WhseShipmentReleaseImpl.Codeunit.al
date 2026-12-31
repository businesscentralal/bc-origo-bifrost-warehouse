namespace Origo.Bifrost.Warehouse;

using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Request;
using Origo.Bifrost;

/// <summary>
/// Implements Warehouse.Shipment.Release.
/// Releases a warehouse shipment through Whse.-Shipment Release (codeunit 7310), the same as the Release action,
/// so picks can be created. An already released shipment answers success with changed false.
/// </summary>
codeunit 10078433 "Whse Shipment Release Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;

    trigger OnRun()
    var
        ShipmentHeader: Record "Warehouse Shipment Header";
        Context: Codeunit "Whse Write Context ori";
        WhseShipmentRelease: Codeunit "Whse.-Shipment Release";
        Payload: JsonObject;
        Token: JsonToken;
        MissingPayloadErr: Label 'The shipment release payload was empty.', Comment = 'is-IS=Gögnin til að gefa út afhendingu voru tóm.';
    begin
        if not Context.TryGetPayload(Payload) then
            Error(MissingPayloadErr);
        Payload.Get('shipmentNo', Token);
        ShipmentHeader.Get(CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(ShipmentHeader."No.")));
        // The outer Codeunit.Run commits, or the caller does under Omit Commit.
        WhseShipmentRelease.SetSuppressCommit(true);
        WhseShipmentRelease.Release(ShipmentHeader);
        Context.SetResult(ShipmentHeader."No.", 0);
    end;

    /// <summary>Returns whether the caller can write warehouse shipments and pick requests.</summary>
    /// <returns>True when the caller can release a shipment.</returns>
    procedure IsEnabled(): Boolean
    begin
        exit(HasWritePermission());
    end;

    /// <summary>Returns the table this message type filters.</summary>
    /// <returns>The warehouse shipment header table.</returns>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Warehouse Shipment Header");
    end;

    /// <summary>Returns a short description of Warehouse.Shipment.Release.</summary>
    /// <returns>Description of this message type.</returns>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Releases a warehouse shipment so picks can be created.', Comment = 'is-IS=Gefur út vöruhúsaafhendingu svo hægt sé að stofna tínslu. Leitarorð: gefa út afhendingu, gefa út vöruhúsaafhendingu, tilbúið til tínslu, staða afhendingar útgefin, samþykkja afhendingu.';
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search keywords for this message type.</summary>
    /// <returns>Comma-separated keywords.</returns>
    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'release shipment, release warehouse shipment, ready to pick, shipment status released, approve shipment', Comment = 'is-IS=gefa út afhendingu, gefa út vöruhúsaafhendingu, tilbúið til tínslu, staða afhendingar útgefin, samþykkja afhendingu';
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Returns the selection description shown before the caller runs the type.</summary>
    /// <returns>Selection description.</returns>
    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Changes data. Releases a warehouse shipment that has lines. Use Warehouse.Shipment.Reopen to change it again.', Comment = 'is-IS=Breytir gögnum. Gefur út vöruhúsaafhendingu sem hefur línur. Notaðu Warehouse.Shipment.Reopen til að breyta henni aftur.';
    begin
        exit(SelectionLbl);
    end;

    /// <summary>Returns the subject envelope.</summary>
    /// <param name="Envelope">Receives the envelope.</param>
    /// <returns>True when the envelope is used.</returns>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('guid');
        Forms.Add('document no.');
        Envelope := Parts.RecordEnvelope(Forms, 'The Warehouse Shipment to release: its SystemId or No.', false);
        exit(true);
    end;

    /// <summary>Returns the target chapter.</summary>
    /// <param name="Target">Receives the target entries.</param>
    /// <returns>True when a target is declared.</returns>
    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'guid', 'The SystemId of the Warehouse Shipment Header.'));
        Target.Add(ContractMgt.TargetEntry('subject', 'document no.', 'The No. of the Warehouse Shipment Header.'));
        Target.Add(ContractMgt.TargetEntry('data.systemId, data.recordSystemId, data.id, data.shipmentNo, data.no', 'guid or document no.', 'The identifier keys accepted for the Warehouse Shipment Header. Every supplied identifier is tried; conflicting identifiers are refused.'));
        exit(true);
    end;

    /// <summary>Returns the parameter chapter.</summary>
    /// <param name="Parameters">Receives the parameters.</param>
    /// <returns>False. The shipment identifiers are the only input.</returns>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Returns the response chapter.</summary>
    /// <param name="Response">Receives the response.</param>
    /// <returns>True when a response is declared.</returns>
    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('shipmentNo', 'string', 'Warehouse shipment number.'));
        Fields.Add(ContractMgt.ResponseField('shipmentSystemId', 'string', 'Warehouse shipment SystemId.'));
        Fields.Add(ContractMgt.ResponseField('shipmentStatus', 'string', 'Released.'));
        Fields.Add(ContractMgt.ResponseField('changed', 'boolean', 'False when the shipment was already released.'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    /// <summary>Returns the error chapter.</summary>
    /// <param name="Errors">Receives the errors.</param>
    /// <returns>True when errors are declared.</returns>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Entry: JsonObject;
        UnknownParameterNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        Parts.AddLookupErrors(Errors, 'Warehouse Shipment Header', 'systemId, recordSystemId, id, shipmentNo, no');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::UnknownParameter, 'The request contains a key this type does not accept.', UnknownParameterNextStepLbl);
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::PreconditionFailed, 'The shipment has no lines with a quantity.', 'Add lines with Warehouse.Shipment.GetSourceDocuments.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot write warehouse shipments.', Parts.HelpRightsNextStep());
        Parts.AddBusinessCentralError(Errors, 'a line without a bin at a bin-mandatory location, or a line without a zone at a directed location');
        exit(true);
    end;

    /// <summary>Returns the effect chapter.</summary>
    /// <param name="Effect">Receives the effect.</param>
    /// <returns>True when an effect is declared.</returns>
    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.WriteEffect(Effect, 'Sets the warehouse shipment status to Released and creates the pick request. Reopen it with Warehouse.Shipment.Reopen.', 'BIFROST Full ori', true);
        exit(true);
    end;

    /// <summary>Returns the metering chapter.</summary>
    /// <param name="Metering">Receives the metering.</param>
    /// <returns>False. This type is not metered.</returns>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Returns related message types.</summary>
    /// <param name="Related">Receives the related types.</param>
    /// <returns>True when related types are declared.</returns>
    procedure GetRelated(var Related: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Shipment.Reopen', 'Use it to reopen the shipment and change it.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Shipment.GetSourceDocuments', 'Use it to add lines before releasing.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Pick.Create', 'Use it after release to create the pick.'));
        exit(true);
    end;

    /// <summary>Returns the workflow chapter.</summary>
    /// <param name="Workflow">Receives the workflow.</param>
    /// <returns>True when a workflow is declared.</returns>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.OutboundWorkflow(Workflow);
        exit(true);
    end;

    /// <summary>Returns an example request and response.</summary>
    /// <param name="Examples">Receives the examples.</param>
    /// <returns>True when an example is declared.</returns>
    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(ContractMgt.Example(
            'Release warehouse shipment SH000001',
            '{"shipmentNo":"SH000001"}',
            '{"status":"Success","shipmentNo":"SH000001","shipmentSystemId":"6f1c1d2e-0000-0000-0000-000000000001","shipmentStatus":"Released","changed":true}'));
        exit(true);
    end;

    /// <summary>Returns the overview.</summary>
    /// <param name="Overview">Receives the overview.</param>
    /// <returns>True when an overview is declared.</returns>
    procedure GetOverview(var Overview: Text): Boolean
    var
        OverviewLbl: Label 'Releases a warehouse shipment, the same as the Release action, so picks can be created. A shipment without lines is refused. An already released shipment answers success with changed false. Nothing is posted.', Comment = 'is-IS=Gefur út vöruhúsaafhendingu, eins og aðgerðin Gefa út, svo hægt sé að stofna tínslu. Afhendingu án lína er hafnað. Afhending sem er þegar útgefin skilar árangri með changed false. Ekkert er bókað.';
    begin
        Overview := OverviewLbl;
        exit(true);
    end;

    /// <summary>Returns the notes chapter.</summary>
    /// <param name="Notes">Receives the notes.</param>
    /// <returns>True. The notes describe the refusals, the no-op case and the order with sibling types.</returns>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The only input is the shipment identifier, as the subject or as systemId, recordSystemId, id, shipmentNo or no under data; any other key is refused as UnknownParameter. On Foundation 28.0.9 and later this happens before execution and before other request problems are collected. ' +
            'Releasing a shipment that is already released is not an error: the call answers success with changed false and writes nothing. ' +
            'A shipment with no line that has a quantity is refused as PreconditionFailed; add lines with Warehouse.Shipment.GetSourceDocuments first. ' +
            'Release is what Business Central does with the Release action: the status becomes Released and the pick request is created, so picks can be made with Warehouse.Pick.Create. If Business Central finds a line incomplete, for example without a bin at a bin-mandatory location, it refuses with its own error text and the shipment stays open. ' +
            'A released shipment cannot take more lines; reopen it with Warehouse.Shipment.Reopen. ' +
            'The caller needs write permission on warehouse shipments and pick requests; BIFROST Full ori alone does not give it. Nothing is posted; the change is committed.';
        exit(true);
    end;

    /// <summary>Returns the inbound direction of this message type.</summary>
    /// <returns>Inbound.</returns>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    /// <summary>Validates the request and releases the shipment.</summary>
    /// <param name="Argument">The request and response message argument.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        ShipmentHeader: Record "Warehouse Shipment Header";
        ShipmentLine: Record "Warehouse Shipment Line";
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        Context: Codeunit "Whse Write Context ori";
        RequestJson: JsonObject;
        Payload: JsonObject;
        FoundSystemId: Guid;
        IdentifierKey: Text;
        Received: Text;
        DeniedLbl: Label 'You do not have permission to release a warehouse shipment.', Comment = 'is-IS=Þú hefur ekki heimild til að gefa út vöruhúsaafhendingu.';
        ProblemsLbl: Label 'Nothing was released.', Comment = 'is-IS=Ekkert var gefið út.';
        NoLinesLbl: Label 'Warehouse shipment %1 has no lines with a quantity.', Comment = '%1 = shipment no., is-IS=Vöruhúsaafhending %1 hefur engar línur með magni.';
        NoLinesNextStepLbl: Label 'Add lines with Warehouse.Shipment.GetSourceDocuments.', Comment = 'is-IS=Bættu við línum með Warehouse.Shipment.GetSourceDocuments.';
    begin
        Context.Reset();
        if not HasWritePermission() then begin
            RespondDenied(Argument, DeniedLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not WhseRecordLookup.TryReadIdentifiers(Argument, 'systemId=guid,recordSystemId=guid,id=guid,shipmentNo=no,no=no', RequestJson) then
            exit;
        // An unknown key is answered together with the lookup problems, so it does not hide them.
        RefuseUnknownKeys(RequestJson, Argument);
        if not WhseRecordLookup.FindRecord(Argument, Database::"Warehouse Shipment Header", 'guid|no', 'systemId=guid,recordSystemId=guid,id=guid,shipmentNo=no,no=no', FoundSystemId) then
            exit;
        if Argument.HasCollectedErrors() then begin
            Argument.RespondWithCollectedErrors("Bifrost Error Code ori"::MultipleErrors, ProblemsLbl);
            exit;
        end;
        ShipmentHeader.GetBySystemId(FoundSystemId);
        if ShipmentHeader.Status = ShipmentHeader.Status::Released then begin
            WriteResponse(Argument, ShipmentHeader, false);
            exit;
        end;
        ShipmentLine.SetRange("No.", ShipmentHeader."No.");
        ShipmentLine.SetFilter(Quantity, '<>0');
        if ShipmentLine.IsEmpty() then begin
            // The refusal names the key that identified the shipment: subject, shipmentNo or a SystemId key (#71).
            IdentifierKey := WhseRecordLookup.IdentifierParameter(Argument, RequestJson, 'systemId=guid,recordSystemId=guid,id=guid,shipmentNo=no,no=no', Received);
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoLinesLbl, ShipmentHeader."No."), IdentifierKey, Received, '', NoLinesNextStepLbl);
            exit;
        end;
        Payload.Add('shipmentNo', ShipmentHeader."No.");
        Context.SetPayload(Payload);
        // Codeunit.Run with a return value is illegal inside the Omit Commit write transaction (#18).
        if Argument."Omit Commit" then
            Codeunit.Run(Codeunit::"Whse Shipment Release Impl ori")
        else
            if not Codeunit.Run(Codeunit::"Whse Shipment Release Impl ori") then begin
                Context.Reset();
                Argument.RespondWithLastError();
                exit;
            end;
        Context.Reset();
        ShipmentHeader.Get(ShipmentHeader."No.");
        WriteResponse(Argument, ShipmentHeader, true);
    end;

    local procedure WriteResponse(var Argument: Record "Message Argument ori"; ShipmentHeader: Record "Warehouse Shipment Header"; Changed: Boolean)
    var
        ResponseJson: JsonObject;
    begin
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('shipmentNo', ShipmentHeader."No.");
        ResponseJson.Add('shipmentSystemId', Format(ShipmentHeader.SystemId, 0, 4));
        if ShipmentHeader.Status = ShipmentHeader.Status::Released then
            ResponseJson.Add('shipmentStatus', 'Released')
        else
            ResponseJson.Add('shipmentStatus', 'Open');
        ResponseJson.Add('changed', Changed);
        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure RefuseUnknownKeys(RequestJson: JsonObject; var Argument: Record "Message Argument ori")
    var
        KeyName: Text;
        UnknownLbl: Label 'The key %1 is not a parameter of this message type.', Comment = '%1 = key, is-IS=Lykillinn %1 er ekki viðfang þessarar skilaboðagerðar.';
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        foreach KeyName in RequestJson.Keys() do
            if not (KeyName in ['systemId', 'recordSystemId', 'id', 'shipmentNo', 'no']) then
                Argument.AddError("Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, KeyName, '', UnknownNextStepLbl);
    end;

    local procedure AddDeclaredError(var Errors: JsonArray; var Entry: JsonObject; ContractMgt: Codeunit "Msg Contract Mgt ori"; ErrorCode: Enum "Bifrost Error Code ori"; WhenText: Text; NextStep: Text)
    begin
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry(ErrorCode, WhenText, NextStep);
        Entry.Add('nextStep', NextStep);
        Errors.Add(Entry);
    end;

    local procedure HasWritePermission(): Boolean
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
        WriteTables.Add(Database::"Warehouse Shipment Header");
        WriteTables.Add(Database::"Whse. Pick Request");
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
}
