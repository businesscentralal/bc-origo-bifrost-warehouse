namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Activity.History;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// Runs twelve warehouse message types as a user without the permission (#188, #190). Each test uses a real document,
/// compares the code, the text and the next step in 1033 and 1039, and checks that no document or line was added,
/// changed in number or removed.
/// </summary>
codeunit 97078 "Whse Denied Rights Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ReceiptHelper: Codeunit "Whse Receipt Test Helper ori";
        ShipmentHelper: Codeunit "Whse Shipment Test Helper ori";
        TestData: Codeunit "Whse Test Data ori";
        Confirmation: Codeunit "Whse Test Confirmation ori";
        Rights: Option None,ReadOnly,HeaderWrite,NoPosting,NoInvoicing;
        FullNextStepLbl: Label 'Ask an administrator to assign BIFROST Whse - Full ori.', Locked = true;
        FullNextStepIsLbl: Label 'Biddu stjórnanda um að úthluta BIFROST Whse - Full ori.', Locked = true;
        ReadNextStepLbl: Label 'Ask an administrator to assign BIFROST Whse - Read ori.', Locked = true;
        ReadNextStepIsLbl: Label 'Biddu stjórnanda um að úthluta BIFROST Whse - Read ori.', Locked = true;
        PostingDeniedLbl: Label 'Posting denied: missing ''BIFROST %1 ori'' permission set.', Locked = true;
        PostingDeniedIsLbl: Label 'Bókun hafnað: vantar ''BIFROST %1 ori'' heimildasett.', Locked = true;
        GateNextStepLbl: Label 'Ask an administrator to assign the BIFROST %1 ori permission set.', Locked = true;
        GateNextStepIsLbl: Label 'Biddu stjórnanda um að úthluta heimildasettinu BIFROST %1 ori.', Locked = true;

    /// <summary>Warehouse.Pick.Create refuses a user who has no rights to the warehouse tables and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PickCreate_WithoutRights_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to create a warehouse pick.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsatínslu.', Locked = true;
    begin
        Subject := ArrangeShipment(true);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Pick.Create", Subject, RequestText, Rights::None, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Pick.Create refuses a user who may only read and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PickCreate_WithReadOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to create a warehouse pick.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsatínslu.', Locked = true;
    begin
        Subject := ArrangeShipment(true);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Pick.Create", Subject, RequestText, Rights::ReadOnly, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Pick.Create refuses a user who may only read, also through the dispatcher, and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PickCreate_ThroughDispatcher_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to create a warehouse pick.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsatínslu.', Locked = true;
    begin
        Subject := ArrangeShipment(true);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Pick.Create", Subject, RequestText, Rights::ReadOnly, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, true);
    end;

    /// <summary>Warehouse.Pick.Create refuses a user who may write the header but not the lines and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PickCreate_WithHeaderWriteOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to create a warehouse pick.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsatínslu.', Locked = true;
    begin
        Subject := ArrangeShipment(true);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Pick.Create", Subject, RequestText, Rights::HeaderWrite, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Putaway.Create refuses a user who has no rights to the warehouse tables and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PutawayCreate_WithoutRights_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to create a warehouse put-away.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsafrágang.', Locked = true;
    begin
        Subject := ArrangePostedReceipt();
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Putaway.Create", Subject, RequestText, Rights::None, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Putaway.Create refuses a user who may only read and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PutawayCreate_WithReadOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to create a warehouse put-away.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsafrágang.', Locked = true;
    begin
        Subject := ArrangePostedReceipt();
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Putaway.Create", Subject, RequestText, Rights::ReadOnly, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Putaway.Create refuses a user who may write the header but not the lines and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PutawayCreate_WithHeaderWriteOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to create a warehouse put-away.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsafrágang.', Locked = true;
    begin
        Subject := ArrangePostedReceipt();
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Putaway.Create", Subject, RequestText, Rights::HeaderWrite, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Receipt.Create refuses a user who has no rights to the warehouse tables and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ReceiptCreate_WithoutRights_ReturnsPermissionDenied()
    var
        RequestText: Text;
        DeniedLbl: Label 'You do not have permission to create a warehouse receipt.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsamóttöku.', Locked = true;
    begin
        RequestText := ArrangePurchaseOrder();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Receipt.Create", '', RequestText, Rights::None, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Receipt.Create refuses a user who may only read and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ReceiptCreate_WithReadOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        DeniedLbl: Label 'You do not have permission to create a warehouse receipt.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsamóttöku.', Locked = true;
    begin
        RequestText := ArrangePurchaseOrder();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Receipt.Create", '', RequestText, Rights::ReadOnly, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Receipt.Create refuses a user who may write the header but not the lines and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ReceiptCreate_WithHeaderWriteOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        DeniedLbl: Label 'You do not have permission to create a warehouse receipt.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsamóttöku.', Locked = true;
    begin
        RequestText := ArrangePurchaseOrder();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Receipt.Create", '', RequestText, Rights::HeaderWrite, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Shipment.Create refuses a user who has no rights to the warehouse tables and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentCreate_WithoutRights_ReturnsPermissionDenied()
    var
        RequestText: Text;
        DeniedLbl: Label 'You do not have permission to create a warehouse shipment.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsaafhendingu.', Locked = true;
    begin
        RequestText := ArrangeSalesOrder();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.Create", '', RequestText, Rights::None, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Shipment.Create refuses a user who may only read and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentCreate_WithReadOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        DeniedLbl: Label 'You do not have permission to create a warehouse shipment.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsaafhendingu.', Locked = true;
    begin
        RequestText := ArrangeSalesOrder();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.Create", '', RequestText, Rights::ReadOnly, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Shipment.Create refuses a user who may write the header but not the lines and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentCreate_WithHeaderWriteOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        DeniedLbl: Label 'You do not have permission to create a warehouse shipment.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að stofna vöruhúsaafhendingu.', Locked = true;
    begin
        RequestText := ArrangeSalesOrder();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.Create", '', RequestText, Rights::HeaderWrite, false, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Receipt.PreviewPost refuses a user who has no rights to the warehouse tables and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ReceiptPreviewPost_WithoutRights_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to preview the posting of a warehouse receipt. The preview runs the posting and rolls it back, so it needs write permission on the receipt header and lines.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að forskoða bókun vöruhúsamóttöku. Forskoðunin keyrir bókunina og afturkallar hana, svo hún krefst skrifheimildar á haus og línur móttökunnar.', Locked = true;
    begin
        Subject := ArrangeReceipt();
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Receipt.PreviewPost", Subject, RequestText, Rights::None, true, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Receipt.PreviewPost refuses a user who may only read and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ReceiptPreviewPost_WithReadOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to preview the posting of a warehouse receipt. The preview runs the posting and rolls it back, so it needs write permission on the receipt header and lines.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að forskoða bókun vöruhúsamóttöku. Forskoðunin keyrir bókunina og afturkallar hana, svo hún krefst skrifheimildar á haus og línur móttökunnar.', Locked = true;
    begin
        Subject := ArrangeReceipt();
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Receipt.PreviewPost", Subject, RequestText, Rights::ReadOnly, true, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Receipt.PreviewPost refuses a user who may write the header but not the lines and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ReceiptPreviewPost_WithHeaderWriteOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to preview the posting of a warehouse receipt. The preview runs the posting and rolls it back, so it needs write permission on the receipt header and lines.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að forskoða bókun vöruhúsamóttöku. Forskoðunin keyrir bókunina og afturkallar hana, svo hún krefst skrifheimildar á haus og línur móttökunnar.', Locked = true;
    begin
        Subject := ArrangeReceipt();
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Receipt.PreviewPost", Subject, RequestText, Rights::HeaderWrite, true, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Shipment.PreviewPost refuses a user who has no rights to the warehouse tables and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentPreviewPost_WithoutRights_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to preview the posting of a warehouse shipment. The preview runs the posting and rolls it back, so it needs write permission on the shipment header and lines.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að forskoða bókun vöruhúsaafhendingar. Forskoðunin keyrir bókunina og afturkallar hana, svo hún krefst skrifheimildar á haus og línur afhendingarinnar.', Locked = true;
    begin
        Subject := ArrangeShipment(false);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", Subject, RequestText, Rights::None, true, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Shipment.PreviewPost refuses a user who may only read and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentPreviewPost_WithReadOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to preview the posting of a warehouse shipment. The preview runs the posting and rolls it back, so it needs write permission on the shipment header and lines.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að forskoða bókun vöruhúsaafhendingar. Forskoðunin keyrir bókunina og afturkallar hana, svo hún krefst skrifheimildar á haus og línur afhendingarinnar.', Locked = true;
    begin
        Subject := ArrangeShipment(false);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", Subject, RequestText, Rights::ReadOnly, true, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Shipment.PreviewPost refuses a user who may only read, also through the dispatcher, and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentPreviewPost_ThroughDispatcher_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to preview the posting of a warehouse shipment. The preview runs the posting and rolls it back, so it needs write permission on the shipment header and lines.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að forskoða bókun vöruhúsaafhendingar. Forskoðunin keyrir bókunina og afturkallar hana, svo hún krefst skrifheimildar á haus og línur afhendingarinnar.', Locked = true;
    begin
        Subject := ArrangeShipment(false);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", Subject, RequestText, Rights::ReadOnly, true, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, true);
    end;

    /// <summary>Warehouse.Shipment.PreviewPost refuses a user who may write the header but not the lines and changes nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentPreviewPost_WithHeaderWriteOnly_ReturnsPermissionDenied()
    var
        RequestText: Text;
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to preview the posting of a warehouse shipment. The preview runs the posting and rolls it back, so it needs write permission on the shipment header and lines.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að forskoða bókun vöruhúsaafhendingar. Forskoðunin keyrir bókunina og afturkallar hana, svo hún krefst skrifheimildar á haus og línur afhendingarinnar.', Locked = true;
    begin
        Subject := ArrangeShipment(false);
        RequestText := '{}';
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", Subject, RequestText, Rights::HeaderWrite, true, DeniedLbl, DeniedIsLbl, FullNextStepLbl, FullNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Activity.Get refuses a user who has no rights to the warehouse tables and shows no records.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ActivityGet_WithoutRights_ReturnsPermissionDenied()
    var
        Subject: Code[20];
        DeniedLbl: Label 'You do not have permission to read warehouse activities.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að lesa vöruhúsaaðgerðir.', Locked = true;
    begin
        Subject := ArrangeActivity();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Activity.Get", Subject, '{}', Rights::None, false, DeniedLbl, DeniedIsLbl, ReadNextStepLbl, ReadNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.Activity.Get still answers a user who may only read.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ActivityGet_WithReadOnly_ReturnsRecords()
    var
        ResponseJson: JsonObject;
        Subject: Code[20];
    begin
        Subject := ArrangeActivity();
        LowerRights(Rights::ReadOnly);
        Confirmation.RunMessageInLanguage(Enum::"Message Type ori"::"Warehouse.Activity.Get", Subject, '{}', ResponseJson, 1033);
        RestoreRights();
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreNotEqual('0', TextValue(ResponseJson, 'noOfRecords'), 'A reader must see the seeded record.');
    end;

    /// <summary>Warehouse.BinContent.Get refuses a user who has no rights to the warehouse tables and shows no records.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure BinContentGet_WithoutRights_ReturnsPermissionDenied()
    var
        DeniedLbl: Label 'You do not have permission to read bin contents.', Locked = true;
        DeniedIsLbl: Label 'Þú hefur ekki heimild til að lesa hólfainnihald.', Locked = true;
    begin
        ArrangeBinContent();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.BinContent.Get", '', '{}', Rights::None, false, DeniedLbl, DeniedIsLbl, ReadNextStepLbl, ReadNextStepIsLbl, false);
    end;

    /// <summary>Warehouse.BinContent.Get still answers a user who may only read.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure BinContentGet_WithReadOnly_ReturnsRecords()
    var
        ResponseJson: JsonObject;
    begin
        ArrangeBinContent();
        LowerRights(Rights::ReadOnly);
        Confirmation.RunMessageInLanguage(Enum::"Message Type ori"::"Warehouse.BinContent.Get", '', '{}', ResponseJson, 1033);
        RestoreRights();
        Assert.AreEqual('Success', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreNotEqual('0', TextValue(ResponseJson, 'noOfRecords'), 'A reader must see the seeded record.');
    end;

    /// <summary>Warehouse.Receipt.Post refuses a user without BIFROST WhsePost ori, names that set and posts nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ReceiptPost_WithoutWhsePost_ReturnsPermissionDenied()
    var
        Subject: Code[20];
    begin
        Subject := ArrangeReceipt();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Receipt.Post", Subject, '{}', Rights::NoPosting, false, GateText(PostingDeniedLbl, 'WhsePost'), GateText(PostingDeniedIsLbl, 'WhsePost'), GateText(GateNextStepLbl, 'WhsePost'), GateText(GateNextStepIsLbl, 'WhsePost'), true);
    end;

    /// <summary>Warehouse.Shipment.Post refuses a user without BIFROST WhsePost ori, names that set and posts nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentPost_WithoutWhsePost_ReturnsPermissionDenied()
    var
        Subject: Code[20];
    begin
        Subject := ArrangeShipment(false);
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.Post", Subject, '{}', Rights::NoPosting, false, GateText(PostingDeniedLbl, 'WhsePost'), GateText(PostingDeniedIsLbl, 'WhsePost'), GateText(GateNextStepLbl, 'WhsePost'), GateText(GateNextStepIsLbl, 'WhsePost'), true);
    end;

    /// <summary>Warehouse.Pick.Register refuses a user without BIFROST WhsePost ori, names that set and posts nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PickRegister_WithoutWhsePost_ReturnsPermissionDenied()
    var
        Subject: Code[20];
    begin
        Subject := ArrangePick();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Pick.Register", Subject, '{}', Rights::NoPosting, false, GateText(PostingDeniedLbl, 'WhsePost'), GateText(PostingDeniedIsLbl, 'WhsePost'), GateText(GateNextStepLbl, 'WhsePost'), GateText(GateNextStepIsLbl, 'WhsePost'), true);
    end;

    /// <summary>Warehouse.Putaway.Register refuses a user without BIFROST WhsePost ori, names that set and posts nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PutawayRegister_WithoutWhsePost_ReturnsPermissionDenied()
    var
        Subject: Code[20];
    begin
        Subject := ArrangePutaway();
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Putaway.Register", Subject, '{}', Rights::NoPosting, false, GateText(PostingDeniedLbl, 'WhsePost'), GateText(PostingDeniedIsLbl, 'WhsePost'), GateText(GateNextStepLbl, 'WhsePost'), GateText(GateNextStepIsLbl, 'WhsePost'), true);
    end;

    /// <summary>Warehouse.Shipment.Post with invoice true refuses a user without BIFROST WhseInv ori, names that set and posts nothing.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure ShipmentPostInvoice_WithoutWhseInv_ReturnsPermissionDenied()
    var
        Subject: Code[20];
    begin
        Subject := ArrangeShipment(false);
        AssertRefusedAndUnchanged(Enum::"Message Type ori"::"Warehouse.Shipment.Post", Subject, '{"invoice":true}', Rights::NoInvoicing, true, GateText(PostingDeniedLbl, 'WhseInv'), GateText(PostingDeniedIsLbl, 'WhseInv'), GateText(GateNextStepLbl, 'WhseInv'), GateText(GateNextStepIsLbl, 'WhseInv'), true);
    end;

    /// <summary>Warehouse.Putaway.Create needs write access to the put-away only, not to the posted receipt it reads.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure PutawayCreate_ActivityWriteOnly_IsEnabled()
    var
        PostedWhseReceiptHeader: Record "Posted Whse. Receipt Header";
        MessageTypeInterface: Interface "Msg Interface ori";
        Enabled: Boolean;
        CanWritePostedReceipt: Boolean;
    begin
        LowerRights(Rights::NoPosting);
        CanWritePostedReceipt := PostedWhseReceiptHeader.WritePermission();
        MessageTypeInterface := Enum::"Message Type ori"::"Warehouse.Putaway.Create";
        Enabled := MessageTypeInterface.IsEnabled();
        RestoreRights();
        Assert.IsFalse(CanWritePostedReceipt, 'The test user must not have write access to posted receipts.');
        Assert.IsTrue(Enabled, 'Write access to warehouse activities is enough to create a put-away.');
    end;

    /// <summary>The help of the eight types lists the refusal with its English next step, in an English and an Icelandic session.</summary>
    [Test]
    procedure Help_ListsPermissionDenied()
    begin
        AssertHelp(Enum::"Message Type ori"::"Warehouse.Activity.Get", ReadNextStepLbl);
        AssertHelp(Enum::"Message Type ori"::"Warehouse.BinContent.Get", ReadNextStepLbl);
        AssertHelp(Enum::"Message Type ori"::"Warehouse.Pick.Create", FullNextStepLbl);
        AssertHelp(Enum::"Message Type ori"::"Warehouse.Putaway.Create", FullNextStepLbl);
        AssertHelp(Enum::"Message Type ori"::"Warehouse.Receipt.Create", FullNextStepLbl);
        AssertHelp(Enum::"Message Type ori"::"Warehouse.Shipment.Create", FullNextStepLbl);
        AssertHelp(Enum::"Message Type ori"::"Warehouse.Receipt.PreviewPost", FullNextStepLbl);
        AssertHelp(Enum::"Message Type ori"::"Warehouse.Shipment.PreviewPost", FullNextStepLbl);
    end;

    local procedure AssertHelp(MessageType: Enum "Message Type ori"; ExpectedNextStep: Text)
    var
        OriginalLanguage: Integer;
        LanguageId: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach LanguageId in Languages() do begin
            GlobalLanguage(LanguageId);
            AssertHelpEntry(MessageType, ExpectedNextStep);
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    local procedure AssertHelpEntry(MessageType: Enum "Message Type ori"; ExpectedNextStep: Text)
    var
        Contract: Interface "Msg Contract ori";
        Errors: JsonArray;
        Entry: JsonToken;
        Entries: Integer;
    begin
        Contract := MessageType;
        Assert.IsTrue(Contract.GetErrors(Errors), 'The help must declare errors.');
        foreach Entry in Errors do
            if (TextValue(Entry.AsObject(), 'code') = 'PermissionDenied') and (TextValue(Entry.AsObject(), 'nextStep') = ExpectedNextStep) then
                Entries += 1;
        Assert.AreEqual(1, Entries, Format(MessageType) + ' lists PermissionDenied with this next step once: ' + ExpectedNextStep);
    end;

    local procedure AssertRefusedAndUnchanged(MessageType: Enum "Message Type ori"; Subject: Code[20]; RequestText: Text; UserRights: Option; ExpectedEnabled: Boolean; ExpectedError: Text; ExpectedErrorIs: Text; ExpectedNextStep: Text; ExpectedNextStepIs: Text; ThroughDispatcher: Boolean)
    var
        MessageTypeInterface: Interface "Msg Interface ori";
        CountsBefore: Text;
        EnglishJson: JsonObject;
        IcelandicJson: JsonObject;
        Enabled: Boolean;
        OriginalLanguage: Integer;
    begin
        CountsBefore := DocumentCounts();
        OriginalLanguage := GlobalLanguage();
        LowerRights(UserRights);
        MessageTypeInterface := MessageType;
        Enabled := MessageTypeInterface.IsEnabled();
        if ThroughDispatcher then begin
            Confirmation.RunMessageInLanguage(MessageType, Subject, RequestText, EnglishJson, 1033);
            Confirmation.RunMessageInLanguage(MessageType, Subject, RequestText, IcelandicJson, 1039);
        end else begin
            GlobalLanguage(1033);
            EnglishJson := Execute(MessageType, Subject, RequestText);
            GlobalLanguage(1039);
            IcelandicJson := Execute(MessageType, Subject, RequestText);
        end;
        GlobalLanguage(OriginalLanguage);
        RestoreRights();

        Assert.AreEqual(ExpectedEnabled, Enabled, 'IsEnabled');
        AssertDenied(EnglishJson, ExpectedError, ExpectedNextStep);
        AssertDenied(IcelandicJson, ExpectedErrorIs, ExpectedNextStepIs);
        Assert.AreEqual(CountsBefore, DocumentCounts(), 'A refused call must not add or remove documents or lines.');
    end;

    local procedure AssertDenied(ResponseJson: JsonObject; ExpectedError: Text; ExpectedNextStep: Text)
    begin
        Assert.AreEqual('Error', TextValue(ResponseJson, 'status'), ResponseText(ResponseJson));
        Assert.AreEqual('PermissionDenied', TextValue(ResponseJson, 'code'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedError, TextValue(ResponseJson, 'error'), ResponseText(ResponseJson));
        Assert.AreEqual(ExpectedNextStep, TextValue(ResponseJson, 'nextStep'), ResponseText(ResponseJson));
        Assert.IsFalse(ResponseJson.Contains('result'), 'A refusal must not show records.');
        Assert.IsFalse(ResponseJson.Contains('noOfRecords'), 'A refusal must not show the number of records.');
    end;

    local procedure Execute(MessageType: Enum "Message Type ori"; Subject: Code[20]; RequestText: Text): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        MessageTypeInterface: Interface "Msg Interface ori";
        RequestJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Version := "Message Version ori"::"1.0";
        TempArgument.Subject := Subject;
        TempArgument.Insert(true);
        RequestJson.ReadFrom(RequestText);
        TempArgument.SetRequestJson(RequestJson);
        MessageTypeInterface := MessageType;
        MessageTypeInterface.ExecuteBifrostTask(TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure LowerRights(UserRights: Option)
    begin
        case UserRights of
            Rights::None:
                begin
                    LibraryLowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
                    LibraryLowerPermissions.AddPermissionSet('Whse NoRead Test ori');
                end;
            Rights::ReadOnly:
                begin
                    LibraryLowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
                    LibraryLowerPermissions.AddPermissionSet('Whse DocRead Tst ori');
                end;
            Rights::HeaderWrite:
                begin
                    LibraryLowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Read ori');
                    LibraryLowerPermissions.AddPermissionSet('Whse DocRead Tst ori');
                    LibraryLowerPermissions.AddPermissionSet('Whse HdrWr Tst ori');
                end;
            else begin
                LibraryLowerPermissions.PushPermissionSetWithoutDefaults('BIFROST Full ori');
                LibraryLowerPermissions.AddPermissionSet('Whse Gate Test ori');
                if UserRights = Rights::NoInvoicing then
                    LibraryLowerPermissions.AddPermissionSet('BIFROST WhsePost ori');
            end;
        end;
    end;

    local procedure RestoreRights()
    begin
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('SUPER');
    end;

    local procedure DocumentCounts(): Text
    var
        ActivityHeader: Record "Warehouse Activity Header";
        ActivityLine: Record "Warehouse Activity Line";
        PostedReceiptHeader: Record "Posted Whse. Receipt Header";
        PostedReceiptLine: Record "Posted Whse. Receipt Line";
        PostedShipmentHeader: Record "Posted Whse. Shipment Header";
        PostedShipmentLine: Record "Posted Whse. Shipment Line";
        ReceiptHeader: Record "Warehouse Receipt Header";
        ReceiptLine: Record "Warehouse Receipt Line";
        RegisteredHeader: Record "Registered Whse. Activity Hdr.";
        RegisteredLine: Record "Registered Whse. Activity Line";
        ShipmentHeader: Record "Warehouse Shipment Header";
        ShipmentLine: Record "Warehouse Shipment Line";
        CountsTok: Label 'activities %1/%2, receipts %3/%4, shipments %5/%6', Locked = true;
        PostedCountsTok: Label ', registered %1/%2, posted receipts %3/%4, posted shipments %5/%6', Locked = true;
    begin
        exit(
            StrSubstNo(CountsTok, ActivityHeader.Count(), ActivityLine.Count(), ReceiptHeader.Count(), ReceiptLine.Count(), ShipmentHeader.Count(), ShipmentLine.Count()) +
            StrSubstNo(PostedCountsTok, RegisteredHeader.Count(), RegisteredLine.Count(), PostedReceiptHeader.Count(), PostedReceiptLine.Count(), PostedShipmentHeader.Count(), PostedShipmentLine.Count()));
    end;

    local procedure ArrangePurchaseOrder(): Text
    var
        Item: Record Item;
        Location: Record Location;
        PurchaseHeader: Record "Purchase Header";
    begin
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        exit(SourceRequest('PurchaseOrder', PurchaseHeader."No."));
    end;

    local procedure ArrangeSalesOrder(): Text
    var
        Item: Record Item;
        Location: Record Location;
        SalesHeader: Record "Sales Header";
    begin
        ShipmentHelper.SetupLocationAndItem(Location, Item, 100);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        exit(SourceRequest('SalesOrder', SalesHeader."No."));
    end;

    local procedure SourceRequest(SourceType: Text; SourceNo: Code[20]) RequestText: Text
    var
        RequestJson: JsonObject;
        SourceJson: JsonObject;
        SourcesArray: JsonArray;
    begin
        SourceJson.Add('sourceType', SourceType);
        SourceJson.Add('documentNo', SourceNo);
        SourcesArray.Add(SourceJson);
        RequestJson.Add('sourceDocuments', SourcesArray);
        RequestJson.WriteTo(RequestText);
    end;

    local procedure ArrangeReceipt(): Code[20]
    var
        Item: Record Item;
        Location: Record Location;
        PurchaseHeader: Record "Purchase Header";
        ReceiptHeader: Record "Warehouse Receipt Header";
    begin
        ReceiptHelper.SetupLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(ReceiptHeader, PurchaseHeader);
        exit(ReceiptHeader."No.");
    end;

    local procedure ArrangePostedReceipt(): Code[20]
    var
        Item: Record Item;
        Location: Record Location;
        PostedReceiptHeader: Record "Posted Whse. Receipt Header";
        PurchaseHeader: Record "Purchase Header";
        ReceiptHeader: Record "Warehouse Receipt Header";
    begin
        ReceiptHelper.SetupReceivePutawayLocationAndItem(Location, Item, 0);
        ReceiptHelper.CreateReleasedPurchaseOrder(PurchaseHeader, Item."No.", Location.Code, 5);
        ReceiptHelper.CreateWhseReceiptFromPurchaseOrder(ReceiptHeader, PurchaseHeader);
        ReceiptHelper.PostWhseReceipt(ReceiptHeader, PostedReceiptHeader);
        exit(PostedReceiptHeader."No.");
    end;

    local procedure ArrangeShipment(RequirePick: Boolean): Code[20]
    var
        Item: Record Item;
        Location: Record Location;
        SalesHeader: Record "Sales Header";
        ShipmentHeader: Record "Warehouse Shipment Header";
    begin
        if RequirePick then
            ShipmentHelper.SetupPickLocationAndItem(Location, Item, 100)
        else
            ShipmentHelper.SetupLocationAndItem(Location, Item, 100);
        ShipmentHelper.CreateReleasedSalesOrder(SalesHeader, Item."No.", Location.Code, 5);
        ShipmentHelper.CreateWhseShipmentFromSalesOrder(ShipmentHeader, SalesHeader);
        exit(ShipmentHeader."No.");
    end;

    local procedure ArrangePick(): Code[20]
    begin
        exit(SeedActivity(Enum::"Warehouse Activity Type"::Pick, 'DENIED190-PICK'));
    end;

    local procedure ArrangePutaway(): Code[20]
    begin
        exit(SeedActivity(Enum::"Warehouse Activity Type"::"Put-away", 'DENIED190-PUT'));
    end;

    local procedure ArrangeActivity(): Code[20]
    begin
        exit(SeedActivity(Enum::"Warehouse Activity Type"::Pick, 'DENIED190-READ'));
    end;

    local procedure SeedActivity(ActivityType: Enum "Warehouse Activity Type"; ActivityNo: Code[20]): Code[20]
    var
        ActivityHeader: Record "Warehouse Activity Header";
    begin
        if not ActivityHeader.Get(ActivityType, ActivityNo) then
            TestData.CreateActivity(ActivityType, ActivityNo, '', '', '');
        exit(ActivityNo);
    end;

    local procedure ArrangeBinContent()
    var
        BinContent: Record "Bin Content";
    begin
        if not BinContent.Get('DENIED190', 'DENIED190', 'DENIED190', '', '') then
            TestData.CreateBinContent('DENIED190', 'DENIED190', 'DENIED190', '', '');
    end;

    local procedure GateText(TextTemplate: Text; SetName: Text): Text
    begin
        exit(StrSubstNo(TextTemplate, SetName));
    end;

    local procedure Languages() LanguageIds: List of [Integer]
    begin
        LanguageIds.Add(1033);
        LanguageIds.Add(1039);
    end;

    local procedure TextValue(Source: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if Source.Get(KeyName, Token) then
            if Token.IsValue() then
                exit(Token.AsValue().AsText());
        exit('');
    end;

    local procedure ResponseText(ResponseJson: JsonObject) Result: Text
    begin
        ResponseJson.WriteTo(Result);
    end;
}
