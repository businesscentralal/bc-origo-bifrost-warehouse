namespace Origo.Bifrost.Warehouse;

using Origo.Bifrost;

/// <summary>
/// Small shared readers for the warehouse journal, worksheet and activity line message types (#48-#50, #55-#57).
/// Payload values were validated before the isolated run, so these readers only read; request validation
/// stays in "Whse Write Context ori".
/// </summary>
codeunit 10078467 "Whse Msg Values ori"
{
    Access = Internal;

    /// <summary>Reads a text value, or an empty text when the key is missing or not a value.</summary>
    /// <param name="Parent">Object to read.</param>
    /// <param name="Name">Key name.</param>
    /// <returns>The text value.</returns>
    internal procedure TextValue(Parent: JsonObject; Name: Text): Text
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

    /// <summary>Reads a decimal value, or zero.</summary>
    /// <param name="Parent">Object to read.</param>
    /// <param name="Name">Key name.</param>
    /// <returns>The number.</returns>
    internal procedure DecimalValue(Parent: JsonObject; Name: Text): Decimal
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit(0);
        if not Token.IsValue() then
            exit(0);
        if Token.AsValue().IsNull() then
            exit(0);
        exit(Token.AsValue().AsDecimal());
    end;

    /// <summary>Reads an integer value, or zero.</summary>
    /// <param name="Parent">Object to read.</param>
    /// <param name="Name">Key name.</param>
    /// <returns>The integer.</returns>
    internal procedure IntegerValue(Parent: JsonObject; Name: Text): Integer
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit(0);
        if not Token.IsValue() then
            exit(0);
        if Token.AsValue().IsNull() then
            exit(0);
        exit(Token.AsValue().AsInteger());
    end;

    /// <summary>Reads a boolean value, or false.</summary>
    /// <param name="Parent">Object to read.</param>
    /// <param name="Name">Key name.</param>
    /// <returns>The boolean.</returns>
    internal procedure BooleanValue(Parent: JsonObject; Name: Text): Boolean
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit(false);
        if not Token.IsValue() then
            exit(false);
        if Token.AsValue().IsNull() then
            exit(false);
        exit(Token.AsValue().AsBoolean());
    end;

    /// <summary>Reads a date written as YYYY-MM-DD, or 0D.</summary>
    /// <param name="Parent">Object to read.</param>
    /// <param name="Name">Key name.</param>
    /// <returns>The date.</returns>
    internal procedure DateValue(Parent: JsonObject; Name: Text): Date
    var
        Value: Date;
    begin
        if not Evaluate(Value, TextValue(Parent, Name), 9) then
            exit(0D);
        exit(Value);
    end;

    /// <summary>Returns the array under a key, or an empty array.</summary>
    /// <param name="Parent">Object to read.</param>
    /// <param name="Name">Key name.</param>
    /// <returns>The array.</returns>
    internal procedure ArrayValue(Parent: JsonObject; Name: Text): JsonArray
    var
        Token: JsonToken;
        Empty: JsonArray;
    begin
        if not Parent.Get(Name, Token) then
            exit(Empty);
        if not Token.IsArray() then
            exit(Empty);
        exit(Token.AsArray());
    end;

    /// <summary>Reads an optional date parameter written as YYYY-MM-DD.</summary>
    /// <param name="SourceJson">Request object or one line of it.</param>
    /// <param name="KeyName">Parameter name.</param>
    /// <param name="Argument">Collects format errors.</param>
    /// <param name="Value">Receives the date.</param>
    /// <param name="Present">True when a date was present.</param>
    /// <param name="ParameterName">Parameter path written on an error.</param>
    /// <returns>False when the value is not a date.</returns>
    internal procedure ReadDate(SourceJson: JsonObject; KeyName: Text; var Argument: Record "Message Argument ori"; var Value: Date; var Present: Boolean; ParameterName: Text): Boolean
    var
        Context: Codeunit "Whse Write Context ori";
        ReceivedText: Text;
        TextPresent: Boolean;
        FormatLbl: Label 'Parameter %1 must be a date written as YYYY-MM-DD.', Comment = '%1 = parameter, is-IS=Viðfangið %1 verður að vera dagsetning á sniðinu YYYY-MM-DD.';
    begin
        Value := 0D;
        Present := false;
        if not Context.ReadText(SourceJson, KeyName, 10, Argument, ReceivedText, TextPresent, ParameterName) then
            exit(false);
        if not TextPresent then
            exit(true);
        if not Evaluate(Value, ReceivedText, 9) then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, KeyName), ParameterName, ReceivedText, 'YYYY-MM-DD', Context.DateNextStep(ParameterName, ReceivedText, Context.IsoDateNextStep()));
            exit(false);
        end;
        Present := true;
        exit(true);
    end;

    /// <summary>Reads an optional array parameter.</summary>
    /// <param name="SourceJson">Request object.</param>
    /// <param name="KeyName">Parameter name.</param>
    /// <param name="Argument">Collects format errors.</param>
    /// <param name="Value">Receives the array.</param>
    /// <param name="Present">True when an array was present.</param>
    /// <returns>False when the value is not an array.</returns>
    internal procedure ReadArray(SourceJson: JsonObject; KeyName: Text; var Argument: Record "Message Argument ori"; var Value: JsonArray; var Present: Boolean): Boolean
    var
        Token: JsonToken;
        FormatLbl: Label 'Parameter %1 must be an array of objects.', Comment = '%1 = parameter, is-IS=Viðfangið %1 verður að vera fylki hluta.';
        FormatNextStepLbl: Label 'Send the lines as an array of objects.', Comment = 'is-IS=Sendu línurnar sem fylki hluta.';
    begin
        Clear(Value);
        Present := false;
        if not SourceJson.Get(KeyName, Token) then
            exit(true);
        if Token.IsValue() then
            if Token.AsValue().IsNull() then
                exit(true);
        if not Token.IsArray() then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, KeyName), KeyName, '', 'array', FormatNextStepLbl);
            exit(false);
        end;
        Value := Token.AsArray();
        Present := true;
        exit(true);
    end;

    /// <summary>Returns the object at an array index, or adds a format error.</summary>
    /// <param name="Lines">The array.</param>
    /// <param name="Index">Zero-based index.</param>
    /// <param name="ArrayName">Parameter name of the array.</param>
    /// <param name="Argument">Collects format errors.</param>
    /// <param name="LineObject">Receives the object.</param>
    /// <returns>True when the entry is an object.</returns>
    internal procedure TryGetLineObject(Lines: JsonArray; Index: Integer; ArrayName: Text; var Argument: Record "Message Argument ori"; var LineObject: JsonObject): Boolean
    var
        Token: JsonToken;
        FormatLbl: Label 'Each entry of %1 must be an object.', Comment = '%1 = parameter, is-IS=Hver færsla í %1 verður að vera hlutur.';
        FormatNextStepLbl: Label 'Send the lines as an array of objects.', Comment = 'is-IS=Sendu línurnar sem fylki hluta.';
    begin
        Clear(LineObject);
        Lines.Get(Index, Token);
        if not Token.IsObject() then begin
            Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(FormatLbl, ArrayName), LineParameter(ArrayName, Index, ''), '', 'object', FormatNextStepLbl);
            exit(false);
        end;
        LineObject := Token.AsObject();
        exit(true);
    end;

    /// <summary>Adds UnknownParameter for every key that is not in the allowed list.</summary>
    /// <param name="SourceJson">Request object or one line of it.</param>
    /// <param name="AllowedKeys">The declared keys.</param>
    /// <param name="Argument">Collects the errors.</param>
    /// <param name="ArrayName">Array name for a line, or empty for the request.</param>
    /// <param name="Index">Line index, or -1 for the request.</param>
    internal procedure RefuseUnknownKeys(SourceJson: JsonObject; AllowedKeys: List of [Text]; var Argument: Record "Message Argument ori"; ArrayName: Text; Index: Integer)
    var
        KeyName: Text;
        UnknownLbl: Label 'The key %1 is not a parameter of this message type.', Comment = '%1 = key, is-IS=Lykillinn %1 er ekki viðfang þessarar skilaboðagerðar.';
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        foreach KeyName in SourceJson.Keys() do
            if not AllowedKeys.Contains(KeyName) then
                Argument.AddError("Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), LineParameter(ArrayName, Index, KeyName), KeyName, '', UnknownNextStepLbl);
    end;

    /// <summary>
    /// Reads sourceDocuments and checks the shape of every entry before the caller creates anything (#179).
    /// Answers the first problem found.
    /// </summary>
    /// <param name="RequestJson">Request object.</param>
    /// <param name="Argument">Receives the refusal.</param>
    /// <param name="ValidTypes">The accepted sourceType values, separated by a comma and a space.</param>
    /// <param name="Sources">Receives the entries.</param>
    /// <returns>False when the request was refused.</returns>
    internal procedure ReadSourceDocuments(RequestJson: JsonObject; var Argument: Record "Message Argument ori"; ValidTypes: Text; var Sources: JsonArray): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Token: JsonToken;
        Entry: JsonToken;
        SourceObject: JsonObject;
        SourceType: Text;
        ValidType: Text;
        Index: Integer;
        IsValid: Boolean;
        MissingSourcesErr: Label 'sourceDocuments is required and must contain at least one entry.', Comment = 'is-IS=sourceDocuments er nauðsynlegt og verður að innihalda að minnsta kosti eina færslu.';
        NotArrayErr: Label 'sourceDocuments must be an array of objects.', Comment = 'is-IS=sourceDocuments verður að vera fylki hluta.';
        NotObjectErr: Label 'Each entry of sourceDocuments must be an object.', Comment = 'is-IS=Hver færsla í sourceDocuments verður að vera hlutur.';
        TooLongLbl: Label 'Parameter %1 is longer than %2 characters.', Comment = '%1 = parameter, %2 = maximum, is-IS=Viðfangið %1 er lengra en %2 stafir.';
        TooLongNextStepLbl: Label 'Send a shorter value.', Comment = 'is-IS=Sendu styttra gildi.';
        UnsupportedSourceErr: Label 'Unsupported sourceType ''%1''. Expected: %2.', Comment = '%1 = sourceType value, %2 = valid values, is-IS=sourceType ''%1'' er ekki stutt. Væntanlegt er: %2.';
    begin
        Clear(Sources);
        if RequestJson.Get('sourceDocuments', Token) then
            if Token.IsValue() then
                if Token.AsValue().IsNull() then
                    Clear(Token);
        if not RequestJson.Contains('sourceDocuments') or IsNullToken(Token) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, MissingSourcesErr, 'sourceDocuments', '', 'array', Parts.MissingSourceNextStep());
            exit(false);
        end;
        if not Token.IsArray() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, NotArrayErr, 'sourceDocuments', '', 'array', Parts.SourceFormatNextStep());
            exit(false);
        end;
        Sources := Token.AsArray();
        if Sources.Count() = 0 then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, MissingSourcesErr, 'sourceDocuments', '', 'array', Parts.MissingSourceNextStep());
            exit(false);
        end;

        for Index := 0 to Sources.Count() - 1 do begin
            Sources.Get(Index, Entry);
            if not Entry.IsObject() then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, NotObjectErr, LineParameter('sourceDocuments', Index, ''), '', 'object', Parts.SourceFormatNextStep());
                exit(false);
            end;
            SourceObject := Entry.AsObject();
            if not CheckSourceText(SourceObject, 'sourceType', Index, Argument) then
                exit(false);
            if not CheckSourceText(SourceObject, 'documentNo', Index, Argument) then
                exit(false);
            // A longer number would be cut to 20 characters and could match another document (#223).
            if StrLen(TextValue(SourceObject, 'documentNo')) > 20 then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(TooLongLbl, LineParameter('sourceDocuments', Index, 'documentNo'), 20), LineParameter('sourceDocuments', Index, 'documentNo'), CopyStr(TextValue(SourceObject, 'documentNo'), 1, 80), 'text', TooLongNextStepLbl);
                exit(false);
            end;
            SourceType := TextValue(SourceObject, 'sourceType');
            IsValid := false;
            foreach ValidType in ValidTypes.Split(', ') do
                if UpperCase(ValidType) = UpperCase(SourceType) then
                    IsValid := true;
            if not IsValid then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedSourceErr, CopyStr(SourceType, 1, 80), ValidTypes), LineParameter('sourceDocuments', Index, 'sourceType'), CopyStr(SourceType, 1, 80), ValidTypes, Parts.SourceTypeValueNextStep());
                exit(false);
            end;
        end;
        exit(true);
    end;

    local procedure IsNullToken(Token: JsonToken): Boolean
    begin
        if not Token.IsValue() then
            exit(false);
        exit(Token.AsValue().IsNull());
    end;

    local procedure CheckSourceText(SourceObject: JsonObject; KeyName: Text; Index: Integer; var Argument: Record "Message Argument ori"): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Token: JsonToken;
        NotTextErr: Label '%1 must be a text value.', Comment = '%1 = parameter, is-IS=%1 verður að vera textagildi.';
        MissingKeyErr: Label '%1 is required.', Comment = '%1 = parameter, is-IS=%1 er nauðsynlegt.';
    begin
        if SourceObject.Get(KeyName, Token) then
            if not Token.IsValue() then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotTextErr, LineParameter('sourceDocuments', Index, KeyName)), LineParameter('sourceDocuments', Index, KeyName), '', 'string', Parts.SourceFormatNextStep());
                exit(false);
            end;
        if TextValue(SourceObject, KeyName) = '' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingKeyErr, LineParameter('sourceDocuments', Index, KeyName)), LineParameter('sourceDocuments', Index, KeyName), '', 'string', Parts.MissingSourceNextStep());
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>
    /// Returns whether a message type is in the caller's roster: an installed app declares it and it is enabled.
    /// Used before a next step names a type of an app Warehouse does not depend on (#68).
    /// </summary>
    /// <param name="TypeName">The message type name, for example Inventory.TrackingAvailability.Get.</param>
    /// <returns>True when the type exists and is enabled for the caller.</returns>
    internal procedure IsTypeInRoster(TypeName: Text): Boolean
    var
        MessageType: Enum "Message Type ori";
        MessageTypeInterface: Interface "Msg Interface ori";
        Position: Integer;
    begin
        Position := Enum::"Message Type ori".Names().IndexOf(TypeName);
        if Position = 0 then
            exit(false);
        MessageType := Enum::"Message Type ori".FromInteger(Enum::"Message Type ori".Ordinals().Get(Position));
        MessageTypeInterface := MessageType;
        exit(MessageTypeInterface.IsEnabled());
    end;

    /// <summary>Builds a parameter path such as lines[2].itemNo.</summary>
    /// <param name="ArrayName">Array name, or empty.</param>
    /// <param name="Index">Line index, or -1.</param>
    /// <param name="KeyName">Key name, or empty.</param>
    /// <returns>The parameter path.</returns>
    internal procedure LineParameter(ArrayName: Text; Index: Integer; KeyName: Text): Text
    var
        LinePathLbl: Label '%1[%2]', Locked = true;
        KeyPathLbl: Label '%1[%2].%3', Locked = true;
    begin
        if (ArrayName = '') or (Index < 0) then
            exit(KeyName);
        if KeyName = '' then
            exit(StrSubstNo(LinePathLbl, ArrayName, Index));
        exit(StrSubstNo(KeyPathLbl, ArrayName, Index, KeyName));
    end;

    /// <summary>Adds one declared error with its next step to an errors chapter.</summary>
    /// <param name="Errors">The errors chapter.</param>
    /// <param name="ErrorCode">The error code.</param>
    /// <param name="WhenText">When the error is answered.</param>
    /// <param name="NextStep">What the caller should do.</param>
    internal procedure AddDeclaredError(var Errors: JsonArray; ErrorCode: Enum "Bifrost Error Code ori"; WhenText: Text; NextStep: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Entry: JsonObject;
    begin
        Entry := ContractMgt.ErrorEntry(ErrorCode, WhenText, NextStep);
        if not Entry.Contains('nextStep') then
            Entry.Add('nextStep', NextStep);
        Errors.Add(Entry);
    end;

    /// <summary>Returns true when the text is a GUID.</summary>
    /// <param name="Value">Text to test.</param>
    /// <returns>True for a GUID.</returns>
    internal procedure IsGuid(Value: Text): Boolean
    var
        Parsed: Guid;
    begin
        if Value = '' then
            exit(false);
        exit(Evaluate(Parsed, Value));
    end;

    /// <summary>Writes a date as YYYY-MM-DD, or an empty text for 0D.</summary>
    /// <param name="Value">The date.</param>
    /// <returns>The text.</returns>
    internal procedure DateText(Value: Date): Text
    begin
        if Value = 0D then
            exit('');
        exit(Format(Value, 0, 9));
    end;
}
