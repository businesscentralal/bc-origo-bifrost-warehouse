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
    // Foundation raises OnGetAppStatus for every installed app, in the caller's session (#211).
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        LocationStepTok: Label 'LOCATION', Locked = true;
        DocumentGetTok: Label 'Warehouse.Document.Get', Locked = true;
        LocationStepLbl: Label 'Location with warehouse handling', Comment = 'is-IS=Birgðageymsla með vöruhúsameðhöndlun';
        LocationActionLbl: Label 'Open Locations and set up at least one location that uses bins, receipts, shipments, picks or put-aways.', Comment = 'is-IS=Opnaðu birgðageymslur og settu upp a.m.k. eina birgðageymslu sem notar hólf, móttökur, afhendingar, tínslu eða frágang.';
        ReadyNextLbl: Label 'Read open warehouse receipts and shipments with Warehouse.Document.Get.', Comment = 'is-IS=Lestu opnar vöruhúsamóttökur og -afhendingar með Warehouse.Document.Get.';
        SetupUnreadableLbl: Label 'The warehouse setup cannot be read because read access to the Location table is missing. An administrator can give you that access.', Comment = 'is-IS=Ekki er hægt að lesa uppsetningu vöruhússins því að lesaðgang að töflunni Birgðageymsla vantar. Kerfisstjóri getur veitt þér þann aðgang.';
        PermissionNoteLbl: Label 'Posting and registering need the permission set BIFROST WhsePost ori; invoicing when a shipment is posted also needs BIFROST WhseInv ori.', Comment = 'is-IS=Bókun og skráning þurfa heimildasamstæðuna BIFROST WhsePost ori; reikningsfærsla við bókun afhendingar þarf einnig BIFROST WhseInv ori.';
        WizardNoteLbl: Label 'The assisted setup Set up Bifrost Warehouse walks through user access. Warehouse makes no outbound HTTP calls of its own.', Comment = 'is-IS=Uppsetning með leiðsögn, Setja upp Bifröst vöruhús, fer yfir aðgang notenda. Vöruhús sendir engar eigin HTTP-beiðnir út á við.';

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

    /// <summary>Fills the builder from this app's setup: a location with warehouse handling. Warehouse needs no outbound HTTP.</summary>
    /// <param name="Detail">True for the subject detail: adds the steps and notes.</param>
    /// <param name="AppStatus">The builder Foundation passed for this app.</param>
    internal procedure WriteStatus(Detail: Boolean; var AppStatus: Codeunit "Help App Status ori")
    var
        Location: Record Location;
        HasLocation: Boolean;
    begin
        // Without read access the state of the location step is unknown: no step and no page link.
        if not Location.ReadPermission() then begin
            AppStatus.SetReady(false);
            AppStatus.SetNextStep(SetupUnreadableLbl, '', 0);
            if Detail then
                AddNotes(AppStatus);
            exit;
        end;

        HasLocation := HasWarehouseLocation();
        AppStatus.SetReady(HasLocation);
        if HasLocation then
            AppStatus.SetNextStep(ReadyNextLbl, DocumentGetTok, 0)
        else
            AppStatus.SetNextStep(LocationActionLbl, '', Page::"Location List");
        if not Detail then
            exit;

        AppStatus.AddStep(LocationStepTok, LocationStepLbl, HasLocation);
        AppStatus.SetStepAction(LocationStepTok, '', Page::"Location List", LocationActionLbl);
        AddNotes(AppStatus);
    end;

    local procedure AddNotes(var AppStatus: Codeunit "Help App Status ori")
    begin
        AppStatus.AddNote(PermissionNoteLbl);
        AppStatus.AddNote(WizardNoteLbl);
    end;

    /// <summary>True when at least one location uses bins or warehouse receipts, shipments, picks or put-aways. Read-only, one IsEmpty. The caller has checked read access.</summary>
    internal procedure HasWarehouseLocation(): Boolean
    var
        Location: Record Location;
    begin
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
