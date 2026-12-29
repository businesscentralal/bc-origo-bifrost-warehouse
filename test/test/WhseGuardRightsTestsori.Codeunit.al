namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Foundation.AuditCodes;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.Environment;
using System.Reflection;
using System.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// #193: Foundation raises the data guard events in the caller's session, so the guard codeunit must run for users
/// without any permission set of this app, and it must still refuse the same tables and fields.
/// Only BIFROST API ori runs Data.Records.Set, and it grants execute on every codeunit. A missing right therefore
/// shows in the guard event test, run alone in a fresh session, and in the codeunit property test.
/// </summary>
codeunit 97048 "Whse Guard Rights Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        LibraryAssert: Codeunit System.TestLibraries.Utilities."Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        ApiRoleTok: Label 'BIFROST API ori', Locked = true;
        DashboardViewerRoleTok: Label 'BIFROST DashView ori', Locked = true;
        GuardReadRoleTok: Label 'Whse GuardRd Tst ori', Locked = true;
        GuardWriteRoleTok: Label 'Whse GuardWr Tst ori', Locked = true;
        BinHintTok: Label 'Warehouse.Bin.Create, Warehouse.Bin.Get', Locked = true;
        DefaultBinHintTok: Label 'Warehouse.DefaultBin.Set', Locked = true;
        FullRoleTok: Label 'BIFROST Full ori', Locked = true;
        ReadRoleTok: Label 'BIFROST Read ori', Locked = true;
        WarehouseNameTok: Label 'Bifrost Warehouse', Locked = true;
        FoundationNameTok: Label 'Bifrost Foundation', Locked = true;
        UnreadableEnTxt: Label 'The warehouse setup cannot be read because read access to the Location table is missing. An administrator can give you that access.', Locked = true;
        UnreadableIsTxt: Label 'Ekki er hægt að lesa uppsetningu vöruhússins því að lesaðgang að töflunni Birgðageymsla vantar. Kerfisstjóri getur veitt þér þann aðgang.', Locked = true;
        MissingPropertyTok: Label '%1 %2: InherentPermissions "%3", InherentEntitlements "%4"', Comment = '%1 = codeunit ID, %2 = codeunit name, %3 = inherent permissions, %4 = inherent entitlements', Locked = true;

    [Test]
    procedure DataRecordsSet_UnrelatedTable_NoAppPermissionSet_English()
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: permissions
        AssertUnrelatedTableIsWritten(1033);
    end;

    [Test]
    procedure DataRecordsSet_UnrelatedTable_NoAppPermissionSet_Icelandic()
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: permissions
        AssertUnrelatedTableIsWritten(1039);
    end;

    [Test]
    procedure DataRecordsSet_GuardedTableAndField_NoAppPermissionSet_English()
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: a fix that opens guarded data
        AssertGuardedWritesAreRefused(1033);
    end;

    [Test]
    procedure DataRecordsSet_GuardedTableAndField_NoAppPermissionSet_Icelandic()
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: a fix that opens guarded data
        AssertGuardedWritesAreRefused(1039);
    end;

    [Test]
    procedure GuardEvents_WithoutCodeunitGrant_SameTablesAndFields()
    var
        ActivityLine: Record "Warehouse Activity Line";
        BinContent: Record "Bin Content";
        ShipmentLine: Record "Warehouse Shipment Line";
        TempArgument: Record "Message Argument ori" temporary;
        WritePolicy: Codeunit "Write Policy ori";
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: permissions
        LoadFoundationSession();
        AssertNoGuardGrant(DashboardViewerRoleTok);
        AssertNoGuardGrant(GuardReadRoleTok);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet(GuardReadRoleTok);
        LowerPermissions.AddPermissionSet(DashboardViewerRoleTok);
        LibraryAssert.IsFalse(ShipmentLine.WritePermission(), 'Restricted permissions must be active.');

        LibraryAssert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::Bin, false), 'Bin must stay write restricted.');
        LibraryAssert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Warehouse Activity Line", true), 'Force must not open the activity line.');
        LibraryAssert.IsTrue(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Bin Content", BinContent.FieldNo(Default)), 'Bin Content Default must stay write restricted.');
        LibraryAssert.IsTrue(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Warehouse Activity Line", ActivityLine.FieldNo("Qty. to Handle")), 'Qty. to Handle must stay write restricted.');
        LibraryAssert.IsTrue(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Warehouse Shipment Line", ShipmentLine.FieldNo("Qty. to Ship")), 'Qty. to Ship must stay write restricted.');
        LibraryAssert.IsFalse(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Reason Code", false), 'An unrelated table stays open.');
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    [Test]
    procedure HelpAppsGet_FullRoleOnly_SetupCannotBeRead()
    begin
        // Issue #211 | Time: independent of Today/WorkDate | Risk: permissions
        AssertSetupCannotBeRead(FullRoleTok);
    end;

    [Test]
    procedure HelpAppsGet_ReadRoleOnly_SetupCannotBeRead()
    begin
        // Issue #211 | Time: independent of Today/WorkDate | Risk: permissions
        AssertSetupCannotBeRead(ReadRoleTok);
    end;

    /// <summary>
    /// Foundation raises OnGetAppStatus for every installed app in the caller's session. A new subscriber codeunit of this
    /// app is covered without a change here.
    /// </summary>
    [Test]
    procedure HelpAppsSubscribers_HaveInherentExecute()
    begin
        // Issue #211 | Time: independent of Today/WorkDate | Risk: permissions
        AssertSubscribersHaveInherentExecute(false, Codeunit::"Help Apps Events ori");
    end;

    /// <summary>
    /// Fails when a codeunit of this app with an automatic subscriber on Message Argument ori lacks InherentPermissions = X or
    /// InherentEntitlements = X. A new subscriber codeunit is covered without a change here.
    /// </summary>
    [Test]
    procedure MessageArgumentSubscribers_HaveInherentExecute()
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: permissions
        AssertSubscribersHaveInherentExecute(true, Database::"Message Argument ori");
    end;

    local procedure AssertSubscribersHaveInherentExecute(PublisherIsTable: Boolean; PublisherId: Integer)
    var
        CodeUnitMetadata: Record "CodeUnit Metadata";
        EventSubscription: Record "Event Subscription";
        WarehouseApp: ModuleInfo;
        Checked: List of [Integer];
        Missing: TextBuilder;
    begin
        LibraryAssert.IsTrue(NavApp.GetModuleInfo(WarehouseAppId(), WarehouseApp), 'The Warehouse app must be installed.');
        if PublisherIsTable then
            EventSubscription.SetRange("Publisher Object Type", EventSubscription."Publisher Object Type"::Table)
        else
            EventSubscription.SetRange("Publisher Object Type", EventSubscription."Publisher Object Type"::Codeunit);
        EventSubscription.SetRange("Publisher Object ID", PublisherId);
        EventSubscription.SetFilter("Subscriber Instance", '<>%1', 'Manual');
        if EventSubscription.FindSet() then
            repeat
                if not Checked.Contains(EventSubscription."Subscriber Codeunit ID") then
                    if CodeUnitMetadata.Get(EventSubscription."Subscriber Codeunit ID") then
                        if CodeUnitMetadata."App ID" = WarehouseApp.Id() then begin
                            Checked.Add(EventSubscription."Subscriber Codeunit ID");
                            if (CodeUnitMetadata.InherentPermissions <> 'X') or (CodeUnitMetadata.InherentEntitlements <> 'X') then
                                Missing.AppendLine(StrSubstNo(MissingPropertyTok, CodeUnitMetadata.ID, CodeUnitMetadata.Name, CodeUnitMetadata.InherentPermissions, CodeUnitMetadata.InherentEntitlements));
                        end;
            until EventSubscription.Next() = 0;
        LibraryAssert.AreNotEqual(0, Checked.Count(), 'At least one subscriber of this app must be found.');
        LibraryAssert.AreEqual('', Missing.ToText(), 'Automatic subscriber codeunits need both properties set to X.');
    end;

    local procedure AssertSetupCannotBeRead(RoleId: Code[20])
    var
        Location: Record Location;
        LibraryWarehouse: Codeunit "Library - Warehouse";
        Languages: List of [Integer];
        Foundation: JsonObject;
        Warehouse: JsonObject;
        Detail: JsonObject;
        Token: JsonToken;
        LanguageId: Integer;
        Expected: Text;
        ResponseText: Text;
        CanReadLocation: Boolean;
    begin
        // [GIVEN] A location with bins exists, and the user has only this Foundation role (with this app's extension).
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        LoadFoundationSession();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            if LanguageId = 1033 then
                Expected := UnreadableEnTxt
            else
                Expected := UnreadableIsTxt;
            LowerPermissions.StartLoggingNAVPermissions();
            LowerPermissions.SetExactPermissionSet(RoleId);
            CanReadLocation := Location.ReadPermission();
            // [WHEN] Help.Apps.Get for another app and for this app.
            Foundation := HelpAppsGet(FoundationNameTok, LanguageId);
            Warehouse := HelpAppsGet(WarehouseNameTok, LanguageId);
            LowerPermissions.StopLoggingNAVPermissions();
            // [THEN] Both succeed, and this app says that its setup cannot be read.
            LibraryAssert.IsFalse(CanReadLocation, 'The user must not read Location.');
            AssertSuccess(Foundation);
            AssertSuccess(Warehouse);
            Warehouse.Get('result', Token);
            Detail := Token.AsObject();
            Detail.WriteTo(ResponseText);
            LibraryAssert.AreEqual('app', TextValue(Detail, 'statusSource'), ResponseText);
            LibraryAssert.AreEqual('false', TextValue(Detail, 'ready'), ResponseText);
            LibraryAssert.AreEqual(Expected, TextValue(Detail, 'nextStep'), ResponseText);
            LibraryAssert.AreEqual('', TextValue(Detail, 'nextPageUrl'), ResponseText);
            if Detail.Get('setupSteps', Token) then
                LibraryAssert.AreEqual(0, Token.AsArray().Count(), ResponseText);
            LibraryAssert.IsTrue(Detail.Get('notes', Token), ResponseText);
            LibraryAssert.AreEqual(2, Token.AsArray().Count(), ResponseText);
        end;
    end;

    local procedure HelpAppsGet(Subject: Text; LanguageId: Integer) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseTime: Duration;
        EmptyTaskId: Guid;
        MessageId: Guid;
        ResponseText: Text;
        ResponseContentType: Text[100];
        OriginalLanguage: Integer;
    begin
        // No Library Assert here: this runs with lowered permissions.
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        RequestContent.AddText('{}');
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Help.Apps.Get", "Message Version ori"::"1.0", CopyStr(Subject, 1, 250), '', 'application/json', RequestContent, EmptyTaskId, LanguageId, MessageId, ResponseContent, ResponseContentType, ResponseTime);
        GlobalLanguage(OriginalLanguage);
        ResponseContent.GetSubText(ResponseText, 1);
        if not Response.ReadFrom(ResponseText) then
            Error(ResponseText);
    end;

    local procedure AssertSuccess(Response: JsonObject)
    var
        ResponseText: Text;
    begin
        Response.WriteTo(ResponseText);
        LibraryAssert.AreEqual('Success', TextValue(Response, 'status'), ResponseText);
    end;

    local procedure AssertUnrelatedTableIsWritten(LanguageId: Integer)
    var
        ReasonCode: Record "Reason Code";
        Fields: JsonObject;
        Response: JsonObject;
        NewCode: Code[10];
        SavedGuard: Integer;
        ResponseText: Text;
    begin
        // [GIVEN] A reason code of this test, an open change log write guard and a user without any permission set of this app.
        LowerPermissions.StopLoggingNAVPermissions();
        NewCode := NewReasonCode();
        ReasonCode.Code := NewCode;
        ReasonCode.Insert();
        SavedGuard := SetWriteGuard(OpenGuardOrdinal());
        Fields.Add('Description', 'Guard rights 193');
        LowerToApiWriter();
        // [WHEN] The user changes it with the generic data type.
        Response := SendSet('Reason Code', 'Code', NewCode, Fields, LanguageId);
        LowerPermissions.StopLoggingNAVPermissions();
        SetWriteGuard(SavedGuard);
        ReasonCode.Get(NewCode);
        Response.WriteTo(ResponseText);
        // [THEN] The record is changed.
        LibraryAssert.AreEqual('Success', TextValue(Response, 'status'), ResponseText);
        LibraryAssert.AreEqual('Guard rights 193', ReasonCode.Description, 'The reason code must be changed.');
        ReasonCode.Delete();
        Commit();
    end;

    local procedure AssertGuardedWritesAreRefused(LanguageId: Integer)
    var
        Bin: Record Bin;
        BinFields: JsonObject;
        ContentFields: JsonObject;
        BinResponse: JsonObject;
        ContentResponse: JsonObject;
        NewCode: Code[10];
    begin
        // [GIVEN] A user without any permission set of this app.
        LowerPermissions.StopLoggingNAVPermissions();
        NewCode := NewReasonCode();
        BinFields.Add('Description', 'Guard rights 193');
        ContentFields.Add('Default', true);
        LowerToApiWriter();
        // [WHEN] The user writes a guarded table and a guarded field with the generic data type.
        BinResponse := SendSet('Bin', 'Code', NewCode, BinFields, LanguageId);
        ContentResponse := SendSet('Bin Content', 'BinCode', NewCode, ContentFields, LanguageId);
        LowerPermissions.StopLoggingNAVPermissions();
        // [THEN] Both are refused with the dedicated type as the next step, and no bin exists.
        AssertRefused(BinResponse, BinHintTok);
        AssertRefused(ContentResponse, DefaultBinHintTok);
        Bin.SetRange(Code, NewCode);
        LibraryAssert.IsTrue(Bin.IsEmpty(), 'No bin may be written.');
    end;

    local procedure AssertRefused(Response: JsonObject; ExpectedHint: Text)
    var
        ResponseText: Text;
    begin
        Response.WriteTo(ResponseText);
        LibraryAssert.AreEqual('Error', TextValue(Response, 'status'), ResponseText);
        LibraryAssert.AreEqual('PermissionDenied', TextValue(Response, 'code'), ResponseText);
        LibraryAssert.AreEqual(ExpectedHint, TextValue(Response, 'nextStep'), ResponseText);
    end;

    local procedure SendSet(TableName: Text; KeyName: Text; KeyValue: Text; Fields: JsonObject; LanguageId: Integer): JsonObject
    var
        Request: JsonObject;
        Rows: JsonArray;
        Row: JsonObject;
        PrimaryKey: JsonObject;
    begin
        PrimaryKey.Add(KeyName, KeyValue);
        Row.Add('primaryKey', PrimaryKey);
        Row.Add('fields', Fields);
        Rows.Add(Row);
        Request.Add('tableName', TableName);
        Request.Add('data', Rows);
        exit(Send("Message Type ori"::"Data.Records.Set", Request, LanguageId));
    end;

    local procedure Send(MessageType: Enum "Message Type ori"; Request: JsonObject; LanguageId: Integer) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseTime: Duration;
        EmptyTaskId: Guid;
        MessageId: Guid;
        RequestText: Text;
        ResponseText: Text;
        ResponseContentType: Text[100];
    begin
        Request.WriteTo(RequestText);
        RequestContent.AddText(RequestText);
        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", '', '', 'application/json', RequestContent, EmptyTaskId, LanguageId, MessageId, ResponseContent, ResponseContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        LibraryAssert.IsTrue(Response.ReadFrom(ResponseText), 'Foundation must return a JSON response: ' + CopyStr(ResponseText, 1, 1000));
    end;

    /// <summary>
    /// Foundation's internal line error context is not in BIFROST DashView ori, so it is used once first.
    /// Help.Implementation.Get for itself only does not load the guard codeunit, which would hide a missing right.
    /// </summary>
    local procedure LoadFoundationSession()
    var
        Request: JsonObject;
        Names: JsonArray;
    begin
        LowerPermissions.StopLoggingNAVPermissions();
        Names.Add('Help.Implementation.Get');
        Request.Add('messageTypes', Names);
        Send("Message Type ori"::"Help.Implementation.Get", Request, 1033);
        Commit();
    end;

    local procedure LowerToApiWriter()
    var
        ShipmentLine: Record "Warehouse Shipment Line";
    begin
        AssertNoGuardGrant(GuardWriteRoleTok);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet(ApiRoleTok);
        LowerPermissions.AddPermissionSet(GuardWriteRoleTok);
        LibraryAssert.IsFalse(ShipmentLine.WritePermission(), 'Restricted permissions must be active.');
    end;

    /// <summary>The role grants no execute on the guard codeunit and has no wildcard for codeunits.</summary>
    local procedure AssertNoGuardGrant(RoleId: Code[20])
    var
        ExpandedPermission: Record "Expanded Permission";
    begin
        ExpandedPermission.SetRange("Role ID", RoleId);
        LibraryAssert.IsFalse(ExpandedPermission.IsEmpty(), RoleId + ' must exist.');
        ExpandedPermission.SetRange("Object Type", ExpandedPermission."Object Type"::Codeunit);
        ExpandedPermission.SetFilter("Object ID", '0|%1', Codeunit::"Whse Data Restrict ori");
        LibraryAssert.IsTrue(ExpandedPermission.IsEmpty(), RoleId + ' must not grant execute on the guard codeunit.');
    end;

    /// <summary>The guard enum is internal to Foundation, so the field is set by name through a record reference.</summary>
    local procedure SetWriteGuard(NewGuard: Integer) OldGuard: Integer
    var
        SetupField: Record Field;
        SetupRef: RecordRef;
        GuardRef: FieldRef;
    begin
        SetupField.SetRange(TableNo, Database::"Setup ori");
        SetupField.SetRange(FieldName, 'ChangeLog Write Guard');
        SetupField.FindFirst();
        SetupRef.Open(Database::"Setup ori");
        if not SetupRef.FindFirst() then begin
            SetupRef.Init();
            SetupRef.Insert();
        end;
        GuardRef := SetupRef.Field(SetupField."No.");
        OldGuard := GuardRef.Value();
        GuardRef.Value := NewGuard;
        SetupRef.Modify(false);
        SetupRef.Close();
        Commit();
    end;

    local procedure OpenGuardOrdinal(): Integer
    begin
        exit(0); // value Open of Foundation's guard enum
    end;

    local procedure NewReasonCode(): Code[10]
    begin
        exit(CopyStr('Z' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 10));
    end;

    local procedure TextValue(Parent: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Parent.Get(Name, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure WarehouseAppId(): Guid
    begin
        exit('47acac54-3873-496f-9e88-157f36413e89');
    end;
}
