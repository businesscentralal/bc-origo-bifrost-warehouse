namespace Origo.Bifrost.Warehouse;

using Origo.Bifrost;

/// <summary>
/// Record lookup for warehouse message types.
/// Same rules as Foundation's internal FindRecordByIdentifiers: subject and request JSON
/// keys are tried, and the error response is written on Argument when no single record results.
/// Every identifier that was sent must find the record: one that matches nothing is RecordNotFound naming
/// its key, even when another identifier found a record; two that find different records are ConflictingIdentifiers.
/// </summary>
codeunit 10078455 "Whse Record Lookup ori"
{
    Access = Internal;

    var
        SubjectSourceTok: Label 'subject', Locked = true;
        GuidTok: Label 'GUID', Locked = true;
        IntegerTok: Label 'integer', Locked = true;
        IdentifierMissingErr: Label '%1 identifier is missing. Pass it as the subject, or as one of: %2.', Comment = '%1 = table caption, %2 = accepted JSON keys, is-IS=Auðkenni vantar fyrir %1. Sendu það sem subject eða sem eitt af: %2.';
        IdentifierMissingNextStepTxt: Label 'Send the number or SystemId as the subject, or in one of: %1.', Comment = '%1 = accepted JSON keys, is-IS=Sendu númerið eða SystemId sem subject eða í einu af: %1.';
        IdentifierNotFoundErr: Label '%1 "%2" was not found (from %3).', Comment = '%1 = table caption, %2 = value received, %3 = subject or JSON key, is-IS=%1 "%2" fannst ekki (úr %3).';
        IdentifierNotFoundNextStepTxt: Label 'Check the number with Data.Records.Get on table %1.', Comment = '%1 = table caption, is-IS=Athugaðu númerið með Data.Records.Get á töflunni %1.';
        SystemIdNotFoundNextStepTxt: Label 'Check the SystemId with Data.Records.Get on table %1.', Comment = '%1 = table caption, is-IS=Athugaðu SystemId með Data.Records.Get á töflunni %1.';
        IdentifierAmbiguousErr: Label '%1 "%2" matches more than one document. Pass it as one of: %3.', Comment = '%1 = table caption, %2 = value received, %3 = JSON keys of the matching document types, is-IS=%1 "%2" passar við fleiri en eitt skjal. Sendu það sem eitt af: %3.';
        IdentifierAmbiguousNextStepTxt: Label 'Send the number again in the key of the document type you mean: %1.', Comment = '%1 = JSON keys, is-IS=Sendu númerið aftur í lyklinum fyrir þá skjalagerð sem þú átt við: %1.';
        IdentifiersDisagreeErr: Label 'The identifiers in %1 and %2 point to different records.', Comment = '%1 = first source, %2 = second source, is-IS=Auðkennin í %1 og %2 vísa á mismunandi færslur.';
        IdentifiersDisagreeNextStepTxt: Label 'Send only one identifier: %1 or %2.', Comment = '%1 = first source, %2 = second source, is-IS=Sendu aðeins eitt auðkenni: %1 eða %2.';
        IdentifiersConflictErr: Label 'The request identifies more than one %1.', Comment = '%1 = table caption, is-IS=Beiðnin auðkennir fleiri en eitt %1.';
        InvalidIdentifierFormatErr: Label '"%1" is not a valid %2 (from %3).', Comment = '%1 = value received, %2 = expected format, %3 = subject or JSON key, is-IS="%1" er ekki gilt %2 (úr %3).';
        RecordNotFoundSummaryErr: Label '%1 was not found.', Comment = '%1 = table caption, is-IS=%1 fannst ekki.';

    /// <summary>
    /// Finds one record from the subject and the request JSON keys.
    /// </summary>
    /// <param name="Argument">The message argument. Receives the error response when lookup fails.</param>
    /// <param name="TableNo">The table to look in.</param>
    /// <param name="SubjectSpec">What a subject can be, separated by '|': guid, no, entry, or doc&lt;ordinal&gt;:&lt;key&gt;.</param>
    /// <param name="KeySpec">Request JSON keys and their kinds, separated by commas, e.g. systemId=guid,no=no.</param>
    /// <param name="FoundSystemId">Receives the SystemId of the record found.</param>
    /// <returns>True when exactly one record was found.</returns>
    procedure FindRecord(var Argument: Record "Message Argument ori"; TableNo: Integer; SubjectSpec: Text; KeySpec: Text; var FoundSystemId: Guid): Boolean
    var
        RecordReference: RecordRef;
        RequestJson: JsonObject;
        Token: JsonToken;
        LookupErrors: JsonArray;
        ConflictError: JsonObject;
        Entry: JsonToken;
        KeyEntry: Text;
        KeyName: Text;
        KeyNames: TextBuilder;
        Value: Text;
        FoundSource: Text;
        TableCaptionText: Text;
        Supplied: Boolean;
        RefusedCount: Integer;
        CollectedBefore: Boolean;
    begin
        Clear(FoundSystemId);
        // Problems the caller collected before the lookup (an unknown key, a bad value) are answered together with the
        // lookup problems, under MultipleErrors.
        CollectedBefore := Argument.HasCollectedErrors();
        if not TryReadIdentifiers(Argument, KeySpec, RequestJson) then
            exit(false);
        RecordReference.Open(TableNo);
        TableCaptionText := RecordReference.Caption();
        if Argument.Subject <> '' then begin
            Supplied := true;
            TryIdentifier(RecordReference, SubjectSpec, Argument.Subject, SubjectSourceTok, FoundSystemId, FoundSource, LookupErrors, ConflictError);
        end;
        foreach KeyEntry in KeySpec.Split(',') do begin
            KeyName := KeyEntry.Split('=').Get(1);
            if KeyNames.Length() > 0 then
                KeyNames.Append(', ');
            KeyNames.Append(KeyName);
            if RequestJson.Get(KeyName, Token) then begin
                Value := Argument.TokenAsText(Token);
                if Value <> '' then begin
                    Supplied := true;
                    TryIdentifier(RecordReference, KeyEntry.Split('=').Get(2), Value, KeyName, FoundSystemId, FoundSource, LookupErrors, ConflictError);
                end;
            end;
        end;
        RecordReference.Close();

        if ConflictError.Keys().Count() > 0 then begin
            FlushOneError(Argument, ConflictError);
            Argument.RespondWithCollectedErrors(TopLevelCode("Bifrost Error Code ori"::ConflictingIdentifiers, CollectedBefore), Summary(StrSubstNo(IdentifiersConflictErr, TableCaptionText), CollectedBefore));
            exit(false);
        end;
        // Every identifier that was sent must find the record: one that matches nothing, or is not well-formed, is refused
        // even when another one found a record (Foundation's rule). Only an ambiguous plain value is settled by another
        // identifier that found exactly one record.
        if not IsNullGuid(FoundSystemId) then begin
            foreach Entry in LookupErrors do
                if not IsAmbiguityEntry(Entry.AsObject()) then begin
                    FlushOneError(Argument, Entry.AsObject());
                    RefusedCount += 1;
                end;
            if RefusedCount = 0 then
                exit(true);
            Clear(FoundSystemId);
            Argument.RespondWithCollectedErrors(TopLevelCode("Bifrost Error Code ori"::RecordNotFound, CollectedBefore), Summary(StrSubstNo(RecordNotFoundSummaryErr, TableCaptionText), CollectedBefore));
            exit(false);
        end;
        if not Supplied then
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(IdentifierMissingErr, TableCaptionText, KeyNames.ToText()), '', '', '', StrSubstNo(IdentifierMissingNextStepTxt, KeyNames.ToText()));
        foreach Entry in LookupErrors do
            FlushOneError(Argument, Entry.AsObject());
        Argument.RespondWithCollectedErrors(TopLevelCode("Bifrost Error Code ori"::RecordNotFound, CollectedBefore), Summary(StrSubstNo(RecordNotFoundSummaryErr, TableCaptionText), CollectedBefore));
        exit(false);
    end;

    /// <summary>Validates the request object and all text identifiers before any record lookup.</summary>
    /// <param name="Argument">The argument that receives structured validation errors.</param>
    /// <param name="KeySpec">Identifier keys and kinds, in validation order.</param>
    /// <param name="RequestJson">Receives the validated request object.</param>
    /// <returns>True when the request and every supplied identifier have the expected JSON type.</returns>
    internal procedure TryReadIdentifiers(var Argument: Record "Message Argument ori"; KeySpec: Text; var RequestJson: JsonObject): Boolean
    var
        Token: JsonToken;
        KeyEntry: Text;
        KeyName: Text;
        Received: Text;
        HasErrors: Boolean;
        InvalidTypeErr: Label 'Parameter "%1" must be %2.', Comment = '%1 = parameter name, %2 = expected JSON type, is-IS=Viðfangið "%1" verður að vera %2.';
        ObjectTypeTxt: Label 'a JSON object', Comment = 'is-IS=JSON-hlutur';
        StringTypeTxt: Label 'a JSON string', Comment = 'is-IS=JSON-strengur';
        ObjectNextStepTxt: Label 'Send data as a JSON object.', Comment = 'is-IS=Sendu data sem JSON-hlut.';
        StringNextStepTxt: Label 'Send the value as a JSON string.', Comment = 'is-IS=Sendu gildið sem JSON-streng.';
        InvalidValuesErr: Label 'Several identifier values have an invalid format.', Comment = 'is-IS=Nokkur auðkennisgildi eru á ógildu sniði.';
    begin
        Clear(RequestJson);
        if not TryReadRequestObject(Argument, RequestJson) then begin
            ClearLastError();
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(InvalidTypeErr, 'data', ObjectTypeTxt), 'data', '', ObjectTypeTxt, ObjectNextStepTxt);
            exit(false);
        end;
        HasErrors := false;
        foreach KeyEntry in KeySpec.Split(',') do begin
            KeyName := KeyEntry.Split('=').Get(1);
            if RequestJson.Get(KeyName, Token) then begin
                Token.WriteTo(Received);
                // JSON strings always serialize with an opening quotation mark; other JSON types do not.
                if CopyStr(Received, 1, 1) <> '"' then begin
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(InvalidTypeErr, KeyName, StringTypeTxt), KeyName, CopyStr(Received, 1, 80), StringTypeTxt, StringNextStepTxt);
                    HasErrors := true;
                end;
            end;
        end;
        if HasErrors then begin
            Argument.RespondWithCollectedErrors("Bifrost Error Code ori"::MultipleErrors, InvalidValuesErr);
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>
    /// Names the request key that identified the record, for a refusal about that record (#71): subject when a subject was
    /// sent, else the first identifier key of KeySpec that holds a value. Every identifier sent matched the same record, so
    /// any of them names it.
    /// </summary>
    /// <param name="Argument">The message argument.</param>
    /// <param name="RequestJson">The request read by TryReadIdentifiers.</param>
    /// <param name="KeySpec">Request JSON keys and their kinds, e.g. systemId=guid,no=no.</param>
    /// <param name="Received">Receives the value sent for that key.</param>
    /// <returns>The key: subject, or a key under data. Empty when nothing was sent.</returns>
    internal procedure IdentifierParameter(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; KeySpec: Text; var Received: Text): Text
    var
        Token: JsonToken;
        KeyEntry: Text;
        KeyName: Text;
    begin
        Received := '';
        if Argument.Subject <> '' then begin
            Received := Argument.Subject;
            exit(SubjectSourceTok);
        end;
        foreach KeyEntry in KeySpec.Split(',') do begin
            KeyName := KeyEntry.Split('=').Get(1);
            if RequestJson.Get(KeyName, Token) then begin
                Received := Argument.TokenAsText(Token);
                if Received <> '' then
                    exit(KeyName);
            end;
        end;
        exit('');
    end;

    [TryFunction]
    local procedure TryReadRequestObject(var Argument: Record "Message Argument ori"; var RequestJson: JsonObject)
    begin
        RequestJson := Argument.GetRequestJson();
    end;

    local procedure TryIdentifier(var RecordReference: RecordRef; Kinds: Text; Value: Text; IdentifierSource: Text; var FoundSystemId: Guid; var FoundSource: Text; var LookupErrors: JsonArray; var ConflictError: JsonObject)
    var
        Kind: Text;
        CandidateSystemId: Guid;
        MatchSystemId: Guid;
        MatchKeys: TextBuilder;
        Matches: Integer;
        EntryNo: Integer;
        IsGuidValue: Boolean;
        TriedKey: Boolean;
    begin
        IsGuidValue := Evaluate(CandidateSystemId, Value);
        foreach Kind in Kinds.Split('|') do
            if Kind = 'guid' then begin
                if IsGuidValue then begin
                    TriedKey := true;
                    if FindBySystemId(RecordReference, CandidateSystemId) then begin
                        Matches += 1;
                        MatchSystemId := CandidateSystemId;
                    end;
                end;
            end else
                if not IsGuidValue then begin
                    TriedKey := true;
                    if Kind = 'entry' then
                        if not Evaluate(EntryNo, Value, 9) then begin
                            LookupErrors.Add(BuildErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(InvalidIdentifierFormatErr, Value, IntegerTok, IdentifierSource), IdentifierSource, Value, IntegerTok, ''));
                            exit;
                        end;
                    if FindByKey(RecordReference, DocumentKindOrdinal(Kind), Value) then begin
                        Matches += 1;
                        MatchSystemId := RecordReference.Field(RecordReference.SystemIdNo()).Value();
                        if MatchKeys.Length() > 0 then
                            MatchKeys.Append(', ');
                        MatchKeys.Append(DocumentKindKey(Kind, IdentifierSource));
                    end;
                end;

        if not TriedKey then begin
            LookupErrors.Add(BuildErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(InvalidIdentifierFormatErr, Value, GuidTok, IdentifierSource), IdentifierSource, Value, GuidTok, GuidNextStep()));
            exit;
        end;
        case Matches of
            0:
                // A GUID was looked up as the SystemId, so the next step says to check the SystemId, not the number.
                if IsGuidValue then
                    LookupErrors.Add(BuildErrorEntry("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(IdentifierNotFoundErr, RecordReference.Caption(), Value, IdentifierSource), IdentifierSource, Value, '', StrSubstNo(SystemIdNotFoundNextStepTxt, RecordReference.Caption())))
                else
                    LookupErrors.Add(BuildErrorEntry("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(IdentifierNotFoundErr, RecordReference.Caption(), Value, IdentifierSource), IdentifierSource, Value, '', StrSubstNo(IdentifierNotFoundNextStepTxt, RecordReference.Caption())));
            1:
                if IsNullGuid(FoundSystemId) then begin
                    FoundSystemId := MatchSystemId;
                    FoundSource := IdentifierSource;
                end else
                    if MatchSystemId <> FoundSystemId then
                        ConflictError := BuildErrorEntry("Bifrost Error Code ori"::ConflictingIdentifiers, StrSubstNo(IdentifiersDisagreeErr, FoundSource, IdentifierSource), IdentifierSource, Value, '', StrSubstNo(IdentifiersDisagreeNextStepTxt, FoundSource, IdentifierSource));
            else
                LookupErrors.Add(BuildErrorEntry("Bifrost Error Code ori"::AmbiguousRecord, StrSubstNo(IdentifierAmbiguousErr, RecordReference.Caption(), Value, MatchKeys.ToText()), IdentifierSource, Value, '', StrSubstNo(IdentifierAmbiguousNextStepTxt, MatchKeys.ToText())));
        end;
    end;

    /// <summary>The nextStep of a SystemId that is not a GUID (#230).</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure GuidNextStep(): Text
    var
        NextStepLbl: Label 'Send the SystemId as a GUID, or send the number in a number key.', Comment = 'is-IS=Sendu SystemId sem GUID eða sendu númerið í lykli fyrir númer.';
    begin
        exit(NextStepLbl);
    end;

    local procedure TopLevelCode(LookupCode: Enum "Bifrost Error Code ori"; CollectedBefore: Boolean): Enum "Bifrost Error Code ori"
    begin
        if CollectedBefore then
            exit("Bifrost Error Code ori"::MultipleErrors);
        exit(LookupCode);
    end;

    local procedure Summary(LookupSummary: Text; CollectedBefore: Boolean): Text
    var
        SeveralProblemsErr: Label 'The request has several problems; errors lists each one.', Comment = 'is-IS=Beiðnin hefur nokkur vandamál; errors telur hvert þeirra upp.';
    begin
        if CollectedBefore then
            exit(SeveralProblemsErr);
        exit(LookupSummary);
    end;

    local procedure IsAmbiguityEntry(Entry: JsonObject): Boolean
    begin
        exit(ReadTextProperty(Entry, 'code') = ErrorCodeName("Bifrost Error Code ori"::AmbiguousRecord));
    end;

    local procedure FindBySystemId(var RecordReference: RecordRef; RecordSystemId: Guid): Boolean
    var
        SystemIdField: FieldRef;
    begin
        RecordReference.Reset();
        SystemIdField := RecordReference.Field(RecordReference.SystemIdNo());
        SystemIdField.SetRange(RecordSystemId);
        exit(RecordReference.FindFirst());
    end;

    local procedure FindByKey(var RecordReference: RecordRef; DocumentTypeOrdinal: Integer; Value: Text): Boolean
    var
        DocumentTypeField: FieldRef;
        NoField: FieldRef;
        IntegerValue: Integer;
    begin
        RecordReference.Reset();
        if DocumentTypeOrdinal >= 0 then begin
            DocumentTypeField := RecordReference.Field(RecordReference.KeyIndex(1).FieldIndex(1).Number());
            DocumentTypeField.SetRange(DocumentTypeOrdinal);
            NoField := RecordReference.Field(RecordReference.KeyIndex(1).FieldIndex(2).Number());
        end else
            NoField := RecordReference.Field(RecordReference.KeyIndex(1).FieldIndex(1).Number());
        case NoField.Type() of
            FieldType::Integer:
                begin
                    if not Evaluate(IntegerValue, Value, 9) then
                        exit(false);
                    NoField.SetRange(IntegerValue);
                end;
            FieldType::Code:
                begin
                    if StrLen(Value) > NoField.Length() then
                        exit(false);
                    NoField.SetRange(UpperCase(Value));
                end;
            else begin
                if StrLen(Value) > NoField.Length() then
                    exit(false);
                NoField.SetRange(Value);
            end;
        end;
        exit(RecordReference.FindFirst());
    end;

    local procedure DocumentKindOrdinal(Kind: Text) Ordinal: Integer
    begin
        Ordinal := -1;
        if not Kind.StartsWith('doc') then
            exit;
        if not Evaluate(Ordinal, Kind.Split(':').Get(1).Substring(4), 9) then
            Ordinal := -1;
    end;

    local procedure DocumentKindKey(Kind: Text; IdentifierSource: Text): Text
    begin
        if Kind.Contains(':') then
            exit(Kind.Split(':').Get(2));
        exit(IdentifierSource);
    end;

    local procedure BuildErrorEntry(ErrorCode: Enum "Bifrost Error Code ori"; Message: Text; Parameter: Text; Received: Text; Expected: Text; NextStep: Text) Entry: JsonObject
    begin
        AddCodeProperty(Entry, 'code', ErrorCode);
        AddTextProperty(Entry, 'error', Message);
        AddTextProperty(Entry, 'parameter', Parameter);
        AddTextProperty(Entry, 'received', CopyStr(Received, 1, 250));
        AddTextProperty(Entry, 'expected', Expected);
        AddTextProperty(Entry, 'nextStep', NextStep);
    end;

    local procedure FlushOneError(var Argument: Record "Message Argument ori"; Entry: JsonObject)
    var
        Token: JsonToken;
        Parameter: Text;
        Received: Text;
        Expected: Text;
        NextStep: Text;
        Message: Text;
    begin
        Entry.Get('error', Token);
        Message := Token.AsValue().AsText();
        Parameter := ReadTextProperty(Entry, 'parameter');
        Received := ReadTextProperty(Entry, 'received');
        Expected := ReadTextProperty(Entry, 'expected');
        NextStep := ReadTextProperty(Entry, 'nextStep');
        Entry.Get('code', Token);
        Argument.AddError(ErrorCodeFromName(Token.AsValue().AsText()), Message, Parameter, Received, Expected, NextStep);
    end;

    local procedure ReadTextProperty(Entry: JsonObject; PropertyKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not Entry.Get(PropertyKey, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure AddTextProperty(var Entry: JsonObject; PropertyKey: Text; Value: Text)
    begin
        if Value <> '' then
            Entry.Add(PropertyKey, Value);
    end;

    local procedure AddCodeProperty(var Entry: JsonObject; PropertyKey: Text; ErrorCode: Enum "Bifrost Error Code ori")
    begin
        if ErrorCode = "Bifrost Error Code ori"::None then
            exit;
        Entry.Add(PropertyKey, ErrorCodeName(ErrorCode));
    end;

    local procedure ErrorCodeName(ErrorCode: Enum "Bifrost Error Code ori"): Text
    var
        Index: Integer;
    begin
        Index := Enum::"Bifrost Error Code ori".Ordinals().IndexOf(ErrorCode.AsInteger());
        if Index = 0 then
            exit('');
        exit(Enum::"Bifrost Error Code ori".Names().Get(Index));
    end;

    local procedure ErrorCodeFromName(Name: Text): Enum "Bifrost Error Code ori"
    var
        Index: Integer;
    begin
        Index := Enum::"Bifrost Error Code ori".Names().IndexOf(Name);
        if Index = 0 then
            exit("Bifrost Error Code ori"::None);
        exit(Enum::"Bifrost Error Code ori".FromInteger(Enum::"Bifrost Error Code ori".Ordinals().Get(Index)));
    end;
}
