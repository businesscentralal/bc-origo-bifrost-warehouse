namespace Origo.Bifrost.Warehouse;

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Request;
using Microsoft.Warehouse.Setup;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Item;
using Microsoft.Sales.Document;
using Microsoft.Purchases.Document;
using Microsoft.Service.Document;
using Origo.Bifrost;

/// <summary>
/// Shared contract chapters for the Warehouse message types.
/// </summary>
codeunit 10078459 "Whse Contract Parts ori"
{
    Access = Internal;

    internal procedure RecordEnvelope(SubjectForms: List of [Text]; SubjectDescription: Text; DataRequired: Boolean): JsonObject
    var
        Envelope: JsonObject;
        Subject: JsonObject;
        Forms: JsonArray;
        Form: Text;
    begin
        foreach Form in SubjectForms do
            Forms.Add(Form);
        Subject.Add('use', 'optional');
        Subject.Add('forms', Forms);
        Subject.Add('description', SubjectDescription);
        Envelope.Add('subject', Subject);
        Envelope.Add('dataRequired', DataRequired);
        Envelope.Add('version', '1.0');
        Envelope.Add('contentType', 'text/json');
        exit(Envelope);
    end;

    internal procedure RecordTarget(RecordName: Text; DataKeys: Text): JsonArray
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Target: JsonArray;
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'guid', 'The SystemId of the ' + RecordName + '.'));
        Target.Add(ContractMgt.TargetEntry('subject', 'document no.', 'The No. of the ' + RecordName + '.'));
        Target.Add(ContractMgt.TargetEntry('data.' + DataKeys, 'guid or document no.', 'The identifier keys accepted for the ' + RecordName + '. Every supplied identifier is tried; conflicting identifiers are refused.'));
        exit(Target);
    end;

    internal procedure ActivityTarget(ActivityName: Text; NumberKey: Text): JsonArray
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Target: JsonArray;
    begin
        Target.Add(ContractMgt.TargetEntry('subject', 'guid', 'The SystemId of the Warehouse Activity Header.'));
        Target.Add(ContractMgt.TargetEntry('subject', 'activity no.', 'The number of the ' + ActivityName + '.'));
        Target.Add(ContractMgt.TargetEntry('data.systemId, data.recordSystemId, data.id', 'guid', 'The SystemId of the Warehouse Activity Header.'));
        Target.Add(ContractMgt.TargetEntry('data.' + NumberKey + ', data.no', 'activity no.', 'The number of the ' + ActivityName + '.'));
        exit(Target);
    end;

    internal procedure AddPagingParameters(var Parameters: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(ContractMgt.Parameter('skip', 'integer', false, 'Number of matching records to skip. Defaults to 0.'));
        Parameters.Add(ContractMgt.Parameter('take', 'integer', false, 'Maximum number of records to return. The default is 100, and 0 also gives the default. A value over 1000 is read as 1000; take in the answer shows the value that was used.'));
    end;

    /// <summary>
    /// Lists the skip and take refusals of a paged read, each with the nextStep the answer gives (#74). A negative value
    /// is InvalidParameter; a value that is not a whole number is InvalidParameterFormat. When skip or take is the only
    /// problem, the platform answers it; when the type has already collected other problems, the type adds the paging
    /// problem to errors[] of the MultipleErrors answer with the paging nextStep.
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    /// <param name="CollectedWithOtherProblems">True for the types that report a bad skip or take together with the other request problems.</param>
    internal procedure AddPagingErrors(var Errors: JsonArray; CollectedWithOtherProblems: Boolean)
    var
        Context: Codeunit "Whse Write Context ori";
        IntegerNextStepLbl: Label 'Send the value as an integer.', Comment = 'is-IS=Sendu gildið sem heiltölu.';
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameter,
            'skip or take is negative. The parameter names the key and expected says zero or greater.',
            Context.PagingNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'skip or take is not a whole number. The parameter names the key.',
            IntegerNextStepLbl));
        if CollectedWithOtherProblems then
            Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
                'skip or take is not a whole number and another request value failed too; its entry in errors[] of the MultipleErrors answer has this nextStep.',
                Context.PagingNextStep()));
    end;

    /// <summary>Declares the paging refusals answered by the collecting reader, including a single bad value.</summary>
    /// <param name="Errors">Receives the negative-value and format errors with the collecting reader's nextStep.</param>
    internal procedure AddCollectedPagingErrors(var Errors: JsonArray)
    var
        Context: Codeunit "Whse Write Context ori";
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameter,
            'skip or take is negative. The parameter names the key and expected says zero or greater.',
            Context.PagingNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'skip or take is not a whole number. A single problem is answered directly; several are listed in errors[] of MultipleErrors.',
            Context.PagingNextStep()));
    end;

    /// <summary>
    /// Lists the date refusals of a type, each with the nextStep the answer gives (#74). A local day-month-year date such as
    /// 20.10.2026 or 20-10-2026 is answered with the value to send back, e.g. "Resend shipmentDateFrom as 2026-10-20.";
    /// the help lists that nextStep as the pattern "Resend &lt;parameter&gt; as YYYY-MM-DD.". Any other unreadable date gets
    /// the fallback nextStep.
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    /// <param name="DateKeys">The date keys of the type, comma separated.</param>
    /// <param name="FallbackNextStep">The nextStep of a date that is not a local day-month-year date.</param>
    internal procedure AddDateErrors(var Errors: JsonArray; DateKeys: Text; FallbackNextStep: Text)
    var
        Context: Codeunit "Whse Write Context ori";
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'A date (' + DateKeys + ') is written as a local day-month-year date such as 20.10.2026 or 20-10-2026. The parameter names the key; nextStep names it too and gives the date to send back, e.g. Resend ' + FirstKey(DateKeys) + ' as 2026-10-20.',
            Context.ResendDatePattern()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'A date (' + DateKeys + ') cannot be read as YYYY-MM-DD. The parameter names the key.',
            FallbackNextStep));
    end;

    /// <summary>Lists the refusal of a date range whose to date is before its from date, with the nextStep the answer gives (#74).</summary>
    /// <param name="Errors">Receives the entry.</param>
    /// <param name="RangeKeys">The from and to keys of the type's date ranges.</param>
    internal procedure AddDateRangeError(var Errors: JsonArray; RangeKeys: Text)
    var
        Context: Codeunit "Whse Write Context ori";
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameter,
            'A date range ends before it starts (' + RangeKeys + '). The parameter names the to key.',
            Context.DateRangeNextStep()));
    end;

    local procedure FirstKey(Keys: Text): Text
    begin
        if Keys.Contains(',') then
            exit(Keys.Split(',').Get(1).Trim());
        exit(Keys.Trim());
    end;

    /// <summary>
    /// Lists the errors of the shared document lookup, each with the nextStep the lookup answers (#71): a missing identifier,
    /// an identifier that matches nothing (by number or by SystemId), identifiers for different records, and the JSON format refusals.
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    /// <param name="RecordName">The table caption the lookup names, e.g. Warehouse Shipment Header.</param>
    /// <param name="IdentifierKeys">The identifier keys under data, comma separated, as the lookup lists them.</param>
    internal procedure AddLookupErrors(var Errors: JsonArray; RecordName: Text; IdentifierKeys: Text)
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::MissingParameter,
            'No ' + RecordName + ' identifier was sent.',
            'Send the number or SystemId as the subject, or in one of: ' + IdentifierKeys + '.'));
        AddRecordNotFoundErrors(Errors, RecordName);
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::ConflictingIdentifiers,
            'Two identifiers point to different records. The answer names both keys.',
            'Send only one identifier, or identifiers for the same record.'));
        AddIdentifierFormatErrors(Errors);
    end;

    /// <summary>Lists optional lookup errors; callers add any supported conflict error.</summary>
    /// <param name="Errors">Receives the entries.</param>
    /// <param name="RecordName">The table caption the lookup names.</param>
    internal procedure AddOptionalLookupErrors(var Errors: JsonArray; RecordName: Text)
    begin
        AddRecordNotFoundErrors(Errors, RecordName);
        AddIdentifierFormatErrors(Errors);
    end;

    local procedure AddRecordNotFoundErrors(var Errors: JsonArray; RecordName: Text)
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::RecordNotFound,
            'A number that was sent does not match a ' + RecordName + ', also when another identifier matches one. The parameter names the key.',
            'Check the number with Data.Records.Get on table ' + RecordName + '.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::RecordNotFound,
            'A SystemId that was sent does not match a ' + RecordName + ', also when another identifier matches one. The parameter names the key.',
            'Check the SystemId with Data.Records.Get on table ' + RecordName + '.'));
    end;

    local procedure AddIdentifierFormatErrors(var Errors: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'data is not a JSON object.',
            'Send data as a JSON object.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'An identifier key under data is not a JSON string. The parameter names the offending key.',
            'Send the value as a JSON string.'));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'A SystemId key holds a value that is not a GUID. The parameter names the key and expected says GUID.',
            'Send the SystemId as a GUID, or send the number in a number key.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::MultipleErrors,
            'More than one value failed validation, for example several identifiers of the wrong type, or an unknown key together with an identifier that matches nothing. errors[] lists each one with its own code.',
            'Correct every listed value and send the request again.'));
    end;

    /// <summary>
    /// Lists the errors of Warehouse.Receipt.PreviewPost and Warehouse.Shipment.PreviewPost: every refusal the preview answers,
    /// each with the nextStep of the answer (#71).
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    /// <param name="RecordName">The document table caption, e.g. Warehouse Shipment Header.</param>
    /// <param name="IdentifierKeys">The identifier keys under data, comma separated.</param>
    /// <param name="QtyKey">The line quantity key: qtyToReceive or qtyToShip.</param>
    /// <param name="IsShipment">True for the shipment, which also refuses a quantity above the picked quantity.</param>
    /// <param name="OmitCommitNextStep">The nextStep the preview answers inside a rollback chain.</param>
    /// <param name="NothingToPostNextStep">The nextStep the preview answers when nothing would be posted.</param>
    internal procedure AddDocumentPreviewErrors(var Errors: JsonArray; RecordName: Text; IdentifierKeys: Text; QtyKey: Text; IsShipment: Boolean; OmitCommitNextStep: Text; NothingToPostNextStep: Text)
    var
        DocumentName: Text;
        UnknownParameterNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        if IsShipment then
            DocumentName := 'warehouse shipment'
        else
            DocumentName := 'warehouse receipt';
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed,
            'The request runs inside a rollback chain (Omit Commit), where a posting preview cannot run.',
            OmitCommitNextStep));
        AddLookupErrors(Errors, RecordName, IdentifierKeys);
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::NothingToPreview,
            'The document has no lines, or no line would post a quantity.',
            NothingToPostNextStep));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'lines is not an array, or a line is not an object.',
            'Send lines as an array of objects with lineNo and the quantity.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'A line value has the wrong JSON type: lineNo must be an integer and ' + QtyKey + ' a number. The parameter names the value, e.g. lines[0].' + QtyKey + '.',
            'Send text for codes, numbers for quantities and true or false for options.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::MissingParameter,
            'A line has no lineNo or no ' + QtyKey + '.',
            'Send lineNo and the quantity on every line.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidLine,
            'A lineNo is listed more than once.',
            'Send each line once.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidLine,
            'A lineNo is not on the document.',
            'Read the lines first.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidLine,
            QtyKey + ' is negative or above the outstanding quantity of the line.',
            'Read the outstanding quantity on the line and lower it.'));
        if IsShipment then
            Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed,
                'qtyToShip is more than the picked quantity that is not yet shipped, at a location that requires pick.',
                'Register the pick first.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::UnknownParameter,
            'The request or a line contains a key this type does not accept.',
            UnknownParameterNextStepLbl));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PermissionDenied,
            'The caller cannot preview the posting: write permission on the ' + DocumentName + ' header and lines is missing. The preview runs the posting and rolls it back.',
            HelpRightsNextStep()));
        AddRetryableError(Errors);
        AddBusinessCentralError(Errors, 'invalid quantities, posting setup or source-document state');
    end;

    /// <summary>
    /// Lists the errors of Warehouse.Receipt.Post and Warehouse.Shipment.Post. Each entry carries the nextStep the
    /// answer gives, and InvalidParameterFormat names the line values of the wrong JSON type as well (#54 AC11).
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    /// <param name="RecordName">The document table caption, e.g. Warehouse Receipt Header.</param>
    /// <param name="IdentifierKeys">The identifier keys under data, comma separated.</param>
    /// <param name="QtyKey">The line quantity key: qtyToReceive or qtyToShip.</param>
    /// <param name="IsShipment">True for the shipment, which also refuses a quantity above the picked quantity.</param>
    internal procedure AddDocumentPostErrors(var Errors: JsonArray; RecordName: Text; IdentifierKeys: Text; QtyKey: Text; IsShipment: Boolean)
    var
        PreconditionWhen: Text;
        PreconditionNextStep: Text;
        UnknownParameterNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::MissingParameter,
            'No ' + RecordName + ' identifier was sent, or a line has no lineNo or no ' + QtyKey + '.',
            'Send the number or SystemId as the subject, or in one of: ' + IdentifierKeys + '. Send lineNo and ' + QtyKey + ' on every line.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::RecordNotFound,
            'An identifier that was sent does not match a ' + RecordName + ', also when another identifier matches one. The parameter names the key.',
            'Check the number with Data.Records.Get on table ' + RecordName + '. For a SystemId, check the SystemId the same way.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::ConflictingIdentifiers,
            'Two identifiers point to different records.',
            'Send only one identifier, or identifiers for the same record.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            'data is not a JSON object, an identifier key under data is not a JSON string, a SystemId is not a GUID, lines is not an array of objects, or a line value has the wrong JSON type: lineNo must be an integer and ' + QtyKey + ' a number. The parameter names the offending key, e.g. lines[0].' + QtyKey + '.',
            'Send data as an object with the identifier keys as strings, and each line as an object with lineNo as an integer and ' + QtyKey + ' as a number.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::MultipleErrors,
            'More than one value failed validation, for example an unknown key together with problems in the lines. errors[] lists each one with its own code.',
            'Correct every listed value and send the request again. Nothing was posted.'));
        if IsShipment then
            Errors.Add(NextStepEntry("Bifrost Error Code ori"::PermissionDenied,
                'The caller lacks BIFROST WhsePost ori, or invoice is true and the caller lacks BIFROST WhseInv ori.',
                'Ask an administrator to assign the BIFROST WhsePost ori permission set, and BIFROST WhseInv ori to invoice.'))
        else
            Errors.Add(NextStepEntry("Bifrost Error Code ori"::PermissionDenied,
                'The caller lacks BIFROST WhsePost ori.',
                'Ask an administrator to assign the BIFROST WhsePost ori permission set.'));
        if IsShipment then begin
            PreconditionWhen := 'The Warehouse Shipment has no lines, every line would ship zero, or qtyToShip is above the picked quantity at a location that requires pick.';
            PreconditionNextStep := 'Set a quantity above zero on at least one line, or register the pick first.';
        end else begin
            PreconditionWhen := 'The Warehouse Receipt has no lines, or every line would receive zero.';
            PreconditionNextStep := 'Set a quantity above zero on at least one line.';
        end;
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed, PreconditionWhen, PreconditionNextStep));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidLine,
            'A lineNo is not on the document or is listed twice, or ' + QtyKey + ' is negative or above the outstanding quantity.',
            'Read the lines first, send each line once, and read the outstanding quantity on the line and lower it.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::UnknownParameter,
            'The request or a line contains a key this type does not accept.',
            UnknownParameterNextStepLbl));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::BusinessCentralError,
            'Business Central''s own error text. Typical causes: invalid quantities, posting setup or source-document state.',
            'Read the returned text; it names the field or setup to fix.'));
    end;

    local procedure NextStepEntry(ErrorCode: Enum "Bifrost Error Code ori"; WhenText: Text; NextStep: Text) Entry: JsonObject
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Entry := ContractMgt.ErrorEntry(ErrorCode, WhenText, NextStep);
        Entry.Add('nextStep', NextStep);
    end;

    /// <summary>
    /// Answers the last error as Retryable when it is a lock, a deadlock or a record-changed conflict, as Foundation recognises them (#232).
    /// Call it right after a failed Codeunit.Run or posting preview, which has rolled the work back. Another error leaves Argument unchanged.
    /// </summary>
    /// <param name="Argument">Receives the Retryable answer with the next step to send the same call again.</param>
    /// <returns>True when Argument was answered.</returns>
    internal procedure RespondRetryable(var Argument: Record "Message Argument ori"): Boolean
    var
        TempProbe: Record "Message Argument ori" temporary;
        CodeToken: JsonToken;
    begin
        // The classification is Foundation's; a separate record keeps its answer out of Argument for every other error.
        // Its answer can only be read back from an inserted row.
        TempProbe.ID := Argument.ID;
        TempProbe.Type := Argument.Type;
        TempProbe.Insert();
        TempProbe.RespondWithLastError();
        if not TempProbe.GetResponseJson().Get('code', CodeToken) then
            exit(false);
        if CodeToken.AsValue().AsText() <> 'Retryable' then
            exit(false);
        Argument.RespondWithLastError();
        exit(true);
    end;

    /// <summary>
    /// Declares Retryable in the help of a type that posts, registers, previews or prints (#232). Foundation adds it for write types only.
    /// </summary>
    /// <param name="Errors">Receives the entry.</param>
    internal procedure AddRetryableError(var Errors: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Entry: JsonToken;
        CodeToken: JsonToken;
        FixToken: JsonToken;
    begin
        ContractMgt.AddRetryableWriteError(Errors);
        // Foundation's entry has the next step as its fix only; the warehouse entries carry it as nextStep too.
        foreach Entry in Errors do
            if Entry.AsObject().Get('code', CodeToken) and Entry.AsObject().Get('fix', FixToken) then
                if (CodeToken.AsValue().AsText() = 'Retryable') and not Entry.AsObject().Contains('nextStep') then
                    Entry.AsObject().Add('nextStep', FixToken.AsValue().AsText());
    end;

    internal procedure AddBusinessCentralError(var Errors: JsonArray; TypicalCauses: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::BusinessCentralError, 'Business Central''s own error text.', 'Read the returned text; it names the field or setup to fix. Typical causes: ' + TypicalCauses));
    end;

    /// <summary>Returns whether the caller has every table right in the lists.</summary>
    /// <param name="WriteTables">Tables the message type writes.</param>
    /// <param name="ReadTables">Tables the message type reads.</param>
    /// <returns>True when no right is missing.</returns>
    internal procedure HasRights(WriteTables: List of [Integer]; ReadTables: List of [Integer]): Boolean
    begin
        exit(MissingRightsText(WriteTables, ReadTables) = '');
    end;

    /// <summary>Refuses with PermissionDenied, naming every missing table right of the type's check (#223).</summary>
    /// <param name="Argument">Receives the refusal.</param>
    /// <param name="DeniedText">The first sentence of the message type.</param>
    /// <param name="ParameterName">The parameter that asked for the right, or blank.</param>
    /// <param name="WriteTables">Tables the message type writes.</param>
    /// <param name="ReadTables">Tables the message type reads.</param>
    internal procedure RespondMissingRights(var Argument: Record "Message Argument ori"; DeniedText: Text; ParameterName: Text; WriteTables: List of [Integer]; ReadTables: List of [Integer])
    var
        NextStepLbl: Label 'Ask an administrator to give you a permission set with these rights.', Comment = 'is-IS=Biddu stjórnanda um að úthluta þér heimildasetti með þessum heimildum.';
    begin
        Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DeniedText + ' ' + MissingRightsText(WriteTables, ReadTables), ParameterName, '', '', NextStepLbl);
    end;

    local procedure MissingRightsText(WriteTables: List of [Integer]; ReadTables: List of [Integer]): Text
    var
        MissingWrite: Text;
        MissingRead: Text;
        WriteLbl: Label 'Missing: write (insert, modify and delete) on %1.', Comment = '%1 = table captions, is-IS=Vantar: skrifheimild (færa inn, breyta og eyða) á %1.';
        ReadLbl: Label 'Missing: read on %1.', Comment = '%1 = table captions, is-IS=Vantar: lesheimild á %1.';
        WriteAndReadLbl: Label 'Missing: write (insert, modify and delete) on %1; read on %2.', Comment = '%1 = table captions to write, %2 = table captions to read, is-IS=Vantar: skrifheimild (færa inn, breyta og eyða) á %1; lesheimild á %2.';
    begin
        MissingWrite := MissingTables(WriteTables, true);
        MissingRead := MissingTables(ReadTables, false);
        case true of
            (MissingWrite <> '') and (MissingRead <> ''):
                exit(StrSubstNo(WriteAndReadLbl, MissingWrite, MissingRead));
            MissingWrite <> '':
                exit(StrSubstNo(WriteLbl, MissingWrite));
            MissingRead <> '':
                exit(StrSubstNo(ReadLbl, MissingRead));
        end;
    end;

    local procedure MissingTables(TableNos: List of [Integer]; ForWrite: Boolean) Captions: Text
    var
        RecRef: RecordRef;
        TableNo: Integer;
        Allowed: Boolean;
    begin
        foreach TableNo in TableNos do begin
            RecRef.Open(TableNo);
            if ForWrite then
                Allowed := RecRef.WritePermission()
            else
                Allowed := RecRef.ReadPermission();
            if not Allowed then begin
                if Captions <> '' then
                    Captions += ', ';
                Captions += RecRef.Caption();
            end;
            RecRef.Close();
        end;
    end;

    /// <summary>The help nextStep of a missing table right.</summary>
    internal procedure HelpRightsNextStep(): Text
    var
        HelpOnlyTok: Label 'Ask an administrator to give you a permission set with these rights.', Locked = true;
    begin
        exit(HelpOnlyTok);
    end;

    /// <summary>The help nextStep of the types that need table rights and the posting gate.</summary>
    internal procedure HelpGateNextStep(): Text
    var
        HelpOnlyTok: Label 'Ask an administrator to give you a permission set with the missing table rights, and to assign BIFROST WhsePost ori when that set is missing.', Locked = true;
    begin
        exit(HelpOnlyTok);
    end;

    /// <summary>The help nextStep of the types that also need the invoicing gate.</summary>
    internal procedure HelpInvoiceGateNextStep(): Text
    var
        HelpOnlyTok: Label 'Ask an administrator to give you a permission set with the missing table rights, and to assign BIFROST WhsePost ori, plus BIFROST WhseInv ori for invoice true, when that set is missing.', Locked = true;
    begin
        exit(HelpOnlyTok);
    end;

    /// <summary>
    /// Refuses when the outstanding inventory lines of the source document exist and none is at a location that
    /// requires receipt (inbound) or shipment (outbound). Call only when no warehouse document holds lines for it (#223).
    /// </summary>
    /// <param name="Argument">Receives the refusal.</param>
    /// <param name="IsShipment">True for Warehouse.Shipment.Create.</param>
    /// <param name="SourceTableNo">Source line table of the request.</param>
    /// <param name="SourceSubtype">Source document type.</param>
    /// <param name="DocumentNo">Source document number.</param>
    /// <param name="DocumentParameter">The parameter the refusal names.</param>
    /// <param name="SourceType">The sourceType as sent.</param>
    /// <returns>True when the refusal was written.</returns>
    internal procedure RefuseLocationWithoutHandling(var Argument: Record "Message Argument ori"; IsShipment: Boolean; SourceTableNo: Integer; SourceSubtype: Integer; DocumentNo: Code[20]; DocumentParameter: Text; SourceType: Text): Boolean
    var
        WarehouseSetup: Record "Warehouse Setup";
        Location: Record Location;
        LocationCodes: List of [Code[10]];
        SourceLocations: List of [Code[10]];
        LocationCode: Code[10];
        Names: Text;
        Message: Text;
        NextStep: Text;
        HasBlank: Boolean;
        Handles: Boolean;
        ReceiptLocationLbl: Label 'No Warehouse Receipt was created for %1 ''%2''. Require Receive is off on the Location card of: %3.', Comment = '%1 = sourceType, %2 = documentNo, %3 = location codes, is-IS=Engin vöruhúsamóttaka var stofnuð fyrir %1 ''%2''. Krefjast móttöku er ekki valið á birgðageymsluspjaldi: %3.';
        ShipmentLocationLbl: Label 'No Warehouse Shipment was created for %1 ''%2''. Require Shipment is off on the Location card of: %3.', Comment = '%1 = sourceType, %2 = documentNo, %3 = location codes, is-IS=Engin vöruhúsaafhending var stofnuð fyrir %1 ''%2''. Krefjast afhendingar er ekki valið á birgðageymsluspjaldi: %3.';
        ReceiptBlankLbl: Label 'No Warehouse Receipt was created for %1 ''%2''. The lines have no location and Require Receive is off in Warehouse Setup.', Comment = '%1 = sourceType, %2 = documentNo, is-IS=Engin vöruhúsamóttaka var stofnuð fyrir %1 ''%2''. Línurnar eru án birgðageymslu og Krefjast móttöku er ekki valið í grunni vöruhúss.';
        ShipmentBlankLbl: Label 'No Warehouse Shipment was created for %1 ''%2''. The lines have no location and Require Shipment is off in Warehouse Setup.', Comment = '%1 = sourceType, %2 = documentNo, is-IS=Engin vöruhúsaafhending var stofnuð fyrir %1 ''%2''. Línurnar eru án birgðageymslu og Krefjast afhendingar er ekki valið í grunni vöruhúss.';
        AlsoBlankReceiptLbl: Label 'Lines without a location are also affected: Require Receive is off in Warehouse Setup.', Comment = 'is-IS=Þetta á einnig við um línur án birgðageymslu: Krefjast móttöku er ekki valið í grunni vöruhúss.';
        AlsoBlankShipmentLbl: Label 'Lines without a location are also affected: Require Shipment is off in Warehouse Setup.', Comment = 'is-IS=Þetta á einnig við um línur án birgðageymslu: Krefjast afhendingar er ekki valið í grunni vöruhúss.';
        ReceiptBlankNextStepLbl: Label 'Turn on Require Receive in Warehouse Setup, or set a location on the lines, and send the request again.', Comment = 'is-IS=Kveiktu á Krefjast móttöku í grunni vöruhúss eða settu birgðageymslu á línurnar og sendu beiðnina aftur.';
        ShipmentBlankNextStepLbl: Label 'Turn on Require Shipment in Warehouse Setup, or set a location on the lines, and send the request again.', Comment = 'is-IS=Kveiktu á Krefjast afhendingar í grunni vöruhúss eða settu birgðageymslu á línurnar og sendu beiðnina aftur.';
    begin
        // Business Central writes no warehouse request at a location without handling, so the order's own lines decide.
        SourceLocations := OutstandingLocations(SourceTableNo, SourceSubtype, DocumentNo);
        if SourceLocations.Count() = 0 then
            exit(false);
        foreach LocationCode in SourceLocations do begin
            if LocationCode = '' then begin
                if not WarehouseSetup.Get() then
                    Clear(WarehouseSetup);
                if IsShipment then
                    Handles := WarehouseSetup."Require Shipment"
                else
                    Handles := WarehouseSetup."Require Receive";
                HasBlank := true;
            end else begin
                Location.Get(LocationCode);
                if IsShipment then
                    Handles := Location."Require Shipment"
                else
                    Handles := Location."Require Receive";
                if not LocationCodes.Contains(LocationCode) then
                    LocationCodes.Add(LocationCode);
            end;
            if Handles then
                exit(false);
        end;

        foreach LocationCode in LocationCodes do begin
            if Names <> '' then
                Names += ', ';
            Names += LocationCode;
        end;
        if Names = '' then begin
            if IsShipment then begin
                Message := StrSubstNo(ShipmentBlankLbl, SourceType, DocumentNo);
                NextStep := ShipmentBlankNextStepLbl;
            end else begin
                Message := StrSubstNo(ReceiptBlankLbl, SourceType, DocumentNo);
                NextStep := ReceiptBlankNextStepLbl;
            end;
        end else
            if IsShipment then begin
                Message := StrSubstNo(ShipmentLocationLbl, SourceType, DocumentNo, Names);
                NextStep := RequireShipmentNextStep();
                if HasBlank then
                    Message += ' ' + AlsoBlankShipmentLbl;
            end else begin
                Message := StrSubstNo(ReceiptLocationLbl, SourceType, DocumentNo, Names);
                NextStep := RequireReceiveNextStep();
                if HasBlank then
                    Message += ' ' + AlsoBlankReceiptLbl;
            end;
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, Message, DocumentParameter, DocumentNo, '', NextStep);
        exit(true);
    end;

    local procedure OutstandingLocations(SourceTableNo: Integer; SourceSubtype: Integer; DocumentNo: Code[20]) Locations: List of [Code[10]]
    var
        SalesLine: Record "Sales Line";
        PurchaseLine: Record "Purchase Line";
        ServiceLine: Record "Service Line";
    begin
        case SourceTableNo of
            Database::"Sales Line":
                begin
                    SalesLine.SetRange("Document Type", "Sales Document Type".FromInteger(SourceSubtype));
                    SalesLine.SetRange("Document No.", DocumentNo);
                    SalesLine.SetRange(Type, SalesLine.Type::Item);
                    SalesLine.SetRange("Drop Shipment", false);
                    SalesLine.SetFilter("Outstanding Quantity", '>0');
                    if SalesLine.FindSet() then
                        repeat
                            AddInventoryLocation(Locations, SalesLine."No.", SalesLine."Location Code");
                        until SalesLine.Next() = 0;
                end;
            Database::"Purchase Line":
                begin
                    PurchaseLine.SetRange("Document Type", "Purchase Document Type".FromInteger(SourceSubtype));
                    PurchaseLine.SetRange("Document No.", DocumentNo);
                    PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
                    PurchaseLine.SetRange("Drop Shipment", false);
                    PurchaseLine.SetFilter("Outstanding Quantity", '>0');
                    if PurchaseLine.FindSet() then
                        repeat
                            AddInventoryLocation(Locations, PurchaseLine."No.", PurchaseLine."Location Code");
                        until PurchaseLine.Next() = 0;
                end;
            Database::"Service Line":
                begin
                    ServiceLine.SetRange("Document Type", "Service Document Type".FromInteger(SourceSubtype));
                    ServiceLine.SetRange("Document No.", DocumentNo);
                    ServiceLine.SetRange(Type, ServiceLine.Type::Item);
                    ServiceLine.SetFilter("Outstanding Quantity", '>0');
                    if ServiceLine.FindSet() then
                        repeat
                            AddInventoryLocation(Locations, ServiceLine."No.", ServiceLine."Location Code");
                        until ServiceLine.Next() = 0;
                end;
        end;
    end;

    local procedure AddInventoryLocation(var Locations: List of [Code[10]]; ItemNo: Code[20]; LocationCode: Code[10])
    var
        Item: Record Item;
    begin
        if not Item.Get(ItemNo) then
            exit;
        if Item.Type <> Item.Type::Inventory then
            exit;
        if not Locations.Contains(LocationCode) then
            Locations.Add(LocationCode);
    end;

    /// <summary>Lists the refusal of a type whose caller lacks a table right.</summary>
    /// <param name="Errors">Receives the entry.</param>
    internal procedure AddMissingRightsError(var Errors: JsonArray)
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PermissionDenied, 'The caller lacks a right to a table this type uses. The error names the table and the right.', HelpRightsNextStep()));
    end;

    internal procedure AddPermissionError(var Errors: JsonArray; PermissionSetName: Text)
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PermissionDenied, 'The caller lacks ' + PermissionSetName + '.', 'Ask an administrator to assign the ' + PermissionSetName + ' permission set.'));
    end;

    /// <summary>Lists the refusals of Warehouse.Receipt.Create and Warehouse.Shipment.Create with the nextSteps the runtime answers (#179).</summary>
    /// <param name="Errors">Receives the entries.</param>
    /// <param name="SourceKinds">The accepted sourceType values.</param>
    /// <param name="IsShipment">True for Warehouse.Shipment.Create.</param>
    internal procedure AddSourceDocumentErrors(var Errors: JsonArray; SourceKinds: Text; IsShipment: Boolean)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        NothingCreatedNextStep: Text;
        RoutingNextStep: Text;
    begin
        if IsShipment then begin
            NothingCreatedNextStep := NothingToShipNextStep();
            RoutingNextStep := RequireShipmentNextStep();
        end else begin
            NothingCreatedNextStep := NothingToReceiveNextStep();
            RoutingNextStep := RequireReceiveNextStep();
        end;
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::MissingParameter, 'sourceDocuments is missing or empty, or an entry has no sourceType or documentNo. parameter names the value, e.g. sourceDocuments[0].sourceType.', MissingSourceNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat, 'sourceDocuments is not an array, an entry is not an object, or sourceType or documentNo is an object or an array.', SourceFormatNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat, 'documentNo is longer than 20 characters. Nothing is created.', 'Send a shorter value.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameter, 'sourceType is not one of: ' + SourceKinds + '. expected lists the valid values.', SourceTypeValueNextStep()));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::RecordNotFound, 'A source document does not exist.', 'Check each sourceType and documentNo.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed, 'A source document is not Released.', ReleaseSourceNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed, 'locationCode is not the location of the source document. expected holds that location.', SourceLocationNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed, 'No location of the order requires warehouse handling (sales, purchase, service or transfer order). The error names the location, or Warehouse Setup for lines without one.', RoutingNextStep));
        if IsShipment then
            Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed, 'Lines without a location, and Require Shipment is off in Warehouse Setup.', 'Turn on Require Shipment in Warehouse Setup, or set a location on the lines, and send the request again.'))
        else
            Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed, 'Lines without a location, and Require Receive is off in Warehouse Setup.', 'Turn on Require Receive in Warehouse Setup, or set a location on the lines, and send the request again.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PreconditionFailed, 'No warehouse document holds lines for the source and none was created.', NothingCreatedNextStep));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PermissionDenied, 'locationCode was sent and that field is closed to writes in this company.', ClosedFieldNextStep()));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::BusinessCentralError, 'Business Central rejected source document creation.', 'Read the returned error text and correct the source document or setup.'));
    end;

    /// <summary>The nextStep of a missing source document value.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure MissingSourceNextStep(): Text
    var
        NextStepLbl: Label 'Send sourceDocuments with at least one entry, each with sourceType and documentNo.', Comment = 'is-IS=Sendu sourceDocuments með að minnsta kosti einni færslu, hverja með sourceType og documentNo.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a source document value of the wrong JSON type.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure SourceFormatNextStep(): Text
    var
        NextStepLbl: Label 'Send sourceDocuments as an array of objects with sourceType and documentNo as text.', Comment = 'is-IS=Sendu sourceDocuments sem fylki hluta með sourceType og documentNo sem texta.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of an unknown sourceType.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure SourceTypeValueNextStep(): Text
    var
        NextStepLbl: Label 'Send one of the sourceType values listed in expected.', Comment = 'is-IS=Sendu eitt af sourceType-gildunum sem talin eru upp í expected.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a source document that is not released.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure ReleaseSourceNextStep(): Text
    var
        NextStepLbl: Label 'Release the source document in Business Central and send the request again.', Comment = 'is-IS=Gefðu upprunaskjalið út í Business Central og sendu beiðnina aftur.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a locationCode that is not the location of the source document.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure SourceLocationNextStep(): Text
    var
        NextStepLbl: Label 'Send the location of the source document in locationCode, or leave locationCode out.', Comment = 'is-IS=Sendu birgðageymslu upprunaskjalsins í locationCode eða slepptu locationCode.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a location without Require Receive.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure RequireReceiveNextStep(): Text
    var
        NextStepLbl: Label 'Turn on Require Receive on the Location card and send the request again.', Comment = 'is-IS=Kveiktu á Krefjast móttöku á birgðageymsluspjaldinu og sendu beiðnina aftur.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a location without Require Shipment.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure RequireShipmentNextStep(): Text
    var
        NextStepLbl: Label 'Turn on Require Shipment on the Location card and send the request again.', Comment = 'is-IS=Kveiktu á Krefjast afhendingar á birgðageymsluspjaldinu og sendu beiðnina aftur.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep when no warehouse receipt was created.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure NothingToReceiveNextStep(): Text
    var
        NextStepLbl: Label 'Check on the source document that the location requires receipt, that quantity remains to receive and that put-away has not started.', Comment = 'is-IS=Athugaðu á upprunaskjalinu að birgðageymslan krefjist móttöku, að magn sé eftir til móttöku og að frágangur sé ekki hafinn.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep when no warehouse shipment was created.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure NothingToShipNextStep(): Text
    var
        NextStepLbl: Label 'Check on the source document that the location requires shipment, that quantity remains to ship and that picking has not started.', Comment = 'is-IS=Athugaðu á upprunaskjalinu að birgðageymslan krefjist afhendingar, að magn sé eftir til afhendingar og að tínsla sé ekki hafin.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a service order that is not released to ship.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure ServiceReleaseNextStep(): Text
    var
        NextStepLbl: Label 'Release the service order to ship in Business Central and send the request again.', Comment = 'is-IS=Gefðu þjónustupöntunina út til afhendingar í Business Central og sendu beiðnina aftur.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a service order location that cannot be used.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure ServiceLocationNextStep(): Text
    var
        NextStepLbl: Label 'Use the service order location and enable Require Shipment on its Location card.', Comment = 'is-IS=Notaðu staðsetningu þjónustupöntunarinnar og virkjaðu Krefjast afhendingar á birgðageymsluspjaldinu.';
    begin
        exit(NextStepLbl);
    end;

    internal procedure AddActivityParameters(var Parameters: JsonArray; IncludeOptions: Boolean)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(ContractMgt.Parameter('assignedUserId', 'string', false, 'User assigned to the created Warehouse Activity Header.'));
        Parameters.Add(ContractMgt.Parameter('sortingMethod', 'string', false, 'Warehouse activity sorting method. ' + ActivitySortingMethods()));
        if IncludeOptions then begin
            Parameters.Add(ContractMgt.Parameter('setBreakbulkFilter', 'boolean', false, 'Must be false; true is refused because this option is not supported.'));
            Parameters.Add(ContractMgt.Parameter('doNotFillQtyToHandle', 'boolean', false, 'Must be false; true is refused because this option is not supported.'));
        end;
    end;

    /// <summary>
    /// Lists the values sortingMethod accepts, for the parameter text. The names are read from the enum, so the help follows it (#189).
    /// </summary>
    /// <returns>One English sentence that names every value.</returns>
    internal procedure ActivitySortingMethods(): Text
    var
        Name: Text;
        Names: Text;
        OneOfTok: Label 'One of: %1.', Comment = '%1 = comma separated enum names', Locked = true;
    begin
        foreach Name in Enum::"Whse. Activity Sorting Method".Names() do begin
            if Names <> '' then
                Names += ', ';
            Names += Name;
        end;
        exit(StrSubstNo(OneOfTok, Names));
    end;

    /// <summary>
    /// Lists the option refusals of Warehouse.Pick.Create and Warehouse.Putaway.Create, with the nextSteps the runtime answers (#71).
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    internal procedure AddActivityOptionErrors(var Errors: JsonArray)
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameter,
            'sortingMethod is not a warehouse activity sorting method. expected lists the valid values.',
            SortingMethodNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameter,
            'setBreakbulkFilter or doNotFillQtyToHandle is true; only false is supported. The parameter names the option.',
            UnsupportedOptionNextStep()));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::PermissionDenied,
            'assignedUserId or sortingMethod was sent and that field is closed to writes in this company. The parameter names the key.',
            ClosedFieldNextStep()));
    end;

    /// <summary>Adds the errors of optional single values sent as an array or an object (#227).</summary>
    /// <param name="Errors">The errors chapter.</param>
    /// <param name="TextKeys">The text parameters, as written in the help.</param>
    /// <param name="BooleanKeys">The boolean parameters, as written in the help, or empty.</param>
    internal procedure AddComplexValueErrors(var Errors: JsonArray; TextKeys: Text; BooleanKeys: Text)
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
            TextKeys + ' is an array or an object. Nothing is created.',
            'Send text for codes, numbers for quantities and true or false for options.'));
        if BooleanKeys <> '' then
            Errors.Add(NextStepEntry("Bifrost Error Code ori"::InvalidParameterFormat,
                BooleanKeys + ' is an array or an object. Nothing is created.',
                'Send true or false.'));
    end;

    /// <summary>The nextStep of an unknown sortingMethod.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure SortingMethodNextStep(): Text
    var
        NextStepLbl: Label 'Send one of the sorting methods listed in expected.', Comment = 'is-IS=Sendu eina af röðunaraðferðunum sem taldar eru upp í expected.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of an activity option sent as true.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure UnsupportedOptionNextStep(): Text
    var
        NextStepLbl: Label 'Leave the option out or send false.', Comment = 'is-IS=Slepptu valkostinum eða sendu false.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>The nextStep of a field that is closed to writes.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure ClosedFieldNextStep(): Text
    var
        NextStepLbl: Label 'Leave the field out; an administrator has closed it to writes.', Comment = 'is-IS=Slepptu reitnum; stjórnandi hefur lokað fyrir skrif í hann.';
    begin
        exit(NextStepLbl);
    end;

    /// <summary>Adds one error entry whose fix and nextStep are the same text.</summary>
    /// <param name="Errors">Receives the entry.</param>
    /// <param name="ErrorCode">The error code.</param>
    /// <param name="WhenText">When the error is answered.</param>
    /// <param name="NextStep">The nextStep of the answer.</param>
    internal procedure AddNextStepError(var Errors: JsonArray; ErrorCode: Enum "Bifrost Error Code ori"; WhenText: Text; NextStep: Text)
    begin
        Errors.Add(NextStepEntry(ErrorCode, WhenText, NextStep));
    end;

    internal procedure ReadEffect(var Effect: JsonObject; Changes: Text; PermissionSetName: Text)
    begin
        ReadEffect(Effect, Changes, PermissionSetName, true);
    end;

    internal procedure ReadEffect(var Effect: JsonObject; Changes: Text; PermissionSetName: Text; Idempotent: Boolean)
    begin
        Effect.Add('effect', 'read');
        Effect.Add('changes', Changes);
        Effect.Add('idempotent', Idempotent);
        Effect.Add('permissionSet', PermissionSetName);
    end;

    internal procedure WriteEffect(var Effect: JsonObject; Changes: Text; PermissionSetName: Text; Idempotent: Boolean)
    begin
        Effect.Add('effect', 'write');
        Effect.Add('changes', Changes);
        Effect.Add('idempotent', Idempotent);
        Effect.Add('permissionSet', PermissionSetName);
    end;

    /// <summary>
    /// Declares an irreversible effect and names what expectedCount counts (#97, core#1365 D2).
    /// The count sentence is first, with no leading space, so a later Foundation confirmation rule can append without removing it.
    /// </summary>
    /// <param name="MessageType">The irreversible warehouse type.</param>
    /// <param name="Effect">Receives the effect chapter.</param>
    /// <param name="Changes">What the call changes, after the count sentence.</param>
    /// <param name="PermissionSetName">The permission set the effect names.</param>
    internal procedure IrreversibleEffect(MessageType: Enum "Message Type ori"; var Effect: JsonObject; Changes: Text; PermissionSetName: Text)
    begin
        Effect.Add('effect', 'irreversible');
        Effect.Add('changes', (CountDefinition(MessageType) + ' ' + Changes).Trim());
        Effect.Add('idempotent', false);
        Effect.Add('permissionSet', PermissionSetName);
    end;

    /// <summary>
    /// Declares expectedCount with the counted unit and the side-effect-free preview (#97).
    /// An existing declaration is left as it is.
    /// </summary>
    /// <param name="MessageType">The irreversible warehouse type.</param>
    /// <param name="Parameters">Receives the parameter when it is not already declared.</param>
    internal procedure AddExpectedCountParameter(MessageType: Enum "Message Type ori"; var Parameters: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Entry: JsonToken;
        NameToken: JsonToken;
    begin
        foreach Entry in Parameters do
            if Entry.AsObject().Get('name', NameToken) then
                if NameToken.AsValue().AsText() = 'expectedCount' then
                    exit;
        Parameters.Add(ContractMgt.Parameter('expectedCount', 'integer', false, ExpectedCountParameterDescription(MessageType)));
    end;

    /// <summary>
    /// Lists the two refusals of the confirmation check of an irreversible type (#187).
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    internal procedure AddConfirmationErrors(var Errors: JsonArray)
    begin
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::ConfirmationRequired,
            'expectedCount is missing and Require Confirmation for Irreversible Messages is enabled in Bifrost Setup, as it is by default. Nothing was changed. expected holds the count.',
            'Send the same request again with expectedCount set to the count in expected.'));
        Errors.Add(NextStepEntry("Bifrost Error Code ori"::ConfirmationMismatch,
            'expectedCount is not the count the call would affect. Nothing was changed. received holds the count that was sent and expected holds the right one.',
            'Check what the call would affect, then send the same request again with expectedCount set to the count in expected.'));
    end;

    /// <summary>
    /// Adds the first step of an irreversible call as an example: the request without expectedCount and its ConfirmationRequired answer (#187).
    /// </summary>
    /// <param name="Examples">Receives the example.</param>
    /// <param name="RequestText">The request of the first example, without expectedCount.</param>
    /// <param name="RecordName">The record the answer names.</param>
    internal procedure AddConfirmationExample(var Examples: JsonArray; RequestText: Text; RecordName: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        AnswerTok: Label '{"status":"Error","code":"ConfirmationRequired","error":"This call cannot be undone and was not run. It would affect 1 (record %1). Nothing was changed.","parameter":"expectedCount","expected":"1","nextStep":"Send the same request again with expectedCount set to 1."}', Comment = '%1 = record', Locked = true;
    begin
        Examples.Add(ContractMgt.Example(
            'First step: without expectedCount nothing is changed, and the answer gives the count to send',
            RequestText,
            StrSubstNo(AnswerTok, RecordName)));
    end;

    /// <summary>
    /// Adds totals and preview, the two fields a posting preview fills from the captured entries, with the fields they hold (#187).
    /// </summary>
    /// <param name="Fields">Receives the two response fields.</param>
    internal procedure AddPreviewFields(var Fields: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        TotalsFields: JsonArray;
        TableFields: JsonArray;
        Totals: JsonObject;
        Preview: JsonObject;
    begin
        TotalsFields.Add(ContractMgt.ResponseField('balanced', 'boolean', 'True when debit and credit are equal. Present only when G/L entries were captured.'));
        TotalsFields.Add(ContractMgt.ResponseField('totalDebitLCY', 'number', 'Sum of the debit amounts on the captured G/L entries; 0 when there are none.'));
        TotalsFields.Add(ContractMgt.ResponseField('totalCreditLCY', 'number', 'Sum of the credit amounts on the captured G/L entries; 0 when there are none.'));
        Totals := ContractMgt.ResponseField('totals', 'object', 'Totals over the captured G/L entries, in local currency.');
        Totals.Add('children', TotalsFields);
        Fields.Add(Totals);
        TableFields.Add(ContractMgt.ResponseField('tableId', 'integer', 'Number of the ledger table, for example 32 for Item Ledger Entry.'));
        TableFields.Add(ContractMgt.ResponseField('tableName', 'string', 'Name of the table.'));
        TableFields.Add(ContractMgt.ResponseField('tableCaption', 'string', 'Caption of the table.'));
        TableFields.Add(ContractMgt.ResponseField('entryCount', 'integer', 'Number of entries captured in the table.'));
        TableFields.Add(ContractMgt.ResponseField('entries', 'array', 'The captured entries, each with id, primaryKey and fields.'));
        Preview := ContractMgt.ResponseField('preview', 'array', 'Captured preview entries grouped by table.');
        Preview.Add('children', TableFields);
        Fields.Add(Preview);
    end;

    /// <summary>
    /// Reads expectedCount on the execute path. Foundation has already checked it (#97).
    /// The handler does not confirm or refuse the count.
    /// </summary>
    /// <param name="RequestJson">The request.</param>
    /// <returns>True when the request sends expectedCount.</returns>
    internal procedure ReadExpectedCount(RequestJson: JsonObject): Boolean
    var
        Token: JsonToken;
    begin
        exit(RequestJson.Get('expectedCount', Token));
    end;

    /// <summary>The expectedCount parameter text: the unit, then how to read it without a side effect.</summary>
    /// <param name="MessageType">The irreversible warehouse type.</param>
    /// <returns>The parameter description in the session language.</returns>
    internal procedure ExpectedCountParameterDescription(MessageType: Enum "Message Type ori"): Text
    begin
        exit((CountDefinition(MessageType) + ' ' + PreviewHowText()).Trim());
    end;

    /// <summary>What expectedCount counts. Warehouse irreversible types use Foundation's default counter of one per call.</summary>
    /// <param name="MessageType">The irreversible warehouse type.</param>
    /// <returns>The count sentence in the session language.</returns>
    internal procedure CountDefinition(MessageType: Enum "Message Type ori"): Text
    var
        ShipmentPostTxt: Label 'expectedCount counts the one named warehouse shipment (1 per call), not its lines, the quantities shipped or the source documents.', Comment = 'is-IS=expectedCount telur eina nefnda vöruhúsaafhendingu (1 fyrir hvert kall), ekki línur hennar, afhent magn eða upprunaskjölin.';
        ReceiptPostTxt: Label 'expectedCount counts the one named warehouse receipt (1 per call), not its lines or the quantities received.', Comment = 'is-IS=expectedCount telur eina nefnda vöruhúsamóttöku (1 fyrir hvert kall), ekki línur hennar eða móttekið magn.';
        PickRegisterTxt: Label 'expectedCount counts the one named warehouse pick (1 per call), not its lines or the quantity registered.', Comment = 'is-IS=expectedCount telur eina nefnda vöruhúsatínslu (1 fyrir hvert kall), ekki línur hennar eða skráð magn.';
        PutawayRegisterTxt: Label 'expectedCount counts the one named warehouse put-away (1 per call), not its lines or the bin quantities changed.', Comment = 'is-IS=expectedCount telur einn nefndan vöruhúsafrágang (1 fyrir hvert kall), ekki línur hans eða breytt magn í hólfum.';
        MovementRegisterTxt: Label 'expectedCount counts the one named warehouse movement (1 per call), not its lines or the warehouse entries written.', Comment = 'is-IS=expectedCount telur eina nefnda vöruhúsafærslu (1 fyrir hvert kall), ekki línur hennar eða vöruhúsfærslurnar sem eru skrifaðar.';
        InvtPickPostTxt: Label 'expectedCount counts the one named inventory pick (1 per call), not its lines, the quantity posted or the source documents.', Comment = 'is-IS=expectedCount telur eina nefnda birgðatínslu (1 fyrir hvert kall), ekki línur hennar, bókað magn eða upprunaskjölin.';
        InvtPutPostTxt: Label 'expectedCount counts the one named inventory put-away (1 per call), not its lines, the quantity posted or the source documents.', Comment = 'is-IS=expectedCount telur einn nefndan birgðafrágang (1 fyrir hvert kall), ekki línur hans, bókað magn eða upprunaskjölin.';
        InvtMoveRegisterTxt: Label 'expectedCount counts the one named inventory movement (1 per call), not its lines or the warehouse entries written.', Comment = 'is-IS=expectedCount telur eina nefnda birgðafærslu (1 fyrir hvert kall), ekki línur hennar eða vöruhúsfærslurnar sem eru skrifaðar.';
        JournalRegisterTxt: Label 'expectedCount counts one call (1), not the warehouse journal lines, the warehouse entries or the warehouse register.', Comment = 'is-IS=expectedCount telur eitt kall (1), ekki línur vöruhúsfærslubókarinnar, vöruhúsfærslurnar eða vöruhússkráninguna.';
        PhysInventoryTxt: Label 'expectedCount counts one call (1), not the physical inventory journal lines, the differences or the warehouse entries.', Comment = 'is-IS=expectedCount telur eitt kall (1), ekki línur birgðatalningarfærslubókarinnar, mismuninn eða vöruhúsfærslurnar.';
        OneCallTxt: Label 'expectedCount counts one call (1), not the records the call creates or changes.', Comment = 'is-IS=expectedCount telur eitt kall (1), ekki færslurnar sem kallið stofnar eða breytir.';
    begin
        case MessageType of
            "Message Type ori"::"Warehouse.Shipment.Post":
                exit(ShipmentPostTxt);
            "Message Type ori"::"Warehouse.Receipt.Post":
                exit(ReceiptPostTxt);
            "Message Type ori"::"Warehouse.Pick.Register":
                exit(PickRegisterTxt);
            "Message Type ori"::"Warehouse.Putaway.Register":
                exit(PutawayRegisterTxt);
            "Message Type ori"::"Warehouse.Movement.Register":
                exit(MovementRegisterTxt);
            "Message Type ori"::"Warehouse.InventoryPick.Post":
                exit(InvtPickPostTxt);
            "Message Type ori"::"Warehouse.InventoryPutAway.Post":
                exit(InvtPutPostTxt);
            "Message Type ori"::"Warehouse.InventoryMovement.Register":
                exit(InvtMoveRegisterTxt);
            "Message Type ori"::"Warehouse.Journal.Register":
                exit(JournalRegisterTxt);
            "Message Type ori"::"Warehouse.PhysInventory.Register":
                exit(PhysInventoryTxt);
            else
                exit(OneCallTxt);
        end;
    end;

    local procedure PreviewHowText(): Text
    var
        HowTxt: Label 'Always checked when sent. Required only when Require Confirmation for Irreversible Messages is enabled in Bifrost Setup (on by default; an administrator can turn it off per company). When enabled, call without expectedCount and read expected; nothing is changed.', Comment = 'is-IS=Alltaf athugað við sendingu. Aðeins krafist þegar kveikt er á Krefjast staðfestingar fyrir óafturkræf skilaboð í Bifröst uppsetningu (kveikt sjálfgefið; stjórnandi getur slökkt á því fyrir hvert fyrirtæki). Þegar kveikt er á því skal senda beiðnina án expectedCount og lesa expected; engu er breytt.';
    begin
        exit(HowTxt);
    end;

    internal procedure Response(var ResponseJson: JsonObject; Fields: JsonArray)
    begin
        ResponseJson.Add('contentType', 'text/json');
        ResponseJson.Add('fields', Fields);
    end;

    internal procedure AddStatusField(var Fields: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Fields.Add(ContractMgt.ResponseField('status', 'string', 'Success on a successful call; Error responses use the standard error envelope.'));
    end;

    /// <summary>Adds postedDocuments of a warehouse posting, with the fields of each entry (#237).</summary>
    /// <param name="Fields">Receives the response field.</param>
    internal procedure AddPostedDocumentsField(var Fields: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Children: JsonArray;
        Field: JsonObject;
    begin
        Children.Add(ContractMgt.ResponseField('postedSourceDocument', 'string', 'Type of the posted source document, for example Posted Receipt or Posted Shipment, as Business Central captions it in the session language.'));
        Children.Add(ContractMgt.ResponseField('postedSourceNo', 'string', 'Number of the posted source document.'));
        Children.Add(ContractMgt.ResponseField('sourceDocument', 'string', 'Type of the source document, for example Purchase Order or Sales Order, as Business Central captions it in the session language.'));
        Children.Add(ContractMgt.ResponseField('sourceNo', 'string', 'Number of the source document.'));
        Field := ContractMgt.ResponseField('postedDocuments', 'array', 'Distinct posted source-document summaries.');
        Field.Add('children', Children);
        Fields.Add(Field);
    end;

    /// <summary>Adds lines of a warehouse posting, with the fields of each entry (#237).</summary>
    /// <param name="Fields">Receives the response field.</param>
    /// <param name="Description">The description of the array.</param>
    internal procedure AddPostedLinesField(var Fields: JsonArray; Description: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Children: JsonArray;
        Field: JsonObject;
    begin
        Children.Add(ContractMgt.ResponseField('lineNo', 'integer', 'Warehouse document line number.'));
        Children.Add(ContractMgt.ResponseField('itemNo', 'string', 'Item number of the line.'));
        Children.Add(ContractMgt.ResponseField('quantityPosted', 'number', 'Quantity the post handles on the line.'));
        Children.Add(ContractMgt.ResponseField('quantityRemaining', 'number', 'Outstanding quantity of the line less the posted quantity.'));
        Field := ContractMgt.ResponseField('lines', 'array', Description);
        Field.Add('children', Children);
        Fields.Add(Field);
    end;

    /// <summary>
    /// The inbound warehouse flow: receipt, receive posting, put-away.
    /// </summary>
    /// <param name="Workflow">Receives the workflow chapter.</param>
    internal procedure InboundWorkflow(var Workflow: JsonObject)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Receipt.Create', 'Create the Warehouse Receipt from a released Purchase Order, Sales Return Order or inbound Transfer Order.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Receipt.PreviewPost', 'Inspect the predicted entries without committing.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Receipt.Post', 'Post the receive; the source document is received, not invoiced.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Putaway.Create', 'Create the put-away from the Posted Warehouse Receipt when the location uses put-away.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Putaway.Register', 'Register the put-away to place the goods in their bins.'));
        Workflow.Add('steps', Steps);
    end;

    /// <summary>
    /// The outbound warehouse flow: shipment, pick, shipment posting.
    /// </summary>
    /// <param name="Workflow">Receives the workflow chapter.</param>
    internal procedure OutboundWorkflow(var Workflow: JsonObject)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Shipment.Create', 'Create the Warehouse Shipment from a released Sales Order or outbound Transfer Order.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Pick.Create', 'Create the pick from the Warehouse Shipment when the location uses picks.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Pick.Register', 'Register the pick; it updates the shipment quantities.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Shipment.PreviewPost', 'Inspect the predicted entries without committing.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Shipment.Post', 'Post the shipment, and optionally invoice the source document.'));
        Workflow.Add('steps', Steps);
    end;
}
