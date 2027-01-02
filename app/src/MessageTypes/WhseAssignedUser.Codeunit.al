namespace Origo.Bifrost.Warehouse;

using Microsoft.Assembly.Document;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Projects.Project.Planning;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Service.Document;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Request;
using Microsoft.Warehouse.Setup;

using Origo.Bifrost;

/// <summary>
/// Checks assignedUserId before Warehouse.Pick.Create, Putaway.Create, Receipt.Create and Shipment.Create write anything (#241).
/// Business Central commits the document it creates, so a user that is refused afterwards would leave the document behind.
/// </summary>
codeunit 10078482 "Whse Assigned User ori"
{
    Access = Internal;

    /// <summary>Refuses a user that cannot be assigned at one location.</summary>
    /// <param name="Argument">Receives the refusal.</param>
    /// <param name="AssignedUserId">The user sent.</param>
    /// <param name="LocationCode">Location of the document that would be created.</param>
    /// <returns>True when the user can be assigned.</returns>
    internal procedure CheckLocation(var Argument: Record "Message Argument ori"; AssignedUserId: Code[50]; LocationCode: Code[10]): Boolean
    var
        WarehouseEmployee: Record "Warehouse Employee";
        Parts: Codeunit "Whse Contract Parts ori";
        WriteTables: List of [Integer];
        ReadTables: List of [Integer];
        NotEmployeeLbl: Label 'User %1 is not a warehouse employee of location %2.', Comment = '%1 = user, %2 = location, is-IS=Notandi %1 er ekki vöruhússtarfsmaður staðsetningar %2.';
        NoLocationLbl: Label 'User %1 is not a warehouse employee for documents without a location.', Comment = '%1 = user, is-IS=Notandi %1 er ekki vöruhússtarfsmaður fyrir skjöl án staðsetningar.';
        DeniedLbl: Label 'You do not have permission to assign a warehouse employee.', Comment = 'is-IS=Þú hefur ekki heimild til að úthluta á vöruhússtarfsmann.';
        RefusalText: Text;
    begin
        if TryAssign(AssignedUserId, LocationCode) then
            exit(true);
        ClearLastError();
        if not WarehouseEmployee.ReadPermission() then begin
            ReadTables.Add(Database::"Warehouse Employee");
            Parts.RespondMissingRights(Argument, DeniedLbl, 'assignedUserId', WriteTables, ReadTables);
            exit(false);
        end;
        if LocationCode = '' then
            RefusalText := StrSubstNo(NoLocationLbl, AssignedUserId)
        else
            RefusalText := StrSubstNo(NotEmployeeLbl, AssignedUserId, LocationCode);
        Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, RefusalText, 'assignedUserId', AssignedUserId, '', NotEmployeeNextStep());
        exit(false);
    end;

    /// <summary>Refuses a user that cannot be assigned at every location where a source document gets a receipt or shipment.</summary>
    /// <param name="Argument">Receives the refusal.</param>
    /// <param name="AssignedUserId">The user sent.</param>
    /// <param name="Inbound">True for a receipt, false for a shipment.</param>
    /// <param name="SourceType">The sourceType as sent.</param>
    /// <param name="DocumentNo">Source document number.</param>
    /// <returns>True when the user can be assigned, or the source has no open warehouse request.</returns>
    internal procedure CheckSource(var Argument: Record "Message Argument ori"; AssignedUserId: Code[50]; Inbound: Boolean; SourceType: Text; DocumentNo: Code[20]): Boolean
    var
        Location: Record Location;
        WarehouseRequest: Record "Warehouse Request";
        Locations: List of [Code[10]];
        Handled: Boolean;
    begin
        if Inbound then
            WarehouseRequest.SetRange(Type, WarehouseRequest.Type::Inbound)
        else
            WarehouseRequest.SetRange(Type, WarehouseRequest.Type::Outbound);
        SetSourceFilter(WarehouseRequest, Inbound, SourceType, DocumentNo);
        WarehouseRequest.SetRange("Document Status", WarehouseRequest."Document Status"::Released);
        WarehouseRequest.SetRange("Completely Handled", false);
        WarehouseRequest.SetLoadFields("Location Code");
        if WarehouseRequest.FindSet() then
            repeat
                if Inbound then
                    Handled := Location.RequireReceive(WarehouseRequest."Location Code")
                else
                    Handled := Location.RequireShipment(WarehouseRequest."Location Code");
                if Handled then
                    AddLocation(Locations, WarehouseRequest."Location Code");
            until WarehouseRequest.Next() = 0;
        exit(CheckLocations(Argument, AssignedUserId, Locations));
    end;

    /// <summary>Refuses a user that cannot be assigned at every location where an order or project gets a pick.</summary>
    /// <param name="Argument">Receives the refusal.</param>
    /// <param name="AssignedUserId">The user sent.</param>
    /// <param name="DocumentType">Production, Assembly or Job.</param>
    /// <param name="DocumentNo">Order or project number.</param>
    /// <returns>True when the user can be assigned, or no line of the order is picked in a warehouse.</returns>
    internal procedure CheckOrder(var Argument: Record "Message Argument ori"; AssignedUserId: Code[50]; DocumentType: Enum "Warehouse Activity Document Type"; DocumentNo: Code[20]): Boolean
    var
        ProdOrderComponent: Record "Prod. Order Component";
        AssemblyLine: Record "Assembly Line";
        JobPlanningLine: Record "Job Planning Line";
        Locations: List of [Code[10]];
    begin
        case DocumentType of
            DocumentType::Production:
                begin
                    ProdOrderComponent.SetRange(Status, ProdOrderComponent.Status::Released);
                    ProdOrderComponent.SetRange("Prod. Order No.", DocumentNo);
                    ProdOrderComponent.SetFilter("Expected Quantity", '>0');
                    ProdOrderComponent.SetRange("Completely Picked", false);
                    ProdOrderComponent.SetLoadFields("Location Code");
                    if ProdOrderComponent.FindSet() then
                        repeat
                            AddPickLocation(Locations, DocumentType, ProdOrderComponent."Location Code");
                        until ProdOrderComponent.Next() = 0;
                end;
            DocumentType::Assembly:
                begin
                    AssemblyLine.SetRange("Document Type", AssemblyLine."Document Type"::Order);
                    AssemblyLine.SetRange("Document No.", DocumentNo);
                    AssemblyLine.SetRange(Type, AssemblyLine.Type::Item);
                    AssemblyLine.SetFilter("Remaining Quantity (Base)", '>0');
                    AssemblyLine.SetLoadFields("Location Code");
                    if AssemblyLine.FindSet() then
                        repeat
                            AddPickLocation(Locations, DocumentType, AssemblyLine."Location Code");
                        until AssemblyLine.Next() = 0;
                end;
            DocumentType::Job:
                begin
                    JobPlanningLine.SetRange("Job No.", DocumentNo);
                    JobPlanningLine.SetRange(Type, JobPlanningLine.Type::Item);
                    JobPlanningLine.SetFilter(Quantity, '>0');
                    JobPlanningLine.SetRange("Completely Picked", false);
                    JobPlanningLine.SetLoadFields("Location Code");
                    if JobPlanningLine.FindSet() then
                        repeat
                            AddPickLocation(Locations, DocumentType, JobPlanningLine."Location Code");
                        until JobPlanningLine.Next() = 0;
                end;
        end;
        exit(CheckLocations(Argument, AssignedUserId, Locations));
    end;

    /// <summary>The nextStep of a user that is not a warehouse employee of the location.</summary>
    /// <returns>The nextStep text in the session language.</returns>
    internal procedure NotEmployeeNextStep(): Text
    var
        NextStepLbl: Label 'Send a warehouse employee of the location, or omit assignedUserId.', Comment = 'is-IS=Sendu vöruhússtarfsmann staðsetningarinnar, eða slepptu assignedUserId.';
    begin
        exit(NextStepLbl);
    end;

    [TryFunction]
    local procedure TryAssign(AssignedUserId: Code[50]; LocationCode: Code[10])
    var
        WarehouseActivityHeader: Record "Warehouse Activity Header";
    begin
        // Business Central's own rule for the field; the receipt and shipment headers have the same one. Nothing is inserted.
        WarehouseActivityHeader."Location Code" := LocationCode;
        WarehouseActivityHeader.Validate("Assigned User ID", AssignedUserId);
    end;

    local procedure CheckLocations(var Argument: Record "Message Argument ori"; AssignedUserId: Code[50]; Locations: List of [Code[10]]): Boolean
    var
        LocationCode: Code[10];
    begin
        foreach LocationCode in Locations do
            if not CheckLocation(Argument, AssignedUserId, LocationCode) then
                exit(false);
        exit(true);
    end;

    local procedure AddLocation(var Locations: List of [Code[10]]; LocationCode: Code[10])
    begin
        if not Locations.Contains(LocationCode) then
            Locations.Add(LocationCode);
    end;

    local procedure AddPickLocation(var Locations: List of [Code[10]]; DocumentType: Enum "Warehouse Activity Document Type"; LocationCode: Code[10])
    var
        Location: Record Location;
        Picked: Boolean;
    begin
        if Locations.Contains(LocationCode) then
            exit;
        if not Location.Get(LocationCode) then
            Picked := Location.RequirePicking(LocationCode)
        else
            case DocumentType of
                DocumentType::Production:
                    Picked := Location."Prod. Consump. Whse. Handling" in [Location."Prod. Consump. Whse. Handling"::"Warehouse Pick (mandatory)", Location."Prod. Consump. Whse. Handling"::"Warehouse Pick (optional)"];
                DocumentType::Assembly:
                    Picked := Location."Asm. Consump. Whse. Handling" in [Location."Asm. Consump. Whse. Handling"::"Warehouse Pick (mandatory)", Location."Asm. Consump. Whse. Handling"::"Warehouse Pick (optional)"];
                DocumentType::Job:
                    Picked := Location."Job Consump. Whse. Handling" in [Location."Job Consump. Whse. Handling"::"Warehouse Pick (mandatory)", Location."Job Consump. Whse. Handling"::"Warehouse Pick (optional)"];
            end;
        if Picked then
            Locations.Add(LocationCode);
    end;

    local procedure SetSourceFilter(var WarehouseRequest: Record "Warehouse Request"; Inbound: Boolean; SourceType: Text; DocumentNo: Code[20])
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
    begin
        case UpperCase(SourceType) of
            'SALESORDER':
                WarehouseRequest.SetSourceFilter(Database::"Sales Line", SalesHeader."Document Type"::Order.AsInteger(), DocumentNo);
            'SALESRETURNORDER':
                WarehouseRequest.SetSourceFilter(Database::"Sales Line", SalesHeader."Document Type"::"Return Order".AsInteger(), DocumentNo);
            'PURCHASEORDER':
                WarehouseRequest.SetSourceFilter(Database::"Purchase Line", PurchaseHeader."Document Type"::Order.AsInteger(), DocumentNo);
            'SERVICEORDER':
                WarehouseRequest.SetSourceFilter(Database::"Service Line", ServiceHeader."Document Type"::Order.AsInteger(), DocumentNo);
            'TRANSFERORDER':
                if Inbound then
                    WarehouseRequest.SetSourceFilter(Database::"Transfer Line", 1, DocumentNo)
                else
                    WarehouseRequest.SetSourceFilter(Database::"Transfer Line", 0, DocumentNo);
        end;
    end;
}
