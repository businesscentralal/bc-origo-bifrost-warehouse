namespace Origo.Bifrost.Warehouse;

/// <summary>
/// Implementation of the Warehouse.Pick.Register message type.
/// Registers a Warehouse Pick using BC's `Whse.-Activity-Register` codeunit. Gated by
/// `BIFROST WhsePost ori`. After registration the source `Warehouse Shipment Line` rows
/// receive the picked quantity and the pick header moves to history.
/// </summary>

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Activity.History;
using Microsoft.Warehouse.Document;

using Origo.Bifrost;

codeunit 10078414 "Whse Pick Register Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;

    procedure IsEnabled(): Boolean
    var
        WhsePostingGate: Codeunit "Whse Posting Gate ori";
    begin
        exit(WhsePostingGate.HasPostingPermission());
    end;
    procedure GetFilterTableNo() FilterTableId: Integer
    begin
        exit(Database::"Warehouse Activity Header");
    end;

    procedure GetDescription() Description: Text[250]
    var
        DescriptionLbl: Label 'Registers a warehouse pick, the same as the Register Pick action, and updates the picked quantities on the warehouse shipment.', Comment = 'is-IS=Skráir vöruhúsatínslu, eins og aðgerðin Skrá tínslu, og uppfærir tínt magn á vöruhúsaafhendingunni. Leitarorð: skrá tínslu, vörur tíndar, tínslu lokið, staðfesta tínslu.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'register pick, goods picked, picking done, confirm picking', Comment = 'is-IS=skrá tínslu, vörur tíndar, tínslu lokið, staðfesta tínslu';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Irreversible. Registers an existing Warehouse Pick and updates shipment quantities.', Comment = 'is-IS=Óafturkræft. Skráir fyrirliggjandi tínslu og uppfærir magn í afhendingu.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('guid');
        Forms.Add('activity no.');
        Envelope := Parts.RecordEnvelope(Forms, 'The Warehouse Pick to register: its SystemId or pick number.', false);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Target := Parts.ActivityTarget('Warehouse Pick', 'pickNo');
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.AddExpectedCountParameter("Message Type ori"::"Warehouse.Pick.Register", Parameters);
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        ShipmentLineChildren: JsonArray;
        Fields: JsonArray;
        ShipmentLineField: JsonObject;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('pickNo', 'string', 'Registered pick number.'));
        Fields.Add(ContractMgt.ResponseField('linesRegistered', 'integer', 'Number of pick lines registered.'));
        Fields.Add(ContractMgt.ResponseField('totalQtyRegistered', 'number', 'Total quantity registered.'));
        Fields.Add(ContractMgt.ResponseField('shipmentNo', 'string', 'Source Warehouse Shipment number when available.'));
        Fields.Add(ContractMgt.ResponseField('shipmentSystemId', 'string', 'Source Warehouse Shipment SystemId when available.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('shipmentNo', 'string', 'Warehouse Shipment number.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('lineNo', 'integer', 'Warehouse shipment line number.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('sourceDocument', 'string', 'Type of the source document, for example Sales Order, as Business Central captions it in the session language.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('sourceNo', 'string', 'Number of the source document.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('sourceLineNo', 'integer', 'Line number on the source document.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('itemNo', 'string', 'Item number of the line.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('qty', 'number', 'Quantity of the shipment line.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('qtyPicked', 'number', 'Quantity picked on the line after the registration.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('qtyToShip', 'number', 'Quantity to ship on the line.'));
        ShipmentLineChildren.Add(ContractMgt.ResponseField('qtyOutstanding', 'number', 'Quantity not yet shipped.'));
        ShipmentLineField := ContractMgt.ResponseField('shipmentLines', 'array', 'Source shipment line summaries.');
        ShipmentLineField.Add('children', ShipmentLineChildren);
        Fields.Add(ShipmentLineField);
        Fields.Add(ContractMgt.ResponseField('registeredPickNo', 'string', 'Registered activity number when available.'));
        Fields.Add(ContractMgt.ResponseField('registeredPickSystemId', 'string', 'Registered activity SystemId when available.'));
        Fields.Add(ContractMgt.ResponseField('message', 'string', 'Human-readable result.'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.AddLookupErrors(Errors, 'Warehouse Activity Header', 'systemId, recordSystemId, id, pickNo, no');
        Parts.AddPermissionError(Errors, 'BIFROST WhsePost ori');
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'The identified warehouse activity is not a pick.', NotActivityNextStep());
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'The warehouse pick has no lines.', NoLinesNextStep());
        Parts.AddBusinessCentralError(Errors, 'invalid quantities or warehouse activity state');
        Parts.AddConfirmationErrors(Errors);
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.IrreversibleEffect("Message Type ori"::"Warehouse.Pick.Register", Effect, 'Registers the Warehouse Pick, moves it to history and updates the source shipment quantities.', 'BIFROST WhsePost ori');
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
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Pick.Create', 'Use it first when a Warehouse Pick does not exist.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Shipment.Post', 'Use it after registering the pick to post the shipment.'));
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
        Parts: Codeunit "Whse Contract Parts ori";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(ContractMgt.Example(
            'Register pick PI000001',
            '{"pickNo":"PI000001","expectedCount":1}',
            '{"status":"Success","pickNo":"PI000001","linesRegistered":2,"totalQtyRegistered":10,"shipmentNo":"SH000001","shipmentSystemId":"6f1c1d2e-0000-0000-0000-000000000012","shipmentLines":[{"shipmentNo":"SH000001","lineNo":10000,"sourceDocument":"Sales Order","sourceNo":"101005","sourceLineNo":10000,"itemNo":"1896-S","qty":5,"qtyPicked":5,"qtyToShip":5,"qtyOutstanding":5}],"registeredPickNo":"RP000001","registeredPickSystemId":"6f1c1d2e-0000-0000-0000-000000000013","message":"Warehouse Pick PI000001 (2 lines) registered against Warehouse Shipment SH000001."}'));
        Parts.AddConfirmationExample(Examples, '{"pickNo":"PI000001"}', 'PI000001');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Irreversibly registers a Warehouse Pick and updates its source Warehouse Shipment quantities.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The call registers the whole pick with the quantity to handle that is on its lines; it accepts no line quantities. To register part of a pick, set the quantity to handle first with Warehouse.ActivityLine.SetQtyToHandle. ' +
            'The caller needs BIFROST WhsePost ori. The pick is found from subject or from pickNo, no, systemId, recordSystemId or id; a number is looked up among picks only. A SystemId or number that belongs to another kind of warehouse activity is refused with PreconditionFailed, and a pick without lines is refused the same way. ' +
            'Business Central commits the registration. If it rejects the registration, for example because no line has a quantity to handle, the answer is BusinessCentralError with its text. ' +
            'linesRegistered counts every line the pick had before registration and totalQtyRegistered sums the quantity to handle over all of them. On a directed location a pick has a take line and a place line for the same quantity, so the total counts both. ' +
            'shipmentNo, shipmentSystemId and shipmentLines are only returned when the pick belongs to a warehouse shipment. shipmentLines describes every line of that shipment as it stands after registration, not only the lines of this pick. registeredPickNo and registeredPickSystemId are left out if no registered pick is found. ' +
            'After registration, post the shipment with Warehouse.Shipment.Post.';
        exit(true);
    end;

    procedure GetMessageDirection() MessageDirection: Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        RegisteredWhseActivityHdr: Record "Registered Whse. Activity Hdr.";
        WhseShipmentHeader: Record "Warehouse Shipment Header";
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        WhsePostingGate: Codeunit "Whse Posting Gate ori";
        Parts: Codeunit "Whse Contract Parts ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        ShipmentLinesArray: JsonArray;
        PickNoBeforeRun: Code[20];
        SourceShipmentNo: Code[20];
        LinesInPickBeforeRun: Integer;
        TotalQtyToHandleBeforeRun: Decimal;
        NoLinesErr: Label 'Warehouse Pick %1 has no lines.', Comment = '%1 = pick no., is-IS=Vöruhúsatínsla %1 hefur engar línur.';
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not WhsePostingGate.AssertCanPost(Argument) then
            exit;

        if not WhseRecordLookup.TryReadIdentifiers(Argument, 'systemId=guid,recordSystemId=guid,id=guid,pickNo=no,no=no', RequestJson) then
            exit;
        Parts.ReadExpectedCount(RequestJson);
        if not FindWarehousePick(Argument, WarehouseActivityHeader) then
            exit;

        PickNoBeforeRun := WarehouseActivityHeader."No.";

        // Snapshot the pick's lines so we can summarise after the header moves to history.
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("No.", PickNoBeforeRun);
        if WarehouseActivityLine.IsEmpty() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoLinesErr, PickNoBeforeRun), '', '', '', NoLinesNextStep());
            exit;
        end;
        LinesInPickBeforeRun := WarehouseActivityLine.Count();
        WarehouseActivityLine.CalcSums("Qty. to Handle");
        TotalQtyToHandleBeforeRun := WarehouseActivityLine."Qty. to Handle";

        // Source Warehouse Shipment is on the activity line as "Whse. Document No." when the
        // pick was created from a Warehouse Shipment.
        WarehouseActivityLine.FindFirst();
        if WarehouseActivityLine."Whse. Document Type" = WarehouseActivityLine."Whse. Document Type"::Shipment then
            SourceShipmentNo := WarehouseActivityLine."Whse. Document No.";

        if Argument."Omit Commit" then
            Codeunit.Run(Codeunit::"Whse.-Activity-Register", WarehouseActivityLine)
        else
            if not Codeunit.Run(Codeunit::"Whse.-Activity-Register", WarehouseActivityLine) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::BusinessCentralError, GetLastErrorText(), '', '', '', '');
                exit;
            end;

        BuildShipmentLinesArray(SourceShipmentNo, ShipmentLinesArray);

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('pickNo', PickNoBeforeRun);
        ResponseJson.Add('linesRegistered', LinesInPickBeforeRun);
        ResponseJson.Add('totalQtyRegistered', TotalQtyToHandleBeforeRun);
        if SourceShipmentNo <> '' then begin
            ResponseJson.Add('shipmentNo', SourceShipmentNo);
            if WhseShipmentHeader.Get(SourceShipmentNo) then
                ResponseJson.Add('shipmentSystemId', Format(WhseShipmentHeader.SystemId, 0, 4));
        end;
        ResponseJson.Add('shipmentLines', ShipmentLinesArray);

        RegisteredWhseActivityHdr.SetRange("Whse. Activity No.", PickNoBeforeRun);
        if RegisteredWhseActivityHdr.FindLast() then begin
            ResponseJson.Add('registeredPickNo', RegisteredWhseActivityHdr."No.");
            ResponseJson.Add('registeredPickSystemId', Format(RegisteredWhseActivityHdr.SystemId, 0, 4));
        end;

        ResponseJson.Add('message', BuildSuccessMessage(PickNoBeforeRun, LinesInPickBeforeRun, SourceShipmentNo));

        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure FindWarehousePick(var Argument: Record "Message Argument ori"; var WarehouseActivityHeader: Record "Warehouse Activity Header"): Boolean
    var
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        FoundSystemId: Guid;
        DocumentKind: Text;
        NotPickErr: Label 'Warehouse Activity %1 is not of Type Pick.', Comment = '%1 = activity no., is-IS=Vöruhúsavirkni %1 er ekki af tegundinni tínsla.';
    begin
        // Every identifier sent is tried; the shared lookup answers missing, not found and conflicts.
        // A number is looked up as Type = Pick; a SystemId may name any activity, so the type is checked after.
        DocumentKind := 'doc' + Format(WarehouseActivityHeader.Type::Pick.AsInteger(), 0, 9) + ':pickNo';
        if not WhseRecordLookup.FindRecord(Argument, Database::"Warehouse Activity Header", 'guid|' + DocumentKind, 'systemId=guid,recordSystemId=guid,id=guid,pickNo=' + DocumentKind + ',no=' + DocumentKind, FoundSystemId) then
            exit(false);
        WarehouseActivityHeader.GetBySystemId(FoundSystemId);
        if WarehouseActivityHeader.Type <> WarehouseActivityHeader.Type::Pick then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NotPickErr, WarehouseActivityHeader."No."), '', '', '', NotActivityNextStep());
            exit(false);
        end;
        exit(true);
    end;

    local procedure BuildShipmentLinesArray(WhseShipmentNo: Code[20]; var ShipmentLinesArray: JsonArray)
    var
        WhseShipmentLine: Record "Warehouse Shipment Line";
        LineObject: JsonObject;
    begin
        if WhseShipmentNo = '' then
            exit;
        WhseShipmentLine.SetRange("No.", WhseShipmentNo);
        if not WhseShipmentLine.FindSet() then
            exit;
        repeat
            Clear(LineObject);
            LineObject.Add('shipmentNo', WhseShipmentLine."No.");
            LineObject.Add('lineNo', WhseShipmentLine."Line No.");
            LineObject.Add('sourceDocument', Format(WhseShipmentLine."Source Document"));
            LineObject.Add('sourceNo', WhseShipmentLine."Source No.");
            LineObject.Add('sourceLineNo', WhseShipmentLine."Source Line No.");
            LineObject.Add('itemNo', WhseShipmentLine."Item No.");
            LineObject.Add('qty', WhseShipmentLine.Quantity);
            LineObject.Add('qtyPicked', WhseShipmentLine."Qty. Picked");
            LineObject.Add('qtyToShip', WhseShipmentLine."Qty. to Ship");
            LineObject.Add('qtyOutstanding', WhseShipmentLine."Qty. Outstanding");
            ShipmentLinesArray.Add(LineObject);
        until WhseShipmentLine.Next() = 0;
    end;

    local procedure BuildSuccessMessage(PickNo: Code[20]; LinesRegistered: Integer; SourceShipmentNo: Code[20]): Text
    var
        FromShipmentMsg: Label 'Warehouse Pick %1 (%2 lines) registered against Warehouse Shipment %3.', Comment = '%1 = pick no., %2 = line count, %3 = shipment no.', Locked = true;
        StandaloneMsg: Label 'Warehouse Pick %1 (%2 lines) registered.', Comment = '%1 = pick no., %2 = line count', Locked = true;
    begin
        if SourceShipmentNo <> '' then
            exit(StrSubstNo(FromShipmentMsg, PickNo, LinesRegistered, SourceShipmentNo));
        exit(StrSubstNo(StandaloneMsg, PickNo, LinesRegistered));
    end;

    local procedure NoLinesNextStep(): Text
    var
        NextStepLbl: Label 'Send a warehouse pick that has lines.', Comment = 'is-IS=Sendu vöruhúsatínslu sem hefur línur.';
    begin
        exit(NextStepLbl);
    end;

    local procedure NotActivityNextStep(): Text
    var
        NextStepLbl: Label 'Send the number or SystemId of a warehouse pick.', Comment = 'is-IS=Sendu númer eða SystemId vöruhúsatínslu.';
    begin
        exit(NextStepLbl);
    end;
}