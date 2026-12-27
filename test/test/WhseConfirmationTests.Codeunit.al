namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Foundation.Company;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.Globalization;
using System.TestLibraries.Utilities;

/// <summary>Guards the counted-confirmation fixture helper without disabling Foundation's confirmation gate.</summary>
codeunit 97034 "Whse Confirmation Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Helper: Codeunit "Whse Test Confirmation ori";

    /// <summary>A missing target reaches the same handler refusal after automatic or explicit confirmation.</summary>
    [Test]
    procedure PreviewCount_ReachesOriginalValidation()
    var
        AutomaticResponse: JsonObject;
        ExplicitResponse: JsonObject;
        RequestText: Text;
    begin
        // #93 AC1: a self-owned nonexistent target cannot mutate warehouse documents.
        RequestText := '{}';
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Pick.Register", 'X-NO-PICK-93', RequestText, AutomaticResponse, false), 'Automatic confirmation returns JSON.');
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Pick.Register", 'X-NO-PICK-93', '{"expectedCount":1}', ExplicitResponse, false), 'Explicit confirmation returns JSON.');
        Assert.AreEqual(ResponseCode(ExplicitResponse), ResponseCode(AutomaticResponse), 'Automatic confirmation must reach the same target validation.');
        Assert.AreNotEqual('ConfirmationRequired', ResponseCode(AutomaticResponse), 'The helper must confirm the preview.');
        Assert.AreEqual('{}', RequestText, 'The caller payload remains unchanged.');
    end;

    /// <summary>An explicit wrong count remains refused rather than being silently repaired.</summary>
    [Test]
    procedure ExplicitWrongCount_IsNotReplaced()
    var
        ResponseJson: JsonObject;
    begin
        // #93 AC1: Foundation's default one-record counter is checked before target lookup.
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Pick.Register", 'X-NO-PICK-93', '{"expectedCount":0}', ResponseJson, false), 'Mismatch returns JSON.');
        Assert.AreEqual('ConfirmationMismatch', ResponseCode(ResponseJson), 'The helper must preserve explicit confirmation refusals.');
    end;

    /// <summary>An invalid count retains the original validation error.</summary>
    [Test]
    procedure InvalidCount_IsNotReplaced()
    var
        ResponseJson: JsonObject;
    begin
        // #93 AC1: invalid input cannot become a confirmed mutation.
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Pick.Register", 'X-NO-PICK-93', '{"expectedCount":-1}', ResponseJson, false), 'Invalid count returns JSON.');
        Assert.AreEqual('InvalidParameterFormat', ResponseCode(ResponseJson), 'The original invalid-count refusal remains.');
    end;

    /// <summary>Confirmed posting must reach its original target validation.</summary>
    [Test]
    procedure ConfirmedPost_AcceptsRootCount()
    var
        ResponseJson: JsonObject;
    begin
        // #93 AC4: the full suite reproduced UnknownParameter for this platform control.
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Receipt.Post", '', '{"expectedCount":1}', ResponseJson, false), 'Confirmed request returns JSON.');
        Assert.AreEqual('MissingParameter', ResponseCode(ResponseJson), 'Root confirmation is accepted before target validation.');
    end;

    /// <summary>The root confirmation control is not a warehouse line parameter.</summary>
    [Test]
    procedure ConfirmedPost_RejectsNestedCount()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocLineQty: Codeunit "Whse Doc Line Qty ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        PlannedLines: JsonArray;
        ResponseText: Text;
    begin
        // #93 AC4: isolate nested parsing without requiring or posting a real document.
        TempArgument.Init();
        TempArgument.Version := "Message Version ori"::"1.0";
        TempArgument.Insert(true);
        RequestJson.ReadFrom('{"expectedCount":1,"lines":[{"lineNo":10000,"expectedCount":1}]}');
        DocLineQty.ReadLines(RequestJson, TempArgument, false, 'X-NO-RCPT-93', PlannedLines);
        TempArgument.RespondWithCollectedErrors("Bifrost Error Code ori"::MultipleErrors, 'Nested validation');
        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.WriteTo(ResponseText);
        Assert.IsTrue(ResponseText.Contains('lines[0].expectedCount'), 'The nested confirmation key remains unknown.');
    end;

    /// <summary>Reversible writes do not gain an undeclared confirmation parameter.</summary>
    [Test]
    procedure ReversibleWrite_RejectsCount()
    var
        ResponseJson: JsonObject;
        ResponseText: Text;
    begin
        Assert.IsTrue(Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Journal.Create", '', '{"expectedCount":1}', ResponseJson, false), 'Write validation returns JSON.');
        ResponseJson.WriteTo(ResponseText);
        Assert.IsTrue(ResponseText.Contains('UnknownParameter'), 'An ordinary write keeps strict unknown-key validation.');
    end;

    /// <summary>Icelandic is asked for while Bifrost Setup defaults to English.</summary>
    [Test]
    procedure IcelandicRequest_IgnoresEnglishSetupDefault()
    begin
        // #174 AC1, AC2: '{}' is refused before any document is read, so no warehouse data is needed.
        VerifyLanguageOverSetupDefault(1039, 1033, 'sourceDocuments er nauðsynlegt og verður að innihalda að minnsta kosti eina færslu.');
    end;

    /// <summary>English is asked for while Bifrost Setup defaults to Icelandic.</summary>
    [Test]
    procedure EnglishRequest_IgnoresIcelandicSetupDefault()
    begin
        // #174 AC1, AC2: the opposite direction, so a 1033 answer cannot come from the built-in English fallback.
        VerifyLanguageOverSetupDefault(1033, 1039, 'sourceDocuments is required and must contain at least one entry.');
    end;

    /// <summary>A dispatch without a language runs in English while Bifrost Setup defaults to Icelandic, in both transaction modes.</summary>
    [Test]
    procedure DefaultDispatch_IgnoresIcelandicSetupDefault()
    var
        CommittedResponse: JsonObject;
        OmitCommitResponse: JsonObject;
        ErrorToken: JsonToken;
        OriginalCode: Code[10];
        CommittedSucceeded: Boolean;
        OmitCommitSucceeded: Boolean;
    begin
        // #192: the tests compare RunMessage answers with fixed English texts, so the helper itself must fix the language.
        OriginalCode := ExchangeSetupLanguage(LanguageCodeFor(1039));
        CommittedSucceeded := Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Receipt.Create", '', '{}', CommittedResponse, false);
        OmitCommitSucceeded := Helper.RunMessage(Enum::"Message Type ori"::"Warehouse.Receipt.Create", '', '{}', OmitCommitResponse, true);

        // Put the default back before any assertion can stop the test.
        ExchangeSetupLanguage(OriginalCode);
        Assert.IsTrue(CommittedSucceeded, 'The committed refusal must be JSON.');
        Assert.IsTrue(CommittedResponse.Get('error', ErrorToken), 'The committed refusal must have error text.');
        Assert.AreEqual('sourceDocuments is required and must contain at least one entry.', ErrorToken.AsValue().AsText(), 'The committed answer must be in English.');
        Assert.IsTrue(OmitCommitSucceeded, 'The Omit Commit refusal must be JSON.');
        Assert.IsTrue(OmitCommitResponse.Get('error', ErrorToken), 'The Omit Commit refusal must have error text.');
        Assert.AreEqual('sourceDocuments is required and must contain at least one entry.', ErrorToken.AsValue().AsText(), 'The Omit Commit answer must be in English.');
    end;

    local procedure VerifyLanguageOverSetupDefault(RequestedLanguageId: Integer; DefaultLanguageId: Integer; ExpectedText: Text)
    var
        CompanyInformation: Record "Company Information";
        Language: Record Language;
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        ResponseJson: JsonObject;
        ErrorToken: JsonToken;
        ConflictingCode: Code[10];
        DefaultAfterCall: Code[10];
        OriginalCode: Code[10];
        CompanyVersion: BigInteger;
        CallerLanguageId: Integer;
        LanguageCount: Integer;
        Succeeded: Boolean;
    begin
        ConflictingCode := LanguageCodeFor(DefaultLanguageId);
        OriginalCode := ExchangeSetupLanguage(ConflictingCode);
        CompanyInformation.Get();
        CompanyVersion := CompanyInformation.SystemRowVersion;
        LanguageCount := Language.Count();
        CallerLanguageId := GlobalLanguage();

        Succeeded := ReceiptHelper.RunMessageInLanguage(Enum::"Message Type ori"::"Warehouse.Receipt.Create", '', '{}', ResponseJson, RequestedLanguageId);

        // Put the default back before any assertion can stop the test.
        DefaultAfterCall := ExchangeSetupLanguage(OriginalCode);
        Assert.IsTrue(Succeeded, 'The refusal must be JSON.');
        Assert.IsTrue(ResponseJson.Get('error', ErrorToken), 'The refusal must have error text.');
        Assert.AreEqual(ExpectedText, ErrorToken.AsValue().AsText(), 'The answer must be in the requested language, not in the Bifrost Setup default.');
        Assert.AreEqual(CallerLanguageId, GlobalLanguage(), 'The language of the caller must be restored.');
        Assert.AreEqual(ConflictingCode, DefaultAfterCall, 'The helper must leave the Bifrost Setup default alone.');
        CompanyInformation.Get();
        Assert.AreEqual(CompanyVersion, CompanyInformation.SystemRowVersion, 'The helper must not write Company Information.');
        Assert.AreEqual(LanguageCount, Language.Count(), 'The helper must not add a language.');
    end;

    local procedure ExchangeSetupLanguage(NewCode: Code[10]) PreviousCode: Code[10]
    var
        SetupRef: RecordRef;
        LanguageRef: FieldRef;
    begin
        // The field is internal to Foundation, so it is reached by number: 14 = Default Language Code.
        SetupRef.Open(Database::"Setup ori");
        Assert.IsTrue(SetupRef.FindFirst(), 'Bifrost Setup must exist.');
        LanguageRef := SetupRef.Field(14);
        Assert.AreEqual('Default Language Code', LanguageRef.Name(), 'Field 14 must still be the default language.');
        PreviousCode := LanguageRef.Value();
        LanguageRef.Value(NewCode);
        SetupRef.Modify(false);
        SetupRef.Close();
        Commit();
    end;

    local procedure LanguageCodeFor(WindowsLanguageId: Integer): Code[10]
    var
        Language: Record Language;
    begin
        Language.SetRange("Windows Language ID", WindowsLanguageId);
        if Language.FindFirst() then
            exit(Language.Code);
        Language.Init();
        Language.Code := CopyStr('W174' + Format(WindowsLanguageId), 1, MaxStrLen(Language.Code));
        Language.Name := 'Warehouse locale test';
        Language."Windows Language ID" := WindowsLanguageId;
        Language.Insert();
        exit(Language.Code);
    end;

    local procedure ResponseCode(ResponseJson: JsonObject): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(ResponseJson.Get('code', Token), 'A nonexistent fixture must return an error code.');
        exit(Token.AsValue().AsText());
    end;
}
