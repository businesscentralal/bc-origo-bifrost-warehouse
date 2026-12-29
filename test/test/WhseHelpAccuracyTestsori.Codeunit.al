namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Location;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Journal;
using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>
/// The help says what the types do: line keys only inside their array (#182), confirmation examples, confirmation codes and
/// response fields (#187), page size, sorting methods and the required lines of an internal pick (#189).
/// </summary>
codeunit 97066 "Whse Help Accuracy Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        ContractAssert: Codeunit "Whse Contract Assert ori";

    /// <summary>#182 AC1: the nine types declare each line key inside its array, described, and not at the top level.</summary>
    [Test]
    procedure LineKeys_AreDeclaredOnlyInsideTheirArray()
    begin
        // Time: independent of WorkDate | Risk: none, the help is only read.
        AssertLineKeys("Message Type ori"::"Warehouse.ActivityLine.AssignTracking", 'entries', 'lineNo,lineSystemId,lotNo,serialNo,packageNo,quantity,expirationDate');
        AssertLineKeys("Message Type ori"::"Warehouse.ActivityLine.SetQtyToHandle", 'lines', 'lineNo,lineSystemId,qtyToHandle');
        AssertLineKeys("Message Type ori"::"Warehouse.Journal.Create", 'lines', 'itemNo,variantCode,unitOfMeasureCode,zoneCode,binCode,fromBin,toBin,quantity,lotNo,serialNo,packageNo,expirationDate');
        AssertLineKeys("Message Type ori"::"Warehouse.PhysInventory.Register", 'lines', 'lineNo,qtyPhysInventory');
        AssertLineKeys("Message Type ori"::"Warehouse.Receipt.Post", 'lines', 'lineNo,qtyToReceive');
        AssertLineKeys("Message Type ori"::"Warehouse.Receipt.PreviewPost", 'lines', 'lineNo,qtyToReceive');
        AssertLineKeys("Message Type ori"::"Warehouse.Shipment.Post", 'lines', 'lineNo,qtyToShip');
        AssertLineKeys("Message Type ori"::"Warehouse.Shipment.PreviewPost", 'lines', 'lineNo,qtyToShip');
        AssertLineKeys("Message Type ori"::"Warehouse.Worksheet.CreateActivities", 'lines', 'lineNo,qtyToHandle');
    end;

    /// <summary>#182 AC2: no type that refuses unknown keys refuses a key its own help lists at the top level.</summary>
    [Test]
    procedure TopLevelKeys_AreAcceptedByTheirType()
    var
        MessageType: Enum "Message Type ori";
        Request: JsonObject;
        KeyName: Text;
        Refused: Text;
        CheckedTypes: List of [Text];
    begin
        // Time: independent of WorkDate | Risk: every text key holds a value that matches no record, so nothing is changed.
        foreach MessageType in ContractAssert.WarehouseTypes() do begin
            Clear(Request);
            Request.Add('noSuchKey182', 'X-182');
            if RefusedKeys(MessageType, Request).Contains('noSuchKey182') then begin
                CheckedTypes.Add(ContractAssert.TypeName(MessageType));
                Request := AllTopLevelKeys(MessageType);
                foreach KeyName in RefusedKeys(MessageType, Request) do
                    if Request.Contains(KeyName) then
                        Refused += ContractAssert.TypeName(MessageType) + '.' + KeyName + ' ';
            end;
        end;
        Assert.AreEqual('', Refused, 'Every top-level key in the help is accepted by its type.');
        AssertChecked(CheckedTypes, 'Warehouse.ActivityLine.AssignTracking');
        AssertChecked(CheckedTypes, 'Warehouse.ActivityLine.SetQtyToHandle');
        AssertChecked(CheckedTypes, 'Warehouse.Journal.Create');
        AssertChecked(CheckedTypes, 'Warehouse.PhysInventory.Register');
        AssertChecked(CheckedTypes, 'Warehouse.Receipt.Post');
        AssertChecked(CheckedTypes, 'Warehouse.Receipt.PreviewPost');
        AssertChecked(CheckedTypes, 'Warehouse.Shipment.Post');
        AssertChecked(CheckedTypes, 'Warehouse.Shipment.PreviewPost');
        AssertChecked(CheckedTypes, 'Warehouse.Worksheet.CreateActivities');
    end;

    /// <summary>#182: a line key at the top level is still refused; only the help changed.</summary>
    [Test]
    procedure LineKeyAtTheTopLevel_IsStillRefused()
    var
        Answer: Text;
    begin
        // Time: independent of WorkDate | Risk: the request is refused before anything is read or written.
        Answer := Format(Send("Message Type ori"::"Warehouse.ActivityLine.SetQtyToHandle", '{"activityType":"Put-away","activityNo":"X-NO-ACT-182","lineNo":10000,"qtyToHandle":11}'));
        Assert.IsTrue(Answer.Contains('UnknownParameter'), 'lineNo at the top level is refused: ' + Answer);
    end;

    /// <summary>#187 AC1 and AC2: each example runs with the default setup, and the first step shows the real answer.</summary>
    [Test]
    procedure IrreversibleTypes_ExamplesShowBothSteps()
    var
        MessageType: Enum "Message Type ori";
        Examples: JsonArray;
        FullRequest: JsonObject;
        FirstStep: JsonObject;
        Shown: JsonObject;
        Answered: JsonObject;
        KeyName: Text;
        TypeName: Text;
        OriginalLanguage: Integer;
    begin
        // Time: independent of WorkDate | Risk: only the request without expectedCount is sent, and it changes nothing.
        RequireConfirmation();
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        foreach MessageType in IrreversibleTypes() do begin
            TypeName := ContractAssert.TypeName(MessageType);
            Examples := ArrayOf(ReadContract(MessageType), 'examples');
            Assert.AreEqual(2, Examples.Count(), TypeName + ' has one example for each step.');
            FullRequest := ObjectOf(Examples, 0, 'request');
            FirstStep := ObjectOf(Examples, 1, 'request');
            Shown := ObjectOf(Examples, 1, 'response');
            Assert.AreEqual('1', TextOf(FullRequest, 'expectedCount'), TypeName + ' example sends expectedCount 1.');
            Assert.AreEqual('Success', TextOf(ObjectOf(Examples, 0, 'response'), 'status'), TypeName + ' example succeeds.');
            FullRequest.Remove('expectedCount');
            Assert.AreEqual(Format(FullRequest), Format(FirstStep), TypeName + ' first step is the same request without expectedCount.');

            Answered := Send(MessageType, Format(FirstStep));
            Assert.AreEqual('ConfirmationRequired', TextOf(Answered, 'code'), TypeName + ' answers the first step with the count.');
            foreach KeyName in Shown.Keys() do
                Assert.AreEqual(TextOf(Answered, KeyName), TextOf(Shown, KeyName), TypeName + ' example shows the real ' + KeyName + '.');
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>#187 AC2: both confirmation codes are in the error list once, and the next step points at expected.</summary>
    [Test]
    procedure IrreversibleTypes_ListBothConfirmationCodes()
    var
        MessageType: Enum "Message Type ori";
    begin
        // Time: independent of WorkDate | Risk: none, the help is only read.
        foreach MessageType in IrreversibleTypes() do begin
            AssertConfirmationCode(MessageType, 'ConfirmationRequired');
            AssertConfirmationCode(MessageType, 'ConfirmationMismatch');
        end;
    end;

    /// <summary>#187 AC2: a count other than the right one is answered with ConfirmationMismatch, received and expected.</summary>
    [Test]
    procedure WrongCount_AnswersReceivedAndExpected()
    var
        Answered: JsonObject;
    begin
        // Time: independent of WorkDate | Risk: a wrong count changes nothing.
        Answered := Send("Message Type ori"::"Warehouse.Movement.Register", '{"movementNo":"X-NO-MOVE-187","expectedCount":2}');
        Assert.AreEqual('ConfirmationMismatch', TextOf(Answered, 'code'), 'A wrong count is refused.');
        Assert.AreEqual('2', TextOf(Answered, 'received'), 'received holds the count that was sent.');
        Assert.AreEqual('1', TextOf(Answered, 'expected'), 'expected holds the right count.');
    end;

    /// <summary>#187 AC3: every field of an activity line in the answer is described in the four types.</summary>
    [Test]
    procedure ActivityLineFields_AreAllDescribed()
    var
        TempActivityLine: Record "Warehouse Activity Line" temporary;
        ActivityLineHelper: Codeunit "Whse ActLine Helper ori";
        LineObject: JsonObject;
    begin
        // Time: independent of WorkDate | Risk: none, the line is temporary.
        LineObject := ActivityLineHelper.LineJson(TempActivityLine);
        AssertChildren("Message Type ori"::"Warehouse.ActivityLine.ChangeBin", 'line', LineObject.Keys());
        AssertChildren("Message Type ori"::"Warehouse.ActivityLine.AssignTracking", 'lines', LineObject.Keys());
        AssertChildren("Message Type ori"::"Warehouse.ActivityLine.SetQtyToHandle", 'lines', LineObject.Keys());
        AssertChildren("Message Type ori"::"Warehouse.ActivityLine.Split", 'line', LineObject.Keys());
        AssertChildren("Message Type ori"::"Warehouse.ActivityLine.Split", 'newLine', LineObject.Keys());
        Assert.IsTrue(LineObject.Contains('variantCode') and LineObject.Contains('unitOfMeasureCode') and LineObject.Contains('qtyHandled'), 'The line answers the three fields the help left out.');
    end;

    /// <summary>#187 AC3: every field of a calculated count line in the answer is described.</summary>
    [Test]
    procedure CountLineFields_AreAllDescribed()
    var
        TempJournalLine: Record "Warehouse Journal Line" temporary;
        JournalHelper: Codeunit "Whse Journal Helper ori";
        LineObject: JsonObject;
    begin
        // Time: independent of WorkDate | Risk: none, the line is temporary.
        LineObject := JournalHelper.LineJson(TempJournalLine);
        AssertChildren("Message Type ori"::"Warehouse.PhysInventory.Calculate", 'lines', LineObject.Keys());
        Assert.IsTrue(LineObject.Contains('entryType') and LineObject.Contains('fromBin') and LineObject.Contains('toBin') and LineObject.Contains('packageNo') and LineObject.Contains('whseDocumentNo'), 'The line answers the fields the help left out.');
    end;

    /// <summary>#187 AC3: both posting previews describe what totals and preview hold.</summary>
    [Test]
    procedure PreviewFields_AreDescribed()
    begin
        // Time: independent of WorkDate | Risk: none, the help is only read.
        AssertChildren("Message Type ori"::"Warehouse.Receipt.PreviewPost", 'totals', ListOf('balanced,totalDebitLCY,totalCreditLCY'));
        AssertChildren("Message Type ori"::"Warehouse.Receipt.PreviewPost", 'preview', ListOf('tableId,tableName,tableCaption,entryCount,entries'));
        AssertChildren("Message Type ori"::"Warehouse.Shipment.PreviewPost", 'totals', ListOf('balanced,totalDebitLCY,totalCreditLCY'));
        AssertChildren("Message Type ori"::"Warehouse.Shipment.PreviewPost", 'preview', ListOf('tableId,tableName,tableCaption,entryCount,entries'));
    end;

    /// <summary>#189 AC1: the eight paged types state the default, the meaning of 0 and the maximum.</summary>
    [Test]
    procedure PagedTypes_StateDefaultZeroAndMaximum()
    begin
        // Time: independent of WorkDate | Risk: none, the help is only read.
        AssertPageSize("Message Type ori"::"Warehouse.Activity.Get");
        AssertPageSize("Message Type ori"::"Warehouse.Bin.Get");
        AssertPageSize("Message Type ori"::"Warehouse.BinContent.Get");
        AssertPageSize("Message Type ori"::"Warehouse.Document.Get");
        AssertPageSize("Message Type ori"::"Warehouse.Location.Get");
        AssertPageSize("Message Type ori"::"Warehouse.PostedDocument.Get");
        AssertPageSize("Message Type ori"::"Warehouse.RegisteredActivity.Get");
        AssertPageSize("Message Type ori"::"Warehouse.Request.Get");
    end;

    /// <summary>#189 AC1: the page size in the answer is the one the help states, and a negative take is refused.</summary>
    [Test]
    procedure PageSize_AnswerMatchesTheHelp()
    begin
        // Time: independent of WorkDate | Risk: none, locations are only read.
        Assert.AreEqual('100', TextOf(Send("Message Type ori"::"Warehouse.Location.Get", '{}'), 'take'), 'The default page size.');
        Assert.AreEqual('100', TextOf(Send("Message Type ori"::"Warehouse.Location.Get", '{"take":0}'), 'take'), 'Zero gives the default.');
        Assert.AreEqual('1000', TextOf(Send("Message Type ori"::"Warehouse.Location.Get", '{"take":1000}'), 'take'), 'The maximum is accepted.');
        Assert.AreEqual('1000', TextOf(Send("Message Type ori"::"Warehouse.Location.Get", '{"take":1001}'), 'take'), 'More than the maximum is read as the maximum.');
        Assert.AreEqual('InvalidParameter', TextOf(Send("Message Type ori"::"Warehouse.Location.Get", '{"take":-1}'), 'code'), 'A negative page size is refused.');
    end;

    /// <summary>#189 AC2: five types list the names of the activity sorting enum, all of them and nothing else.</summary>
    [Test]
    procedure ActivityTypes_ListEverySortingMethod()
    var
        Expected: Text;
    begin
        // Time: independent of WorkDate | Risk: none, the help is only read.
        Expected := 'One of: ' + Joined(Enum::"Whse. Activity Sorting Method".Names()) + '.';
        AssertSortingMethod("Message Type ori"::"Warehouse.Activity.Assign", Expected);
        AssertSortingMethod("Message Type ori"::"Warehouse.InternalPick.Create", Expected);
        AssertSortingMethod("Message Type ori"::"Warehouse.InternalPutaway.Create", Expected);
        AssertSortingMethod("Message Type ori"::"Warehouse.Pick.Create", Expected);
        AssertSortingMethod("Message Type ori"::"Warehouse.Putaway.Create", Expected);
    end;

    /// <summary>#189 AC2: every listed sorting method is accepted, and Bin, which the old help named, is not.</summary>
    [Test]
    procedure ActivityAssign_AcceptsTheListedSortingMethods()
    var
        Name: Text;
        Answer: Text;
    begin
        // Time: independent of WorkDate | Risk: the activity does not exist, so nothing is changed.
        foreach Name in Enum::"Whse. Activity Sorting Method".Names() do begin
            Answer := Format(Send("Message Type ori"::"Warehouse.Activity.Assign", AssignRequest(Name)));
            Assert.IsFalse(Answer.Contains('"parameter":"sortingMethod"'), Name + ' is accepted: ' + Answer);
        end;
        Answer := Format(Send("Message Type ori"::"Warehouse.Activity.Assign", AssignRequest('Bin')));
        Assert.IsTrue(Answer.Contains('"parameter":"sortingMethod"'), 'Bin is not a sorting method: ' + Answer);
    end;

    /// <summary>#189 AC2: Warehouse.Document.Update lists the values of the receipt field and of the shipment field.</summary>
    [Test]
    procedure DocumentUpdate_ListsReceiptAndShipmentValues()
    begin
        // Time: independent of WorkDate | Risk: none, the help is only read.
        AssertDocumentSorting();
    end;

    /// <summary>#189: a caller without read access to the documents still gets the whole list, because the help reads no record.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure DocumentUpdate_HelpNeedsNoDocumentAccess()
    var
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        // Time: independent of WorkDate | Risk: permissions are lowered for this test only.
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse NoRead Test ori');
        AssertDocumentSorting();
    end;

    /// <summary>#189 AC3: lines is required for an internal pick, optional for an internal put-away, and the pick refuses a request without it.</summary>
    [Test]
    procedure InternalPick_LinesAreRequired()
    var
        Location: Record Location;
        JnlHelper: Codeunit "Whse Jnl Test Helper ori";
        Answer: Text;
    begin
        // Time: independent of WorkDate | Risk: the request is refused, no internal pick is created.
        Assert.AreEqual('true', LowerCase(TextOf(ParameterOf("Message Type ori"::"Warehouse.InternalPick.Create", 'lines'), 'required')), 'lines of an internal pick.');
        Assert.AreEqual('false', LowerCase(TextOf(ParameterOf("Message Type ori"::"Warehouse.InternalPutaway.Create", 'lines'), 'required')), 'lines of an internal put-away: getBinContent can be sent instead.');
        JnlHelper.CreateDirectedLocation(Location);
        Answer := Format(Send("Message Type ori"::"Warehouse.InternalPick.Create", '{"locationCode":"' + Location.Code + '"}'));
        Assert.IsTrue(Answer.Contains('MissingParameter') and Answer.Contains('"parameter":"lines"'), 'A pick without lines is refused: ' + Answer);
    end;

    local procedure IrreversibleTypes() Types: List of [Enum "Message Type ori"]
    begin
        Types.Add("Message Type ori"::"Warehouse.InventoryMovement.Register");
        Types.Add("Message Type ori"::"Warehouse.InventoryPick.Post");
        Types.Add("Message Type ori"::"Warehouse.InventoryPutAway.Post");
        Types.Add("Message Type ori"::"Warehouse.Movement.Register");
        Types.Add("Message Type ori"::"Warehouse.Pick.Register");
        Types.Add("Message Type ori"::"Warehouse.Putaway.Register");
        Types.Add("Message Type ori"::"Warehouse.Receipt.Post");
        Types.Add("Message Type ori"::"Warehouse.Shipment.Post");
        Types.Add("Message Type ori"::"Warehouse.Journal.Register");
        Types.Add("Message Type ori"::"Warehouse.PhysInventory.Register");
    end;

    local procedure AssertLineKeys(MessageType: Enum "Message Type ori"; ArrayName: Text; LineKeys: Text)
    var
        Contract: JsonObject;
        ArrayParameter: JsonObject;
        KeyName: Text;
    begin
        Contract := ReadContract(MessageType);
        Assert.IsTrue(FindEntry(ArrayOf(Contract, 'parameters'), ArrayName, ArrayParameter), ContractAssert.TypeName(MessageType) + ' declares ' + ArrayName);
        AssertDescribed(ArrayOf(ArrayParameter, 'children'), ListOf(LineKeys), ContractAssert.TypeName(MessageType) + '.' + ArrayName);
        foreach KeyName in ListOf(LineKeys) do
            Assert.IsFalse(HasEntry(ArrayOf(Contract, 'parameters'), KeyName), ContractAssert.TypeName(MessageType) + ' does not list ' + KeyName + ' at the top level.');
    end;

    local procedure AssertChildren(MessageType: Enum "Message Type ori"; FieldName: Text; ChildNames: List of [Text])
    var
        ResponseToken: JsonToken;
        Field: JsonObject;
    begin
        ReadContract(MessageType).Get('response', ResponseToken);
        Assert.IsTrue(FindEntry(ArrayOf(ResponseToken.AsObject(), 'fields'), FieldName, Field), ContractAssert.TypeName(MessageType) + ' describes ' + FieldName);
        AssertDescribed(ArrayOf(Field, 'children'), ChildNames, ContractAssert.TypeName(MessageType) + '.' + FieldName);
    end;

    local procedure AssertDescribed(Entries: JsonArray; Names: List of [Text]; Context: Text)
    var
        Entry: JsonObject;
        Name: Text;
    begin
        foreach Name in Names do begin
            Assert.IsTrue(FindEntry(Entries, Name, Entry), Context + ' describes ' + Name);
            Assert.AreNotEqual('', TextOf(Entry, 'description'), Context + '.' + Name + ' has a description.');
        end;
    end;

    local procedure AssertConfirmationCode(MessageType: Enum "Message Type ori"; CodeName: Text)
    var
        Entry: JsonToken;
        Found: Integer;
    begin
        foreach Entry in ArrayOf(ReadContract(MessageType), 'errors') do
            if TextOf(Entry.AsObject(), 'code') = CodeName then begin
                Found += 1;
                Assert.IsTrue(TextOf(Entry.AsObject(), 'nextStep').Contains('the same request again with expectedCount set to the count in expected'), ContractAssert.TypeName(MessageType) + ' ' + CodeName + ' next step.');
            end;
        Assert.AreEqual(1, Found, ContractAssert.TypeName(MessageType) + ' lists ' + CodeName + ' once.');
    end;

    local procedure AssertPageSize(MessageType: Enum "Message Type ori")
    var
        Description: Text;
    begin
        Description := TextOf(ParameterOf(MessageType, 'take'), 'description');
        Assert.IsTrue(Description.Contains('The default is 100, and 0 also gives the default.'), ContractAssert.TypeName(MessageType) + ' states the default and 0: ' + Description);
        Assert.IsTrue(Description.Contains('A value over 1000 is read as 1000'), ContractAssert.TypeName(MessageType) + ' states the maximum: ' + Description);
    end;

    local procedure AssertSortingMethod(MessageType: Enum "Message Type ori"; Expected: Text)
    var
        Description: Text;
    begin
        Description := TextOf(ParameterOf(MessageType, 'sortingMethod'), 'description');
        Assert.IsTrue(Description.EndsWith(Expected), ContractAssert.TypeName(MessageType) + ' lists the sorting methods: ' + Description);
        Assert.IsFalse(Description.Contains('for example'), ContractAssert.TypeName(MessageType) + ' names no example value: ' + Description);
    end;

    local procedure AssertDocumentSorting()
    var
        ReceiptHeader: Record "Warehouse Receipt Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
        Header: JsonObject;
        SortingMethod: JsonObject;
        ReceiptValues: Text;
        ShipmentValues: Text;
        Description: Text;
    begin
        ReceiptValues := FieldValues(Database::"Warehouse Receipt Header", ReceiptHeader.FieldNo("Sorting Method"));
        ShipmentValues := FieldValues(Database::"Warehouse Shipment Header", ShipmentHeader.FieldNo("Sorting Method"));
        Assert.IsTrue(ReceiptValues.Contains('Shelf or Bin') and ShipmentValues.Contains('Shelf or Bin'), 'The fields have named values.');
        Header := ParameterOf("Message Type ori"::"Warehouse.Document.Update", 'header');
        Assert.IsTrue(FindEntry(ArrayOf(Header, 'children'), 'sortingMethod', SortingMethod), 'header declares sortingMethod.');
        Description := TextOf(SortingMethod, 'description');
        if ReceiptValues = ShipmentValues then
            Assert.IsTrue(Description.EndsWith('One of: ' + ReceiptValues + '.'), 'The shared values are listed: ' + Description)
        else
            Assert.IsTrue(Description.EndsWith('Receipt, one of: ' + ReceiptValues + '. Shipment, one of: ' + ShipmentValues + '.'), 'The values are listed for each document: ' + Description);
    end;

    local procedure FieldValues(TableNo: Integer; FieldNo: Integer): Text
    var
        TableRef: RecordRef;
        ValueRef: FieldRef;
        Values: List of [Text];
        Index: Integer;
    begin
        TableRef.Open(TableNo, true);
        ValueRef := TableRef.Field(FieldNo);
        for Index := 1 to ValueRef.EnumValueCount() do
            Values.Add(ValueRef.GetEnumValueName(Index));
        exit(Joined(Values));
    end;

    local procedure AssertChecked(CheckedTypes: List of [Text]; TypeName: Text)
    begin
        Assert.IsTrue(CheckedTypes.Contains(TypeName), TypeName + ' refuses unknown keys, so its top-level keys were checked.');
    end;

    local procedure AssignRequest(SortingMethod: Text): Text
    begin
        exit('{"activities":[{"activityType":"Pick","activityNo":"X-NO-PICK-189"}],"sortingMethod":"' + SortingMethod + '"}');
    end;

    local procedure ReadContract(MessageType: Enum "Message Type ori") Contract: JsonObject
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), ContractAssert.TypeName(MessageType) + ' has a contract.');
    end;

    local procedure ParameterOf(MessageType: Enum "Message Type ori"; Name: Text) Entry: JsonObject
    begin
        Assert.IsTrue(FindEntry(ArrayOf(ReadContract(MessageType), 'parameters'), Name, Entry), ContractAssert.TypeName(MessageType) + ' declares ' + Name);
    end;

    local procedure HasEntry(Entries: JsonArray; Name: Text): Boolean
    var
        Entry: JsonObject;
    begin
        exit(FindEntry(Entries, Name, Entry));
    end;

    local procedure FindEntry(Entries: JsonArray; Name: Text; var Entry: JsonObject): Boolean
    var
        Token: JsonToken;
    begin
        foreach Token in Entries do
            if TextOf(Token.AsObject(), 'name') = Name then begin
                Entry := Token.AsObject();
                exit(true);
            end;
        exit(false);
    end;

    /// <summary>One request with every top-level key the help of the type lists. Each value has the declared type, because a wrong type can be refused before the key names are checked.</summary>
    local procedure AllTopLevelKeys(MessageType: Enum "Message Type ori") Request: JsonObject
    var
        Parameter: JsonToken;
        EmptyArray: JsonArray;
        EmptyObject: JsonObject;
        KeyName: Text;
    begin
        foreach Parameter in ArrayOf(ReadContract(MessageType), 'parameters') do begin
            KeyName := TextOf(Parameter.AsObject(), 'name');
            case true of
                Request.Contains(KeyName):
                    ;
                KeyName = 'expectedCount':
                    Request.Add(KeyName, 1);
                TextOf(Parameter.AsObject(), 'type') in ['integer', 'number']:
                    Request.Add(KeyName, 1);
                TextOf(Parameter.AsObject(), 'type') = 'boolean':
                    Request.Add(KeyName, false);
                TextOf(Parameter.AsObject(), 'type') = 'date':
                    Request.Add(KeyName, '2026-01-15');
                TextOf(Parameter.AsObject(), 'type') = 'array':
                    Request.Add(KeyName, EmptyArray);
                TextOf(Parameter.AsObject(), 'type') = 'object':
                    Request.Add(KeyName, EmptyObject);
                else
                    Request.Add(KeyName, 'X-182');
            end;
        end;
    end;

    /// <summary>Sends the request and returns the keys the answer refuses as unknown.</summary>
    local procedure RefusedKeys(MessageType: Enum "Message Type ori"; Request: JsonObject) Keys: List of [Text]
    var
        Answer: JsonObject;
        Problem: JsonToken;
    begin
        Answer := Send(MessageType, Format(Request));
        AddRefusedKey(Answer, Keys);
        foreach Problem in ArrayOf(Answer, 'errors') do
            AddRefusedKey(Problem.AsObject(), Keys);
    end;

    local procedure AddRefusedKey(Problem: JsonObject; var Keys: List of [Text])
    begin
        if TextOf(Problem, 'code') = 'UnknownParameter' then
            Keys.Add(TextOf(Problem, 'parameter'));
    end;

    /// <summary>One dispatch exactly as sent.</summary>
    local procedure Send(MessageType: Enum "Message Type ori"; RequestText: Text) ResponseJson: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseContentType: Text[100];
        ResponseText: Text;
    begin
        RequestContent.AddText(RequestText);
        Dispatcher.Execute(MessageType, Enum::"Message Version ori"::"1.0", '',
            'Bifrost Warehouse Tests', 'text/json', RequestContent, ResponseContent, ResponseContentType, false);
        ResponseContent.GetSubText(ResponseText, 1, ResponseContent.Length());
        Assert.IsTrue(ResponseJson.ReadFrom(ResponseText), 'The response should be JSON.');
    end;

    /// <summary>Turns the company's confirmation requirement on. Test isolation puts the old value back.</summary>
    local procedure RequireConfirmation()
    var
        SetupRef: RecordRef;
        RequireRef: FieldRef;
    begin
        // The field is internal to Foundation, so it is reached by number: 36 = Require Irreversible Confirm.
        SetupRef.Open(Database::"Setup ori");
        if SetupRef.FindFirst() then begin
            RequireRef := SetupRef.Field(36);
            Assert.AreEqual('Require Irreversible Confirm', RequireRef.Name(), 'Field 36 must still be the confirmation requirement.');
            RequireRef.Value(true);
            SetupRef.Modify(false);
        end;
        SetupRef.Close();
    end;

    local procedure ObjectOf(Entries: JsonArray; Index: Integer; KeyName: Text): JsonObject
    var
        Entry: JsonToken;
        Token: JsonToken;
    begin
        Entries.Get(Index, Entry);
        Entry.AsObject().Get(KeyName, Token);
        exit(Token.AsObject());
    end;

    local procedure Joined(Values: List of [Text]) Result: Text
    var
        Value: Text;
    begin
        foreach Value in Values do begin
            if Result <> '' then
                Result += ', ';
            Result += Value;
        end;
    end;

    local procedure ListOf(Names: Text): List of [Text]
    begin
        exit(Names.Split(','));
    end;

    local procedure TextOf(Source: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(KeyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure ArrayOf(Source: JsonObject; KeyName: Text) Result: JsonArray
    var
        Token: JsonToken;
    begin
        if not Source.Get(KeyName, Token) then
            exit;
        if Token.IsArray() then
            Result := Token.AsArray();
    end;
}
