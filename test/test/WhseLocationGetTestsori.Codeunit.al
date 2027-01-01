namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>Verifies the location profile, permission boundaries and public contract for issue 109.</summary>
codeunit 97065 "Whse Location Get Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    /// <summary>AC01: returns the exact none profile.</summary>
    [Test]
    procedure Scenario_AC01_NoneLocation()
    var
        Location: Record Location;
        Profile: JsonObject;
    begin
        // Story #109, AC01 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location."Require Receive" := false;
        Location."Require Shipment" := false;
        Location."Require Put-away" := false;
        Location."Require Pick" := false;
        Location."Bin Mandatory" := false;
        Location."Directed Put-away and Pick" := false;
        Location.Modify();
        Profile := ReadLocation(Location.Code);
        Assert.AreEqual('none', TextOf(Profile, 'flow'), 'Flow follows setup.');
        Assert.AreEqual(0, ArrayOf(Profile, 'inboundTypes').Count(), 'Exact supported operation count.');
        Assert.AreEqual(0, ArrayOf(Profile, 'outboundTypes').Count(), 'Exact supported operation count.');
    end;

    /// <summary>AC02: returns the exact basic profile.</summary>
    [Test]
    procedure Scenario_AC02_BasicLocation()
    var
        Location: Record Location;
        Profile: JsonObject;
    begin
        // Story #109, AC02 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location."Require Receive" := false;
        Location."Require Shipment" := false;
        Location."Require Put-away" := true;
        Location."Require Pick" := true;
        Location."Bin Mandatory" := true;
        Location."Directed Put-away and Pick" := false;
        Location.Modify();
        Profile := ReadLocation(Location.Code);
        Assert.AreEqual('basic', TextOf(Profile, 'flow'), 'Flow follows setup.');
        Assert.AreEqual(2, ArrayOf(Profile, 'inboundTypes').Count(), 'Exact supported operation count.');
        Assert.AreEqual('Warehouse.InventoryPutAway.Create', ArrayText(Profile, 'inboundTypes', 0), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.InventoryPutAway.Post', ArrayText(Profile, 'inboundTypes', 1), 'Operation order follows the warehouse flow.');
        Assert.AreEqual(2, ArrayOf(Profile, 'outboundTypes').Count(), 'Exact supported operation count.');
        Assert.AreEqual('Warehouse.InventoryPick.Create', ArrayText(Profile, 'outboundTypes', 0), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.InventoryPick.Post', ArrayText(Profile, 'outboundTypes', 1), 'Operation order follows the warehouse flow.');
    end;

    /// <summary>AC03: returns the exact receiptShipment profile.</summary>
    [Test]
    procedure Scenario_AC03_ReceiptshipmentLocation()
    var
        Location: Record Location;
        Profile: JsonObject;
    begin
        // Story #109, AC03 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location."Require Receive" := true;
        Location."Require Shipment" := true;
        Location."Require Put-away" := false;
        Location."Require Pick" := false;
        Location."Bin Mandatory" := false;
        Location."Directed Put-away and Pick" := false;
        Location.Modify();
        Profile := ReadLocation(Location.Code);
        Assert.AreEqual('receiptShipment', TextOf(Profile, 'flow'), 'Flow follows setup.');
        Assert.AreEqual(2, ArrayOf(Profile, 'inboundTypes').Count(), 'Exact supported operation count.');
        Assert.AreEqual('Warehouse.Receipt.Create', ArrayText(Profile, 'inboundTypes', 0), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Receipt.Post', ArrayText(Profile, 'inboundTypes', 1), 'Operation order follows the warehouse flow.');
        Assert.AreEqual(2, ArrayOf(Profile, 'outboundTypes').Count(), 'Exact supported operation count.');
        Assert.AreEqual('Warehouse.Shipment.Create', ArrayText(Profile, 'outboundTypes', 0), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Shipment.Post', ArrayText(Profile, 'outboundTypes', 1), 'Operation order follows the warehouse flow.');
    end;

    /// <summary>AC04: returns the exact directed profile.</summary>
    [Test]
    procedure Scenario_AC04_DirectedLocation()
    var
        Location: Record Location;
        Profile: JsonObject;
    begin
        // Story #109, AC04 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location."Require Receive" := true;
        Location."Require Shipment" := true;
        Location."Require Put-away" := true;
        Location."Require Pick" := true;
        Location."Bin Mandatory" := true;
        Location."Directed Put-away and Pick" := true;
        Location.Modify();
        Profile := ReadLocation(Location.Code);
        Assert.AreEqual('directed', TextOf(Profile, 'flow'), 'Flow follows setup.');
        Assert.AreEqual(4, ArrayOf(Profile, 'inboundTypes').Count(), 'Exact supported operation count.');
        Assert.AreEqual('Warehouse.Receipt.Create', ArrayText(Profile, 'inboundTypes', 0), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Receipt.Post', ArrayText(Profile, 'inboundTypes', 1), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Putaway.Create', ArrayText(Profile, 'inboundTypes', 2), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Putaway.Register', ArrayText(Profile, 'inboundTypes', 3), 'Operation order follows the warehouse flow.');
        Assert.AreEqual(4, ArrayOf(Profile, 'outboundTypes').Count(), 'Exact supported operation count.');
        Assert.AreEqual('Warehouse.Shipment.Create', ArrayText(Profile, 'outboundTypes', 0), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Pick.Create', ArrayText(Profile, 'outboundTypes', 1), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Pick.Register', ArrayText(Profile, 'outboundTypes', 2), 'Operation order follows the warehouse flow.');
        Assert.AreEqual('Warehouse.Shipment.Post', ArrayText(Profile, 'outboundTypes', 3), 'Operation order follows the warehouse flow.');
    end;

    /// <summary>AC05: returns all declared setup values.</summary>
    [Test]
    procedure Scenario_AC05_FieldsMatchLocation()
    var
        Location: Record Location;
        Context: Codeunit "Whse Write Context ori";
        RecordReference: RecordRef;
        Profile: JsonObject;
    begin
        // Story #109, AC05 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location.Name := 'Location profile field fixture';
        Location."Use As In-Transit" := true;
        Location."Require Receive" := true;
        Location."Require Shipment" := true;
        Location."Require Put-away" := true;
        Location."Require Pick" := true;
        Location."Bin Mandatory" := true;
        Location."Directed Put-away and Pick" := true;
        Location."Use Cross-Docking" := true;
        Location."Use ADCS" := true;
        Location."Use Put-away Worksheet" := true;
        Location."Always Create Pick Line" := true;
        Location."Always Create Put-away Line" := true;
        Location."Put-away Template Code" := 'X109';
        Location."Pick According to FEFO" := true;
        Location."Receipt Bin Code" := 'X109';
        Location."Shipment Bin Code" := 'X109';
        Location."Adjustment Bin Code" := 'X109';
        Location."Cross-Dock Bin Code" := 'X109';
        Location."Open Shop Floor Bin Code" := 'X109';
        Location."To-Assembly Bin Code" := 'X109';
        Location."From-Assembly Bin Code" := 'X109';
        Location."Asm.-to-Order Shpt. Bin Code" := 'X109';
        Location."To-Job Bin Code" := 'X109';
        Location."To-Production Bin Code" := 'X109';
        Location."From-Production Bin Code" := 'X109';
        Location.Modify();
        Profile := ReadLocation(Location.Code);
        RecordReference.GetTable(Location);
        Assert.AreEqual(Location."Code", TextOf(Profile, 'code'), 'Code matches Business Central.');
        Assert.AreEqual(Location."Name", TextOf(Profile, 'name'), 'Name matches Business Central.');
        Assert.AreEqual(Location."Use As In-Transit", BooleanOf(Profile, 'useAsInTransit'), 'Use As In-Transit matches Business Central.');
        Assert.AreEqual(Location."Require Receive", BooleanOf(Profile, 'requireReceive'), 'Require Receive matches Business Central.');
        Assert.AreEqual(Location."Require Shipment", BooleanOf(Profile, 'requireShipment'), 'Require Shipment matches Business Central.');
        Assert.AreEqual(Location."Require Put-away", BooleanOf(Profile, 'requirePutAway'), 'Require Put-away matches Business Central.');
        Assert.AreEqual(Location."Require Pick", BooleanOf(Profile, 'requirePick'), 'Require Pick matches Business Central.');
        Assert.AreEqual(Location."Bin Mandatory", BooleanOf(Profile, 'binMandatory'), 'Bin Mandatory matches Business Central.');
        Assert.AreEqual(Location."Directed Put-away and Pick", BooleanOf(Profile, 'directedPutAwayAndPick'), 'Directed Put-away and Pick matches Business Central.');
        Assert.AreEqual(Location."Use Cross-Docking", BooleanOf(Profile, 'useCrossDocking'), 'Use Cross-Docking matches Business Central.');
        Assert.AreEqual(Location."Use ADCS", BooleanOf(Profile, 'useADCS'), 'Use ADCS matches Business Central.');
        Assert.AreEqual(Location."Use Put-away Worksheet", BooleanOf(Profile, 'usePutAwayWorksheet'), 'Use Put-away Worksheet matches Business Central.');
        Assert.AreEqual(Location."Always Create Pick Line", BooleanOf(Profile, 'alwaysCreatePickLine'), 'Always Create Pick Line matches Business Central.');
        Assert.AreEqual(Location."Always Create Put-away Line", BooleanOf(Profile, 'alwaysCreatePutAwayLine'), 'Always Create Put-away Line matches Business Central.');
        Assert.AreEqual(Context.EnumValueName(RecordReference, Location.FieldNo("Default Bin Selection")), TextOf(Profile, 'defaultBinSelection'), 'Default Bin Selection matches Business Central.');
        Assert.AreEqual(Context.EnumValueName(RecordReference, Location.FieldNo("Pick Bin Policy")), TextOf(Profile, 'pickBinPolicy'), 'Pick Bin Policy matches Business Central.');
        Assert.AreEqual(Context.EnumValueName(RecordReference, Location.FieldNo("Put-away Bin Policy")), TextOf(Profile, 'putAwayBinPolicy'), 'Put-away Bin Policy matches Business Central.');
        Assert.AreEqual(Location."Put-away Template Code", TextOf(Profile, 'putAwayTemplateCode'), 'Put-away Template Code matches Business Central.');
        Assert.AreEqual(Location."Pick According to FEFO", BooleanOf(Profile, 'pickAccordingToFEFO'), 'Pick According to FEFO matches Business Central.');
        Assert.AreEqual(Location."Receipt Bin Code", TextOf(Profile, 'receiptBinCode'), 'Receipt Bin Code matches Business Central.');
        Assert.AreEqual(Location."Shipment Bin Code", TextOf(Profile, 'shipmentBinCode'), 'Shipment Bin Code matches Business Central.');
        Assert.AreEqual(Location."Adjustment Bin Code", TextOf(Profile, 'adjustmentBinCode'), 'Adjustment Bin Code matches Business Central.');
        Assert.AreEqual(Location."Cross-Dock Bin Code", TextOf(Profile, 'crossDockBinCode'), 'Cross-Dock Bin Code matches Business Central.');
        Assert.AreEqual(Location."Open Shop Floor Bin Code", TextOf(Profile, 'openShopFloorBinCode'), 'Open Shop Floor Bin Code matches Business Central.');
        Assert.AreEqual(Location."To-Assembly Bin Code", TextOf(Profile, 'toAssemblyBinCode'), 'To-Assembly Bin Code matches Business Central.');
        Assert.AreEqual(Location."From-Assembly Bin Code", TextOf(Profile, 'fromAssemblyBinCode'), 'From-Assembly Bin Code matches Business Central.');
        Assert.AreEqual(Location."Asm.-to-Order Shpt. Bin Code", TextOf(Profile, 'asmToOrderShptBinCode'), 'Asm.-to-Order Shpt. Bin Code matches Business Central.');
        Assert.AreEqual(Location."To-Job Bin Code", TextOf(Profile, 'toJobBinCode'), 'To-Job Bin Code matches Business Central.');
        Assert.AreEqual(Context.EnumValueName(RecordReference, Location.FieldNo("Asm. Consump. Whse. Handling")), TextOf(Profile, 'asmConsumpWhseHandling'), 'Asm. Consump. Whse. Handling matches Business Central.');
        Assert.AreEqual(Context.EnumValueName(RecordReference, Location.FieldNo("Job Consump. Whse. Handling")), TextOf(Profile, 'jobConsumpWhseHandling'), 'Job Consump. Whse. Handling matches Business Central.');
        Assert.AreEqual(Context.EnumValueName(RecordReference, Location.FieldNo("Prod. Consump. Whse. Handling")), TextOf(Profile, 'prodConsumpWhseHandling'), 'Prod. Consump. Whse. Handling matches Business Central.');
        Assert.AreEqual(Context.EnumValueName(RecordReference, Location.FieldNo("Prod. Output Whse. Handling")), TextOf(Profile, 'prodOutputWhseHandling'), 'Prod. Output Whse. Handling matches Business Central.');
        Assert.AreEqual(Location."To-Production Bin Code", TextOf(Profile, 'toProductionBinCode'), 'To-Production Bin Code matches Business Central.');
        Assert.AreEqual(Location."From-Production Bin Code", TextOf(Profile, 'fromProductionBinCode'), 'From-Production Bin Code matches Business Central.');
    end;

    /// <summary>AC06: filters before counting and paging.</summary>
    [Test]
    procedure Scenario_AC06_DirectedFilter()
    var
        Location: Record Location;
        Matching: Record Location;
        Response: JsonObject;
        Entry: JsonToken;
    begin
        // Story #109, AC06 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location."Directed Put-away and Pick" := true;
        Location.Modify();
        Matching.SetRange("Directed Put-away and Pick", true);
        Run('{"directed":true,"take":1}', 1033, Response);
        Success(Response);
        Assert.AreEqual(Matching.Count(), IntegerOf(Response, 'noOfRecords'), 'Count precedes paging.');
        Assert.AreEqual(1, ArrayOf(Response, 'locations').Count(), 'take limits the page.');
        foreach Entry in ArrayOf(Response, 'locations') do
            Assert.IsTrue(BooleanOf(Entry.AsObject(), 'directedPutAwayAndPick'), 'Every returned location matches.');
        Run('{"directed":false}', 1033, Response);
        Success(Response);
        foreach Entry in ArrayOf(Response, 'locations') do
            Assert.IsFalse(BooleanOf(Entry.AsObject(), 'directedPutAwayAndPick'), 'False is an explicit filter.');
    end;

    /// <summary>AC07: filters by mandatory bins.</summary>
    [Test]
    procedure Scenario_AC07_BinMandatoryFilter()
    var
        Location: Record Location;
        Response: JsonObject;
        Entry: JsonToken;
    begin
        // Story #109, AC07 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location."Bin Mandatory" := true;
        Location.Modify();
        Run('{"binMandatory":true}', 1033, Response);
        Success(Response);
        Assert.IsTrue(IntegerOf(Response, 'noOfRecords') > 0, 'Our fixture matches.');
        foreach Entry in ArrayOf(Response, 'locations') do
            Assert.IsTrue(BooleanOf(Entry.AsObject(), 'binMandatory'), 'Every result matches.');
    end;

    /// <summary>AC08: includes the self-created employee and its default flag.</summary>
    [Test]
    procedure Scenario_AC08_EmployeesListed()
    var
        Location: Record Location;
        Employee: Record "Warehouse Employee";
        Profile: JsonObject;
        Entry: JsonObject;
    begin
        // Story #109, AC08 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Employee.Init();
        Employee."User ID" := 'X109-EMPLOYEE';
        Employee."Location Code" := Location.Code;
        Employee.Default := true;
        Employee.Insert();
        Profile := ReadLocation(Location.Code);
        Assert.IsTrue(BooleanOf(Profile, 'warehouseEmployeesIncluded'), 'Employee read permission is visible.');
        Entry := First(Profile, 'warehouseEmployees');
        Assert.AreEqual(Employee."User ID", TextOf(Entry, 'userId'), 'Own fixture employee returned.');
        Assert.IsTrue(BooleanOf(Entry, 'default'), 'Default flag returned.');
    end;

    /// <summary>AC09: location readers do not gain employee read permission.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC09_EmployeesNotReadable()
    var
        Location: Record Location;
        Employee: Record "Warehouse Employee";
        Implementation: Codeunit "Whse Location Get Impl ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Profile: JsonObject;
        Response: JsonObject;
    begin
        // Story #109, AC09 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse LocRead Tst ori');
        LowerPermissions.AddPermissionSet('Whse Gate Test ori');
        Assert.IsTrue(Implementation.IsEnabled(), 'Location remains readable.');
        Assert.IsFalse(Employee.ReadPermission(), 'Employee permission is absent.');
        Run('{"locationCode":"' + Location.Code + '"}', 1033, Response);
        Success(Response);
        Profile := First(Response, 'locations');
        Assert.IsFalse(BooleanOf(Profile, 'warehouseEmployeesIncluded'), 'Omission is explicit.');
        Assert.IsFalse(Profile.Contains('warehouseEmployees'), 'No employee rows leak.');
    end;

    /// <summary>AC10: answers a structured RecordNotFound refusal.</summary>
    [Test]
    procedure Scenario_AC10_UnknownLocation()
    begin
        // Story #109, AC10 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refusal('{"locationCode":"X109-NONE"}', 'RecordNotFound');
    end;

    /// <summary>AC11: answers a structured InvalidParameter refusal.</summary>
    [Test]
    procedure Scenario_AC11_CodeWithFilter()
    begin
        // Story #109, AC11 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refusal('{"locationCode":"X109-NONE","directed":true}', 'InvalidParameter');
    end;

    /// <summary>AC12: answers a structured InvalidParameterFormat refusal.</summary>
    [Test]
    procedure Scenario_AC12_WrongJsonType()
    begin
        // Story #109, AC12 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refusal('{"directed":"true"}', 'InvalidParameterFormat');
    end;

    /// <summary>AC13: answers a structured InvalidParameter refusal.</summary>
    [Test]
    procedure Scenario_AC13_NegativeTake()
    begin
        // Story #109, AC13 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refusal('{"take":-1}', 'InvalidParameter');
    end;

    /// <summary>AC14: answers a structured UnknownParameter refusal.</summary>
    [Test]
    procedure Scenario_AC14_UnknownKey()
    begin
        // Story #109, AC14 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Refusal('{"surprise":true}', 'UnknownParameter');
    end;

    /// <summary>AC15: refuses before reading location data.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC15_PermissionDenied()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Implementation: Codeunit "Whse Location Get Impl ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // Story #109, AC15 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        PrepareArgument(TempArgument, '{}');
        LowerPermissions.PushPermissionSetWithoutDefaults('Whse NoRead Test ori');
        Assert.IsFalse(Implementation.IsEnabled(), 'No location table read rights.');
        Implementation.ExecuteBifrostTask(TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Error', TextOf(Response, 'status'), 'Refusal is structured.');
        Assert.AreEqual('PermissionDenied', TextOf(Response, 'code'), 'Permission refusal.');
        Assert.AreNotEqual('', TextOf(Response, 'nextStep'), 'Actionable next step.');
    end;

    /// <summary>AC16: public implementation help reports standard chargeability.</summary>
    [Test]
    procedure Scenario_AC16_Chargeable()
    var
        Helper: Codeunit "Whse Shipment Test Helper ori";
        Response: JsonObject;
        Token: JsonToken;
    begin
        // Story #109, AC16 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        Commit();
        Assert.IsTrue(Helper.RunLocalizedMessage("Message Type ori"::"Help.Implementation.Get", '{"messageTypes":["Warehouse.Location.Get"],"chapters":["metering"]}', 1033, Response), 'Help is JSON.');
        Success(Response);
        Response := First(Response, 'result');
        Response.Get('metering', Token);
        Assert.IsTrue(BooleanOf(Token.AsObject(), 'chargeable'), 'Warehouse operations are chargeable.');
    end;

    /// <summary>AC17: translates discovery and refusals while preserving English chapters.</summary>
    [Test]
    procedure Scenario_AC17_HelpLanguages()
    var
        Implementation: Codeunit "Whse Location Get Impl ori";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        EnglishContract: JsonObject;
        IcelandicContract: JsonObject;
        EnglishResponse: JsonObject;
        IcelandicResponse: JsonObject;
        EnglishDescription: Text;
        EnglishKeywords: Text;
        EnglishSelection: Text;
        OriginalLanguage: Integer;
    begin
        // Story #109, AC17 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        EnglishDescription := Implementation.GetDescription();
        EnglishKeywords := Implementation.GetKeywords();
        EnglishSelection := Implementation.GetSelectionDescription();
        ContractMgt.GetContract("Message Type ori"::"Warehouse.Location.Get", EnglishContract);
        GlobalLanguage(1039);
        ContractMgt.GetContract("Message Type ori"::"Warehouse.Location.Get", IcelandicContract);
        Assert.AreNotEqual(EnglishDescription, Implementation.GetDescription(), 'Description translated.');
        Assert.AreNotEqual(EnglishKeywords, Implementation.GetKeywords(), 'Keywords translated.');
        Assert.AreNotEqual(EnglishSelection, Implementation.GetSelectionDescription(), 'Selection translated.');
        GlobalLanguage(OriginalLanguage);
        Assert.AreEqual(JsonText(EnglishContract), JsonText(IcelandicContract), 'Every help chapter stays English.');
        Run('{"surprise":true}', 1033, EnglishResponse);
        Run('{"surprise":true}', 1039, IcelandicResponse);
        Assert.AreEqual('UnknownParameter', TextOf(IcelandicResponse, 'code'), 'Stable machine code.');
        Assert.AreNotEqual(TextOf(EnglishResponse, 'error'), TextOf(IcelandicResponse, 'error'), 'Refusal translated.');
        Assert.AreNotEqual(TextOf(EnglishResponse, 'nextStep'), TextOf(IcelandicResponse, 'nextStep'), 'Next step translated.');
    end;

    /// <summary>F1: boolean-filter help never gives boolean guidance for a location code.</summary>
    [Test]
    procedure Scenario_F1_ErrorGuidance()
    var
        Implementation: Codeunit "Whse Location Get Impl ori";
        Errors: JsonArray;
        Entry: JsonToken;
        DeclaredError: JsonObject;
        OriginalLanguage: Integer;
        LanguageId: Integer;
        LanguageIds: List of [Integer];
        BooleanRows: Integer;
        LongCodeRows: Integer;
    begin
        // Story #109, AC12/AC17 | Time: independent | Risk: read-only help.
        OriginalLanguage := GlobalLanguage();
        LanguageIds.Add(1033);
        LanguageIds.Add(1039);
        foreach LanguageId in LanguageIds do begin
            GlobalLanguage(LanguageId);
            Clear(Errors);
            BooleanRows := 0;
            LongCodeRows := 0;
            Implementation.GetErrors(Errors);
            foreach Entry in Errors do begin
                DeclaredError := Entry.AsObject();
                if TextOf(DeclaredError, 'nextStep') = 'Send true or false.' then begin
                    BooleanRows += 1;
                    Assert.AreEqual('directed or binMandatory is not a boolean.', TextOf(DeclaredError, 'when'), 'Boolean guidance applies only to boolean filters.');
                end;
                if TextOf(DeclaredError, 'when').Contains('exceeds ten characters') then begin
                    LongCodeRows += 1;
                    Assert.AreEqual('Send a shorter value.', TextOf(DeclaredError, 'nextStep'), 'Overlong codes require a shorter value.');
                end;
            end;
            GlobalLanguage(OriginalLanguage);
            Assert.AreEqual(1, BooleanRows, 'One dedicated boolean-filter error.');
            Assert.AreEqual(1, LongCodeRows, 'Only one error covers overlong location codes.');
        end;
    end;

    /// <summary>Paging edge cases preserve the total and return stable code order.</summary>
    [Test]
    procedure Scenario_AC13_PagingEdges()
    var
        Location: Record Location;
        AllLocations: Record Location;
        Response: JsonObject;
    begin
        // Story #109, AC13 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Run('{}', 1033, Response);
        Success(Response);
        Assert.AreEqual(AllLocations.Count(), IntegerOf(Response, 'noOfRecords'), 'No selector returns all locations.');
        Run('{"skip":2147483647}', 1033, Response);
        Success(Response);
        Assert.AreEqual(0, ArrayOf(Response, 'locations').Count(), 'Skip past end returns empty page.');
        Refusal('{"skip":-1}', 'InvalidParameter');
        Refusal('{"directed":null}', 'InvalidParameterFormat');
        Refusal('{"locationCode":"TOO-LONG-CODE"}', 'InvalidParameterFormat');
        Refusal('{"locationCode":"X109-NONE","binMandatory":false}', 'InvalidParameter');
    end;

    /// <summary>#227: an array or object sent for a boolean filter is refused in both languages and changes no location or bin.</summary>
    [Test]
    procedure BooleanFilters_ArrayOrObject_AreRefused()
    var
        Location: Record Location;
        Bin: Record Bin;
        LocationBefore: Text;
        BinBefore: Text;
        FilterName: Text;
        ComplexValue: Text;
        Response: JsonObject;
    begin
        // Issue #227, AC1 and AC2 | Time: independent of Today and WorkDate | Risk: isolated self-created data.
        CreateLocation(Location);
        Location."Bin Mandatory" := true;
        Location.Modify();
        Bin."Location Code" := Location.Code;
        Bin.Code := 'A-01';
        Bin.Insert();
        LocationBefore := Format(Location);
        BinBefore := Format(Bin);

        foreach FilterName in 'directed,binMandatory'.Split(',') do
            foreach ComplexValue in '[]|{}|[true]'.Split('|') do begin
                Refusal('{"' + FilterName + '":' + ComplexValue + '}', 'InvalidParameterFormat');
                AssertBooleanRefusal(FilterName, ComplexValue, 1033, 'Parameter ' + FilterName + ' must be true or false.', 'Send true or false.');
                AssertBooleanRefusal(FilterName, ComplexValue, 1039, 'Viðfangið ' + FilterName + ' verður að vera true eða false.', 'Sendu true eða false.');
            end;
        Run('{"directed":[],"binMandatory":{}}', 1033, Response);
        Assert.AreEqual('MultipleErrors', TextOf(Response, 'code'), JsonText(Response));
        Assert.AreEqual(2, ArrayOf(Response, 'errors').Count(), 'Both filters are listed.');
        Location.Get(Location.Code);
        Bin.Get(Bin."Location Code", Bin.Code);
        Assert.AreEqual(LocationBefore, Format(Location), 'The location is unchanged.');
        Assert.AreEqual(BinBefore, Format(Bin), 'The bin is unchanged.');

        // null keeps its own refusal; true, false and an omitted filter keep their meaning.
        Run('{"binMandatory":null}', 1033, Response);
        Assert.AreEqual('InvalidParameterFormat', TextOf(Response, 'code'), JsonText(Response));
        Assert.AreEqual('Parameter binMandatory cannot be null.', TextOf(Response, 'error'), JsonText(Response));
        Assert.AreEqual('Omit optional parameters or send a value of the declared type.', TextOf(Response, 'nextStep'), JsonText(Response));
        Assert.AreEqual(CountLocations(true), CountAnswered('{"binMandatory":true}'), 'true selects the locations with mandatory bins.');
        Assert.AreEqual(CountLocations(false), CountAnswered('{"binMandatory":false}'), 'false selects the locations without mandatory bins.');
        Assert.AreEqual(CountLocations(true) + CountLocations(false), CountAnswered('{}'), 'An omitted filter selects every location.');
    end;

    /// <summary>#227: a reader with plain read access gets the same refusal.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure BooleanFilter_ArrayAsReader_IsRefused()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        // Issue #227, AC1 | Time: independent | Risk: read only.
        LowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Whse LocRead Tst ori');
        LowerPermissions.AddPermissionSet('Whse Gate Test ori');
        AssertBooleanRefusal('binMandatory', '[]', 1033, 'Parameter binMandatory must be true or false.', 'Send true or false.');
    end;

    local procedure AssertBooleanRefusal(FilterName: Text; ComplexValue: Text; LanguageId: Integer; ExpectedError: Text; ExpectedNextStep: Text)
    var
        Response: JsonObject;
    begin
        Run('{"' + FilterName + '":' + ComplexValue + '}', LanguageId, Response);
        Assert.AreEqual('InvalidParameterFormat', TextOf(Response, 'code'), JsonText(Response));
        Assert.AreEqual(FilterName, TextOf(Response, 'parameter'), JsonText(Response));
        Assert.AreEqual(ExpectedError, TextOf(Response, 'error'), JsonText(Response));
        Assert.AreEqual(ExpectedNextStep, TextOf(Response, 'nextStep'), JsonText(Response));
    end;

    local procedure CountLocations(BinMandatory: Boolean): Integer
    var
        Location: Record Location;
    begin
        Location.SetRange("Bin Mandatory", BinMandatory);
        exit(Location.Count());
    end;

    local procedure CountAnswered(RequestText: Text): Integer
    var
        Response: JsonObject;
    begin
        Run(RequestText, 1033, Response);
        Success(Response);
        exit(IntegerOf(Response, 'noOfRecords'));
    end;

    local procedure CreateLocation(var Location: Record Location)
    begin
        Location.Init();
        Location.Code := CopyStr('X' + DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(Location.Code));
        Location.Name := 'Issue 109 isolated fixture';
        Location.Insert();
    end;

    local procedure ReadLocation(LocationCode: Code[10]): JsonObject
    var
        Response: JsonObject;
    begin
        Run('{"locationCode":"' + LocationCode + '"}', 1033, Response);
        Success(Response);
        exit(First(Response, 'locations'));
    end;

    local procedure PrepareArgument(var Argument: Record "Message Argument ori" temporary; RequestText: Text)
    var
        RequestJson: JsonObject;
    begin
        Argument.Init();
        Argument.Type := "Message Type ori"::"Warehouse.Location.Get";
        Argument.Version := "Message Version ori"::"1.0";
        Argument."Content Type" := 'application/json';
        Argument.Insert(true);
        RequestJson.ReadFrom(RequestText);
        Argument.SetRequestJson(RequestJson);
    end;

    local procedure Run(RequestText: Text; LanguageId: Integer; var Response: JsonObject)
    var
        MessageId: Guid;
    begin
        Dispatch(RequestText, LanguageId, Response, MessageId);
    end;
    local procedure Dispatch(RequestText: Text; LanguageId: Integer; var Response: JsonObject; var MessageId: Guid)
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseContentType: Text[100];
        ResponseText: Text;
        ResponseTime: Duration;
        EmptyTask: Guid;
    begin
        Clear(Response);
        RequestContent.AddText(RequestText);
        Commit();
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Warehouse.Location.Get", "Message Version ori"::"1.0", '',
            'XWAREHOUSE109', 'application/json', RequestContent, EmptyTask, LanguageId, MessageId,
            ResponseContent, ResponseContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1, ResponseContent.Length());
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Dispatcher returns JSON: ' + ResponseText);
    end;

    local procedure Refusal(RequestText: Text; ExpectedCode: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        ContractAssert: Codeunit "Whse Contract Assert ori";
        MessageRecord: RecordRef;
        Field: FieldRef;
        Response: JsonObject;
        LoggedResponse: JsonObject;
        MessageId: Guid;
        Content: InStream;
        LoggedText: Text;
    begin
        Dispatch(RequestText, 1033, Response, MessageId);
        ContractAssert.AssertAnswerAndErrorsDeclared("Message Type ori"::"Warehouse.Location.Get", Response);
        Assert.AreEqual('Error', TextOf(Response, 'status'), JsonText(Response));
        Assert.AreEqual(ExpectedCode, TextOf(Response, 'code'), JsonText(Response));
        Assert.AreNotEqual('', TextOf(Response, 'nextStep'), 'Every refusal explains the next step.');
        // Foundation keeps its queue internal; inspect only this request through the record reference.
        MessageRecord.Open(10077897);
        Field := MessageRecord.Field(1);
        Field.SetRange(MessageId);
        Assert.IsTrue(MessageRecord.FindFirst(), 'Foundation persisted this request.');
        TempBlob.FromRecordRef(MessageRecord, 9);
        TempBlob.CreateInStream(Content, TextEncoding::UTF8);
        Content.ReadText(LoggedText);
        MessageRecord.Close();
        Assert.IsTrue(LoggedResponse.ReadFrom(LoggedText), 'Persisted response is JSON.');
        Assert.AreEqual('Error', TextOf(LoggedResponse, 'status'), 'Foundation entry records the refusal.');
        Assert.AreEqual(ExpectedCode, TextOf(LoggedResponse, 'code'), 'Foundation entry records the code.');
    end;

    local procedure Success(Response: JsonObject)
    begin
        Assert.AreEqual('Success', TextOf(Response, 'status'), JsonText(Response));
    end;

    local procedure TextOf(Value: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        Value.Get(Name, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure IntegerOf(Value: JsonObject; Name: Text): Integer
    var
        Token: JsonToken;
    begin
        Value.Get(Name, Token);
        exit(Token.AsValue().AsInteger());
    end;

    local procedure BooleanOf(Value: JsonObject; Name: Text): Boolean
    var
        Token: JsonToken;
    begin
        Value.Get(Name, Token);
        exit(Token.AsValue().AsBoolean());
    end;

    local procedure ArrayOf(Value: JsonObject; Name: Text): JsonArray
    var
        Token: JsonToken;
    begin
        Value.Get(Name, Token);
        exit(Token.AsArray());
    end;

    local procedure ArrayText(Value: JsonObject; Name: Text; Index: Integer): Text
    var
        Values: JsonArray;
        Token: JsonToken;
    begin
        Values := ArrayOf(Value, Name);
        Values.Get(Index, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure First(Value: JsonObject; Name: Text): JsonObject
    var
        Values: JsonArray;
        Token: JsonToken;
    begin
        Values := ArrayOf(Value, Name);
        Assert.IsTrue(Values.Count() > 0, 'Array is not empty: ' + Name);
        Values.Get(0, Token);
        exit(Token.AsObject());
    end;

    local procedure JsonText(Value: JsonObject) Result: Text
    begin
        Value.WriteTo(Result);
    end;
}
