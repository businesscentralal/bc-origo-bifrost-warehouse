namespace Origo.Bifrost.Warehouse;

/// <summary>
/// Implementation of the Warehouse.Receipt.Create message type.
/// Creates one Warehouse Receipt per source document supplied (Sales Return Order, Purchase Order,
/// or Inbound Transfer Order) by delegating to BC's Get Source Doc. Inbound (codeunit 5751).
/// Each source produces its own Warehouse Receipt Header (BC standard behaviour). Optional
/// `assignedUserId` and `postingDate` are applied to each created header after creation.
/// </summary>

using Microsoft.Inventory.Location;
using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Request;

using Origo.Bifrost;

codeunit 10078409 "Whse Receipt Create Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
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
        WriteTables.Add(Database::"Warehouse Receipt Header");
        WriteTables.Add(Database::"Warehouse Receipt Line");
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
        exit(Database::"Warehouse Receipt Header");
    end;

    procedure GetDescription() Description: Text[250]
    var
        DescriptionLbl: Label 'Creates Warehouse Receipt(s) from one or more released source documents (Sales Return Order, Purchase Order, Inbound Transfer Order).', Comment = 'is-IS=Stofnar vöruhúsamóttökur úr einu eða fleiri útgefnum upprunaskjölum (vöruskilapöntun, innkaupapöntun, innleiðar-millifærslupöntun). Leitarorð: vöruhúsamóttaka, stofna móttöku, von á vörum, undirbúa móttöku, innmóttaka, vörur á leiðinni.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'warehouse receipt, create receipt, expect goods, prepare to receive, inbound receipt, goods arriving', Comment = 'is-IS=vöruhúsamóttaka, stofna móttöku, von á vörum, undirbúa móttöku, innmóttaka, vörur á leiðinni';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Creates inbound warehouse receipts from released sales return, purchase, or transfer orders; use Warehouse.Receipt.Post to receive one.', Comment = 'is-IS=Stofnar innleiðarmóttökur úr útgefnum söluskila-, innkaupa- eða millifærslupöntunum; notaðu Warehouse.Receipt.Post til að móttaka.';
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
        Target.Add(ContractMgt.TargetEntry('data.sourceDocuments[].documentNo', 'document no.', 'The released Sales Return Order, Purchase Order or inbound Transfer Order from which a Warehouse Receipt is created.'));
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        SourceChildren: JsonArray;
        SourceParameter: JsonObject;
        LocationCheckLbl: Label 'Optional check of all routed warehouse request locations for sales and purchase documents; transfer orders use the header. It does not override or filter source lines.', Comment = 'is-IS=Valfrjáls athugun á birgðageymslum vöruhúsabeiðna fyrir sölu- og innkaupaskjöl; millifærslupantanir nota hausinn. Upprunalínum er hvorki breytt né síað.';
    begin
        SourceChildren.Add(ContractMgt.Parameter('sourceType', 'string', true, 'Kind of source document: SalesReturnOrder, PurchaseOrder or TransferOrder. Not case sensitive.'));
        SourceChildren.Add(ContractMgt.Parameter('documentNo', 'string', true, 'No. of the released source document, at most 20 characters.'));
        SourceParameter := ContractMgt.Parameter('sourceDocuments', 'array', true, 'One or more source documents. Each child has sourceType (SalesReturnOrder, PurchaseOrder or TransferOrder) and documentNo.');
        SourceParameter.Add('children', SourceChildren);
        Parameters.Add(SourceParameter);
        Parameters.Add(ContractMgt.Parameter('locationCode', 'string', false, LocationCheckLbl));
        Parameters.Add(ContractMgt.Parameter('assignedUserId', 'string', false, 'User assigned to each created Warehouse Receipt Header.'));
        Parameters.Add(ContractMgt.Parameter('postingDate', 'string', false, 'Posting date applied to each created Warehouse Receipt Header.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('noOfReceipts', 'integer', 'Number of entries in receipts. An entry with alreadyExisted true was not created by this call.'));
        Fields.Add(ContractMgt.ResponseField('receipts', 'array', 'One Warehouse Receipt summary per source with recordSystemId, no, locationCode, assignedUserId, sourceType, sourceDocumentNo, linesCreated and alreadyExisted (boolean, always present: true when the receipt held lines for the source before this call and nothing was created).'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Context: Codeunit "Whse Write Context ori";
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.AddNextStepError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot create a warehouse receipt: write permission on warehouse receipt headers and lines is missing.', Parts.HelpRightsNextStep());
        Parts.AddSourceDocumentErrors(Errors, 'SalesReturnOrder, PurchaseOrder, TransferOrder', false);
        Parts.AddComplexValueErrors(Errors, 'locationCode or assignedUserId', '');
        Parts.AddDateErrors(Errors, 'postingDate', Context.IsoDateNextStep());
        Parts.AddAssignedUserErrors(Errors, 'receipt');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.WriteEffect(Effect, 'Creates Warehouse Receipt Header and Line records and applies requested header fields. Business Central commits after each receipt header it creates, so the receipts are not rolled back with the caller''s transaction.', 'BIFROST Full ori', false);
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
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Receipt.Post', 'Use it after creation to receive the Warehouse Receipt.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Putaway.Create', 'Use it after posting when the received goods require put-away.'));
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
            'Create a receipt from released purchase order 106001',
            '{"sourceDocuments":[{"sourceType":"PurchaseOrder","documentNo":"106001"}]}',
            '{"status":"Success","noOfReceipts":1,"receipts":[{"recordSystemId":"6f1c1d2e-0000-0000-0000-000000000011","no":"RE000001","locationCode":"WHITE","assignedUserId":"","sourceType":"PurchaseOrder","sourceDocumentNo":"106001","linesCreated":2,"alreadyExisted":false}]}'));
        Examples.Add(ContractMgt.Example(
            'Create a receipt for a transfer order and assign it to a user',
            '{"sourceDocuments":[{"sourceType":"TransferOrder","documentNo":"TO000001"}],"assignedUserId":"JSMITH","postingDate":"2026-10-21"}',
            '{"status":"Success","noOfReceipts":1,"receipts":[{"recordSystemId":"6f1c1d2e-0000-0000-0000-000000000012","no":"RE000002","locationCode":"WHITE","assignedUserId":"JSMITH","sourceType":"TransferOrder","sourceDocumentNo":"TO000001","linesCreated":1,"alreadyExisted":false}]}'));
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Irreversibly creates one Warehouse Receipt for each released Sales Return Order, Purchase Order or inbound Transfer Order supplied in sourceDocuments (Business Central commits each new receipt).';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        LocationNoteLbl: Label 'For sales and purchase documents, locationCode checks all pending routed warehouse requests, not the header location; mixed locations are refused before creation. It never moves or filters source lines. Transfer orders use their source header location. ', Comment = 'is-IS=Fyrir sölu- og innkaupaskjöl athugar locationCode allar óafgreiddar vöruhúsabeiðnir sem krefjast vöruhúsameðhöndlunar, ekki birgðageymslu haussins; mismunandi birgðageymslum er hafnað áður en skjal er stofnað. Upprunalínum er hvorki breytt né síað. Millifærslupantanir nota birgðageymslu haussins. ';
    begin
        Notes := 'One Warehouse Receipt is created per source document, in the order listed, and Business Central commits as it goes: if a later source is refused, the receipts already created for earlier sources stay. ' +
            'Every entry of sourceDocuments is checked for its values and sourceType before the first document is created. ' +
            'Each source must exist and be Released, and its warehouse request locations (the Transfer-to location for a transfer order) must have Require Receive set. ' +
            LocationNoteLbl +
            'sourceType accepts SalesReturnOrder, PurchaseOrder and TransferOrder only, not case sensitive; a sales order or purchase return order is refused. ' +
            'assignedUserId and postingDate are applied to each header after it is created, so a user that does not exist or a date Business Central refuses leaves the receipt created without that value. postingDate must be an ISO date (YYYY-MM-DD). ' +
            'If no receipt lines exist for a source afterwards (no lines left to receive, or put-away already started) the call is refused. linesCreated counts every line on the receipt that is reported for the source. ' +
            'Repeating the call creates nothing for a source that is already on an open receipt: the entry answers that receipt with alreadyExisted true and status Success, and assignedUserId and postingDate are still written to it. ' +
            'When Business Central creates another receipt for the remaining lines, the entry answers the new one with alreadyExisted false. The flag is set per entry. ' +
            'The receipt is only created here: use Warehouse.Receipt.Post to receive it and Warehouse.Putaway.Create for the put-away.';
        exit(true);
    end;

    procedure GetMessageDirection() MessageDirection: Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        WhseReceiptHeader: Record "Warehouse Receipt Header";
        RequestValueReader: Codeunit "Request Value Reader ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Context: Codeunit "Whse Write Context ori";
        Values: Codeunit "Whse Msg Values ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        SourcesArray: JsonArray;
        ResultArray: JsonArray;
        LocationFilter: Code[10];
        AssignedUserIdValue: Code[50];
        PostingDateValue: Date;
        HasAssignedUserId: Boolean;
        HasPostingDate: Boolean;
        I: Integer;
        FieldWriteRestrictedErr: Label 'Field %1 is restricted for write on table %2.', Comment = '%1 = field caption, %2 = table caption, is-IS=Ekki er heimilt að skrifa í reitinn %1 í töflunni %2.';
        DeniedLbl: Label 'You do not have permission to create a warehouse receipt.', Comment = 'is-IS=Þú hefur ekki heimild til að stofna vöruhúsamóttöku.';
    begin
        if not IsEnabled() then begin
            RespondDenied(Argument, DeniedLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        RequestJson := Argument.GetRequestJson();

        if not Values.ReadSourceDocuments(RequestJson, Argument, 'SalesReturnOrder, PurchaseOrder, TransferOrder', SourcesArray) then
            exit;

        // These types answer the first problem they find.
        Context.RefuseComplexText(RequestJson, 'locationCode', Argument);
        if Context.RespondCollectedErrors(Argument) then
            exit;
        Context.RefuseComplexText(RequestJson, 'assignedUserId', Argument);
        if Context.RespondCollectedErrors(Argument) then
            exit;

        // Optional locationCode — used only to validate sources match (no override on the header).
        LocationFilter := ReadCode10(RequestJson, 'locationCode');
        if LocationFilter <> '' then
            if RequestValueReader.IsFieldWriteRestricted(Database::"Warehouse Receipt Header", WhseReceiptHeader.FieldNo("Location Code")) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, StrSubstNo(FieldWriteRestrictedErr, WhseReceiptHeader.FieldCaption("Location Code"), WhseReceiptHeader.TableCaption()), 'locationCode', '', '', Parts.ClosedFieldNextStep());
                exit;
            end;

        // Optional header overrides
        AssignedUserIdValue := ReadCode50(RequestJson, 'assignedUserId');
        HasAssignedUserId := AssignedUserIdValue <> '';
        if not RequestValueReader.TryReadDate(Argument, RequestJson, 'postingDate', false, PostingDateValue) then
            exit;
        HasPostingDate := PostingDateValue <> 0D;

        // Business Central commits what it creates, so the user is checked at every location of every source first (#241).
        if HasAssignedUserId then
            for I := 0 to SourcesArray.Count() - 1 do
                if not CheckAssignedUser(Argument, SourcesArray, I, AssignedUserIdValue) then
                    exit;

        // Process each source
        for I := 0 to SourcesArray.Count() - 1 do
            if not ProcessSource(Argument, SourcesArray, I, LocationFilter, AssignedUserIdValue, HasAssignedUserId, PostingDateValue, HasPostingDate, ResultArray) then
                exit;

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('noOfReceipts', ResultArray.Count());
        ResponseJson.Add('receipts', ResultArray);

        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure CheckAssignedUser(var Argument: Record "Message Argument ori"; SourcesArray: JsonArray; Index: Integer; AssignedUserIdValue: Code[50]): Boolean
    var
        AssignedUser: Codeunit "Whse Assigned User ori";
        SourceToken: JsonToken;
        SourceObject: JsonObject;
    begin
        SourcesArray.Get(Index, SourceToken);
        SourceObject := SourceToken.AsObject();
        exit(AssignedUser.CheckSource(Argument, AssignedUserIdValue, true, ReadString(SourceObject, 'sourceType'), ReadCode20Direct(SourceObject, 'documentNo')));
    end;

    local procedure ProcessSource(var Argument: Record "Message Argument ori"; SourcesArray: JsonArray; Index: Integer; LocationFilter: Code[10]; AssignedUserIdValue: Code[50]; HasAssignedUserId: Boolean; PostingDateValue: Date; HasPostingDate: Boolean; var ResultArray: JsonArray): Boolean
    var
        WhseReceiptHeader: Record "Warehouse Receipt Header";
        Parts: Codeunit "Whse Contract Parts ori";
        Values: Codeunit "Whse Msg Values ori";
        SourceToken: JsonToken;
        SourceObject: JsonObject;
        SourceType: Text;
        DocumentNo: Code[20];
        CreatedHeaderNo: Code[20];
        ReceiptJson: JsonObject;
        DocumentParameter: Text;
        AlreadyExisted: Boolean;
        NoReceiptCreatedErr: Label 'No Warehouse Receipt was created for %1 ''%2'' — already on an open receipt, no lines remain to receive, or put-away already started.', Comment = '%1 = sourceType, %2 = documentNo, is-IS=Engin vöruhúsamóttaka var stofnuð fyrir %1 ''%2'' — skjalið er þegar í opinni móttöku, engar línur eru eftir til móttöku eða frágangur er þegar hafinn.';
    begin
        SourcesArray.Get(Index, SourceToken);
        SourceObject := SourceToken.AsObject();
        SourceType := ReadString(SourceObject, 'sourceType');
        DocumentNo := ReadCode20Direct(SourceObject, 'documentNo');
        DocumentParameter := Values.LineParameter('sourceDocuments', Index, 'documentNo');

        case UpperCase(SourceType) of
            'SALESRETURNORDER':
                if not CreateFromSalesReturnOrder(Argument, DocumentNo, DocumentParameter, LocationFilter, CreatedHeaderNo, AlreadyExisted) then
                    exit(false);
            'PURCHASEORDER':
                if not CreateFromPurchaseOrder(Argument, DocumentNo, DocumentParameter, LocationFilter, CreatedHeaderNo, AlreadyExisted) then
                    exit(false);
            'TRANSFERORDER':
                if not CreateFromTransferOrder(Argument, DocumentNo, DocumentParameter, LocationFilter, CreatedHeaderNo, AlreadyExisted) then
                    exit(false);
        end;

        if CreatedHeaderNo = '' then begin
            if RefusedForLocation(Argument, UpperCase(SourceType), DocumentNo, DocumentParameter, SourceType) then
                exit(false);
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoReceiptCreatedErr, SourceType, DocumentNo), DocumentParameter, DocumentNo, '', Parts.NothingToReceiveNextStep());
            exit(false);
        end;

        WhseReceiptHeader.Get(CreatedHeaderNo);
        if HasAssignedUserId then begin
            WhseReceiptHeader.Validate("Assigned User ID", AssignedUserIdValue);
            WhseReceiptHeader.Modify(true);
        end;
        if HasPostingDate then begin
            WhseReceiptHeader.Validate("Posting Date", PostingDateValue);
            WhseReceiptHeader.Modify(true);
        end;

        ReceiptJson.Add('recordSystemId', Format(WhseReceiptHeader.SystemId, 0, 4));
        ReceiptJson.Add('no', WhseReceiptHeader."No.");
        ReceiptJson.Add('locationCode', WhseReceiptHeader."Location Code");
        ReceiptJson.Add('assignedUserId', WhseReceiptHeader."Assigned User ID");
        ReceiptJson.Add('sourceType', SourceType);
        ReceiptJson.Add('sourceDocumentNo', DocumentNo);
        ReceiptJson.Add('linesCreated', CountLines(WhseReceiptHeader."No."));
        ReceiptJson.Add('alreadyExisted', AlreadyExisted);
        ResultArray.Add(ReceiptJson);
        exit(true);
    end;

    local procedure CreateFromSalesReturnOrder(var Argument: Record "Message Argument ori"; DocumentNo: Code[20]; DocumentParameter: Text; LocationFilter: Code[10]; var CreatedHeaderNo: Code[20]; var AlreadyExisted: Boolean): Boolean
    var
        SalesHeader: Record "Sales Header";
        GetSourceDocInbound: Codeunit "Get Source Doc. Inbound";
        Parts: Codeunit "Whse Contract Parts ori";
        SalesNotReleasedErr: Label 'Sales Return Order ''%1'' is not Released. Release it before creating a Warehouse Receipt.', Comment = '%1 = sales return order no., is-IS=Söluskilapöntun ''%1'' er ekki útgefin. Gefðu hana út áður en þú stofnar vöruhúsamóttöku.';
        ExistingNos: List of [Code[20]];
    begin
        if not SalesHeader.Get(SalesHeader."Document Type"::"Return Order", DocumentNo) then begin
            Argument.RespondWithRecordNotFound(Database::"Sales Header", DocumentNo, DocumentParameter);
            exit(false);
        end;
        if SalesHeader.Status <> SalesHeader.Status::Released then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(SalesNotReleasedErr, DocumentNo), DocumentParameter, DocumentNo, '', Parts.ReleaseSourceNextStep());
            exit(false);
        end;
        if not CheckSourceLocation(Argument, Database::"Sales Line", SalesHeader."Document Type".AsInteger(), DocumentNo, LocationFilter) then
            exit(false);

        ExistingNos := FindHeadersForSource(Database::"Sales Line", SalesHeader."Document Type".AsInteger(), DocumentNo);
        GetSourceDocInbound.CreateFromSalesReturnOrderHideDialog(SalesHeader);
        CreatedHeaderNo := SelectHeader(ExistingNos, FindHeadersForSource(Database::"Sales Line", SalesHeader."Document Type".AsInteger(), DocumentNo), AlreadyExisted);
        exit(true);
    end;

    local procedure CreateFromPurchaseOrder(var Argument: Record "Message Argument ori"; DocumentNo: Code[20]; DocumentParameter: Text; LocationFilter: Code[10]; var CreatedHeaderNo: Code[20]; var AlreadyExisted: Boolean): Boolean
    var
        PurchaseHeader: Record "Purchase Header";
        GetSourceDocInbound: Codeunit "Get Source Doc. Inbound";
        Parts: Codeunit "Whse Contract Parts ori";
        PurchNotReleasedErr: Label 'Purchase Order ''%1'' is not Released. Release it before creating a Warehouse Receipt.', Comment = '%1 = purchase order no., is-IS=Innkaupapöntun ''%1'' er ekki útgefin. Gefðu hana út áður en þú stofnar vöruhúsamóttöku.';
        ExistingNos: List of [Code[20]];
    begin
        if not PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, DocumentNo) then begin
            Argument.RespondWithRecordNotFound(Database::"Purchase Header", DocumentNo, DocumentParameter);
            exit(false);
        end;
        if PurchaseHeader.Status <> PurchaseHeader.Status::Released then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(PurchNotReleasedErr, DocumentNo), DocumentParameter, DocumentNo, '', Parts.ReleaseSourceNextStep());
            exit(false);
        end;
        if not CheckSourceLocation(Argument, Database::"Purchase Line", PurchaseHeader."Document Type".AsInteger(), DocumentNo, LocationFilter) then
            exit(false);

        ExistingNos := FindHeadersForSource(Database::"Purchase Line", PurchaseHeader."Document Type".AsInteger(), DocumentNo);
        GetSourceDocInbound.CreateFromPurchOrderHideDialog(PurchaseHeader);
        CreatedHeaderNo := SelectHeader(ExistingNos, FindHeadersForSource(Database::"Purchase Line", PurchaseHeader."Document Type".AsInteger(), DocumentNo), AlreadyExisted);
        exit(true);
    end;

    local procedure CreateFromTransferOrder(var Argument: Record "Message Argument ori"; DocumentNo: Code[20]; DocumentParameter: Text; LocationFilter: Code[10]; var CreatedHeaderNo: Code[20]; var AlreadyExisted: Boolean): Boolean
    var
        TransferHeader: Record "Transfer Header";
        Location: Record Location;
        GetSourceDocInbound: Codeunit "Get Source Doc. Inbound";
        Parts: Codeunit "Whse Contract Parts ori";
        TransferNotReleasedErr: Label 'Transfer Order ''%1'' is not Released. Release it before creating a Warehouse Receipt.', Comment = '%1 = transfer order no., is-IS=Flutningspöntun ''%1'' er ekki útgefin. Gefðu hana út áður en þú stofnar vöruhúsamóttöku.';
        LocationMismatchErr: Label 'Transfer Order ''%1'' receives at ''%2'' which does not match the requested locationCode ''%3''.', Comment = '%1 = transfer order no., %2 = transfer-to location, %3 = requested location, is-IS=Flutningspöntun ''%1'' er móttekin í ''%2'' sem samsvarar ekki umbeðnu locationCode ''%3''.';
        LocationNotRequireReceiveErr: Label 'Location ''%1'' (Transfer-to on Transfer Order ''%2'') does not require receipt routing — set ''Require Receive'' on the Location card to enable warehouse receipts.', Comment = '%1 = location code, %2 = transfer order no., is-IS=Birgðageymsla ''%1'' (flutt til á flutningspöntun ''%2'') krefst ekki móttöku — veldu ''Krefjast móttöku'' á birgðageymsluspjaldinu til að virkja vöruhúsamóttökur.';
        ExistingNos: List of [Code[20]];
    begin
        if not TransferHeader.Get(DocumentNo) then begin
            Argument.RespondWithRecordNotFound(Database::"Transfer Header", DocumentNo, DocumentParameter);
            exit(false);
        end;
        if TransferHeader.Status <> TransferHeader.Status::Released then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(TransferNotReleasedErr, DocumentNo), DocumentParameter, DocumentNo, '', Parts.ReleaseSourceNextStep());
            exit(false);
        end;
        if (LocationFilter <> '') and (LocationFilter <> TransferHeader."Transfer-to Code") then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(LocationMismatchErr, DocumentNo, TransferHeader."Transfer-to Code", LocationFilter), 'locationCode', LocationFilter, TransferHeader."Transfer-to Code", Parts.SourceLocationNextStep());
            exit(false);
        end;
        if TransferHeader."Transfer-to Code" <> '' then begin
            Location.Get(TransferHeader."Transfer-to Code");
            if not Location."Require Receive" then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(LocationNotRequireReceiveErr, Location.Code, DocumentNo), DocumentParameter, DocumentNo, '', Parts.RequireReceiveNextStep());
                exit(false);
            end;
        end;

        ExistingNos := FindHeadersForSource(Database::"Transfer Line", 1, DocumentNo);
        GetSourceDocInbound.CreateFromInbndTransferOrderHideDialog(TransferHeader);
        CreatedHeaderNo := SelectHeader(ExistingNos, FindHeadersForSource(Database::"Transfer Line", 1, DocumentNo), AlreadyExisted);
        exit(true);
    end;

    /// <summary>
    /// Returns the numbers of the Warehouse Receipts that hold lines for the source document, in line order.
    /// The subtype filter pins sales and service (or transfer) lines to the right document type.
    /// </summary>
    local procedure FindHeadersForSource(SourceTableNo: Integer; SourceSubtype: Integer; SourceDocumentNo: Code[20]) HeaderNos: List of [Code[20]]
    var
        WhseReceiptLine: Record "Warehouse Receipt Line";
    begin
        WhseReceiptLine.SetRange("Source Type", SourceTableNo);
        if SourceTableNo in [Database::"Sales Line", Database::"Purchase Line", Database::"Transfer Line"] then
            WhseReceiptLine.SetRange("Source Subtype", SourceSubtype);
        WhseReceiptLine.SetRange("Source No.", SourceDocumentNo);
        if WhseReceiptLine.FindSet() then
            repeat
                if not HeaderNos.Contains(WhseReceiptLine."No.") then
                    HeaderNos.Add(WhseReceiptLine."No.");
            until WhseReceiptLine.Next() = 0;
    end;

    /// <summary>
    /// Picks the document to answer with: one that was not there before the call, or else the last existing one (#180).
    /// Returns an empty number when no document holds lines for the source.
    /// </summary>
    local procedure SelectHeader(ExistingNos: List of [Code[20]]; CurrentNos: List of [Code[20]]; var AlreadyExisted: Boolean) HeaderNo: Code[20]
    var
        CurrentNo: Code[20];
    begin
        AlreadyExisted := false;
        foreach CurrentNo in CurrentNos do
            if not ExistingNos.Contains(CurrentNo) then
                HeaderNo := CurrentNo;
        if HeaderNo <> '' then
            exit;
        if CurrentNos.Count() = 0 then
            exit;
        AlreadyExisted := true;
        CurrentNos.Get(CurrentNos.Count(), HeaderNo);
    end;

    local procedure CheckSourceLocation(var Argument: Record "Message Argument ori"; SourceTableNo: Integer; SourceSubtype: Integer; DocumentNo: Code[20]; LocationFilter: Code[10]): Boolean
    var
        WarehouseRequest: Record "Warehouse Request";
        GetSourceDocuments: Codeunit "Get Source Doc. Inbound";
        Parts: Codeunit "Whse Contract Parts ori";
        LocationMismatchErr: Label 'Source document ''%1'' has warehouse requests at location ''%2'' which does not match the requested locationCode ''%3''.', Comment = '%1 = source document no., %2 = warehouse request location, %3 = requested location, is-IS=Upprunaskjal ''%1'' er með vöruhúsabeiðnir í birgðageymslu ''%2'' sem samsvarar ekki umbeðnu locationCode ''%3''.';
    begin
        if LocationFilter = '' then
            exit(true);

        WarehouseRequest.SetRange(Type, WarehouseRequest.Type::Inbound);
        WarehouseRequest.SetSourceFilter(SourceTableNo, SourceSubtype, DocumentNo);
        WarehouseRequest.SetRange("Document Status", WarehouseRequest."Document Status"::Released);
        WarehouseRequest.SetRange("Completely Handled", false);
        GetSourceDocuments.GetRequireReceiveRqst(WarehouseRequest);
        if WarehouseRequest.FindSet() then
            repeat
                if WarehouseRequest."Location Code" <> LocationFilter then begin
                    Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(LocationMismatchErr, DocumentNo, WarehouseRequest."Location Code", LocationFilter), 'locationCode', LocationFilter, WarehouseRequest."Location Code", Parts.SourceLocationNextStep());
                    exit(false);
                end;
            until WarehouseRequest.Next() = 0;
        exit(true);
    end;

    local procedure RefusedForLocation(var Argument: Record "Message Argument ori"; SourceKind: Text; DocumentNo: Code[20]; DocumentParameter: Text; SourceType: Text): Boolean
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        case SourceKind of
            'SALESRETURNORDER':
                exit(Parts.RefuseLocationWithoutHandling(Argument, false, Database::"Sales Line", SalesHeader."Document Type"::"Return Order".AsInteger(), DocumentNo, DocumentParameter, SourceType));
            'PURCHASEORDER':
                exit(Parts.RefuseLocationWithoutHandling(Argument, false, Database::"Purchase Line", PurchaseHeader."Document Type"::Order.AsInteger(), DocumentNo, DocumentParameter, SourceType));
        end;
        exit(false);
    end;

    local procedure CountLines(HeaderNo: Code[20]): Integer
    var
        WhseReceiptLine: Record "Warehouse Receipt Line";
    begin
        WhseReceiptLine.SetRange("No.", HeaderNo);
        exit(WhseReceiptLine.Count());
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
