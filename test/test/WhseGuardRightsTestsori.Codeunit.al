namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Foundation.AuditCodes;
using Microsoft.Inventory.Item;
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

    /// <summary>
    /// Fails when a codeunit of this app with an automatic subscriber on Message Argument ori lacks InherentPermissions = X or
    /// InherentEntitlements = X. A new subscriber codeunit is covered without a change here.
    /// </summary>
    [Test]
    procedure MessageArgumentSubscribers_HaveInherentExecute()
    var
        CodeUnitMetadata: Record "CodeUnit Metadata";
        EventSubscription: Record "Event Subscription";
        WarehouseApp: ModuleInfo;
        Checked: List of [Integer];
        Missing: TextBuilder;
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: permissions
        NavApp.GetModuleInfo(WarehouseAppId(), WarehouseApp);
        EventSubscription.SetRange("Publisher Object Type", EventSubscription."Publisher Object Type"::Table);
        EventSubscription.SetRange("Publisher Object ID", Database::"Message Argument ori");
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
        LibraryAssert.IsTrue(Checked.Contains(Codeunit::"Whse Data Restrict ori"), 'The scan must find Whse Data Restrict ori.');
        LibraryAssert.AreEqual('', Missing.ToText(), 'Codeunits with automatic subscribers on Message Argument ori need both properties set to X.');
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
