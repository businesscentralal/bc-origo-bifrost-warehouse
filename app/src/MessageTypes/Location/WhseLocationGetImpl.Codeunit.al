namespace Origo.Bifrost.Warehouse;

using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Setup;
using Origo.Bifrost;

/// <summary>Reads location warehouse profiles and the operations supported by their setup.</summary>
codeunit 10078475 "Whse Location Get Impl ori" implements "Msg Interface ori", "Msg Contract ori", "Msg Discovery ori"
{
    Access = Internal;

    /// <summary>Returns whether the caller can read locations.</summary>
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
        ReadTables.Add(Database::Location);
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

    /// <summary>Returns the location table.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::Location);
    end;

    /// <summary>Describes the warehouse profile reader.</summary>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Reads location warehouse setup, applicable warehouse operations and accessible warehouse employees.', Comment = 'is-IS=Les vöruhúsauppsetningu birgðastaða, viðeigandi vöruhúsaaðgerðir og aðgengilega vöruhúsastarfsmenn. Leitarorð: birgðastaður, vöruhús, móttaka, afhending, tínsla, frágangur.';
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search phrases for warehouse setup.</summary>
    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'location, warehouse setup, warehouse flow, directed put-away and pick, warehouse employee', Comment = 'is-IS=birgðastaður, vöruhúsauppsetning, vöruhúsaferli, beinn frágangur og tínsla, vöruhúsastarfsmaður';
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Explains selection and the read-only effect.</summary>
    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Read-only. Select a location code or filter by directed handling and mandatory bins. Without filters, reads all locations, paged.', Comment = 'is-IS=Lesaðgangur. Veldu kóða birgðastaðar eða síaðu eftir Beinn frágangur og tínsla og skylduhólfum. Án sía eru allir birgðastaðir lesnir, blaðsíðuskipt.';
    begin
        exit(SelectionLbl);
    end;

    /// <summary>No subject identifier is required.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
        Forms: List of [Text];
    begin
        Envelope := Parts.RecordEnvelope(Forms, 'Not used. Select locations through data.locationCode or data filters.', false);
        exit(true);
    end;

    /// <summary>Declares the optional location selector.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('data.locationCode', 'location code', 'Exact location code, at most ten characters.'));
        exit(true);
    end;

    /// <summary>Declares selectors and paging.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parameters.Add(ContractMgt.Parameter('locationCode', 'string', false, 'Exact location code, at most ten characters. Cannot be combined with directed or binMandatory.'));
        Parameters.Add(ContractMgt.Parameter('directed', 'boolean', false, 'Filter by Directed Put-away and Pick. Both true and false are supported.'));
        Parameters.Add(ContractMgt.Parameter('binMandatory', 'boolean', false, 'Filter by Bin Mandatory. Both true and false are supported.'));
        Parts.AddPagingParameters(Parameters);
        exit(true);
    end;

    /// <summary>Declares each returned location field and employee entry.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        Fields: JsonArray;
        LocationFields: JsonArray;
        EmployeeFields: JsonArray;
        Locations: JsonObject;
        Employees: JsonObject;
    begin
        Parts.AddStatusField(Fields);
        Fields.Add(ContractMgt.ResponseField('noOfRecords', 'integer', 'Number of matching locations before paging.'));
        Fields.Add(ContractMgt.ResponseField('skip', 'integer', 'Records skipped.'));
        Fields.Add(ContractMgt.ResponseField('take', 'integer', 'Page size.'));
        LocationFields.Add(ContractMgt.ResponseField('code', 'string', 'Code.'));
        LocationFields.Add(ContractMgt.ResponseField('name', 'string', 'Name.'));
        LocationFields.Add(ContractMgt.ResponseField('useAsInTransit', 'boolean', 'Use As In-Transit.'));
        LocationFields.Add(ContractMgt.ResponseField('requireReceive', 'boolean', 'Require Receive.'));
        LocationFields.Add(ContractMgt.ResponseField('requireShipment', 'boolean', 'Require Shipment.'));
        LocationFields.Add(ContractMgt.ResponseField('requirePutAway', 'boolean', 'Require Put-away.'));
        LocationFields.Add(ContractMgt.ResponseField('requirePick', 'boolean', 'Require Pick.'));
        LocationFields.Add(ContractMgt.ResponseField('binMandatory', 'boolean', 'Bin Mandatory.'));
        LocationFields.Add(ContractMgt.ResponseField('directedPutAwayAndPick', 'boolean', 'Directed Put-away and Pick.'));
        LocationFields.Add(ContractMgt.ResponseField('useCrossDocking', 'boolean', 'Use Cross-Docking.'));
        LocationFields.Add(ContractMgt.ResponseField('useADCS', 'boolean', 'Use ADCS.'));
        LocationFields.Add(ContractMgt.ResponseField('usePutAwayWorksheet', 'boolean', 'Use Put-away Worksheet.'));
        LocationFields.Add(ContractMgt.ResponseField('alwaysCreatePickLine', 'boolean', 'Always Create Pick Line.'));
        LocationFields.Add(ContractMgt.ResponseField('alwaysCreatePutAwayLine', 'boolean', 'Always Create Put-away Line.'));
        LocationFields.Add(ContractMgt.ResponseField('defaultBinSelection', 'string', 'Default Bin Selection' + ' (invariant option or enum name).'));
        LocationFields.Add(ContractMgt.ResponseField('pickBinPolicy', 'string', 'Pick Bin Policy' + ' (invariant option or enum name).'));
        LocationFields.Add(ContractMgt.ResponseField('putAwayBinPolicy', 'string', 'Put-away Bin Policy' + ' (invariant option or enum name).'));
        LocationFields.Add(ContractMgt.ResponseField('putAwayTemplateCode', 'string', 'Put-away Template Code.'));
        LocationFields.Add(ContractMgt.ResponseField('pickAccordingToFEFO', 'boolean', 'Pick According to FEFO.'));
        LocationFields.Add(ContractMgt.ResponseField('receiptBinCode', 'string', 'Receipt Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('shipmentBinCode', 'string', 'Shipment Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('adjustmentBinCode', 'string', 'Adjustment Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('crossDockBinCode', 'string', 'Cross-Dock Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('openShopFloorBinCode', 'string', 'Open Shop Floor Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('toAssemblyBinCode', 'string', 'To-Assembly Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('fromAssemblyBinCode', 'string', 'From-Assembly Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('asmToOrderShptBinCode', 'string', 'Asm.-to-Order Shpt. Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('toJobBinCode', 'string', 'To-Job Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('asmConsumpWhseHandling', 'string', 'Asm. Consump. Whse. Handling' + ' (invariant option or enum name).'));
        LocationFields.Add(ContractMgt.ResponseField('jobConsumpWhseHandling', 'string', 'Job Consump. Whse. Handling' + ' (invariant option or enum name).'));
        LocationFields.Add(ContractMgt.ResponseField('prodConsumpWhseHandling', 'string', 'Prod. Consump. Whse. Handling' + ' (invariant option or enum name).'));
        LocationFields.Add(ContractMgt.ResponseField('prodOutputWhseHandling', 'string', 'Prod. Output Whse. Handling' + ' (invariant option or enum name).'));
        LocationFields.Add(ContractMgt.ResponseField('toProductionBinCode', 'string', 'To-Production Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('fromProductionBinCode', 'string', 'From-Production Bin Code.'));
        LocationFields.Add(ContractMgt.ResponseField('flow', 'string', 'none, basic, receiptShipment or directed.'));
        LocationFields.Add(ContractMgt.ResponseField('inboundTypes', 'array', 'Applicable inbound operations, in workflow order.'));
        LocationFields.Add(ContractMgt.ResponseField('outboundTypes', 'array', 'Applicable outbound operations, in workflow order.'));
        LocationFields.Add(ContractMgt.ResponseField('warehouseEmployeesIncluded', 'boolean', 'Whether the caller may read warehouse employees.'));
        EmployeeFields.Add(ContractMgt.ResponseField('userId', 'string', 'Warehouse employee user ID.'));
        EmployeeFields.Add(ContractMgt.ResponseField('default', 'boolean', 'Whether this is the default location for the user.'));
        Employees := ContractMgt.ResponseField('warehouseEmployees', 'array', 'Employees at this location. Omitted when warehouseEmployeesIncluded is false.');
        Employees.Add('fields', EmployeeFields);
        LocationFields.Add(Employees);
        Locations := ContractMgt.ResponseField('locations', 'array', 'Matching locations ordered by code.');
        Locations.Add('fields', LocationFields);
        Fields.Add(Locations);
        Response.Add('fields', Fields);
        exit(true);
    end;

    /// <summary>Declares structured refusals; chapter text remains English.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Whse Contract Parts ori";
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::PermissionDenied, 'The caller cannot read locations.', Parts.HelpRightsNextStep());
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::RecordNotFound, 'The location code does not exist.', 'Use an existing locationCode or omit it to list locations.');
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::InvalidParameter, 'locationCode is combined with directed or binMandatory.', 'Send locationCode alone or use directed and binMandatory filters without it.');
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::InvalidParameterFormat, 'directed or binMandatory is not a boolean.', 'Send true or false.');
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::UnknownParameter, 'An undeclared parameter was supplied.', UnknownNextStepLbl);
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::MultipleErrors, 'Several parameters failed validation.', 'Correct every listed value and send the request again.');
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::InvalidParameterFormat, 'locationCode is not text.', 'Send text for codes, numbers for quantities and true or false for options.');
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::InvalidParameterFormat, 'locationCode exceeds ten characters.', 'Send a shorter value.');
        AddDeclaredError(Errors, ContractMgt, "Bifrost Error Code ori"::InvalidParameterFormat, 'A supplied parameter is null.', 'Omit optional parameters or send a value of the declared type.');
        Parts.AddPagingErrors(Errors, true);
        exit(true);
    end;

    /// <summary>Declares a read effect without writes or commits.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Whse Contract Parts ori";
    begin
        Parts.ReadEffect(Effect, 'Reads location warehouse setup and accessible warehouse employees. Nothing is written.', 'BIFROST Read ori');
        exit(true);
    end;

    /// <summary>Uses Foundation standard chargeability without additional meters.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Links the operations selected from a location profile.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Related.Add(ContractMgt.RelatedEntry('Warehouse.InventoryPutAway.Create', 'Create an inventory put-away where receipt is not required.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.InventoryPick.Create', 'Create an inventory pick where shipment is not required.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Receipt.Create', 'Create a receipt where receipt is required.'));
        Related.Add(ContractMgt.RelatedEntry('Warehouse.Shipment.Create', 'Create a shipment where shipment is required.'));
        exit(true);
    end;

    /// <summary>Describes choosing an applicable warehouse operation.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Location.Get', 'Read the location profile and its inboundTypes and outboundTypes.'));
        Steps.Add(ContractMgt.WorkflowStep('Warehouse.Receipt.Create', 'For a location requiring receipt, create the receipt from an eligible source.'));
        Workflow.Add('steps', Steps);
        Workflow.Add('text', 'Choose operations from the returned lists. Receipt and shipment locations can require separate put-away and pick operations.');
        exit(true);
    end;

    /// <summary>Provides a request and an empty page example.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(ContractMgt.Example('Find directed warehouse locations', '{"directed":true,"take":10}', '{"status":"Success","noOfRecords":0,"skip":0,"take":10,"locations":[]}'));
        exit(true);
    end;

    /// <summary>Explains how setup determines the profile.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Read warehouse setup before choosing a warehouse operation. flow is directed when Directed Put-away and Pick is enabled, receiptShipment when receipt or shipment is required, basic when put-away or pick is required, and none otherwise. inboundTypes and outboundTypes follow the individual requirements. Nothing is written.';
        exit(true);
    end;

    /// <summary>Documents paging, permissions and employee administration.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Without locationCode or filters, all locations are returned in code order, paged. directed and binMandatory may be combined, but neither may accompany locationCode. noOfRecords is counted before paging. Warehouse employee rows are included only with read permission; otherwise warehouseEmployeesIncluded is false and warehouseEmployees is omitted. Set up employees in Business Central or with Bifrost in Setup Mode. Location setup is never changed. Standard Foundation charging applies. Production, assembly and project settings are values only, not additional workflow lists.';
        exit(true);
    end;

    /// <summary>Returns the outbound direction.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    /// <summary>Validates the request and reads the matching location profiles.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Location: Record Location;
        Context: Codeunit "Whse Write Context ori";
        Lookup: Codeunit "Whse Record Lookup ori";
        RequestJson: JsonObject;
        Response: JsonObject;
        Locations: JsonArray;
        LocationCode: Text;
        KeyName: Text;
        Token: JsonToken;
        HasCode: Boolean;
        HasDirected: Boolean;
        HasBins: Boolean;
        Directed: Boolean;
        Bins: Boolean;
        Skip: Integer;
        Take: Integer;
        NoOfRecords: Integer;
        DeniedLbl: Label 'You do not have permission to read locations.', Comment = 'is-IS=Þú hefur ekki heimild til að lesa birgðastaði.';
        NullLbl: Label 'Parameter %1 cannot be null.', Comment = '%1 = parameter, is-IS=Viðfangið %1 má ekki vera null.';
        NullNextStepLbl: Label 'Omit optional parameters or send a value of the declared type.', Comment = 'is-IS=Slepptu valfrjálsum viðföngum eða sendu gildi af skilgreindri gerð.';
        ProblemsLbl: Label 'The request has invalid values.', Comment = 'is-IS=Beiðnin hefur ógild gildi.';
        FiltersLbl: Label 'locationCode cannot be combined with directed or binMandatory.', Comment = 'is-IS=Ekki er hægt að nota locationCode með directed eða binMandatory.';
        FiltersNextStepLbl: Label 'Send locationCode alone or use directed and binMandatory filters without it.', Comment = 'is-IS=Sendu locationCode eitt og sér eða notaðu síurnar directed og binMandatory án þess.';
        MissingLbl: Label 'Location %1 was not found.', Comment = '%1 = location code, is-IS=Birgðastaður %1 fannst ekki.';
        MissingNextStepLbl: Label 'Use an existing locationCode or omit it to list locations.', Comment = 'is-IS=Notaðu gildan locationCode eða slepptu honum til að fá lista yfir birgðastaði.';
        UnknownLbl: Label 'The key %1 is not a declared parameter.', Comment = '%1 = key, is-IS=Lykillinn %1 er ekki skilgreint viðfang.';
        UnknownNextStepLbl: Label 'Remove this key or consult Help.Implementation.Get for the declared parameters.', Comment = 'is-IS=Fjarlægðu þennan lykil eða skoðaðu Help.Implementation.Get til að sjá skilgreind viðföng.';
    begin
        if not IsEnabled() then begin
            RespondDenied(Argument, DeniedLbl);
            exit;
        end;
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not Lookup.TryReadIdentifiers(Argument, '', RequestJson) then
            exit;
        foreach KeyName in RequestJson.Keys() do begin
            RequestJson.Get(KeyName, Token);
            if Token.IsValue() then
                if Token.AsValue().IsNull() then
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NullLbl, KeyName), KeyName, 'null', '', NullNextStepLbl);
            if not (KeyName in ['locationCode', 'directed', 'binMandatory', 'skip', 'take']) then
                Argument.AddError("Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, '', '', UnknownNextStepLbl);
        end;
        Context.ReadText(RequestJson, 'locationCode', 10, Argument, LocationCode, HasCode, 'locationCode');
        Context.ReadBoolean(RequestJson, 'directed', Argument, Directed, HasDirected, 'directed');
        Context.ReadBoolean(RequestJson, 'binMandatory', Argument, Bins, HasBins, 'binMandatory');
        if HasCode and (HasDirected or HasBins) then
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, FiltersLbl, 'locationCode', LocationCode, '', FiltersNextStepLbl);
        if not Context.RespondOrReadPaging(RequestJson, Argument, ProblemsLbl, Skip, Take) then
            exit;
        Location.ReadIsolation := IsolationLevel::ReadCommitted;
        if HasCode then begin
            Location.SetRange(Code, CopyStr(UpperCase(LocationCode), 1, MaxStrLen(Location.Code)));
            if Location.IsEmpty() then begin
                Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(MissingLbl, LocationCode), 'locationCode', LocationCode, '', MissingNextStepLbl);
                exit;
            end;
        end;
        if HasDirected then
            Location.SetRange("Directed Put-away and Pick", Directed);
        if HasBins then
            Location.SetRange("Bin Mandatory", Bins);
        NoOfRecords := Location.Count();
        if (Skip < NoOfRecords) and (Take > 0) then
            if Location.FindSet() then begin
                if Skip > 0 then
                    Location.Next(Skip);
                repeat
                    Locations.Add(LocationJson(Location));
                    if Locations.Count() >= Take then
                        break;
                until Location.Next() = 0;
            end;
        Response.Add('status', 'Success');
        Response.Add('noOfRecords', NoOfRecords);
        Response.Add('skip', Skip);
        Response.Add('take', Take);
        Response.Add('locations', Locations);
        Argument.SetResponseJson(Response);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure LocationJson(Location: Record Location) Result: JsonObject
    var
        Context: Codeunit "Whse Write Context ori";
        RecordReference: RecordRef;
        InboundTypes: JsonArray;
        OutboundTypes: JsonArray;
    begin
        RecordReference.GetTable(Location);
        Result.Add('code', Location."Code");
        Result.Add('name', Location."Name");
        Result.Add('useAsInTransit', Location."Use As In-Transit");
        Result.Add('requireReceive', Location."Require Receive");
        Result.Add('requireShipment', Location."Require Shipment");
        Result.Add('requirePutAway', Location."Require Put-away");
        Result.Add('requirePick', Location."Require Pick");
        Result.Add('binMandatory', Location."Bin Mandatory");
        Result.Add('directedPutAwayAndPick', Location."Directed Put-away and Pick");
        Result.Add('useCrossDocking', Location."Use Cross-Docking");
        Result.Add('useADCS', Location."Use ADCS");
        Result.Add('usePutAwayWorksheet', Location."Use Put-away Worksheet");
        Result.Add('alwaysCreatePickLine', Location."Always Create Pick Line");
        Result.Add('alwaysCreatePutAwayLine', Location."Always Create Put-away Line");
        Result.Add('defaultBinSelection', Context.EnumValueName(RecordReference, Location.FieldNo("Default Bin Selection")));
        Result.Add('pickBinPolicy', Context.EnumValueName(RecordReference, Location.FieldNo("Pick Bin Policy")));
        Result.Add('putAwayBinPolicy', Context.EnumValueName(RecordReference, Location.FieldNo("Put-away Bin Policy")));
        Result.Add('putAwayTemplateCode', Location."Put-away Template Code");
        Result.Add('pickAccordingToFEFO', Location."Pick According to FEFO");
        Result.Add('receiptBinCode', Location."Receipt Bin Code");
        Result.Add('shipmentBinCode', Location."Shipment Bin Code");
        Result.Add('adjustmentBinCode', Location."Adjustment Bin Code");
        Result.Add('crossDockBinCode', Location."Cross-Dock Bin Code");
        Result.Add('openShopFloorBinCode', Location."Open Shop Floor Bin Code");
        Result.Add('toAssemblyBinCode', Location."To-Assembly Bin Code");
        Result.Add('fromAssemblyBinCode', Location."From-Assembly Bin Code");
        Result.Add('asmToOrderShptBinCode', Location."Asm.-to-Order Shpt. Bin Code");
        Result.Add('toJobBinCode', Location."To-Job Bin Code");
        Result.Add('asmConsumpWhseHandling', Context.EnumValueName(RecordReference, Location.FieldNo("Asm. Consump. Whse. Handling")));
        Result.Add('jobConsumpWhseHandling', Context.EnumValueName(RecordReference, Location.FieldNo("Job Consump. Whse. Handling")));
        Result.Add('prodConsumpWhseHandling', Context.EnumValueName(RecordReference, Location.FieldNo("Prod. Consump. Whse. Handling")));
        Result.Add('prodOutputWhseHandling', Context.EnumValueName(RecordReference, Location.FieldNo("Prod. Output Whse. Handling")));
        Result.Add('toProductionBinCode', Location."To-Production Bin Code");
        Result.Add('fromProductionBinCode', Location."From-Production Bin Code");
        Result.Add('flow', Flow(Location));
        if Location."Require Receive" then begin
            InboundTypes.Add('Warehouse.Receipt.Create');
            InboundTypes.Add('Warehouse.Receipt.Post');
            if Location."Require Put-away" then begin
                InboundTypes.Add('Warehouse.Putaway.Create');
                InboundTypes.Add('Warehouse.Putaway.Register');
            end;
        end else
            if Location."Require Put-away" then begin
                InboundTypes.Add('Warehouse.InventoryPutAway.Create');
                InboundTypes.Add('Warehouse.InventoryPutAway.Post');
            end;
        if Location."Require Shipment" then begin
            OutboundTypes.Add('Warehouse.Shipment.Create');
            if Location."Require Pick" then begin
                OutboundTypes.Add('Warehouse.Pick.Create');
                OutboundTypes.Add('Warehouse.Pick.Register');
            end;
            OutboundTypes.Add('Warehouse.Shipment.Post');
        end else
            if Location."Require Pick" then begin
                OutboundTypes.Add('Warehouse.InventoryPick.Create');
                OutboundTypes.Add('Warehouse.InventoryPick.Post');
            end;
        Result.Add('inboundTypes', InboundTypes);
        Result.Add('outboundTypes', OutboundTypes);
        AddEmployees(Location.Code, Result);
    end;

    local procedure Flow(Location: Record Location): Text
    begin
        if Location."Directed Put-away and Pick" then
            exit('directed');
        if Location."Require Receive" or Location."Require Shipment" then
            exit('receiptShipment');
        if Location."Require Put-away" or Location."Require Pick" then
            exit('basic');
        exit('none');
    end;

    local procedure AddEmployees(LocationCode: Code[10]; var Result: JsonObject)
    var
        Employee: Record "Warehouse Employee";
        Employees: JsonArray;
        Entry: JsonObject;
    begin
        Result.Add('warehouseEmployeesIncluded', Employee.ReadPermission());
        if not Employee.ReadPermission() then
            exit;
        Employee.ReadIsolation := IsolationLevel::ReadCommitted;
        Employee.SetRange("Location Code", LocationCode);
        Employee.SetLoadFields("User ID", "Location Code", Default);
        if Employee.FindSet() then
            repeat
                Clear(Entry);
                Entry.Add('userId', Employee."User ID");
                Entry.Add('default', Employee.Default);
                Employees.Add(Entry);
            until Employee.Next() = 0;
        Result.Add('warehouseEmployees', Employees);
    end;

    local procedure AddDeclaredError(var Errors: JsonArray; ContractMgt: Codeunit "Msg Contract Mgt ori"; ErrorCode: Enum "Bifrost Error Code ori"; WhenText: Text; NextStep: Text)
    var
        Entry: JsonObject;
    begin
        Entry := ContractMgt.ErrorEntry(ErrorCode, WhenText, NextStep);
        Entry.Add('nextStep', NextStep);
        Errors.Add(Entry);
    end;
}
