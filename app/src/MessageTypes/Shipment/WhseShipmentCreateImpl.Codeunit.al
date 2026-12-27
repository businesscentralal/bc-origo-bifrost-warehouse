namespace Origo.Bifrost.Warehouse;

/// <summary>
/// Implementation of the Warehouse.Shipment.Create message type.
/// Creates one Warehouse Shipment per source document supplied (Sales Order or Outbound Transfer Order)
/// by delegating to BC's Get Source Doc. Outbound (codeunit 5752). Each source produces its own
/// Warehouse Shipment Header (BC standard behaviour). Optional `assignedUserId` is applied to each
/// created header after creation.
/// </summary>

using Microsoft.Inventory.Location;
using Microsoft.Inventory.Transfer;
using Microsoft.Sales.Document;
using Microsoft.Service.Document;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Request;

using Origo.Bifrost;

codeunit 10078406 "Whse Shipment Create Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;
    procedure IsEnabled(): Boolean
    var
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
    begin
        exit(WarehouseShipmentHeader.WritePermission() and WarehouseShipmentLine.WritePermission());
    end;
    procedure GetFilterTableNo() FilterTableId: Integer
    begin
        exit(Database::"Warehouse Shipment Header");
    end;

    procedure GetDescription() Description: Text[250]
    var
        DescriptionLbl: Label 'Creates Warehouse Shipment(s) from one or more released source documents (Sales Order, Outbound Transfer Order, Service Order).', Comment = 'is-IS=Stofnar vöruhúsaafhendingar úr einu eða fleiri útgefnum upprunaskjölum (sölupöntun, útleiðar-millifærslupöntun, þjónustupöntun). Leitarorð: vöruhúsaafhending, stofna afhendingu, undirbúa afhendingu, senda pöntun frá vöruhúsi, útsending.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'warehouse shipment, create shipment, prepare shipment, ship the order from the warehouse, outbound shipment, dispatch', Comment = 'is-IS=vöruhúsaafhending, stofna afhendingu, undirbúa afhendingu, senda pöntun frá vöruhúsi, útsending, senda af stað';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Creates outbound warehouse shipments from released sales, transfer or service orders; use Warehouse.Shipment.Post to post one.', Comment = 'is-IS=Stofnar útleiðarafhendingar úr útgefnum sölu-, millifærslu- eða þjónustupöntunum; notaðu Warehouse.Shipment.Post til að bóka afhendingu.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('data only');
        Envelope := Parts.RecordEnvelope(Forms, 'The request must contain one or more source documents under data.', true);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('data.sourceDocuments[].documentNo', 'document no.', 'The released Sales Order, outbound Transfer Order or Service Order from which a Warehouse Shipment is created.'));
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        SourceChildren: JsonArray;
        SourceParameter: JsonObject;
        LocationCheckLbl: Label 'Optional check of all routed warehouse request locations for sales documents; transfer and service orders use the header. It does not override or filter source lines.', Comment = 'is-IS=Valfrjáls athugun á birgðageymslum vöruhúsabeiðna fyrir söluskjöl; millifærslu- og þjónustupantanir nota hausinn. Upprunalínum er hvorki breytt né síað.';
    begin
        SourceChildren.Add(ContractMgt.Parameter('sourceType', 'string', true, 'Kind of source document: SalesOrder, TransferOrder or ServiceOrder. Not case sensitive.'));
        SourceChildren.Add(ContractMgt.Parameter('documentNo', 'string', true, 'No. of the released source document, at most 20 characters.'));
        SourceParameter := ContractMgt.Parameter('sourceDocuments', 'array', true, 'One or more source documents. Each child has sourceType (SalesOrder, TransferOrder or ServiceOrder) and documentNo.');
        SourceParameter.Add('children', SourceChildren);
        Parameters.Add(SourceParameter);
        Parameters.Add(ContractMgt.Parameter('locationCode', 'string', false, LocationCheckLbl));
        Parameters.Add(ContractMgt.Parameter('assignedUserId', 'string', false, 'User assigned to each created Warehouse Shipment Header.'));
        Parameters.Add(ContractMgt.Parameter('postingDate', 'string', false, 'Posting date applied to each created Warehouse Shipment Header.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('noOfShipments', 'integer', 'Number of Warehouse Shipments created.'));
        Fields.Add(ContractMgt.ResponseField('shipments', 'array', 'Created Warehouse Shipment summaries with recordSystemId, no, locationCode, assignedUserId, sourceType, sourceDocumentNo and linesCreated.'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Context: Codeunit "Whse Write Context ori";
        Parts: Codeunit "Whse Contract Parts ori";
        ServiceSource: Codeunit "Whse Service Source ori";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot create a warehouse shipment: write permission on warehouse shipment headers and lines is missing.', 'Ask an administrator to assign BIFROST Whse - Full ori.');
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, ServiceSource.UnavailableText(), ServiceSource.NextStepText()));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::ConflictingIdentifiers, 'The service order location does not match locationCode.', 'Use the service order location.'));
        Parts.AddSourceDocumentErrors(Errors, 'SalesOrder, TransferOrder, ServiceOrder');
        Parts.AddDateErrors(Errors, 'postingDate', Context.IsoDateNextStep());
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.WriteEffect(Effect, 'Creates Warehouse Shipment Header and Line records and applies requested header fields.', 'BIFROST Full ori', false);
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
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Shipment.Post', 'Use it after creation to ship the Warehouse Shipment.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Pick.Create', 'Use it to create a pick for the shipment when warehouse picking is required.'));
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
            'Create a shipment from released sales order 101005',
            '{"sourceDocuments":[{"sourceType":"SalesOrder","documentNo":"101005"}]}',
            '{"status":"Success","noOfShipments":1,"shipments":[{"recordSystemId":"6f1c1d2e-0000-0000-0000-000000000021","no":"SH000001","locationCode":"WHITE","assignedUserId":"","sourceType":"SalesOrder","sourceDocumentNo":"101005","linesCreated":2}]}'));
        Examples.Add(ContractMgt.Example(
            'Create shipments for a sales order and a transfer order and assign them to a user',
            '{"sourceDocuments":[{"sourceType":"SalesOrder","documentNo":"101006"},{"sourceType":"TransferOrder","documentNo":"TO000002"}],"assignedUserId":"JSMITH"}',
            '{"status":"Success","noOfShipments":2,"shipments":[{"recordSystemId":"6f1c1d2e-0000-0000-0000-000000000022","no":"SH000002","locationCode":"WHITE","assignedUserId":"JSMITH","sourceType":"SalesOrder","sourceDocumentNo":"101006","linesCreated":1},{"recordSystemId":"6f1c1d2e-0000-0000-0000-000000000023","no":"SH000003","locationCode":"WHITE","assignedUserId":"JSMITH","sourceType":"TransferOrder","sourceDocumentNo":"TO000002","linesCreated":3}]}'));
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Creates one Warehouse Shipment for each released Sales Order, outbound Transfer Order or Service Order supplied in sourceDocuments.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        LocationNoteLbl: Label 'For sales documents, locationCode checks all pending routed warehouse requests, not the header location; mixed locations are refused before creation. It never moves or filters source lines. Transfer and service orders use their source header location. ', Comment = 'is-IS=Fyrir söluskjöl athugar locationCode allar óafgreiddar vöruhúsabeiðnir sem krefjast vöruhúsameðhöndlunar, ekki birgðageymslu haussins; mismunandi birgðageymslum er hafnað áður en skjal er stofnað. Upprunalínum er hvorki breytt né síað. Millifærslu- og þjónustupantanir nota birgðageymslu haussins. ';
    begin
        Notes := 'One Warehouse Shipment is created per source document, in the order listed. If a later source is refused, the shipments already created for earlier sources are not rolled back by this type. ' +
            'Each source must exist and be Released, and its warehouse request locations (the Transfer-from location for a transfer order) must have Require Shipment set. ' +
            LocationNoteLbl +
            'ServiceOrder requires Premium and Release Status Released to Ship. sourceType accepts SalesOrder, TransferOrder and ServiceOrder, not case sensitive; other kinds such as a purchase return order are refused. ' +
            'assignedUserId and postingDate are applied to each header after it is created, so a user that does not exist or a date Business Central refuses leaves the shipment created without that value. postingDate must be an ISO date (YYYY-MM-DD). ' +
            'If no shipment lines exist for a source afterwards (no lines left to ship, or pick already started) the call is refused. linesCreated counts every line on the shipment that is reported for the source. ' +
            'The shipment is only created here: nothing is picked or posted. Use Warehouse.Pick.Create when the location requires pick, and Warehouse.Shipment.Post to ship.';
        exit(true);
    end;

    procedure GetMessageDirection() MessageDirection: Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        WhseShipmentHeader: Record "Warehouse Shipment Header";
        RequestValueReader: Codeunit "Request Value Reader ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        SourceToken: JsonToken;
        SourcesArray: JsonArray;
        ResultArray: JsonArray;
        LocationFilter: Code[10];
        AssignedUserIdValue: Code[50];
        PostingDateValue: Date;
        HasAssignedUserId: Boolean;
        HasPostingDate: Boolean;
        I: Integer;
        MissingSourcesErr: Label 'sourceDocuments is required and must contain at least one entry.', Comment = 'is-IS=sourceDocuments er nauðsynlegt og verður að innihalda að minnsta kosti eina færslu.';
        FieldWriteRestrictedErr: Label 'Field %1 is restricted for write on table %2.', Comment = '%1 = field caption, %2 = table caption, is-IS=Ekki er heimilt að skrifa í reitinn %1 í töflunni %2.';
        DeniedLbl: Label 'You do not have permission to create a warehouse shipment.', Comment = 'is-IS=Þú hefur ekki heimild til að stofna vöruhúsaafhendingu.';
        DeniedNextStepLbl: Label 'Ask an administrator to assign BIFROST Whse - Full ori.', Comment = 'is-IS=Biddu stjórnanda um að úthluta BIFROST Whse - Full ori.';
    begin
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DeniedLbl, '', '', '', DeniedNextStepLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        RequestJson := Argument.GetRequestJson();

        if not RequestJson.Get('sourceDocuments', SourceToken) then begin
            Argument.RespondWithError(MissingSourcesErr);
            exit;
        end;
        SourcesArray := SourceToken.AsArray();
        if SourcesArray.Count() = 0 then begin
            Argument.RespondWithError(MissingSourcesErr);
            exit;
        end;

        // Optional locationCode — used only to validate sources match (no override on the header).
        LocationFilter := ReadCode10(RequestJson, 'locationCode');
        if LocationFilter <> '' then
            if RequestValueReader.IsFieldWriteRestricted(Database::"Warehouse Shipment Header", WhseShipmentHeader.FieldNo("Location Code")) then begin
                Argument.RespondWithError(StrSubstNo(FieldWriteRestrictedErr, WhseShipmentHeader.FieldCaption("Location Code"), WhseShipmentHeader.TableCaption()));
                exit;
            end;

        // Optional header overrides
        AssignedUserIdValue := ReadCode50(RequestJson, 'assignedUserId');
        HasAssignedUserId := AssignedUserIdValue <> '';
        if not RequestValueReader.TryReadDate(Argument, RequestJson, 'postingDate', false, PostingDateValue) then
            exit;
        HasPostingDate := PostingDateValue <> 0D;

        // Process each source
        for I := 0 to SourcesArray.Count() - 1 do
            if not ProcessSource(Argument, SourcesArray, I, LocationFilter, AssignedUserIdValue, HasAssignedUserId, PostingDateValue, HasPostingDate, ResultArray) then
                exit;

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('noOfShipments', ResultArray.Count());
        ResponseJson.Add('shipments', ResultArray);

        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure ProcessSource(var Argument: Record "Message Argument ori"; SourcesArray: JsonArray; Index: Integer; LocationFilter: Code[10]; AssignedUserIdValue: Code[50]; HasAssignedUserId: Boolean; PostingDateValue: Date; HasPostingDate: Boolean; var ResultArray: JsonArray): Boolean
    var
        WhseShipmentHeader: Record "Warehouse Shipment Header";
        SourceToken: JsonToken;
        SourceObject: JsonObject;
        SourceType: Text;
        DocumentNo: Code[20];
        CreatedHeaderNo: Code[20];
        ShipmentJson: JsonObject;
        InvalidSourceErr: Label 'Source #%1 is missing sourceType or documentNo (both required).', Comment = '%1 = source index, is-IS=Í uppruna nr. %1 vantar sourceType eða documentNo (hvort tveggja er nauðsynlegt).';
        UnsupportedSourceErr: Label 'Unsupported sourceType ''%1''. Expected: SalesOrder, TransferOrder, ServiceOrder.', Comment = '%1 = sourceType value, is-IS=sourceType ''%1'' er ekki stutt. Væntanlegt er: SalesOrder, TransferOrder, ServiceOrder.';
        NoShipmentCreatedErr: Label 'No Warehouse Shipment was created for %1 ''%2'' — already on an open shipment, no lines remain to ship, or pick already started.', Comment = '%1 = sourceType, %2 = documentNo, is-IS=Engin vöruhúsaafhending var stofnuð fyrir %1 ''%2'' — skjalið er þegar í opinni afhendingu, engar línur eru eftir til afhendingar eða tínsla er þegar hafin.';
    begin
        SourcesArray.Get(Index, SourceToken);
        SourceObject := SourceToken.AsObject();
        SourceType := ReadString(SourceObject, 'sourceType');
        DocumentNo := ReadCode20Direct(SourceObject, 'documentNo');
        if (SourceType = '') or (DocumentNo = '') then begin
            Argument.RespondWithError(StrSubstNo(InvalidSourceErr, Index + 1));
            exit(false);
        end;

        case UpperCase(SourceType) of
            'SALESORDER':
                if not CreateFromSalesOrder(Argument, DocumentNo, LocationFilter, CreatedHeaderNo) then
                    exit(false);
            'SERVICEORDER':
                if not CreateFromServiceOrder(Argument, DocumentNo, LocationFilter, CreatedHeaderNo) then
                    exit(false);
            'TRANSFERORDER':
                if not CreateFromTransferOrder(Argument, DocumentNo, LocationFilter, CreatedHeaderNo) then
                    exit(false);
            else begin
                Argument.RespondWithError(StrSubstNo(UnsupportedSourceErr, SourceType));
                exit(false);
            end;
        end;

        if CreatedHeaderNo = '' then begin
            Argument.RespondWithError(StrSubstNo(NoShipmentCreatedErr, SourceType, DocumentNo));
            exit(false);
        end;

        WhseShipmentHeader.Get(CreatedHeaderNo);
        if HasAssignedUserId then begin
            WhseShipmentHeader.Validate("Assigned User ID", AssignedUserIdValue);
            WhseShipmentHeader.Modify(true);
        end;
        if HasPostingDate then begin
            WhseShipmentHeader.Validate("Posting Date", PostingDateValue);
            WhseShipmentHeader.Modify(true);
        end;

        ShipmentJson.Add('recordSystemId', Format(WhseShipmentHeader.SystemId, 0, 4));
        ShipmentJson.Add('no', WhseShipmentHeader."No.");
        ShipmentJson.Add('locationCode', WhseShipmentHeader."Location Code");
        ShipmentJson.Add('assignedUserId', WhseShipmentHeader."Assigned User ID");
        ShipmentJson.Add('sourceType', SourceType);
        ShipmentJson.Add('sourceDocumentNo', DocumentNo);
        ShipmentJson.Add('linesCreated', CountLines(WhseShipmentHeader."No."));
        ResultArray.Add(ShipmentJson);
        exit(true);
    end;

    local procedure CreateFromSalesOrder(var Argument: Record "Message Argument ori"; DocumentNo: Code[20]; LocationFilter: Code[10]; var CreatedHeaderNo: Code[20]): Boolean
    var
        SalesHeader: Record "Sales Header";
        GetSourceDocOutbound: Codeunit "Get Source Doc. Outbound";
        SalesNotReleasedErr: Label 'Sales Order ''%1'' is not Released. Release it before creating a Warehouse Shipment.', Comment = '%1 = sales order no., is-IS=Sölupöntun ''%1'' er ekki útgefin. Gefðu hana út áður en þú stofnar vöruhúsaafhendingu.';
    begin
        if not SalesHeader.Get(SalesHeader."Document Type"::Order, DocumentNo) then begin
            Argument.RespondWithRecordNotFound(Database::"Sales Header", DocumentNo, 'sourceDocuments.documentNo');
            exit(false);
        end;
        if SalesHeader.Status <> SalesHeader.Status::Released then begin
            Argument.RespondWithError(StrSubstNo(SalesNotReleasedErr, DocumentNo));
            exit(false);
        end;
        if not CheckSourceLocation(Argument, Database::"Sales Line", SalesHeader."Document Type".AsInteger(), DocumentNo, LocationFilter) then
            exit(false);

        GetSourceDocOutbound.CreateFromSalesOrderHideDialog(SalesHeader);
        CreatedHeaderNo := FindHeaderForSource(Database::"Sales Line", SalesHeader."Document Type".AsInteger(), DocumentNo);
        exit(true);
    end;

    local procedure CreateFromTransferOrder(var Argument: Record "Message Argument ori"; DocumentNo: Code[20]; LocationFilter: Code[10]; var CreatedHeaderNo: Code[20]): Boolean
    var
        TransferHeader: Record "Transfer Header";
        Location: Record Location;
        GetSourceDocOutbound: Codeunit "Get Source Doc. Outbound";
        TransferNotReleasedErr: Label 'Transfer Order ''%1'' is not Released. Release it before creating a Warehouse Shipment.', Comment = '%1 = transfer order no., is-IS=Flutningspöntun ''%1'' er ekki útgefin. Gefðu hana út áður en þú stofnar vöruhúsaafhendingu.';
        LocationMismatchErr: Label 'Transfer Order ''%1'' ships from ''%2'' which does not match the requested locationCode ''%3''.', Comment = '%1 = transfer order no., %2 = source location, %3 = requested location, is-IS=Flutningspöntun ''%1'' er afhent úr ''%2'' sem samsvarar ekki umbeðnu locationCode ''%3''.';
        LocationNotRequireShipmentErr: Label 'Location ''%1'' (Transfer-from on Transfer Order ''%2'') does not require shipment routing — set ''Require Shipment'' on the Location card to enable warehouse shipments.', Comment = '%1 = location code, %2 = transfer order no., is-IS=Birgðageymsla ''%1'' (flutt frá á flutningspöntun ''%2'') krefst ekki afhendingar — veldu ''Krefjast afhendingar'' á birgðageymsluspjaldinu til að virkja vöruhúsaafhendingar.';
    begin
        if not TransferHeader.Get(DocumentNo) then begin
            Argument.RespondWithRecordNotFound(Database::"Transfer Header", DocumentNo, 'sourceDocuments.documentNo');
            exit(false);
        end;
        if TransferHeader.Status <> TransferHeader.Status::Released then begin
            Argument.RespondWithError(StrSubstNo(TransferNotReleasedErr, DocumentNo));
            exit(false);
        end;
        if (LocationFilter <> '') and (LocationFilter <> TransferHeader."Transfer-from Code") then begin
            Argument.RespondWithError(StrSubstNo(LocationMismatchErr, DocumentNo, TransferHeader."Transfer-from Code", LocationFilter));
            exit(false);
        end;
        if TransferHeader."Transfer-from Code" <> '' then begin
            Location.Get(TransferHeader."Transfer-from Code");
            if not Location."Require Shipment" then begin
                Argument.RespondWithError(StrSubstNo(LocationNotRequireShipmentErr, Location.Code, DocumentNo));
                exit(false);
            end;
        end;

        GetSourceDocOutbound.CreateFromOutbndTransferOrderHideDialog(TransferHeader);
        CreatedHeaderNo := FindHeaderForSource(Database::"Transfer Line", 0, DocumentNo);
        exit(true);
    end;

    local procedure CreateFromServiceOrder(var Argument: Record "Message Argument ori"; DocumentNo: Code[20]; LocationFilter: Code[10]; var CreatedHeaderNo: Code[20]): Boolean
    var
        ServiceHeader: Record "Service Header";
        Location: Record Location;
        ServiceSource: Codeunit "Whse Service Source ori";
        GetServiceSource: Codeunit "Serv. Get Source Doc. Outbound";
        NotReleasedLbl: Label 'Service Order %1 is not Released to Ship.', Comment = '%1 = service order no., is-IS=Þjónustupöntun %1 er ekki útgefin til afhendingar.';
        ReleaseNextStepLbl: Label 'Release the service order to ship in Business Central and send the request again.', Comment = 'is-IS=Gefðu þjónustupöntunina út til afhendingar í Business Central og sendu beiðnina aftur.';
        LocationLbl: Label 'Service Order %1 does not use the requested shipment location.', Comment = '%1 = service order no., is-IS=Þjónustupöntun %1 notar ekki umbeðna afhendingarstaðsetningu.';
        LocationNextStepLbl: Label 'Use the service order location and enable Require Shipment on its Location card.', Comment = 'is-IS=Notaðu staðsetningu þjónustupöntunarinnar og virkjaðu Krefjast afhendingar á birgðageymsluspjaldinu.';
    begin
        if not ServiceSource.CheckAvailable(Argument, 'sourceDocuments.sourceType', 'ServiceOrder') then begin
            Argument.RespondWithCollectedErrors("Bifrost Error Code ori"::PreconditionFailed, ServiceSource.UnavailableText());
            exit(false);
        end;
        if not ServiceHeader.Get(ServiceHeader."Document Type"::Order, DocumentNo) then begin
            Argument.RespondWithRecordNotFound(Database::"Service Header", DocumentNo, 'sourceDocuments.documentNo');
            exit(false);
        end;
        if ServiceHeader."Release Status" <> ServiceHeader."Release Status"::"Released to Ship" then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NotReleasedLbl, DocumentNo), 'sourceDocuments.documentNo', DocumentNo, '', ReleaseNextStepLbl);
            exit(false);
        end;
        if (LocationFilter <> '') and (LocationFilter <> ServiceHeader."Location Code") then begin
            Argument.RespondWithError("Bifrost Error Code ori"::ConflictingIdentifiers, StrSubstNo(LocationLbl, DocumentNo), 'locationCode', LocationFilter, ServiceHeader."Location Code", LocationNextStepLbl);
            exit(false);
        end;
        if ServiceHeader."Location Code" <> '' then begin
            Location.Get(ServiceHeader."Location Code");
            if not Location."Require Shipment" then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(LocationLbl, DocumentNo), 'locationCode', Location.Code, '', LocationNextStepLbl);
                exit(false);
            end;
        end;
        GetServiceSource.CreateFromServiceOrderHideDialog(ServiceHeader);
        CreatedHeaderNo := FindHeaderForSource(Database::"Service Line", ServiceHeader."Document Type".AsInteger(), DocumentNo);
        exit(true);
    end;

    local procedure FindHeaderForSource(SourceTableNo: Integer; SourceSubtype: Integer; SourceDocumentNo: Code[20]): Code[20]
    var
        WhseShipmentLine: Record "Warehouse Shipment Line";
    begin
        WhseShipmentLine.SetRange("Source Type", SourceTableNo);
        if SourceTableNo in [Database::"Sales Line", Database::"Service Line"] then
            WhseShipmentLine.SetRange("Source Subtype", SourceSubtype);
        WhseShipmentLine.SetRange("Source No.", SourceDocumentNo);
        if not WhseShipmentLine.FindLast() then
            exit('');
        exit(WhseShipmentLine."No.");
    end;

    local procedure CheckSourceLocation(var Argument: Record "Message Argument ori"; SourceTableNo: Integer; SourceSubtype: Integer; DocumentNo: Code[20]; LocationFilter: Code[10]): Boolean
    var
        WarehouseRequest: Record "Warehouse Request";
        GetSourceDocuments: Codeunit "Get Source Doc. Outbound";
        LocationMismatchErr: Label 'Source document ''%1'' has warehouse requests at location ''%2'' which does not match the requested locationCode ''%3''.', Comment = '%1 = source document no., %2 = warehouse request location, %3 = requested location, is-IS=Upprunaskjal ''%1'' er með vöruhúsabeiðnir í birgðageymslu ''%2'' sem samsvarar ekki umbeðnu locationCode ''%3''.';
    begin
        if LocationFilter = '' then
            exit(true);

        WarehouseRequest.SetRange(Type, WarehouseRequest.Type::Outbound);
        WarehouseRequest.SetSourceFilter(SourceTableNo, SourceSubtype, DocumentNo);
        WarehouseRequest.SetRange("Document Status", WarehouseRequest."Document Status"::Released);
        WarehouseRequest.SetRange("Completely Handled", false);
        GetSourceDocuments.GetRequireShipRqst(WarehouseRequest);
        if WarehouseRequest.FindSet() then
            repeat
                if WarehouseRequest."Location Code" <> LocationFilter then begin
                    Argument.RespondWithError(StrSubstNo(LocationMismatchErr, DocumentNo, WarehouseRequest."Location Code", LocationFilter));
                    exit(false);
                end;
            until WarehouseRequest.Next() = 0;
        exit(true);
    end;

    local procedure CountLines(HeaderNo: Code[20]): Integer
    var
        WhseShipmentLine: Record "Warehouse Shipment Line";
    begin
        WhseShipmentLine.SetRange("No.", HeaderNo);
        exit(WhseShipmentLine.Count());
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

    local procedure ReadCode10(JObject: JsonObject; PropertyName: Text): Code[10]
    begin
        exit(CopyStr(UpperCase(ReadString(JObject, PropertyName)), 1, 10));
    end;

    local procedure ReadCode50(JObject: JsonObject; PropertyName: Text): Code[50]
    begin
        exit(CopyStr(UpperCase(ReadString(JObject, PropertyName)), 1, 50));
    end;

    local procedure ReadCode20Direct(JObject: JsonObject; PropertyName: Text): Code[20]
    begin
        exit(CopyStr(ReadString(JObject, PropertyName), 1, 20));
    end;
}
