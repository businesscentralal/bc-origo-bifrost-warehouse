namespace Origo.Bifrost.Warehouse;

using Microsoft.Inventory.Location;
using Origo.Bifrost;

/// <summary>
/// Answers Help.Apps.Get for Bifrost Warehouse through Foundation's isolated OnGetAppStatus event (warehouse#149).
/// Reads only, with no writes and no outbound calls.
/// </summary>
codeunit 10078387 "Whse App Status ori"
{
    Access = Internal;

    var
        HttpStepTok: Label 'HTTP', Locked = true;
        LocationStepTok: Label 'LOCATION', Locked = true;
        DocumentGetTok: Label 'Warehouse.Document.Get', Locked = true;
        HttpStepLbl: Label 'Outbound HTTP for Bifrost Warehouse', Comment = 'is-IS=HTTP út á við fyrir Bifröst vöruhús';
        HttpActionLbl: Label 'Open Bifrost Setup and allow HTTP requests for Bifrost Warehouse. An administrator with permission to change extension settings must do this.', Comment = 'is-IS=Opnaðu Bifröst uppsetningu og leyfðu HTTP-beiðnir fyrir Bifröst vöruhús. Stjórnandi með heimild til að breyta stillingum viðbóta þarf að gera þetta.';
        LocationStepLbl: Label 'Location with warehouse handling', Comment = 'is-IS=Birgðageymsla með vöruhúsameðhöndlun';
        LocationActionLbl: Label 'Open Locations and set up at least one location that uses bins, receipts, shipments, picks or put-aways.', Comment = 'is-IS=Opnaðu birgðageymslur og settu upp a.m.k. eina birgðageymslu sem notar hólf, móttökur, afhendingar, tínslu eða frágang.';
        ReadyNextLbl: Label 'Read open warehouse receipts and shipments with Warehouse.Document.Get.', Comment = 'is-IS=Lestu opnar vöruhúsamóttökur og -afhendingar með Warehouse.Document.Get.';
        PermissionNoteLbl: Label 'Posting and registering need the permission set BIFROST WhsePost ori; invoicing when a shipment is posted also needs BIFROST WhseInv ori.', Comment = 'is-IS=Bókun og skráning þurfa heimildasamstæðuna BIFROST WhsePost ori; reikningsfærsla við bókun afhendingar þarf einnig BIFROST WhseInv ori.';
        WizardNoteLbl: Label 'The assisted setup Set up Bifrost Warehouse walks through HTTP and user access.', Comment = 'is-IS=Uppsetning með leiðsögn, Setja upp Bifröst vöruhús, fer yfir HTTP og aðgang notenda.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Help Apps Events ori", OnGetAppStatus, '', false, false)]
    local procedure OnGetAppStatus(AppId: Guid; Detail: Boolean; var AppStatus: Codeunit "Help App Status ori")
    var
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if AppId <> AppInfo.Id() then
            exit;
        WriteStatus(Detail, AppStatus);
    end;

    /// <summary>Fills the builder from this app's setup: HTTP for Bifrost Warehouse, then a location with warehouse handling.</summary>
    /// <param name="Detail">True for the subject detail: adds the steps and notes.</param>
    /// <param name="AppStatus">The builder Foundation passed for this app.</param>
    internal procedure WriteStatus(Detail: Boolean; var AppStatus: Codeunit "Help App Status ori")
    var
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        HttpEnabled: Boolean;
        HasLocation: Boolean;
    begin
        HttpEnabled := WizardMgt.IsHttpEnabled();
        HasLocation := HasWarehouseLocation();
        AppStatus.SetReady(HttpEnabled and HasLocation);
        if not HttpEnabled then
            AppStatus.SetNextStep(HttpActionLbl, '', Page::"Setup Wizard ori")
        else
            if not HasLocation then
                AppStatus.SetNextStep(LocationActionLbl, '', Page::"Location List")
            else
                AppStatus.SetNextStep(ReadyNextLbl, DocumentGetTok, 0);
        if not Detail then
            exit;

        AppStatus.AddStep(HttpStepTok, HttpStepLbl, HttpEnabled);
        AppStatus.SetStepAction(HttpStepTok, '', Page::"Setup Wizard ori", HttpActionLbl);
        AppStatus.AddStep(LocationStepTok, LocationStepLbl, HasLocation);
        AppStatus.SetStepAction(LocationStepTok, '', Page::"Location List", LocationActionLbl);
        AppStatus.AddNote(PermissionNoteLbl);
        AppStatus.AddNote(WizardNoteLbl);
    end;

    /// <summary>True when at least one location uses bins or warehouse receipts, shipments, picks or put-aways. Read-only, one IsEmpty.</summary>
    internal procedure HasWarehouseLocation(): Boolean
    var
        Location: Record Location;
    begin
        if not Location.ReadPermission() then
            exit(false);
        Location.SetLoadFields(Code);
        Location.FilterGroup(-1);
        Location.SetRange("Bin Mandatory", true);
        Location.SetRange("Require Receive", true);
        Location.SetRange("Require Shipment", true);
        Location.SetRange("Require Put-away", true);
        Location.SetRange("Require Pick", true);
        exit(not Location.IsEmpty());
    end;
}
