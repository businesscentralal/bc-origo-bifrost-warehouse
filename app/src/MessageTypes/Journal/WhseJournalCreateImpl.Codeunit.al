namespace Origo.Bifrost.Warehouse;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Tracking;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Tracking;
using Origo.Bifrost;

/// <summary>
/// Implements Warehouse.Journal.Create (#48).
/// Inserts warehouse item journal or warehouse reclassification journal lines through Validate at a directed
/// put-away and pick location, with optional lot, serial and package numbers as warehouse item tracking lines.
/// Nothing is registered; Warehouse.Journal.Register does that.
/// The lines come from the lines array or from a staged file (#197). The codeunit binds itself while staged records are
/// applied, see SkipSerialCheckOfTheLine.
/// </summary>
codeunit 10078446 "Whse Journal Create Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        // State the isolated run takes over from the checking instance (#197).
        TempStagedArgument: Record "Message Argument ori" temporary;
        StagedLines: Codeunit "Staged Lines ori";
        ResultJson: JsonObject;
        StagedInput: Boolean;
        StagedOutput: Boolean;
        LinesKeyTok: Label 'lines', Locked = true;
        MessageTypeTok: Label 'Warehouse.Journal.Create', Locked = true;
        StagedFileNameTok: Label 'warehouse-journal-lines.json', Locked = true;

    trigger OnRun()
    var
        JournalTemplate: Record "Warehouse Journal Template";
        LastLine: Record "Warehouse Journal Line";
        Context: Codeunit "Whse Write Context ori";
        Helper: Codeunit "Whse Journal Helper ori";
        Values: Codeunit "Whse Msg Values ori";
        SerialCheckScope: Codeunit "Whse Journal Create Impl ori";
        Payload: JsonObject;
        Token: JsonToken;
        LineNos: JsonArray;
        TemplateName: Code[10];
        BatchName: Code[10];
        LocationCode: Code[10];
        NextLineNo: Integer;
        RecordIndex: Integer;
        MissingPayloadErr: Label 'The warehouse journal payload was empty.', Comment = 'is-IS=Gögn birgðabókar vöruhússins voru tóm.';
    begin
        if not Context.TryGetPayload(Payload) then
            Error(MissingPayloadErr);
        TemplateName := CopyStr(Values.TextValue(Payload, 'journalTemplateName'), 1, MaxStrLen(TemplateName));
        BatchName := CopyStr(Values.TextValue(Payload, 'journalBatchName'), 1, MaxStrLen(BatchName));
        LocationCode := CopyStr(Values.TextValue(Payload, 'locationCode'), 1, MaxStrLen(LocationCode));
        JournalTemplate.Get(TemplateName);
        Helper.DeleteEmptyLines(TemplateName, BatchName, LocationCode);
        NextLineNo := Helper.LastLineNo(TemplateName, BatchName, LocationCode);
        LastLine."Journal Template Name" := TemplateName;
        LastLine."Journal Batch Name" := BatchName;
        LastLine."Location Code" := LocationCode;
        if StagedInput then
            BindSubscription(SerialCheckScope);
        foreach Token in Values.ArrayValue(Payload, LinesKeyTok) do begin
            NextLineNo += 10000;
            RecordIndex += 1;
            if StagedInput then
                InsertStagedLine(Payload, Token.AsObject(), JournalTemplate, NextLineNo, RecordIndex, LastLine)
            else
                InsertLine(Payload, Token.AsObject(), JournalTemplate, NextLineNo, LastLine);
            LineNos.Add(NextLineNo);
        end;
        if StagedInput then begin
            UnbindSubscription(SerialCheckScope);
            StagedLines.Consume(TempStagedArgument);
            OnAfterConsumeStagedLines();
        end;
        BuildResult(TemplateName, BatchName, LocationCode, LineNos);
    end;

    /// <summary>Returns whether the caller can write warehouse journal lines and their item tracking lines.</summary>
    /// <returns>True when the caller can write the journal and tracking tables.</returns>
    procedure IsEnabled(): Boolean
    begin
        exit(HasWritePermission());
    end;

    /// <summary>Returns the table this message type filters.</summary>
    /// <returns>The warehouse journal line table.</returns>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Warehouse Journal Line");
    end;

    /// <summary>Returns a short description of Warehouse.Journal.Create.</summary>
    /// <returns>Description of this message type.</returns>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Creates warehouse item journal or warehouse reclassification journal lines at a directed location.', Comment = 'is-IS=Stofnar línur í birgðabók vöruhúss eða endurflokkunarbók vöruhúss á beinni staðsetningu. Leitarorð: birgðabók vöruhúss, endurflokkunarbók vöruhúss, leiðrétting hólfs, jákvæð leiðrétting, neikvæð leiðrétting, færa milli hólfa, endurflokka lotu.';
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search keywords for this message type.</summary>
    /// <returns>Comma-separated keywords.</returns>
    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'warehouse item journal, warehouse reclassification journal, bin adjustment, positive adjustment, negative adjustment, move between bins, reclassify lot', Comment = 'is-IS=birgðabók vöruhúss, endurflokkunarbók vöruhúss, leiðrétting hólfs, jákvæð leiðrétting, neikvæð leiðrétting, færa milli hólfa, endurflokka lotu';
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Returns the selection description shown before the caller runs the type.</summary>
    /// <returns>Selection description.</returns>
    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Writes warehouse journal lines at a directed put-away and pick location and registers nothing. Register the batch with Warehouse.Journal.Register. Use Inventory.ItemJournal.* or Inventory.Reclassification.* at a basic location.', Comment = 'is-IS=Skrifar línur í birgðabók vöruhúss á staðsetningu með kveikt á Beinn frágangur og tínsla og skráir ekkert. Skráðu keyrsluna með Warehouse.Journal.Register. Notaðu Inventory.ItemJournal.* eða Inventory.Reclassification.* á einfaldri staðsetningu.';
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
        Forms.Add('location code');
        Envelope := Parts.RecordEnvelope(Forms, 'Optional. The directed location of the batch. Do not send a different location in subject and locationCode.', true);
        exit(true);
    end;

    /// <summary>Returns the target chapter.</summary>
    /// <param name="Target">Receives the target entries.</param>
    /// <returns>True when a target is declared.</returns>
    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'location code', 'The directed location. Optional when locationCode is sent.'));
        Target.Add(ContractMgt.TargetEntry('data.journalTemplateName + data.journalBatchName + data.locationCode', 'journal batch', 'The warehouse item or reclassification journal batch. A warehouse journal batch belongs to one location.'));
        exit(true);
    end;

    /// <summary>Returns the parameter chapter.</summary>
    /// <param name="Parameters">Receives the parameters.</param>
    /// <returns>True when parameters are declared.</returns>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        LineChildren: JsonArray;
        LinesParameter: JsonObject;
    begin
        Parameters.Add(ContractMgt.Parameter('journalTemplateName', 'string', true, 'Warehouse journal template of type Item or Reclassification.'));
        Parameters.Add(ContractMgt.Parameter('journalBatchName', 'string', true, 'Warehouse journal batch name.'));
        Parameters.Add(ContractMgt.Parameter('locationCode', 'string', false, 'Directed put-away and pick location of the batch. Required when subject is empty.'));
        Parameters.Add(ContractMgt.Parameter('registeringDate', 'string', false, 'Registering date written as YYYY-MM-DD. Defaults to the work date.'));
        Parameters.Add(ContractMgt.Parameter('documentNo', 'string', false, 'Warehouse document number. When the batch has a number series, leave it out: the next number of the series is used and any other number is refused.'));
        LinesParameter := ContractMgt.Parameter(LinesKeyTok, 'array', false, 'Journal lines to insert, in order. Exactly one of lines and stagingId is required.');
        LineChildren.Add(ContractMgt.Parameter('itemNo', 'string', true, 'Item number on the line.'));
        LineChildren.Add(ContractMgt.Parameter('variantCode', 'string', false, 'Variant code on the line.'));
        LineChildren.Add(ContractMgt.Parameter('unitOfMeasureCode', 'string', false, 'Unit of measure on the line. Defaults to the base unit of measure.'));
        LineChildren.Add(ContractMgt.Parameter('zoneCode', 'string', false, 'Item journal only. Zone of binCode; it must match the zone of the bin.'));
        LineChildren.Add(ContractMgt.Parameter('binCode', 'string', false, 'Item journal only, required there. The bin that is adjusted.'));
        LineChildren.Add(ContractMgt.Parameter('fromBin', 'string', false, 'Reclassification journal only, required there. The bin the quantity is taken from.'));
        LineChildren.Add(ContractMgt.Parameter('toBin', 'string', false, 'Reclassification journal only, required there. The bin the quantity is placed in.'));
        LineChildren.Add(ContractMgt.Parameter('quantity', 'number', true, 'Quantity in the line unit of measure. Item journal: positive adds to the bin, negative removes from it. Reclassification journal: positive only. Never zero.'));
        LineChildren.Add(ContractMgt.Parameter('lotNo', 'string', false, 'Lot number for an item with warehouse lot tracking.'));
        LineChildren.Add(ContractMgt.Parameter('serialNo', 'string', false, 'Serial number for an item with warehouse serial tracking. The line quantity must then be one base unit.'));
        LineChildren.Add(ContractMgt.Parameter('packageNo', 'string', false, 'Package number for an item with warehouse package tracking.'));
        LineChildren.Add(ContractMgt.Parameter('expirationDate', 'string', false, 'Expiration date of a new lot or serial number, written as YYYY-MM-DD.'));
        LinesParameter.Add('children', LineChildren);
        Parameters.Add(LinesParameter);
        StagedLines.AddParameters(Parameters, 'ExpirationDate, ItemNo_, VariantCode, UnitofMeasureCode, the zone and bin fields, Quantity', '');
        Parameters.Add(ContractMgt.Parameter('itemNo', 'string', false, 'Item number on a line. Required on every line of lines.'));
        Parameters.Add(ContractMgt.Parameter('variantCode', 'string', false, 'Variant code on a line.'));
        Parameters.Add(ContractMgt.Parameter('unitOfMeasureCode', 'string', false, 'Unit of measure on a line. Defaults to the base unit of measure.'));
        Parameters.Add(ContractMgt.Parameter('zoneCode', 'string', false, 'Item journal only. Zone of binCode; it must match the zone of the bin.'));
        Parameters.Add(ContractMgt.Parameter('binCode', 'string', false, 'Item journal only, required there. The bin that is adjusted.'));
        Parameters.Add(ContractMgt.Parameter('fromBin', 'string', false, 'Reclassification journal only, required there. The bin the quantity is taken from.'));
        Parameters.Add(ContractMgt.Parameter('toBin', 'string', false, 'Reclassification journal only, required there. The bin the quantity is placed in.'));
        Parameters.Add(ContractMgt.Parameter('quantity', 'number', false, 'Required on every line of lines. Quantity in the line unit of measure. Item journal: positive adds to the bin, negative removes from it. Reclassification journal: positive only.'));
        Parameters.Add(ContractMgt.Parameter('lotNo', 'string', false, 'Lot number for an item with warehouse lot tracking.'));
        Parameters.Add(ContractMgt.Parameter('serialNo', 'string', false, 'Serial number for an item with warehouse serial tracking. The line quantity must then be one base unit.'));
        Parameters.Add(ContractMgt.Parameter('packageNo', 'string', false, 'Package number for an item with warehouse package tracking.'));
        Parameters.Add(ContractMgt.Parameter('expirationDate', 'string', false, 'Expiration date of a new lot or serial number, written as YYYY-MM-DD.'));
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
        Fields.Add(ContractMgt.ResponseField('journalTemplateName', 'string', 'Warehouse journal template.'));
        Fields.Add(ContractMgt.ResponseField('journalBatchName', 'string', 'Warehouse journal batch.'));
        Fields.Add(ContractMgt.ResponseField('locationCode', 'string', 'Location of the batch.'));
        Fields.Add(ContractMgt.ResponseField('lineNos', 'array', 'Line numbers of the inserted lines, in request order.'));
        Fields.Add(LinesField(ContractMgt, 'Inserted lines: lineNo, itemNo, variantCode, unitOfMeasureCode, entryType, zoneCode, binCode, fromBin, toBin, quantity, lotNo, serialNo, packageNo, whseDocumentNo and registeringDate. Left out with output staged.'));
        StagedLines.AddResponseFields(Fields);
        Fields.Add(ContractMgt.ResponseField('stagingConsumed', 'boolean', 'With stagingId: true, the staged file was used in the same transaction as the new lines.'));
        Parts.Response(Response, Fields);
        exit(true);
    end;

    /// <summary>Returns the error chapter.</summary>
    /// <param name="Errors">Receives the errors.</param>
    /// <returns>True when errors are declared.</returns>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Context: Codeunit "Whse Write Context ori";
        Values: Codeunit "Whse Msg Values ori";
        UnknownParameterNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'The location does not use directed put-away and pick.', 'Use Inventory.ItemJournal.* or Inventory.Reclassification.* for basic locations.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'The batch has a number series and holds lines with another number than its next one.', 'Register or delete the lines in the batch first.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The batch has a number series and documentNo is not its next number.', 'Leave documentNo out; the next number of the batch number series is used.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::InvalidLine, 'A negative adjustment or a reclassification takes more than the bin content holds, or lot, serial or package numbers are sent for an item without warehouse item tracking, or a serial number is sent for more than one base unit.', 'Read Warehouse.BinContent.Get.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The journal template or batch was not found at the location.', 'Create the batch first.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The location, item, variant, unit of measure or bin was not found.', 'Check the value and send the request again.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::MissingParameter, 'journalTemplateName, journalBatchName or locationCode is missing, neither lines nor stagingId was sent, lines is empty, or itemNo, quantity or a bin is missing on a line or in a staged record.', 'Send the batch keys, either lines or stagingId, and, on every line, itemNo, quantity and binCode (item journal) or fromBin and toBin (reclassification journal).');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'A value has the wrong JSON type, is too long, or a date is not YYYY-MM-DD.', 'Send text for codes and dates, numbers for quantities and an array of objects for lines.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The template is a physical inventory template, a quantity is zero, a reclassification quantity is negative, or a line sends the bin keys of the other journal type.', 'Use Warehouse.PhysInventory.* for physical inventory, a non-zero quantity, and the bin keys of the journal type.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::UnknownParameter, 'The request or a line contains a key this type does not accept.', UnknownParameterNextStepLbl);
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::ConflictingIdentifiers, 'subject and locationCode name different locations, or zoneCode is not the zone of binCode.', 'Send one location, and a zone that holds the bin.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot write warehouse journal lines.', 'Ask an administrator to assign BIFROST Whse - Full ori.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::MultipleErrors, 'More than one value failed validation.', 'Correct every listed value and send the request again. Nothing was written.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::BusinessCentralError, 'Business Central rejected a line.', 'Read the returned text and correct the line. Nothing was written.');
        Values.AddDeclaredError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'A staged record sends a field it cannot set: RegisteringDate or Whse_DocumentNo_ (they come from registeringDate and documentNo), a field Business Central sets itself, a New... tracking field or WarrantyDate, or an empty UnitofMeasureCode.', 'Remove the field from the record; the notes list the refused fields.');
        Parts.AddDateErrors(Errors, 'registeringDate, lines[n].expirationDate', Context.IsoDateNextStep());
        StagedLines.AddErrors(Errors);
        exit(true);
    end;

    /// <summary>Returns the effect chapter.</summary>
    /// <param name="Effect">Receives the effect.</param>
    /// <returns>True when an effect is declared.</returns>
    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.WriteEffect(Effect, 'Inserts warehouse journal lines and their warehouse item tracking lines, all or nothing. Nothing is registered and no entry is written until Warehouse.Journal.Register runs. With stagingId the staged file is used up in the same transaction.', 'BIFROST Whse - Full ori', false);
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
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Journal.Register', 'Use it to register the batch.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.BinContent.Get', 'Use it to read the quantity in a bin before a negative adjustment or a reclassification.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Adjustment.Calculate', 'Use it after registering to bring the item ledger in line with the warehouse adjustment bin.'));
        exit(true);
    end;

    /// <summary>Returns the workflow chapter.</summary>
    /// <param name="Workflow">Receives the workflow.</param>
    /// <returns>True when a workflow is declared.</returns>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        Helper: Codeunit "Whse Journal Helper ori";
    begin
        Helper.JournalWorkflow(Workflow);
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
            'Add five units to a pick bin',
            '{"journalTemplateName":"ITEM","journalBatchName":"DEFAULT","locationCode":"WHITE","lines":[{"itemNo":"1896-S","binCode":"W-01-0001","quantity":5}]}',
            '{"status":"Success","journalTemplateName":"ITEM","journalBatchName":"DEFAULT","locationCode":"WHITE","lineNos":[10000],"lines":[{"lineNo":10000,"itemNo":"1896-S","entryType":"Positive Adjmt.","binCode":"W-01-0001","fromBin":"W-11-0001","toBin":"W-01-0001","quantity":5}]}'));
        Examples.Add(ContractMgt.Example(
            'Create the lines of a staged file (each record is {"fields":{"ItemNo_":"1896-S","BinCode":"W-01-0001","Quantity":5,"ReasonCode":"COUNT"}})',
            '{"journalTemplateName":"ITEM","journalBatchName":"DEFAULT","locationCode":"WHITE","stagingId":"3f2b6c1e-8d4a-4c55-9a0e-2b7f1d9c6a10","output":"staged"}',
            '{"status":"Success","journalTemplateName":"ITEM","journalBatchName":"DEFAULT","locationCode":"WHITE","lineNos":[10000,20000],"staged":true,"stagingId":"7a1d0f43-5b2e-4e8a-bf31-0c9d2e4a8b57","stagingConsumed":true}'));
        exit(true);
    end;

    /// <summary>Returns the overview.</summary>
    /// <param name="Overview">Receives the overview.</param>
    /// <returns>True when an overview is declared.</returns>
    procedure GetOverview(var Overview: Text): Boolean
    var
        OverviewLbl: Label 'Inserts warehouse item journal lines (bin adjustments) or warehouse reclassification journal lines (moves between bins, with lot, serial or package numbers) at a directed put-away and pick location. The lines come from the lines array or from a staged file (stagingId). Every line is validated as on the journal page; one failing line writes nothing.', Comment = 'is-IS=Setur inn línur í birgðabók vöruhúss (leiðréttingar hólfa) eða endurflokkunarbók vöruhúss (færslur milli hólfa, með lotu-, rað- eða pakkanúmerum) á staðsetningu með kveikt á Beinn frágangur og tínsla. Línurnar koma úr fylkinu lines eða úr vistaðri skrá (stagingId). Hver lína er staðfest eins og á bókarsíðunni; ein röng lína skrifar ekkert.';
    begin
        Overview := OverviewLbl;
        exit(true);
    end;

    /// <summary>Returns the notes chapter.</summary>
    /// <param name="Notes">Receives the notes.</param>
    /// <returns>True when notes are declared.</returns>
    procedure GetNotes(var Notes: Text): Boolean
    var
        NotesLbl: Label 'A warehouse item journal line adjusts the bin against the location adjustment bin; the item ledger follows when Warehouse.Adjustment.Calculate and Inventory.ItemJournal.Post run. A reclassification line moves the quantity between two bins and keeps its lot, serial and package numbers.', Comment = 'is-IS=Lína í birgðabók vöruhúss leiðréttir hólfið á móti leiðréttingarhólfi staðsetningarinnar; birgðafærslur fylgja þegar Warehouse.Adjustment.Calculate og Inventory.ItemJournal.Post keyra. Endurflokkunarlína færir magnið milli tveggja hólfa og heldur lotu-, rað- og pakkanúmerum sínum.';
        RecordNotesLbl: Label ' Staged file: the fields of a record are named as in Business Central. ItemNo_ and Quantity are required, with BinCode in an item journal or FromBinCode and ToBinCode in a reclassification journal; ZoneCode, FromZoneCode and ToZoneCode are optional and must match their bin. VariantCode, UnitofMeasureCode (left out: the base unit), LotNo_, SerialNo_, PackageNo_ and ExpirationDate work as on a line of lines: the numbers go on the warehouse item tracking line and stay empty on the journal line. Every other writable field may be sent, for example ReasonCode and Description, extension fields included.', Locked = true;
        RefusedNotesLbl: Label ' Refused in a record: JournalTemplateName, JournalBatchName, LocationCode and LineNo_ (set by this message type); RegisteringDate and Whse_DocumentNo_ (send registeringDate and documentNo in the request); EntryType, Phys_Inventory, Qty_Base, Qty_Absolute, Qty_AbsoluteBase, Qty_Calculated, Qty_CalculatedBase, Qty_Phys_Inventory, Qty_Phys_InventoryBase, Qty_perUnitofMeasure, Qty_RoundingPrecision, Qty_RoundingPrecisionBase, SourceType, SourceSubtype, SourceNo_, SourceLineNo_, SourceSublineNo_, SourceDocument, SourceCode, RegisteringNo_Series, FromBinTypeCode, Cubage, Weight, UserID, PhysInvtCountingPeriodCode and PhysInvtCountingPeriodType (Business Central sets them); NewLotNo_, NewSerialNo_, NewPackageNo_, NewExpirationDate and WarrantyDate (a reclassification keeps its tracking numbers).', Locked = true;
        OrderNotesLbl: Label ' Problems in the request and the batch are answered first, then problems in the fields and values of the records, then missing values, items, bins, tracking and bin content for all records together. The document number is checked once for the request. Refusals of lines name lines[n], n from 0. ', Locked = true;
    begin
        Notes := NotesLbl + RecordNotesLbl + RefusedNotesLbl + OrderNotesLbl + StagedLines.GetNotes();
        exit(true);
    end;

    /// <summary>Returns the inbound direction of this message type.</summary>
    /// <returns>Inbound.</returns>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    /// <summary>Validates the batch and the lines and inserts them, or writes nothing.</summary>
    /// <param name="Argument">The request and response message argument.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        JournalTemplate: Record "Warehouse Journal Template";
        WhseRecordLookup: Codeunit "Whse Record Lookup ori";
        Context: Codeunit "Whse Write Context ori";
        Helper: Codeunit "Whse Journal Helper ori";
        Values: Codeunit "Whse Msg Values ori";
        Runner: Codeunit "Whse Journal Create Impl ori";
        RequestJson: JsonObject;
        Payload: JsonObject;
        Lines: JsonArray;
        PlannedLines: JsonArray;
        AllowedKeys: List of [Text];
        TemplateName: Code[10];
        BatchName: Code[10];
        LocationCode: Code[10];
        RegisteringDate: Date;
        DocumentNoText: Text;
        DatePresent: Boolean;
        DocumentNoPresent: Boolean;
        LinesPresent: Boolean;
        TemplateFound: Boolean;
        BatchUsable: Boolean;
        DeniedLbl: Label 'You do not have permission to write warehouse journal lines.', Comment = 'is-IS=Þú hefur ekki heimild til að skrifa línur í birgðabók vöruhúss.';
        DeniedNextStepLbl: Label 'Ask an administrator to assign BIFROST Whse - Full ori.', Comment = 'is-IS=Biddu stjórnanda um að úthluta BIFROST Whse - Full ori.';
        ProblemsLbl: Label 'Nothing was written.', Comment = 'is-IS=Ekkert var skrifað.';
        LinesMissingLbl: Label 'lines is required and must hold at least one line.', Comment = 'is-IS=lines er nauðsynlegt og verður að innihalda að minnsta kosti eina línu.';
        LinesMissingNextStepLbl: Label 'Send at least one line.', Comment = 'is-IS=Sendu að minnsta kosti eina línu.';
        NeitherLbl: Label 'Send lines with at least one line, or stagingId.', Comment = 'is-IS=Sendu lines með að minnsta kosti einni línu, eða stagingId.';
        NeitherNextStepLbl: Label 'Send either lines with at least one line or stagingId.', Comment = 'is-IS=Sendu annaðhvort lines með að minnsta kosti einni línu eða stagingId.';
        DirectedNextStepLbl: Label 'Use Inventory.ItemJournal.* or Inventory.Reclassification.* for basic locations.', Comment = 'is-IS=Notaðu Inventory.ItemJournal.* eða Inventory.Reclassification.* fyrir einfaldar staðsetningar.';
    begin
        Context.Reset();
        if not HasWritePermission() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DeniedLbl, '', '', '', DeniedNextStepLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not WhseRecordLookup.TryReadIdentifiers(Argument, '', RequestJson) then
            exit;
        AllowedKeys.Add('journalTemplateName');
        AllowedKeys.Add('journalBatchName');
        AllowedKeys.Add('locationCode');
        AllowedKeys.Add('registeringDate');
        AllowedKeys.Add('documentNo');
        AllowedKeys.Add(LinesKeyTok);
        AllowedKeys.Add('stagingId');
        AllowedKeys.Add('output');
        Values.RefuseUnknownKeys(RequestJson, AllowedKeys, Argument, '', -1);
        Helper.ReadBatchKeys(RequestJson, Argument, TemplateName, BatchName, LocationCode);
        Values.ReadDate(RequestJson, 'registeringDate', Argument, RegisteringDate, DatePresent, 'registeringDate');
        Context.ReadText(RequestJson, 'documentNo', 20, Argument, DocumentNoText, DocumentNoPresent, 'documentNo');
        StagedInput := StagedLines.HasStagingId(RequestJson);
        if not StagedInput then
            if Values.ReadArray(RequestJson, LinesKeyTok, Argument, Lines, LinesPresent) then
                if not LinesPresent then
                    Argument.AddError("Bifrost Error Code ori"::MissingParameter, NeitherLbl, LinesKeyTok, '', '', NeitherNextStepLbl)
                else
                    if Lines.Count() = 0 then
                        Argument.AddError("Bifrost Error Code ori"::MissingParameter, LinesMissingLbl, LinesKeyTok, '', '', LinesMissingNextStepLbl);
        // Independent problems are answered together (#68): an unknown batch no longer hides the request keys or the
        // lines. The lines are checked for keys, formats and missing values always, for the bin keys of the journal
        // type when the template was found, and against items, bins and bin content only when the batch can be used.
        if (TemplateName <> '') and (BatchName <> '') and (LocationCode <> '') then
            BatchUsable := Helper.CollectBatchProblems(Argument, TemplateName, BatchName, LocationCode, false, DirectedNextStepLbl, JournalTemplate, TemplateFound);
        if BatchUsable then
            Helper.CheckDocumentNo(Argument, TemplateName, BatchName, LocationCode, RegisteringDate, DocumentNoText, true);
        if LinesPresent then
            ReadLines(Lines, Argument, JournalTemplate, TemplateFound, BatchUsable, LocationCode, PlannedLines);
        if not StagedLines.ReadOutput(RequestJson, StagedOutput, Argument) then
            exit;
        if Argument.HasCollectedErrors() then begin
            Argument.RespondWithCollectedErrors("Bifrost Error Code ori"::MultipleErrors, ProblemsLbl);
            exit;
        end;
        if StagedInput then
            if not CheckStagedRecords(RequestJson, Argument, JournalTemplate, LocationCode, PlannedLines) then
                exit;
        Payload.Add('journalTemplateName', TemplateName);
        Payload.Add('journalBatchName', BatchName);
        Payload.Add('locationCode', LocationCode);
        Payload.Add('registeringDate', Values.DateText(RegisteringDate));
        Payload.Add('documentNo', DocumentNoText);
        Payload.Add(LinesKeyTok, PlannedLines);
        Context.SetPayload(Payload);
        // The isolated run takes over the checked state; the staged file is not read again.
        Runner.SetRun(StagedLines, StagedInput, StagedOutput, Argument);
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

    /// <summary>Hands the checked state to the instance that writes the lines.</summary>
    /// <param name="NewStagedLines">The staged-lines instance that loaded and checked the file.</param>
    /// <param name="NewStagedInput">True when the lines come from a staged file.</param>
    /// <param name="NewStagedOutput">True when the created lines go to a new staged file.</param>
    /// <param name="Argument">The message argument, for errors of the staged-lines codeunit.</param>
    internal procedure SetRun(var NewStagedLines: Codeunit "Staged Lines ori"; NewStagedInput: Boolean; NewStagedOutput: Boolean; var Argument: Record "Message Argument ori")
    begin
        StagedLines := NewStagedLines;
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

    local procedure BuildResult(TemplateName: Code[10]; BatchName: Code[10]; LocationCode: Code[10]; LineNos: JsonArray)
    var
        JournalLine: Record "Warehouse Journal Line";
        Helper: Codeunit "Whse Journal Helper ori";
        Token: JsonToken;
        Lines: JsonArray;
    begin
        foreach Token in LineNos do
            if JournalLine.Get(TemplateName, BatchName, LocationCode, Token.AsValue().AsInteger()) then
                Lines.Add(Helper.LineJson(JournalLine));
        Clear(ResultJson);
        ResultJson.Add('status', 'Success');
        ResultJson.Add('journalTemplateName', TemplateName);
        ResultJson.Add('journalBatchName', BatchName);
        ResultJson.Add('locationCode', LocationCode);
        ResultJson.Add('lineNos', LineNos);
        if StagedOutput then
            StagedLines.AddStagedOutput(Lines, StagedFileNameTok, MessageTypeTok, ResultJson)
        else
            ResultJson.Add(LinesKeyTok, Lines);
        if StagedInput then
            ResultJson.Add('stagingConsumed', true);
    end;

    // Foundation's check has passed, so every value can be read. The checks of lines then run on all records.
    local procedure CheckStagedRecords(RequestJson: JsonObject; var Argument: Record "Message Argument ori"; JournalTemplate: Record "Warehouse Journal Template"; LocationCode: Code[10]; var PlannedLines: JsonArray): Boolean
    var
        FieldsObject: JsonObject;
        Taken: Dictionary of [Text, Decimal];
        NoOfRecords: Integer;
        RecordIndex: Integer;
        ProblemsLbl: Label '%1 problems in the staged records. Nothing was written.', Comment = '%1 = number of problems, is-IS=Fjöldi vandamála í vistuðu færslunum: %1. Ekkert var skrifað.';
    begin
        Clear(PlannedLines);
        if not StagedLines.Load(RequestJson, NoOfRecords, Argument) then
            exit(false);
        if not StagedLines.Precheck(Database::"Warehouse Journal Line", Argument) then
            exit(false);
        for RecordIndex := 1 to NoOfRecords do begin
            FieldsObject := StagedLines.GetRecord(RecordIndex, Argument);
            RefuseStagedFields(FieldsObject, RecordIndex, Argument);
            ReadOneLine(StagedLineObject(FieldsObject), RecordIndex - 1, Argument, true, JournalTemplate.Type = JournalTemplate.Type::Reclassification, true, LocationCode, Taken, PlannedLines);
        end;
        if not Argument.HasCollectedErrors() then
            exit(true);
        Argument.RespondWithCollectedErrors("Bifrost Error Code ori"::InvalidLine, StrSubstNo(ProblemsLbl, Argument.GetCollectedErrorsJson().Count()));
        exit(false);
    end;

    local procedure RefuseStagedFields(FieldsObject: JsonObject; RecordIndex: Integer; var Argument: Record "Message Argument ori")
    var
        FieldKey: Text;
        RequestKey: Text;
        FromRequestLbl: Label '%1 in record %2 is set by the request.', Comment = '%1 = field, %2 = record number, is-IS=%1 í færslu %2 ákvarðast af beiðninni.';
        FromRequestNextStepLbl: Label 'Remove the field from the record and send %1 in the request.', Comment = '%1 = request parameter, is-IS=Fjarlægðu reitinn úr færslunni og sendu %1 í beiðninni.';
        SystemFieldLbl: Label 'Business Central sets %1 itself, so record %2 cannot send it.', Comment = '%1 = field, %2 = record number, is-IS=Business Central fyllir sjálft út %1, svo ekki er hægt að senda reitinn í færslu %2.';
        NewTrackingLbl: Label 'Record %2 sends %1. This message type does not change lot, serial or package numbers or their dates.', Comment = '%1 = field, %2 = record number, is-IS=Færsla %2 sendir %1. Þessi skilaboðagerð breytir hvorki lotu-, rað- eða pakkanúmerum né dagsetningum þeirra.';
        RemoveNextStepLbl: Label 'Remove the field from the record.', Comment = 'is-IS=Fjarlægðu reitinn úr færslunni.';
        BlankUnitLbl: Label 'UnitofMeasureCode in record %1 is empty.', Comment = '%1 = record number, is-IS=UnitofMeasureCode í færslu %1 er autt.';
        BlankUnitNextStepLbl: Label 'Leave UnitofMeasureCode out to use the base unit of measure, or send a unit of measure of the item.', Comment = 'is-IS=Slepptu UnitofMeasureCode til að nota grunnmælieininguna, eða sendu mælieiningu vörunnar.';
    begin
        foreach FieldKey in FieldsObject.Keys() do
            case true of
                FieldKey in ['RegisteringDate', 'Whse_DocumentNo_']:
                    begin
                        RequestKey := 'documentNo';
                        if FieldKey = 'RegisteringDate' then
                            RequestKey := 'registeringDate';
                        Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(FromRequestLbl, FieldKey, RecordIndex), StagedParameter(RecordIndex, FieldKey), StagedText(FieldsObject, FieldKey), '', StrSubstNo(FromRequestNextStepLbl, RequestKey));
                    end;
                FieldKey in ['EntryType', 'Phys_Inventory', 'Qty_Base', 'Qty_Absolute', 'Qty_AbsoluteBase', 'Qty_Calculated', 'Qty_CalculatedBase', 'Qty_Phys_InventoryBase',
                             'Qty_perUnitofMeasure', 'Qty_RoundingPrecision', 'Qty_RoundingPrecisionBase', 'SourceType', 'SourceSubtype', 'SourceNo_', 'SourceLineNo_',
                             'SourceSublineNo_', 'SourceDocument', 'SourceCode', 'RegisteringNo_Series', 'FromBinTypeCode', 'Cubage', 'Weight', 'UserID',
                             'PhysInvtCountingPeriodCode', 'PhysInvtCountingPeriodType']:
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(SystemFieldLbl, FieldKey, RecordIndex), StagedParameter(RecordIndex, FieldKey), StagedText(FieldsObject, FieldKey), '', RemoveNextStepLbl);
                FieldKey in ['NewLotNo_', 'NewSerialNo_', 'NewPackageNo_', 'NewExpirationDate', 'WarrantyDate']:
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(NewTrackingLbl, FieldKey, RecordIndex), StagedParameter(RecordIndex, FieldKey), StagedText(FieldsObject, FieldKey), '', RemoveNextStepLbl);
                FieldKey = StagedField('unitOfMeasureCode'):
                    if StagedText(FieldsObject, FieldKey) = '' then
                        Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(BlankUnitLbl, RecordIndex), StagedParameter(RecordIndex, FieldKey), '', '', BlankUnitNextStepLbl);
            end;
    end;

    // The record in the shape of a line of lines, so that the same checks read it. An empty value counts as not sent.
    local procedure StagedLineObject(FieldsObject: JsonObject) LineObject: JsonObject
    var
        Values: Codeunit "Whse Msg Values ori";
        KeyName: Text;
        ValueText: Text;
        Quantity: Decimal;
        ExpirationDate: Date;
    begin
        foreach KeyName in StagedLineKeys() do begin
            ValueText := StagedText(FieldsObject, StagedField(KeyName));
            if ValueText <> '' then
                case KeyName of
                    'quantity':
                        begin
                            Evaluate(Quantity, ValueText, 9);
                            LineObject.Add(KeyName, Quantity);
                        end;
                    'expirationDate':
                        begin
                            Evaluate(ExpirationDate, ValueText, 9);
                            LineObject.Add(KeyName, Values.DateText(ExpirationDate));
                        end;
                    else
                        LineObject.Add(KeyName, UpperCase(ValueText));
                end;
        end;
    end;

    local procedure StagedLineKeys() Keys: List of [Text]
    var
        LineKeysTok: Label 'itemNo,variantCode,unitOfMeasureCode,zoneCode,binCode,fromZone,fromBin,toZone,toBin,quantity,lotNo,serialNo,packageNo,expirationDate', Locked = true;
    begin
        Keys := LineKeysTok.Split(',');
    end;

    local procedure StagedField(KeyName: Text): Text
    begin
        case KeyName of
            'itemNo', 'lotNo', 'serialNo', 'packageNo':
                exit(UpperCase(CopyStr(KeyName, 1, 1)) + CopyStr(KeyName, 2) + '_');
            'unitOfMeasureCode':
                exit('UnitofMeasureCode');
            'fromZone', 'fromBin', 'toZone', 'toBin':
                exit(UpperCase(CopyStr(KeyName, 1, 1)) + CopyStr(KeyName, 2) + 'Code');
            else
                exit(UpperCase(CopyStr(KeyName, 1, 1)) + CopyStr(KeyName, 2));
        end;
    end;

    local procedure StagedText(FieldsObject: JsonObject; FieldKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not FieldsObject.Get(FieldKey, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(DelChr(Token.AsValue().AsText(), '<>', ' '));
    end;

    local procedure StagedParameter(RecordIndex: Integer; FieldKey: Text): Text
    var
        ParameterTok: Label 'stagingId[%1].fields.%2', Comment = '%1 = 1-based record number, %2 = jsonName', Locked = true;
    begin
        exit(StrSubstNo(ParameterTok, RecordIndex, FieldKey));
    end;

    // The name of a line value as the caller sent it: a key of lines, or a field of a staged record.
    local procedure SentName(KeyName: Text): Text
    begin
        if StagedInput then
            exit(StagedField(KeyName));
        exit(KeyName);
    end;

    local procedure LineParameter(Index: Integer; KeyName: Text): Text
    var
        Values: Codeunit "Whse Msg Values ori";
    begin
        if StagedInput then
            exit(StagedParameter(Index + 1, StagedField(KeyName)));
        exit(Values.LineParameter(LinesKeyTok, Index, KeyName));
    end;

    local procedure ReadLines(Lines: JsonArray; var Argument: Record "Message Argument ori"; JournalTemplate: Record "Warehouse Journal Template"; TemplateFound: Boolean; BatchUsable: Boolean; LocationCode: Code[10]; var PlannedLines: JsonArray)
    var
        Values: Codeunit "Whse Msg Values ori";
        LineObject: JsonObject;
        Taken: Dictionary of [Text, Decimal];
        Index: Integer;
    begin
        Clear(PlannedLines);
        for Index := 0 to Lines.Count() - 1 do
            if Values.TryGetLineObject(Lines, Index, 'lines', Argument, LineObject) then
                ReadOneLine(LineObject, Index, Argument, TemplateFound, JournalTemplate.Type = JournalTemplate.Type::Reclassification, BatchUsable, LocationCode, Taken, PlannedLines);
    end;

    local procedure ReadOneLine(LineObject: JsonObject; Index: Integer; var Argument: Record "Message Argument ori"; TemplateFound: Boolean; Reclass: Boolean; BatchUsable: Boolean; LocationCode: Code[10]; var Taken: Dictionary of [Text, Decimal]; var PlannedLines: JsonArray)
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        Bin: Record Bin;
        FromBin: Record Bin;
        ToBin: Record Bin;
        Context: Codeunit "Whse Write Context ori";
        Values: Codeunit "Whse Msg Values ori";
        Planned: JsonObject;
        AllowedKeys: List of [Text];
        ItemText: Text;
        VariantText: Text;
        UomText: Text;
        ZoneText: Text;
        BinText: Text;
        FromBinText: Text;
        ToBinText: Text;
        LotText: Text;
        SerialText: Text;
        PackageText: Text;
        Quantity: Decimal;
        ExpirationDate: Date;
        ItemPresent: Boolean;
        VariantPresent: Boolean;
        UomPresent: Boolean;
        ZonePresent: Boolean;
        BinPresent: Boolean;
        FromBinPresent: Boolean;
        ToBinPresent: Boolean;
        LotPresent: Boolean;
        SerialPresent: Boolean;
        PackagePresent: Boolean;
        QuantityPresent: Boolean;
        ExpirationPresent: Boolean;
        ItemRead: Boolean;
        BinRead: Boolean;
        FromBinRead: Boolean;
        ToBinRead: Boolean;
        QuantityRead: Boolean;
        ErrorCount: Integer;
        FromZoneText: Text;
        ToZoneText: Text;
        FromZonePresent: Boolean;
        ToZonePresent: Boolean;
        MissingNextStep: Text;
        WrongBinKeyNextStep: Text;
        MissingLbl: Label 'Line %1 is missing %2.', Comment = '%1 = line position in the request, counted from 1, %2 = parameter, is-IS=Línu %1 vantar %2.';
        MissingNextStepLbl: Label 'Send itemNo, quantity and binCode (item journal) or fromBin and toBin (reclassification journal) on every line.', Comment = 'is-IS=Sendu itemNo, quantity og binCode (birgðabók) eða fromBin og toBin (endurflokkunarbók) á hverri línu.';
        MissingFieldNextStepLbl: Label 'Send ItemNo_, Quantity and BinCode (item journal) or FromBinCode and ToBinCode (reclassification journal) in every record.', Comment = 'is-IS=Sendu ItemNo_, Quantity og BinCode (birgðabók) eða FromBinCode og ToBinCode (endurflokkunarbók) í hverri færslu.';
        ZeroLbl: Label 'quantity on line %1 must not be zero.', Comment = '%1 = line position in the request, counted from 1, is-IS=quantity á línu %1 má ekki vera núll.';
        NegativeLbl: Label 'quantity on reclassification line %1 must be positive.', Comment = '%1 = line position in the request, counted from 1, is-IS=quantity á endurflokkunarlínu %1 verður að vera jákvætt.';
        QuantityNextStepLbl: Label 'Send a non-zero quantity; a reclassification quantity is positive.', Comment = 'is-IS=Sendu magn sem er ekki núll; magn endurflokkunar er jákvætt.';
        WrongBinKeyLbl: Label 'Line %1 sends %2, which this journal type does not use.', Comment = '%1 = line position in the request, counted from 1, %2 = parameter, is-IS=Lína %1 sendir %2, sem þessi bókartegund notar ekki.';
        WrongBinKeyNextStepLbl: Label 'Send binCode on an item journal line and fromBin and toBin on a reclassification line.', Comment = 'is-IS=Sendu binCode á línu í birgðabók og fromBin og toBin á endurflokkunarlínu.';
        WrongBinFieldNextStepLbl: Label 'Send BinCode in an item journal record, and FromBinCode and ToBinCode in a reclassification record.', Comment = 'is-IS=Sendu BinCode í færslu fyrir birgðabók, og FromBinCode og ToBinCode í færslu fyrir endurflokkunarbók.';
    begin
        AllowedKeys.Add('itemNo');
        AllowedKeys.Add('variantCode');
        AllowedKeys.Add('unitOfMeasureCode');
        AllowedKeys.Add('zoneCode');
        AllowedKeys.Add('binCode');
        AllowedKeys.Add('fromBin');
        AllowedKeys.Add('toBin');
        AllowedKeys.Add('quantity');
        AllowedKeys.Add('lotNo');
        AllowedKeys.Add('serialNo');
        AllowedKeys.Add('packageNo');
        AllowedKeys.Add('expirationDate');
        MissingNextStep := MissingNextStepLbl;
        WrongBinKeyNextStep := WrongBinKeyNextStepLbl;
        if StagedInput then begin
            AllowedKeys.Add('fromZone');
            AllowedKeys.Add('toZone');
            MissingNextStep := MissingFieldNextStepLbl;
            WrongBinKeyNextStep := WrongBinFieldNextStepLbl;
        end;
        ErrorCount := Argument.GetCollectedErrorsJson().Count();
        Values.RefuseUnknownKeys(LineObject, AllowedKeys, Argument, 'lines', Index);
        ItemRead := Context.ReadText(LineObject, 'itemNo', MaxStrLen(Item."No."), Argument, ItemText, ItemPresent, LineParameter(Index, 'itemNo'));
        Context.ReadText(LineObject, 'variantCode', 10, Argument, VariantText, VariantPresent, LineParameter(Index, 'variantCode'));
        Context.ReadText(LineObject, 'unitOfMeasureCode', 10, Argument, UomText, UomPresent, LineParameter(Index, 'unitOfMeasureCode'));
        Context.ReadText(LineObject, 'zoneCode', 10, Argument, ZoneText, ZonePresent, LineParameter(Index, 'zoneCode'));
        // Only a staged record can hold fromZone and toZone; on a line they are unknown keys.
        if StagedInput then begin
            Context.ReadText(LineObject, 'fromZone', 10, Argument, FromZoneText, FromZonePresent, LineParameter(Index, 'fromZone'));
            Context.ReadText(LineObject, 'toZone', 10, Argument, ToZoneText, ToZonePresent, LineParameter(Index, 'toZone'));
        end;
        BinRead := Context.ReadText(LineObject, 'binCode', 20, Argument, BinText, BinPresent, LineParameter(Index, 'binCode'));
        FromBinRead := Context.ReadText(LineObject, 'fromBin', 20, Argument, FromBinText, FromBinPresent, LineParameter(Index, 'fromBin'));
        ToBinRead := Context.ReadText(LineObject, 'toBin', 20, Argument, ToBinText, ToBinPresent, LineParameter(Index, 'toBin'));
        Context.ReadText(LineObject, 'lotNo', 50, Argument, LotText, LotPresent, LineParameter(Index, 'lotNo'));
        Context.ReadText(LineObject, 'serialNo', 50, Argument, SerialText, SerialPresent, LineParameter(Index, 'serialNo'));
        Context.ReadText(LineObject, 'packageNo', 50, Argument, PackageText, PackagePresent, LineParameter(Index, 'packageNo'));
        QuantityRead := Context.ReadDecimal(LineObject, 'quantity', Argument, Quantity, QuantityPresent, LineParameter(Index, 'quantity'));
        Values.ReadDate(LineObject, 'expirationDate', Argument, ExpirationDate, ExpirationPresent, LineParameter(Index, 'expirationDate'));
        // A missing value is reported next to the format errors of the same line (#68); a key with a format error
        // is not also reported as missing.
        if ItemRead and not ItemPresent then
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, Index + 1, SentName('itemNo')), LineParameter(Index, 'itemNo'), '', '', MissingNextStep);
        if QuantityRead and not QuantityPresent then
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, Index + 1, SentName('quantity')), LineParameter(Index, 'quantity'), '', '', MissingNextStep);
        if TemplateFound and Reclass then begin
            if BinPresent then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(WrongBinKeyLbl, Index + 1, SentName('binCode')), LineParameter(Index, 'binCode'), BinText, '', WrongBinKeyNextStep);
            if ZonePresent then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(WrongBinKeyLbl, Index + 1, SentName('zoneCode')), LineParameter(Index, 'zoneCode'), ZoneText, '', WrongBinKeyNextStep);
            if FromBinRead and not FromBinPresent then
                Argument.AddError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, Index + 1, SentName('fromBin')), LineParameter(Index, 'fromBin'), '', '', MissingNextStep);
            if ToBinRead and not ToBinPresent then
                Argument.AddError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, Index + 1, SentName('toBin')), LineParameter(Index, 'toBin'), '', '', MissingNextStep);
        end;
        if TemplateFound and not Reclass then begin
            if FromBinPresent then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(WrongBinKeyLbl, Index + 1, SentName('fromBin')), LineParameter(Index, 'fromBin'), FromBinText, '', WrongBinKeyNextStep);
            if ToBinPresent then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(WrongBinKeyLbl, Index + 1, SentName('toBin')), LineParameter(Index, 'toBin'), ToBinText, '', WrongBinKeyNextStep);
            if FromZonePresent then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(WrongBinKeyLbl, Index + 1, SentName('fromZone')), LineParameter(Index, 'fromZone'), FromZoneText, '', WrongBinKeyNextStep);
            if ToZonePresent then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(WrongBinKeyLbl, Index + 1, SentName('toZone')), LineParameter(Index, 'toZone'), ToZoneText, '', WrongBinKeyNextStep);
            if BinRead and not BinPresent then
                Argument.AddError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, Index + 1, SentName('binCode')), LineParameter(Index, 'binCode'), '', '', MissingNextStep);
        end;
        if QuantityPresent then begin
            if Quantity = 0 then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ZeroLbl, Index + 1), LineParameter(Index, 'quantity'), '0', '', QuantityNextStepLbl);
            if TemplateFound and Reclass and (Quantity < 0) then
                Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(NegativeLbl, Index + 1), LineParameter(Index, 'quantity'), Format(Quantity, 0, 9), '', QuantityNextStepLbl);
        end;
        if Argument.GetCollectedErrorsJson().Count() <> ErrorCount then
            exit;
        if not BatchUsable then
            exit;
        if not ResolveItem(Argument, Index, ItemText, VariantText, UomText, Item, ItemUnitOfMeasure) then
            exit;
        if Reclass then begin
            if not ResolveBin(Argument, Index, 'fromBin', LocationCode, FromBinText, FromBin) then
                exit;
            if not ResolveBin(Argument, Index, 'toBin', LocationCode, ToBinText, ToBin) then
                exit;
            if FromZonePresent then
                if not CheckZone(Argument, Index, 'fromZone', FromZoneText, FromBin) then
                    exit;
            if ToZonePresent then
                if not CheckZone(Argument, Index, 'toZone', ToZoneText, ToBin) then
                    exit;
        end else begin
            if not ResolveBin(Argument, Index, 'binCode', LocationCode, BinText, Bin) then
                exit;
            if ZonePresent then
                if not CheckZone(Argument, Index, 'zoneCode', ZoneText, Bin) then
                    exit;
        end;
        if not CheckTracking(Argument, Index, Item."No.", Quantity * ItemUnitOfMeasure."Qty. per Unit of Measure", LotText, SerialText, PackageText) then
            exit;
        if Reclass then begin
            if not CheckBinContent(Argument, Index, LocationCode, FromBin.Code, Item."No.", CopyStr(VariantText, 1, 10), ItemUnitOfMeasure, Quantity, LotText, SerialText, PackageText, Taken) then
                exit;
        end else
            if Quantity < 0 then
                if not CheckBinContent(Argument, Index, LocationCode, Bin.Code, Item."No.", CopyStr(VariantText, 1, 10), ItemUnitOfMeasure, -Quantity, LotText, SerialText, PackageText, Taken) then
                    exit;
        Planned.Add('itemNo', Item."No.");
        Planned.Add('variantCode', VariantText);
        Planned.Add('unitOfMeasureCode', ItemUnitOfMeasure.Code);
        Planned.Add('binCode', Bin.Code);
        Planned.Add('zoneCode', Bin."Zone Code");
        Planned.Add('fromBin', FromBin.Code);
        Planned.Add('fromZone', FromBin."Zone Code");
        Planned.Add('toBin', ToBin.Code);
        Planned.Add('toZone', ToBin."Zone Code");
        Planned.Add('quantity', Quantity);
        Planned.Add('lotNo', LotText);
        Planned.Add('serialNo', SerialText);
        Planned.Add('packageNo', PackageText);
        Planned.Add('expirationDate', Values.DateText(ExpirationDate));
        PlannedLines.Add(Planned);
    end;

    local procedure ResolveItem(var Argument: Record "Message Argument ori"; Index: Integer; ItemText: Text; VariantText: Text; UomText: Text; var Item: Record Item; var ItemUnitOfMeasure: Record "Item Unit of Measure"): Boolean
    var
        ItemVariant: Record "Item Variant";
        UomCode: Code[10];
        NotFoundLbl: Label '%1 %2 was not found.', Comment = '%1 = table caption, %2 = value, is-IS=%1 %2 fannst ekki.';
        NotFoundNextStepLbl: Label 'Check the value and send the request again.', Comment = 'is-IS=Athugaðu gildið og sendu beiðnina aftur.';
    begin
        Item.SetLoadFields("No.", "Base Unit of Measure");
        if not Item.Get(CopyStr(ItemText, 1, MaxStrLen(Item."No."))) then begin
            Argument.AddError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, Item.TableCaption(), ItemText), LineParameter(Index, 'itemNo'), ItemText, '', NotFoundNextStepLbl);
            exit(false);
        end;
        if VariantText <> '' then begin
            ItemVariant.SetLoadFields("Item No.", Code);
            if not ItemVariant.Get(Item."No.", CopyStr(VariantText, 1, MaxStrLen(ItemVariant.Code))) then begin
                Argument.AddError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, ItemVariant.TableCaption(), VariantText), LineParameter(Index, 'variantCode'), VariantText, '', NotFoundNextStepLbl);
                exit(false);
            end;
        end;
        UomCode := CopyStr(UomText, 1, MaxStrLen(UomCode));
        if UomCode = '' then
            UomCode := Item."Base Unit of Measure";
        ItemUnitOfMeasure.SetLoadFields("Item No.", Code, "Qty. per Unit of Measure");
        if not ItemUnitOfMeasure.Get(Item."No.", UomCode) then begin
            Argument.AddError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, ItemUnitOfMeasure.TableCaption(), UomCode), LineParameter(Index, 'unitOfMeasureCode'), UomCode, '', NotFoundNextStepLbl);
            exit(false);
        end;
        exit(true);
    end;

    local procedure ResolveBin(var Argument: Record "Message Argument ori"; Index: Integer; KeyName: Text; LocationCode: Code[10]; BinText: Text; var Bin: Record Bin): Boolean
    var
        NotFoundLbl: Label 'Bin %1 was not found at location %2.', Comment = '%1 = bin, %2 = location, is-IS=Hólf %1 fannst ekki á staðsetningu %2.';
        NotFoundNextStepLbl: Label 'Check the bin with Warehouse.Bin.Get.', Comment = 'is-IS=Athugaðu hólfið með Warehouse.Bin.Get.';
    begin
        Bin.SetLoadFields("Location Code", Code, "Zone Code");
        if Bin.Get(LocationCode, CopyStr(BinText, 1, MaxStrLen(Bin.Code))) then
            exit(true);
        Argument.AddError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, BinText, LocationCode), LineParameter(Index, KeyName), BinText, '', NotFoundNextStepLbl);
        exit(false);
    end;

    local procedure CheckZone(var Argument: Record "Message Argument ori"; Index: Integer; KeyName: Text; ZoneText: Text; Bin: Record Bin): Boolean
    var
        NextStep: Text;
        ZoneConflictLbl: Label 'Bin %1 is not in zone %2.', Comment = '%1 = bin, %2 = zone, is-IS=Hólf %1 er ekki á svæði %2.';
        ZoneConflictNextStepLbl: Label 'Send a zone that holds the bin, or omit zoneCode.', Comment = 'is-IS=Sendu svæði sem inniheldur hólfið, eða slepptu zoneCode.';
        ZoneFieldNextStepLbl: Label 'Send a zone that holds the bin, or leave %1 out.', Comment = '%1 = field, is-IS=Sendu svæði sem inniheldur hólfið, eða slepptu %1.';
    begin
        if UpperCase(ZoneText) = UpperCase(Bin."Zone Code") then
            exit(true);
        NextStep := ZoneConflictNextStepLbl;
        if StagedInput then
            NextStep := StrSubstNo(ZoneFieldNextStepLbl, SentName(KeyName));
        Argument.AddError("Bifrost Error Code ori"::ConflictingIdentifiers, StrSubstNo(ZoneConflictLbl, Bin.Code, ZoneText), LineParameter(Index, KeyName), ZoneText, Bin."Zone Code", NextStep);
        exit(false);
    end;

    local procedure CheckTracking(var Argument: Record "Message Argument ori"; Index: Integer; ItemNo: Code[20]; QuantityBase: Decimal; LotText: Text; SerialText: Text; PackageText: Text): Boolean
    var
        TempWhseItemTrackingSetup: Record "Item Tracking Setup" temporary;
        ItemTrackingMgt: Codeunit "Item Tracking Management";
        KeyName: Text;
        NextStep: Text;
        NoTrackingLbl: Label 'Item %1 does not use warehouse item tracking, so line %2 cannot carry lot, serial or package numbers.', Comment = '%1 = item, %2 = line position in the request, counted from 1, is-IS=Vara %1 notar ekki vörurakningu í vöruhúsi, svo lína %2 getur ekki borið lotu-, rað- eða pakkanúmer.';
        NoTrackingNextStepLbl: Label 'Remove lotNo, serialNo and packageNo from the line.', Comment = 'is-IS=Fjarlægðu lotNo, serialNo og packageNo af línunni.';
        NoTrackingFieldNextStepLbl: Label 'Remove LotNo_, SerialNo_ and PackageNo_ from the record.', Comment = 'is-IS=Fjarlægðu LotNo_, SerialNo_ og PackageNo_ úr færslunni.';
        SerialLbl: Label 'Line %1 carries serial number %2 for more than one base unit.', Comment = '%1 = line position in the request, counted from 1, %2 = serial no., is-IS=Lína %1 ber raðnúmer %2 fyrir meira en eina grunneiningu.';
        SerialNextStepLbl: Label 'Send one line per serial number with quantity 1.', Comment = 'is-IS=Sendu eina línu fyrir hvert raðnúmer með magnið 1.';
    begin
        if (LotText = '') and (SerialText = '') and (PackageText = '') then
            exit(true);
        if not ItemTrackingMgt.GetWhseItemTrkgSetup(ItemNo, TempWhseItemTrackingSetup) then begin
            KeyName := 'lotNo';
            NextStep := NoTrackingNextStepLbl;
            if StagedInput then begin
                NextStep := NoTrackingFieldNextStepLbl;
                if LotText = '' then
                    KeyName := 'serialNo';
                if (LotText = '') and (SerialText = '') then
                    KeyName := 'packageNo';
            end;
            Argument.AddError("Bifrost Error Code ori"::InvalidLine, StrSubstNo(NoTrackingLbl, ItemNo, Index + 1), LineParameter(Index, KeyName), LotText + SerialText + PackageText, '', NextStep);
            exit(false);
        end;
        if (SerialText <> '') and (Abs(QuantityBase) <> 1) then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidLine, StrSubstNo(SerialLbl, Index + 1, SerialText), LineParameter(Index, 'serialNo'), SerialText, '1', SerialNextStepLbl);
            exit(false);
        end;
        exit(true);
    end;

    local procedure CheckBinContent(var Argument: Record "Message Argument ori"; Index: Integer; LocationCode: Code[10]; BinCode: Code[20]; ItemNo: Code[20]; VariantCode: Code[10]; ItemUnitOfMeasure: Record "Item Unit of Measure"; Quantity: Decimal; LotText: Text; SerialText: Text; PackageText: Text; var Taken: Dictionary of [Text, Decimal]): Boolean
    var
        BinContent: Record "Bin Content";
        Available: Decimal;
        AlreadyTaken: Decimal;
        Requested: Decimal;
        TakenKey: Text;
        ShortLbl: Label 'Bin %1 holds %2 base units of item %3 that can be taken; line %4 asks for %5.', Comment = '%1 = bin, %2 = available, %3 = item, %4 = line position in the request, counted from 1, %5 = requested, is-IS=Hólf %1 geymir %2 grunneiningar af vöru %3 sem má taka; lína %4 biður um %5.';
        ShortNextStepLbl: Label 'Read Warehouse.BinContent.Get.', Comment = 'is-IS=Lestu Warehouse.BinContent.Get.';
    begin
        Requested := Quantity * ItemUnitOfMeasure."Qty. per Unit of Measure";
        TakenKey := BinCode + '|' + ItemNo + '|' + VariantCode + '|' + ItemUnitOfMeasure.Code + '|' + LotText + '|' + SerialText + '|' + PackageText;
        if Taken.ContainsKey(TakenKey) then
            AlreadyTaken := Taken.Get(TakenKey);
        Available := 0;
        if BinContent.Get(LocationCode, BinCode, ItemNo, VariantCode, ItemUnitOfMeasure.Code) then begin
            if LotText <> '' then
                BinContent.SetRange("Lot No. Filter", LotText);
            if SerialText <> '' then
                BinContent.SetRange("Serial No. Filter", SerialText);
            if PackageText <> '' then
                BinContent.SetRange("Package No. Filter", PackageText);
            Available := BinContent.CalcQtyAvailToTake(0);
        end;
        if Requested + AlreadyTaken > Available then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidLine, StrSubstNo(ShortLbl, BinCode, Available - AlreadyTaken, ItemNo, Index + 1, Requested), LineParameter(Index, 'quantity'), Format(Quantity, 0, 9), Format(Available - AlreadyTaken, 0, 9), ShortNextStepLbl);
            exit(false);
        end;
        if Taken.ContainsKey(TakenKey) then
            Taken.Set(TakenKey, AlreadyTaken + Requested)
        else
            Taken.Add(TakenKey, Requested);
        exit(true);
    end;

    local procedure InsertLine(Payload: JsonObject; LineObject: JsonObject; JournalTemplate: Record "Warehouse Journal Template"; LineNo: Integer; var LastLine: Record "Warehouse Journal Line")
    var
        JournalLine: Record "Warehouse Journal Line";
    begin
        StartLine(JournalLine, LastLine, LineNo);
        JournalLine.Insert(true);
        ValidateRequestValues(JournalLine, Payload);
        ValidateLineValues(JournalLine, LineObject, JournalTemplate.Type = JournalTemplate.Type::Reclassification, 0);
        JournalLine.Modify(true);
        InsertTracking(JournalLine, LineObject, JournalTemplate.Type = JournalTemplate.Type::Reclassification);
        LastLine := JournalLine;
    end;

    // The values of lines are validated first, exactly as on the lines path: Business Central compares them with the old
    // values (a negative quantity swaps the bins), and Foundation's Apply does not keep the old value in every version.
    // Apply then writes every field of the record; the values it repeats are the same.
    local procedure InsertStagedLine(Payload: JsonObject; LineObject: JsonObject; JournalTemplate: Record "Warehouse Journal Template"; LineNo: Integer; RecordIndex: Integer; var LastLine: Record "Warehouse Journal Line")
    var
        JournalLine: Record "Warehouse Journal Line";
        RecRef: RecordRef;
        LineDescription: Text[100];
        Reclass: Boolean;
    begin
        Reclass := JournalTemplate.Type = JournalTemplate.Type::Reclassification;
        StagedLines.SetRecordContext(RecordIndex, TempStagedArgument);
        StartLine(JournalLine, LastLine, LineNo);
        ValidateRequestValues(JournalLine, Payload);
        ValidateLineValues(JournalLine, LineObject, Reclass, RecordIndex);
        LineDescription := JournalLine.Description;
        RecRef.GetTable(JournalLine);
        StagedLines.Apply(RecRef, RecordIndex, FixedOrder(Reclass), TempStagedArgument);
        RecRef.SetTable(JournalLine);
        RecRef.Close();
        StagedLines.SetRecordContext(RecordIndex, TempStagedArgument);
        // As on the lines path, the tracking values are kept on the warehouse item tracking line only.
        JournalLine."Serial No." := '';
        JournalLine."Lot No." := '';
        JournalLine."Package No." := '';
        JournalLine."Expiration Date" := 0D;
        // The repeated item number brings the item description back over the one of the variant.
        if not StagedLines.GetRecord(RecordIndex, TempStagedArgument).Contains('Description') then
            JournalLine.Description := LineDescription;
        JournalLine.Insert(true);
        InsertTracking(JournalLine, LineObject, Reclass);
        LastLine := JournalLine;
    end;

    // The bin fields the journal type does not use can only be empty. They come first, so that the used ones have the last word.
    local procedure FixedOrder(Reclass: Boolean) FieldNos: List of [Integer]
    var
        JournalLine: Record "Warehouse Journal Line";
    begin
        // Before the tracking numbers, so that the date is not compared with entries of the lot, as on the lines path.
        FieldNos.Add(JournalLine.FieldNo("Expiration Date"));
        FieldNos.Add(JournalLine.FieldNo("Item No."));
        FieldNos.Add(JournalLine.FieldNo("Variant Code"));
        FieldNos.Add(JournalLine.FieldNo("Unit of Measure Code"));
        if Reclass then begin
            FieldNos.Add(JournalLine.FieldNo("Zone Code"));
            FieldNos.Add(JournalLine.FieldNo("Bin Code"));
        end;
        FieldNos.Add(JournalLine.FieldNo("From Zone Code"));
        FieldNos.Add(JournalLine.FieldNo("From Bin Code"));
        FieldNos.Add(JournalLine.FieldNo("To Zone Code"));
        FieldNos.Add(JournalLine.FieldNo("To Bin Code"));
        if not Reclass then begin
            FieldNos.Add(JournalLine.FieldNo("Zone Code"));
            FieldNos.Add(JournalLine.FieldNo("Bin Code"));
        end;
        FieldNos.Add(JournalLine.FieldNo(Quantity));
    end;

    local procedure StartLine(var JournalLine: Record "Warehouse Journal Line"; LastLine: Record "Warehouse Journal Line"; LineNo: Integer)
    begin
        JournalLine.Init();
        JournalLine.Validate("Journal Template Name", LastLine."Journal Template Name");
        JournalLine.Validate("Journal Batch Name", LastLine."Journal Batch Name");
        JournalLine.Validate("Location Code", LastLine."Location Code");
        JournalLine."Line No." := LineNo;
        JournalLine.SetUpNewLine(LastLine);
    end;

    local procedure ValidateRequestValues(var JournalLine: Record "Warehouse Journal Line"; Payload: JsonObject)
    var
        Values: Codeunit "Whse Msg Values ori";
    begin
        if Values.DateValue(Payload, 'registeringDate') <> 0D then
            JournalLine.Validate("Registering Date", Values.DateValue(Payload, 'registeringDate'));
        if Values.TextValue(Payload, 'documentNo') <> '' then
            JournalLine.Validate("Whse. Document No.", CopyStr(Values.TextValue(Payload, 'documentNo'), 1, MaxStrLen(JournalLine."Whse. Document No.")));
    end;

    local procedure ValidateLineValues(var JournalLine: Record "Warehouse Journal Line"; LineObject: JsonObject; Reclass: Boolean; RecordIndex: Integer)
    var
        Values: Codeunit "Whse Msg Values ori";
    begin
        NameField(RecordIndex, 'itemNo');
        JournalLine.Validate("Item No.", CopyStr(Values.TextValue(LineObject, 'itemNo'), 1, MaxStrLen(JournalLine."Item No.")));
        NameField(RecordIndex, 'variantCode');
        if Values.TextValue(LineObject, 'variantCode') <> '' then
            JournalLine.Validate("Variant Code", CopyStr(Values.TextValue(LineObject, 'variantCode'), 1, MaxStrLen(JournalLine."Variant Code")));
        NameField(RecordIndex, 'unitOfMeasureCode');
        JournalLine.Validate("Unit of Measure Code", CopyStr(Values.TextValue(LineObject, 'unitOfMeasureCode'), 1, MaxStrLen(JournalLine."Unit of Measure Code")));
        if Reclass then begin
            NameField(RecordIndex, 'fromBin');
            JournalLine.Validate("From Zone Code", CopyStr(Values.TextValue(LineObject, 'fromZone'), 1, MaxStrLen(JournalLine."From Zone Code")));
            JournalLine.Validate("From Bin Code", CopyStr(Values.TextValue(LineObject, 'fromBin'), 1, MaxStrLen(JournalLine."From Bin Code")));
            NameField(RecordIndex, 'toBin');
            JournalLine.Validate("To Zone Code", CopyStr(Values.TextValue(LineObject, 'toZone'), 1, MaxStrLen(JournalLine."To Zone Code")));
            JournalLine.Validate("To Bin Code", CopyStr(Values.TextValue(LineObject, 'toBin'), 1, MaxStrLen(JournalLine."To Bin Code")));
        end else begin
            NameField(RecordIndex, 'binCode');
            JournalLine.Validate("Zone Code", CopyStr(Values.TextValue(LineObject, 'zoneCode'), 1, MaxStrLen(JournalLine."Zone Code")));
            JournalLine.Validate("Bin Code", CopyStr(Values.TextValue(LineObject, 'binCode'), 1, MaxStrLen(JournalLine."Bin Code")));
        end;
        NameField(RecordIndex, 'quantity');
        JournalLine.Validate(Quantity, Values.DecimalValue(LineObject, 'quantity'));
    end;

    // An error of Business Central then names the field of the staged record.
    local procedure NameField(RecordIndex: Integer; KeyName: Text)
    begin
        if StagedInput then
            TempStagedArgument.SetErrorContext(StagedParameter(RecordIndex, StagedField(KeyName)), '', '');
    end;

    local procedure InsertTracking(JournalLine: Record "Warehouse Journal Line"; LineObject: JsonObject; Reclass: Boolean)
    var
        TrackingLine: Record "Whse. Item Tracking Line";
        Values: Codeunit "Whse Msg Values ori";
        LotNo: Code[50];
        SerialNo: Code[50];
        PackageNo: Code[50];
    begin
        LotNo := CopyStr(Values.TextValue(LineObject, 'lotNo'), 1, MaxStrLen(LotNo));
        SerialNo := CopyStr(Values.TextValue(LineObject, 'serialNo'), 1, MaxStrLen(SerialNo));
        PackageNo := CopyStr(Values.TextValue(LineObject, 'packageNo'), 1, MaxStrLen(PackageNo));
        if (LotNo = '') and (SerialNo = '') and (PackageNo = '') then
            exit;
        TrackingLine.Init();
        TrackingLine."Entry No." := TrackingLine.GetLastEntryNo() + 1;
        TrackingLine.SetSource(Database::"Warehouse Journal Line", 0, JournalLine."Journal Batch Name", JournalLine."Line No.", JournalLine."Journal Template Name", 0);
        TrackingLine.Validate("Item No.", JournalLine."Item No.");
        TrackingLine.Validate("Location Code", JournalLine."Location Code");
        TrackingLine.Validate("Variant Code", JournalLine."Variant Code");
        TrackingLine.Validate("Qty. per Unit of Measure", JournalLine."Qty. per Unit of Measure");
        TrackingLine.Validate("Quantity (Base)", Abs(JournalLine."Qty. (Base)"));
        TrackingLine.Validate("Serial No.", SerialNo);
        TrackingLine.Validate("Lot No.", LotNo);
        TrackingLine.Validate("Package No.", PackageNo);
        if Reclass then begin
            TrackingLine."New Serial No." := SerialNo;
            TrackingLine."New Lot No." := LotNo;
            TrackingLine."New Package No." := PackageNo;
        end;
        if Values.DateValue(LineObject, 'expirationDate') <> 0D then begin
            TrackingLine.Validate("Expiration Date", Values.DateValue(LineObject, 'expirationDate'));
            if Reclass then
                TrackingLine."New Expiration Date" := TrackingLine."Expiration Date";
        end;
        TrackingLine.Insert(true);
    end;

    local procedure LinesField(ContractMgt: Codeunit "Msg Contract Mgt ori"; Description: Text): JsonObject
    var
        LineFields: JsonArray;
        Lines: JsonObject;
    begin
        LineFields.Add(ContractMgt.ResponseField('lineNo', 'integer', 'Journal line number.'));
        LineFields.Add(ContractMgt.ResponseField('itemNo', 'string', 'Item number.'));
        LineFields.Add(ContractMgt.ResponseField('variantCode', 'string', 'Variant code.'));
        LineFields.Add(ContractMgt.ResponseField('unitOfMeasureCode', 'string', 'Unit of measure.'));
        LineFields.Add(ContractMgt.ResponseField('entryType', 'string', 'Positive Adjmt., Negative Adjmt. or Movement.'));
        LineFields.Add(ContractMgt.ResponseField('zoneCode', 'string', 'Zone of an item journal line.'));
        LineFields.Add(ContractMgt.ResponseField('binCode', 'string', 'Bin of an item journal line.'));
        LineFields.Add(ContractMgt.ResponseField('fromBin', 'string', 'Bin the quantity is taken from.'));
        LineFields.Add(ContractMgt.ResponseField('toBin', 'string', 'Bin the quantity is placed in.'));
        LineFields.Add(ContractMgt.ResponseField('quantity', 'number', 'Quantity of the line.'));
        LineFields.Add(ContractMgt.ResponseField('qtyCalculated', 'number', 'Calculated quantity, used by physical inventory lines.'));
        LineFields.Add(ContractMgt.ResponseField('qtyPhysInventory', 'number', 'Counted quantity, used by physical inventory lines.'));
        LineFields.Add(ContractMgt.ResponseField('lotNo', 'string', 'Lot number of a tracked line.'));
        LineFields.Add(ContractMgt.ResponseField('serialNo', 'string', 'Serial number of a tracked line.'));
        LineFields.Add(ContractMgt.ResponseField('packageNo', 'string', 'Package number of a tracked line.'));
        LineFields.Add(ContractMgt.ResponseField('whseDocumentNo', 'string', 'Warehouse document number.'));
        LineFields.Add(ContractMgt.ResponseField('registeringDate', 'string', 'Registering date, YYYY-MM-DD.'));
        Lines.Add('name', 'lines');
        Lines.Add('type', 'array');
        Lines.Add('description', Description);
        Lines.Add('children', LineFields);
        exit(Lines);
    end;

    [InternalEvent(false)]
    local procedure OnAfterConsumeStagedLines()
    begin
    end;

    // Apply writes SerialNo_ on the journal line for a moment, where Business Central refuses quantity -1. The lines path
    // never writes it there, and CheckTracking has already required one base unit.
    [EventSubscriber(ObjectType::Table, Database::"Warehouse Journal Line", 'OnBeforeCheckSerialNoTrackedQuantity', '', false, false)]
    local procedure SkipSerialCheckOfTheLine(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    local procedure HasWritePermission(): Boolean
    var
        JournalLine: Record "Warehouse Journal Line";
        TrackingLine: Record "Whse. Item Tracking Line";
    begin
        exit(JournalLine.WritePermission() and TrackingLine.WritePermission());
    end;
}
