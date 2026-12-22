namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Location;
using Origo.Bifrost;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;

/// <summary>
/// Tests the Bifrost Warehouse answer to Help.Apps.Get (warehouse#149) through the public dispatcher, in 1033 and 1039.
/// </summary>
codeunit 97038 "Whse App Status Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        WarehouseNameTok: Label 'Bifrost Warehouse', Locked = true;
        FoundationNameTok: Label 'Bifrost Foundation', Locked = true;
        LocationActionEnTxt: Label 'Open Locations and set up at least one location that uses bins, receipts, shipments, picks or put-aways.', Locked = true;
        LocationActionIsTxt: Label 'Opnaðu birgðageymslur og settu upp a.m.k. eina birgðageymslu sem notar hólf, móttökur, afhendingar, tínslu eða frágang.', Locked = true;
        ReadyNextEnTxt: Label 'Read open warehouse receipts and shipments with Warehouse.Document.Get.', Locked = true;
        ReadyNextIsTxt: Label 'Lestu opnar vöruhúsamóttökur og -afhendingar með Warehouse.Document.Get.', Locked = true;

    /// <summary>#172: HTTP off and no warehouse location: the location step is next in 1033 and 1039, never an HTTP step.</summary>
    [Test]
    procedure HttpOffNoLocation_OverviewNamesLocationNextStep()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] HTTP not allowed for Warehouse and no location with warehouse handling
        SetUp(false, false);
        // [WHEN] Help.Apps.Get overview in 1033
        Entry := FindEntry(Run('', 1033), 'setupNotFinished', WarehouseNameTok);
        // [THEN] the app answered, is not ready, and names the location step
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Warehouse must answer for itself.');
        Assert.AreEqual(LocationActionEnTxt, TextOf(Entry, 'nextStep'), 'The location step is next.');
        Assert.IsTrue(TextOf(Entry, 'nextPageUrl').Contains('page=15'), 'The next step opens the Locations list.');
        Assert.IsFalse(Entry.Contains('setupSteps'), 'The overview has no steps.');
        // [WHEN] the same in 1039
        Entry := FindEntry(Run('', 1039), 'setupNotFinished', WarehouseNameTok);
        // [THEN] the location step is next, in Icelandic
        Assert.AreEqual(LocationActionIsTxt, TextOf(Entry, 'nextStep'), 'The location step is next, in Icelandic.');
    end;

    /// <summary>#172: HTTP off with a warehouse location: Warehouse is ready, because it makes no outbound calls.</summary>
    [Test]
    procedure HttpOffWithLocation_ReadyInBothLanguages()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] HTTP not allowed for Warehouse and a location with bins
        SetUp(false, true);
        // [WHEN] Help.Apps.Get overview in 1033 and 1039
        Entry := FindEntry(Run('', 1033), 'ready', WarehouseNameTok);
        // [THEN] ready with the read type next
        Assert.AreEqual(ReadyNextEnTxt, TextOf(Entry, 'nextStep'), 'Ready without outbound HTTP.');
        Entry := FindEntry(Run('', 1039), 'ready', WarehouseNameTok);
        Assert.AreEqual(ReadyNextIsTxt, TextOf(Entry, 'nextStep'), 'Ready without outbound HTTP, in Icelandic.');
    end;

    /// <summary>No warehouse location: the detail in 1039 lists the location step only, and the notes.</summary>
    [Test]
    procedure NoLocation_DetailStepsAndNotesIcelandic()
    var
        Entry: JsonObject;
        Step: JsonObject;
        Steps: JsonArray;
        Token: JsonToken;
    begin
        // [GIVEN] HTTP allowed, no location with warehouse handling
        SetUp(true, false);
        // [WHEN] Help.Apps.Get detail for Bifrost Warehouse in 1039
        Entry := ResultOf(Run(WarehouseNameTok, 1039));
        // [THEN] not ready, one step with its action, two notes
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Detail names the app as the source.');
        Assert.IsFalse(BoolOf(Entry, 'ready'), 'Without a warehouse location the app is not ready.');
        Assert.AreEqual(LocationActionIsTxt, TextOf(Entry, 'nextStep'), 'The location step is next, in Icelandic.');
        Entry.Get('setupSteps', Token);
        Steps := Token.AsArray();
        Assert.AreEqual(1, Steps.Count(), 'One setup step; HTTP is not a step.');
        Steps.Get(0, Token);
        Step := Token.AsObject();
        Assert.AreEqual('LOCATION', TextOf(Step, 'code'), 'Location is the only step.');
        Assert.IsFalse(BoolOf(Step, 'completed'), 'No warehouse location yet.');
        Assert.IsTrue(TextOf(Step, 'pageUrl').Contains('page=15'), 'Location opens the Locations list.');
        Assert.AreEqual(LocationActionIsTxt, TextOf(Step, 'text'), 'Step text in Icelandic.');
        Entry.Get('notes', Token);
        Assert.AreEqual(2, Token.AsArray().Count(), 'Two notes.');
    end;

    /// <summary>Fully set up: the overview lists Warehouse as ready with a read type next, in 1033 and 1039.</summary>
    [Test]
    procedure FullySetUp_ReadyWithReadTypeNext()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] HTTP allowed and a location with bins
        SetUp(true, true);
        // [WHEN] Help.Apps.Get overview in 1033
        Entry := FindEntry(Run('', 1033), 'ready', WarehouseNameTok);
        // [THEN] ready, answered by the app, with Warehouse.Document.Get next
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Warehouse must answer for itself.');
        Assert.AreEqual(ReadyNextEnTxt, TextOf(Entry, 'nextStep'), 'Ready next step names a read type.');
        Assert.AreEqual('Warehouse.Document.Get', TextOf(Entry, 'nextMessageType'), 'The read type is enabled and returned.');
        // [WHEN] the same in 1039
        Entry := FindEntry(Run('', 1039), 'ready', WarehouseNameTok);
        // [THEN] the next step is Icelandic
        Assert.AreEqual(ReadyNextIsTxt, TextOf(Entry, 'nextStep'), 'Ready next step in Icelandic.');
    end;

    /// <summary>Fully set up: the detail says ready and every step is completed.</summary>
    [Test]
    procedure FullySetUp_DetailAllStepsCompleted()
    var
        Entry: JsonObject;
        Token: JsonToken;
        StepToken: JsonToken;
    begin
        SetUp(true, true);
        Entry := ResultOf(Run(WarehouseNameTok, 1033));
        Assert.IsTrue(BoolOf(Entry, 'ready'), 'Detail says ready.');
        Entry.Get('setupSteps', Token);
        Assert.AreEqual(1, Token.AsArray().Count(), 'One setup step.');
        foreach StepToken in Token.AsArray() do
            Assert.IsTrue(BoolOf(StepToken.AsObject(), 'completed'), 'Every step is completed.');
    end;

    /// <summary>Another app's id is ignored: the Warehouse subscriber does not answer for Foundation.</summary>
    [Test]
    procedure OtherApp_IsNotAnsweredByWarehouse()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] Warehouse is not set up, so its answer would say not ready
        SetUp(false, false);
        // [WHEN] Help.Apps.Get detail for Bifrost Foundation
        Entry := ResultOf(Run(FoundationNameTok, 1033));
        // [THEN] Foundation keeps its Assisted Setup answer and carries no Warehouse steps
        Assert.AreEqual('assistedSetup', TextOf(Entry, 'statusSource'), 'Warehouse must not answer for another app.');
        Assert.IsFalse(Entry.Contains('setupSteps'), 'No steps from Warehouse on another app.');
    end;

    local procedure SetUp(HttpEnabled: Boolean; WithLocation: Boolean)
    var
        Location: Record Location;
    begin
        SetHttp(HttpEnabled);
        Location.ModifyAll("Bin Mandatory", false);
        Location.ModifyAll("Require Receive", false);
        Location.ModifyAll("Require Shipment", false);
        Location.ModifyAll("Require Put-away", false);
        Location.ModifyAll("Require Pick", false);
        if WithLocation then
            LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
    end;

    local procedure SetHttp(Enabled: Boolean)
    var
        AppSetting: Record "NAV App Setting";
        WarehouseAppId: Guid;
    begin
        WarehouseAppId := '47acac54-3873-496f-9e88-157f36413e89';
        if not AppSetting.Get(WarehouseAppId) then begin
            AppSetting."App ID" := WarehouseAppId;
            AppSetting.Insert();
        end;
        AppSetting."Allow HttpClient Requests" := Enabled;
        AppSetting.Modify();
    end;

    local procedure Run(Subject: Text; LanguageId: Integer): JsonObject
    var
        Helper: Codeunit "Whse Receipt Test Helper ori";
        Response: JsonObject;
        OriginalLanguage: Integer;
        Succeeded: Boolean;
    begin
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Succeeded := Helper.RunMessageInLanguage(Enum::"Message Type ori"::"Help.Apps.Get", Subject, '{}', Response, LanguageId);
        GlobalLanguage(OriginalLanguage);
        Assert.IsTrue(Succeeded, 'Help.Apps.Get must answer JSON.');
        exit(Response);
    end;

    local procedure ResultOf(Response: JsonObject): JsonObject
    var
        Token: JsonToken;
    begin
        if not Response.Get('result', Token) then
            Error(Format(Response));
        exit(Token.AsObject());
    end;

    local procedure FindEntry(Response: JsonObject; Bucket: Text; Name: Text): JsonObject
    var
        Token: JsonToken;
        Entry: JsonToken;
    begin
        ResultOf(Response).Get(Bucket, Token);
        foreach Entry in Token.AsArray() do
            if TextOf(Entry.AsObject(), 'name') = Name then
                exit(Entry.AsObject());
        Error('%1 is not in %2: %3', Name, Bucket, Format(Response));
    end;

    local procedure TextOf(Object: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Object.Get(Name, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure BoolOf(Object: JsonObject; Name: Text): Boolean
    var
        Token: JsonToken;
    begin
        if not Object.Get(Name, Token) then
            exit(false);
        exit(Token.AsValue().AsBoolean());
    end;
}
