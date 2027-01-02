namespace Origo.Bifrost.Warehouse;

using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using System.Globalization;
using System.Reflection;
using System.Text;
using System.Utilities;
using Origo.Bifrost;

/// <summary>
/// Implements Warehouse.Document.Print: renders a warehouse pick, put-away, movement, receipt or shipment
/// (or a posted receipt or shipment) as PDF through the report Business Central's warehouse report selection names.
/// Nothing is saved: the render is rolled back, so No. Printed stays as it was.
/// </summary>
codeunit 10078472 "Whse Document Print Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;

    /// <summary>Returns whether the caller can read the warehouse report selection.</summary>
    /// <returns>True when the caller can read Report Selection Warehouse.</returns>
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
        Clear(WriteTables);
        ReadTables.Add(Database::"Report Selection Warehouse");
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
    /// <returns>The warehouse report selection table.</returns>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Report Selection Warehouse");
    end;

    /// <summary>Returns a short description of Warehouse.Document.Print.</summary>
    /// <returns>Description of this message type.</returns>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Prints a warehouse pick, put-away, movement, receipt or shipment as a PDF, like the paper list Business Central prints.', Comment = 'is-IS=Prentar tínslulista, frágangslista, tilfærslulista, móttöku eða afhendingu í vöruhúsi sem PDF, eins og pappírslistann sem Business Central prentar. Leitarorð: prenta vöruhúsaskjal, PDF tínslulisti, PDF móttaka, PDF afhending.';
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search keywords for this message type.</summary>
    /// <returns>Comma-separated keywords.</returns>
    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'print warehouse document, pdf, picking list, put-away list, movement list, warehouse receipt, warehouse shipment, posted receipt, posted shipment', Comment = 'is-IS=prenta vöruhúsaskjal, pdf, tínslulisti, frágangslisti, tilfærslulisti, vöruhúsamóttaka, vöruhúsaafhending, bókuð móttaka, bókuð afhending';
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Returns the selection description shown before the caller runs the type.</summary>
    /// <returns>Selection description.</returns>
    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Read-only. Renders one warehouse document as PDF and returns it as base64, or as a staged file with output staged. Nothing else is saved.', Comment = 'is-IS=Lesaðgangur. Býr til PDF af einu vöruhúsaskjali og skilar því sem base64, eða sem vistaðri skrá með output staged. Engu öðru er vistað.';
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
        Forms.Add('document no.');
        Forms.Add('systemId');
        Envelope := Parts.RecordEnvelope(Forms, 'Optional document number or SystemId of the document to print. All supplied identifiers must refer to the same document.', true);
        exit(true);
    end;

    /// <summary>Returns the target chapter.</summary>
    /// <param name="Target">Receives the target entries.</param>
    /// <returns>True when a target is declared.</returns>
    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'document no.', 'The number of the document to print.'));
        Target.Add(ContractMgt.TargetEntry('data.documentNo', 'document no.', 'The number of the document to print.'));
        Target.Add(ContractMgt.TargetEntry('data.systemId', 'systemId', 'SystemId of the document.'));
        exit(true);
    end;

    /// <summary>Returns the parameter chapter.</summary>
    /// <param name="Parameters">Receives the parameters.</param>
    /// <returns>True when parameters are declared.</returns>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(ContractMgt.Parameter('documentType', 'string', true, 'pick, putAway, movement, inventoryPick, inventoryPutAway, inventoryMovement, receipt, shipment, postedReceipt or postedShipment.'));
        Parameters.Add(ContractMgt.Parameter('documentNo', 'string', false, 'Document number. Send documentNo or systemId.'));
        Parameters.Add(ContractMgt.Parameter('systemId', 'string', false, 'SystemId of the document.'));
        Parameters.Add(ContractMgt.Parameter('languageCode', 'string', false, 'Language code the report is rendered in. Defaults to the language of the call.'));
        Parameters.Add(ContractMgt.Parameter('output', 'string', false, 'inline or staged, not case-sensitive, no trimming. Default inline: the PDF is returned as contentBase64. staged: the PDF is stored as a new staged file of the caller and the answer carries stagingId, contentType, fileName and byteSize instead of contentBase64. Chain it with @N.stagingId, for example into Email.Draft.Set attachments.'));
        exit(true);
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
        Fields.Add(ContractMgt.ResponseField('documentType', 'string', 'The document type as sent.'));
        Fields.Add(ContractMgt.ResponseField('documentNo', 'string', 'The number of the printed document.'));
        Fields.Add(ContractMgt.ResponseField('reportId', 'integer', 'The report the warehouse report selection named.'));
        Fields.Add(ContractMgt.ResponseField('reportName', 'string', 'The caption of that report.'));
        Fields.Add(ContractMgt.ResponseField('fileName', 'string', 'A file name for the PDF.'));
        Fields.Add(ContractMgt.ResponseField('mimeType', 'string', 'Always application/pdf.'));
        Fields.Add(ContractMgt.ResponseField('contentBase64', 'string', 'output inline (default): the PDF, base64 encoded. Left out with output staged.'));
        Fields.Add(ContractMgt.ResponseField('sizeBytes', 'integer', 'Size of the PDF in bytes.'));
        Fields.Add(ContractMgt.ResponseField('staged', 'boolean', 'output staged: true.'));
        Fields.Add(ContractMgt.ResponseField('stagingId', 'string', 'output staged: the SystemId of the new staged file, a lowercase GUID without braces. Use @N.stagingId in the next playbook step.'));
        Fields.Add(ContractMgt.ResponseField('contentType', 'string', 'output staged: the stored content type, application/pdf.'));
        Fields.Add(ContractMgt.ResponseField('byteSize', 'integer', 'output staged: the size of the staged PDF in bytes.'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    /// <summary>Returns the error chapter.</summary>
    /// <param name="Errors">Receives the errors.</param>
    /// <returns>True when errors are declared.</returns>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Entry: JsonObject;
        OriginalLanguage: Integer;
        UnknownNextStep: Text;
        UnknownParameterNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        // Read before the language switch: the declared unknown-key next step is rendered in the caller's language.
        UnknownNextStep := UnknownParameterNextStepLbl;
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::MissingParameter, 'documentType is missing, or no document identifier was sent.', 'Send documentType and documentNo or systemId.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::InvalidParameter, 'documentType, languageCode or output is unknown. output must be inline or staged exactly (case-insensitive, no spaces).', 'Use one of the documentType values listed in the help, a language code from the Language list, and output inline or staged.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::RecordNotFound, 'The named document does not exist for that documentType.', 'Read the document first with Warehouse.Document.Get, Warehouse.Activity.Get or Warehouse.PostedDocument.Get.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::ConflictingIdentifiers, 'The supplied identifiers name different documents.', 'Send only identifiers for the same document.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::InvalidParameterFormat, 'A value has the wrong JSON type (output must be a string) or is not a valid identifier.', 'Send text for every parameter.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::UnknownParameter, 'The request contains a key this type does not accept.', UnknownNextStep);
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot read the document table or the warehouse report selection, or the report chosen for a pick, put-away or movement (also inventory) attempts to write the activity and the caller has no write access (insert, modify and delete) on Warehouse Activity Header.', 'Ask an administrator to give you a permission set with these rights. For a report that writes, choose a report that does not write, or get write access (insert, modify and delete) on Warehouse Activity Header from the user''s own Business Central warehouse role.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::PreconditionFailed, 'The warehouse report selection has no report for the document type, or the report failed to render. The message carries Business Central''s own text.', 'Set up the report in Warehouse Report Selections for that document type, or fix the cause named in the text, then send the request again.');
        AddDeclaredError(Errors, Entry, ContractMgt, "Bifrost Error Code ori"::MultipleErrors, 'More than one value failed validation.', 'Correct every listed value and send the request again.');
        Parts.AddLookupErrors(Errors, 'warehouse document', 'documentNo, systemId');
        Parts.AddRetryableError(Errors);
        GlobalLanguage(OriginalLanguage);
        exit(true);
    end;

    /// <summary>Returns the effect chapter.</summary>
    /// <param name="Effect">Receives the effect.</param>
    /// <returns>True when an effect is declared.</returns>
    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.ReadEffect(Effect, 'Renders the document as PDF. Nothing in Business Central changes and No. Printed stays as it was; output staged stores the PDF as a new staged file on each call.', 'BIFROST Read ori', false);
        exit(true);
    end;

    /// <summary>Returns the metering chapter.</summary>
    /// <param name="Metering">Receives the metering.</param>
    /// <returns>False. The type is chargeable at one unit per call.</returns>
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
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Document.Get', 'Find an open receipt or shipment to print.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Activity.Get', 'Find an open pick, put-away or movement to print.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.PostedDocument.Get', 'Find a posted receipt or shipment to print.'));
        exit(true);
    end;

    /// <summary>Returns the workflow chapter.</summary>
    /// <param name="Workflow">Receives the workflow.</param>
    /// <returns>True. The print follows a read of the document.</returns>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Activity.Get', 'Find the pick, put-away or movement.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Document.Print', 'Print it as PDF for the person on the floor; send output staged to get a stagingId instead of contentBase64.'));
        Workflow.Add('steps', Steps);
        Workflow.Add('text', 'To pass the PDF to a later step of a playbook, print with output staged and chain @N.stagingId (N = the step number of this print) into the next step, for example Data.Content.Convert. Other layouts than the one in the warehouse report selection are not offered here; when the Orchestrator app is installed its report-to-file operation can render any report.');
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
            'Print a pick as a staged file for a playbook (chain @N.stagingId)',
            '{"documentType":"pick","documentNo":"PI000001","output":"staged"}',
            '{"status":"Success","documentType":"pick","documentNo":"PI000001","reportId":5752,"reportName":"Picking List","fileName":"pick-PI000001.pdf","mimeType":"application/pdf","sizeBytes":24576,"staged":true,"stagingId":"<new stagingId>","contentType":"application/pdf","byteSize":24576}'));
        Examples.Add(ContractMgt.Example(
            'Print a pick',
            '{"documentType":"pick","documentNo":"PI000001"}',
            '{"status":"Success","documentType":"pick","documentNo":"PI000001","reportId":5752,"reportName":"Picking List","fileName":"pick-PI000001.pdf","mimeType":"application/pdf","contentBase64":"JVBERi0x...","sizeBytes":24576}'));
        exit(true);
    end;

    /// <summary>Returns the overview.</summary>
    /// <param name="Overview">Receives the overview.</param>
    /// <returns>True when an overview is declared.</returns>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Print one warehouse document as PDF: a pick, put-away or movement (warehouse or inventory), a warehouse receipt or shipment, or a posted receipt or shipment. The report is the first one in Business Central''s warehouse report selection for the document type. The PDF comes back as base64 (output inline, the default) or, with output staged, as a staged file whose stagingId the next step takes. No business data is saved.';
        exit(true);
    end;

    /// <summary>Returns the notes chapter.</summary>
    /// <param name="Notes">Receives the notes.</param>
    /// <returns>True. The notes list edge cases.</returns>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'documentType is required and ignores case. documentNo, systemId and subject must all identify the same document of that type. Registered activities are not printed. The standard pick, put-away and movement reports (also inventory) need no write access on Warehouse Activity Header. The user''s own Business Central role must allow reading the documents, the report selection and what the report reads, and running the report. Only a report chosen in Warehouse Report Selections that writes to the activity needs write access (insert, modify and delete); without it the answer is PermissionDenied. ' +
            'The report is the lowest Sequence row of the warehouse report selection for the document type; other layouts are not chosen. ' +
            'Printing does not count: the number of times printed on a pick, put-away or movement stays as it was, and changes the report makes are not kept. ' +
            'A report that fails answers PreconditionFailed with Business Central''s own text. A report or subscriber that starts a separate process and uses its result inside the render may commit; no standard warehouse report does that. ' +
            'output is inline (default) or staged. With staged the PDF is stored as a new staged file of the calling user and company (Source Warehouse.Document.Print) and the answer has no contentBase64; each staged call creates a new file, which the next step takes or the retention policy deletes. Chain the file to the next step with @N.stagingId. Staged files are not limited to 1,048,576 bytes. ' +
            'The call is chargeable, one unit per call. Help chapters remain English in every language.';
        exit(true);
    end;

    /// <summary>Returns the outbound direction of this message type.</summary>
    /// <returns>Outbound.</returns>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Outbound);
    end;

    /// <summary>Validates the request, renders the document and writes the PDF as the response.</summary>
    /// <param name="Argument">The request and response message argument.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        ReportSelection: Record "Report Selection Warehouse";
        Lookup: Codeunit "Whse Record Lookup ori";
        Context: Codeunit "Whse Write Context ori";
        Render: Codeunit "Whse Print Render ori";
        Pdf: Codeunit "Temp Blob";
        Parts: Codeunit "Whse Contract Parts ori";
        RequestJson: JsonObject;
        Usage: Enum "Report Selection Warehouse Usage";
        DocumentTypeText: Text;
        LanguageCode: Text;
        DocumentNo: Text;
        DocumentId: Guid;
        TableNo: Integer;
        ActivityType: Integer;
        LanguageId: Integer;
        OriginalLanguage: Integer;
        ErrorCode: Text;
        ErrorText: Text;
        Present: Boolean;
        DocumentTypeKnown: Boolean;
        Rendered: Boolean;
        Staged: Boolean;
        DeniedLbl: Label 'You do not have permission to print this warehouse document.', Comment = 'is-IS=Þú hefur ekki heimild til að prenta þetta vöruhúsaskjal.';
        ProblemsLbl: Label 'The request has invalid values.', Comment = 'is-IS=Beiðnin hefur ógild gildi.';
        MissingLbl: Label 'documentType is required.', Comment = 'is-IS=documentType er nauðsynlegt.';
        MissingNextStepLbl: Label 'Send documentType pick, putAway, movement, inventoryPick, inventoryPutAway, inventoryMovement, receipt, shipment, postedReceipt or postedShipment.', Comment = 'is-IS=Sendu documentType pick, putAway, movement, inventoryPick, inventoryPutAway, inventoryMovement, receipt, shipment, postedReceipt eða postedShipment.';
        ValueLbl: Label 'Parameter %1 has the value %2, which is not one of the values listed in the help.', Comment = '%1 = parameter, %2 = value, is-IS=Viðfangið %1 hefur gildið %2 sem er ekki eitt af gildunum sem talin eru upp í hjálpinni.';
        ValueNextStepLbl: Label 'Use one of the values listed in the help.', Comment = 'is-IS=Notaðu eitt af gildunum sem talin eru upp í hjálpinni.';
        LanguageNextStepLbl: Label 'Send a language code from the Language list, or leave languageCode out.', Comment = 'is-IS=Sendu tungumálakóða úr tungumálalistanum eða slepptu languageCode.';
        LanguageExpectedLbl: Label 'A code from the Language list', Comment = 'is-IS=Kóði úr tungumálalistanum';
        NotFoundLbl: Label 'The document was not found for documentType %1.', Comment = '%1 = document type, is-IS=Skjalið fannst ekki fyrir documentType %1.';
        NotFoundNextStepLbl: Label 'Check the number and documentType, for example with Warehouse.Activity.Get.', Comment = 'is-IS=Athugaðu númerið og documentType, til dæmis með Warehouse.Activity.Get.';
        NoSelectionLbl: Label 'The warehouse report selection has no report for documentType %1.', Comment = '%1 = document type, is-IS=Skýrsluval vöruhúss hefur enga skýrslu fyrir documentType %1.';
        NoSelectionNextStepLbl: Label 'Set up a report for this document type in Warehouse Report Selections, then send the request again.', Comment = 'is-IS=Settu upp skýrslu fyrir þessa skjalagerð í skýrsluvali vöruhúss og sendu beiðnina aftur.';
        WriteDeniedLbl: Label 'The selected report attempts to write the activity, and your user has no write access (insert, modify and delete) on Warehouse Activity Header. %1', Comment = '%1 = Business Central error text, is-IS=Valda skýrslan reynir að skrifa í aðgerðina og notandinn þinn hefur ekki skrifheimild (færa inn, breyta og eyða) á Warehouse Activity Header. %1';
        WriteDeniedNextStepLbl: Label 'Choose a report that does not write in Warehouse Report Selections, or get write access (insert, modify and delete) on Warehouse Activity Header from your own Business Central warehouse role.', Comment = 'is-IS=Veldu skýrslu sem skrifar ekki í skýrsluvali vöruhúss eða fáðu skrifheimild (færa inn, breyta og eyða) á Warehouse Activity Header úr þínu eigin vöruhúsahlutverki í Business Central.';
        RenderFailedLbl: Label 'The report could not be rendered: %1', Comment = '%1 = Business Central error text, is-IS=Ekki tókst að búa til skýrsluna: %1';
        RenderFailedNextStepLbl: Label 'Fix the cause named in the text, or choose another report in Warehouse Report Selections, then send the request again.', Comment = 'is-IS=Lagaðu orsökina sem textinn nefnir eða veldu aðra skýrslu í skýrsluvali vöruhúss og sendu beiðnina aftur.';
    begin
        if not IsEnabled() then begin
            RespondDenied(Argument, DeniedLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not Lookup.TryReadIdentifiers(Argument, 'documentNo=no,systemId=guid', RequestJson) then
            exit;
        RefuseUnknownKeys(RequestJson, Argument);
        if Context.ReadText(RequestJson, 'documentType', 30, Argument, DocumentTypeText, Present, 'documentType') then
            if not Present then
                Argument.AddError("Bifrost Error Code ori"::MissingParameter, MissingLbl, 'documentType', '', 'pick, putAway, movement, inventoryPick, inventoryPutAway, inventoryMovement, receipt, shipment, postedReceipt, postedShipment', MissingNextStepLbl)
            else begin
                DocumentTypeKnown := ResolveType(DocumentTypeText, Usage, TableNo, ActivityType);
                if not DocumentTypeKnown then
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ValueLbl, 'documentType', DocumentTypeText), 'documentType', DocumentTypeText, 'pick, putAway, movement, inventoryPick, inventoryPutAway, inventoryMovement, receipt, shipment, postedReceipt, postedShipment', ValueNextStepLbl);
            end;
        if Context.ReadText(RequestJson, 'languageCode', 10, Argument, LanguageCode, Present, 'languageCode') then
            if Present then
                if not FindLanguageId(LanguageCode, LanguageId) then
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ValueLbl, 'languageCode', LanguageCode), 'languageCode', LanguageCode, LanguageExpectedLbl, LanguageNextStepLbl);
        ReadOutput(RequestJson, Argument, Staged);
        if Argument.HasCollectedErrors() then begin
            Argument.RespondWithCollectedErrors("Bifrost Error Code ori"::MultipleErrors, ProblemsLbl);
            exit;
        end;
        if not CanReadTable(TableNo) then begin
            RespondTableDenied(Argument, DeniedLbl, TableNo);
            exit;
        end;
        if not ResolveDocument(Argument, TableNo, ActivityType, DocumentId, DocumentNo) then
            exit;
        if not ValidActivityType(ActivityType, DocumentId) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, DocumentTypeText), 'documentType', DocumentTypeText, '', NotFoundNextStepLbl);
            exit;
        end;
        ReportSelection.SetRange(Usage, Usage);
        if not ReportSelection.FindFirst() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoSelectionLbl, DocumentTypeText), 'documentType', DocumentTypeText, '', NoSelectionNextStepLbl);
            exit;
        end;
        Render.Setup(ReportSelection."Report ID", TableNo, DocumentId);
        OriginalLanguage := GlobalLanguage();
        if LanguageId <> 0 then
            GlobalLanguage(LanguageId);
        BindSubscription(Render);
        if Render.Run() then;
        // Every run ends in an error (the rollback); read it before anything else can replace it.
        ErrorCode := GetLastErrorCode();
        ErrorText := GetLastErrorText();
        UnbindSubscription(Render);
        GlobalLanguage(OriginalLanguage);
        Rendered := Render.HasPdf();
        if not Rendered then begin
            if Parts.RespondRetryable(Argument) then
                exit;
            if IsActivityUsage(Usage) and IsRefusedWrite(ErrorCode) and not WarehouseActivityHeader.WritePermission() then
                Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, StrSubstNo(WriteDeniedLbl, ErrorText), 'documentType', DocumentTypeText, '', WriteDeniedNextStepLbl)
            else
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(RenderFailedLbl, ErrorText), 'documentType', DocumentTypeText, '', RenderFailedNextStepLbl);
            exit;
        end;
        Render.GetPdf(Pdf);
        WriteResponse(Argument, DocumentTypeText, DocumentNo, ReportSelection."Report ID", Pdf, Staged);
    end;

    local procedure WriteResponse(var Argument: Record "Message Argument ori"; DocumentTypeText: Text; DocumentNo: Text; ReportId: Integer; Pdf: Codeunit "Temp Blob"; Staged: Boolean)
    var
        AllObjWithCaption: Record AllObjWithCaption;
        BlobStaging: Codeunit "Blob Staging ori";
        Base64Convert: Codeunit "Base64 Convert";
        PdfStream: InStream;
        ResponseJson: JsonObject;
        ReportName: Text;
        FileName: Text;
        StagingId: Guid;
    begin
        if AllObjWithCaption.Get(AllObjWithCaption."Object Type"::Report, ReportId) then
            ReportName := AllObjWithCaption."Object Caption";
        OnBeforeOutputPdf(Pdf, Staged);
        Pdf.CreateInStream(PdfStream);
        FileName := DocumentTypeText + '-' + DocumentNo + '.pdf';
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('documentType', DocumentTypeText);
        ResponseJson.Add('documentNo', DocumentNo);
        ResponseJson.Add('reportId', ReportId);
        ResponseJson.Add('reportName', ReportName);
        ResponseJson.Add('fileName', FileName);
        ResponseJson.Add('mimeType', 'application/pdf');
        if Staged then begin
            StagingId := BlobStaging.Create(PdfStream, FileName, 'application/pdf', 'Warehouse.Document.Print');
            ResponseJson.Add('sizeBytes', Pdf.Length());
            ResponseJson.Add('staged', true);
            ResponseJson.Add('stagingId', LowerCase(Format(StagingId, 0, 4)));
            ResponseJson.Add('contentType', 'application/pdf');
            ResponseJson.Add('byteSize', Pdf.Length());
        end else begin
            ResponseJson.Add('contentBase64', Base64Convert.ToBase64(PdfStream));
            ResponseJson.Add('sizeBytes', Pdf.Length());
        end;
        Argument.SetResponseJson(ResponseJson);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    /// <summary>Raised once per rendered PDF, before it is staged or encoded inline; subscribers must not change the PDF.</summary>
    /// <param name="Pdf">The rendered PDF of this invocation.</param>
    /// <param name="Staged">True when the PDF is about to be staged.</param>
    [InternalEvent(false)]
    local procedure OnBeforeOutputPdf(Pdf: Codeunit "Temp Blob"; Staged: Boolean)
    begin
    end;

    /// <summary>Reads output: absent or null is inline; a string must be inline or staged (case-insensitive, no trimming).</summary>
    local procedure ReadOutput(RequestJson: JsonObject; var Argument: Record "Message Argument ori"; var Staged: Boolean)
    var
        Token: JsonToken;
        Written: Text;
        OutputText: Text;
        FormatLbl: Label 'Parameter output must be text.', Comment = 'is-IS=Viðfangið output verður að vera texti.';
        FormatNextStepLbl: Label 'Send output as text: inline or staged.', Comment = 'is-IS=Sendu output sem texta: inline eða staged.';
        ValueLbl: Label 'Parameter %1 has the value %2, which is not one of the values listed in the help.', Comment = '%1 = parameter, %2 = value, is-IS=Viðfangið %1 hefur gildið %2 sem er ekki eitt af gildunum sem talin eru upp í hjálpinni.';
        ValueNextStepLbl: Label 'Send output inline or staged, or leave output out.', Comment = 'is-IS=Sendu output inline eða staged, eða slepptu output.';
    begin
        Staged := false;
        if not RequestJson.Get('output', Token) then
            exit;
        if Token.IsValue() then
            if Token.AsValue().IsNull() then
                exit;
        Token.WriteTo(Written);
        if not Token.IsValue() or (CopyStr(Written, 1, 1) <> '"') then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, FormatLbl, 'output', '', 'inline, staged', FormatNextStepLbl);
            exit;
        end;
        OutputText := Token.AsValue().AsText();
        case LowerCase(OutputText) of
            'inline':
                exit;
            'staged':
                Staged := true;
            else
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ValueLbl, 'output', CopyStr(OutputText, 1, 80)), 'output', CopyStr(OutputText, 1, 80), 'inline, staged', ValueNextStepLbl);
        end;
    end;

    /// <summary>Returns whether BC's error code says the current user was refused a database write.</summary>
    internal procedure IsRefusedWrite(ErrorCode: Text): Boolean
    begin
        exit(ErrorCode in ['DB:ClientInsertDenied', 'DB:ClientModifyDenied', 'DB:ClientDeleteDenied']);
    end;

    local procedure IsActivityUsage(Usage: Enum "Report Selection Warehouse Usage"): Boolean
    begin
        exit(Usage in [Usage::Pick, Usage::"Put-away", Usage::Movement, Usage::"Invt. Pick", Usage::"Invt. Put-away", Usage::"Invt. Movement"]);
    end;

    local procedure ResolveType(Received: Text; var Usage: Enum "Report Selection Warehouse Usage"; var TableNo: Integer; var ActivityType: Integer): Boolean
    var
        Context: Codeunit "Whse Write Context ori";
    begin
        ActivityType := -1;
        case true of
            Context.SameName(Received, 'pick'):
                SetActivity(Usage::Pick, "Warehouse Activity Type"::Pick, TableNo, ActivityType, Usage);
            Context.SameName(Received, 'putAway'):
                SetActivity(Usage::"Put-away", "Warehouse Activity Type"::"Put-away", TableNo, ActivityType, Usage);
            Context.SameName(Received, 'movement'):
                SetActivity(Usage::Movement, "Warehouse Activity Type"::Movement, TableNo, ActivityType, Usage);
            Context.SameName(Received, 'inventoryPick'):
                SetActivity(Usage::"Invt. Pick", "Warehouse Activity Type"::"Invt. Pick", TableNo, ActivityType, Usage);
            Context.SameName(Received, 'inventoryPutAway'):
                SetActivity(Usage::"Invt. Put-away", "Warehouse Activity Type"::"Invt. Put-away", TableNo, ActivityType, Usage);
            Context.SameName(Received, 'inventoryMovement'):
                SetActivity(Usage::"Invt. Movement", "Warehouse Activity Type"::"Invt. Movement", TableNo, ActivityType, Usage);
            Context.SameName(Received, 'receipt'):
                begin
                    Usage := Usage::Receipt;
                    TableNo := Database::"Warehouse Receipt Header";
                end;
            Context.SameName(Received, 'shipment'):
                begin
                    Usage := Usage::Shipment;
                    TableNo := Database::"Warehouse Shipment Header";
                end;
            Context.SameName(Received, 'postedReceipt'):
                begin
                    Usage := Usage::"Posted Receipt";
                    TableNo := Database::"Posted Whse. Receipt Header";
                end;
            Context.SameName(Received, 'postedShipment'):
                begin
                    Usage := Usage::"Posted Shipment";
                    TableNo := Database::"Posted Whse. Shipment Header";
                end;
            else
                exit(false);
        end;
        exit(true);
    end;

    local procedure SetActivity(NewUsage: Enum "Report Selection Warehouse Usage"; NewType: Enum "Warehouse Activity Type"; var TableNo: Integer; var ActivityType: Integer; var Usage: Enum "Report Selection Warehouse Usage")
    begin
        Usage := NewUsage;
        TableNo := Database::"Warehouse Activity Header";
        ActivityType := NewType.AsInteger();
    end;

    local procedure FindLanguageId(LanguageCode: Text; var LanguageId: Integer): Boolean
    var
        Language: Record Language;
    begin
        if StrLen(LanguageCode) > MaxStrLen(Language.Code) then
            exit(false);
        if not Language.Get(CopyStr(LanguageCode, 1, MaxStrLen(Language.Code))) then
            exit(false);
        LanguageId := Language."Windows Language ID";
        exit(LanguageId <> 0);
    end;

    local procedure RespondTableDenied(var Argument: Record "Message Argument ori"; DeniedText: Text; TableNo: Integer)
    var
        Parts: Codeunit "Whse Contract Parts ori";
        WriteTables: List of [Integer];
        ReadTables: List of [Integer];
    begin
        ReadTables.Add(TableNo);
        Parts.RespondMissingRights(Argument, DeniedText, '', WriteTables, ReadTables);
    end;

    local procedure CanReadTable(TableNo: Integer): Boolean
    var
        RecordReference: RecordRef;
    begin
        RecordReference.Open(TableNo);
        exit(RecordReference.ReadPermission());
    end;

    local procedure ResolveDocument(var Argument: Record "Message Argument ori"; TableNo: Integer; ActivityType: Integer; var DocumentId: Guid; var DocumentNo: Text): Boolean
    var
        Lookup: Codeunit "Whse Record Lookup ori";
        RecordReference: RecordRef;
        NumberKind: Text;
        KeySpec: Text;
        NoFieldNo: Integer;
    begin
        NumberKind := 'no';
        if ActivityType >= 0 then
            NumberKind := 'doc' + Format(ActivityType, 0, 9) + ':documentNo';
        KeySpec := 'documentNo=' + NumberKind + ',systemId=guid';
        if not Lookup.FindRecord(Argument, TableNo, 'guid|' + NumberKind, KeySpec, DocumentId) then
            exit(false);
        RecordReference.Open(TableNo);
        RecordReference.GetBySystemId(DocumentId);
        NoFieldNo := RecordReference.KeyIndex(1).FieldIndex(RecordReference.KeyIndex(1).FieldCount()).Number();
        DocumentNo := Format(RecordReference.Field(NoFieldNo).Value());
        exit(true);
    end;

    local procedure ValidActivityType(ActivityType: Integer; DocumentId: Guid): Boolean
    var
        ActivityHeader: Record "Warehouse Activity Header";
    begin
        if ActivityType < 0 then
            exit(true);
        ActivityHeader.SetRange(SystemId, DocumentId);
        ActivityHeader.SetRange(Type, "Warehouse Activity Type".FromInteger(ActivityType));
        exit(not ActivityHeader.IsEmpty());
    end;

    local procedure RefuseUnknownKeys(RequestJson: JsonObject; var Argument: Record "Message Argument ori")
    var
        KeyName: Text;
        UnknownLbl: Label 'The key %1 is not a parameter of this message type.', Comment = '%1 = key, is-IS=Lykillinn %1 er ekki viðfang þessarar skilaboðagerðar.';
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        foreach KeyName in RequestJson.Keys() do
            if not (KeyName in ['documentType', 'documentNo', 'systemId', 'languageCode', 'output']) then
                Argument.AddError("Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, KeyName, '', UnknownNextStepLbl);
    end;

    local procedure AddDeclaredError(var Errors: JsonArray; var Entry: JsonObject; ContractMgt: Codeunit "Msg Contract Mgt ori"; ErrorCode: Enum "Bifrost Error Code ori"; WhenText: Text; NextStep: Text)
    begin
        Clear(Entry);
        Entry := ContractMgt.ErrorEntry(ErrorCode, WhenText, NextStep);
        Entry.Add('nextStep', NextStep);
        Errors.Add(Entry);
    end;
}
