namespace Origo.Bifrost.Warehouse;

using Microsoft.Warehouse.Activity;
using System.EMail;
using System.Utilities;

/// <summary>
/// Renders one warehouse document as PDF for Warehouse.Document.Print and always rolls the database back.
/// The render runs inside Codeunit.Run; every Commit made while it runs (the report, Whse.-Printed, a subscriber)
/// is ignored, and the run ends with a deliberate error, so no change the report made is kept.
/// </summary>
codeunit 10078396 "Whse Print Render ori"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        PdfBlob: Codeunit "Temp Blob";
        ReportIdValue: Integer;
        TableNoValue: Integer;
        DocumentIdValue: Guid;
        Rendered: Boolean;
        RollbackErr: Label 'The print render is always rolled back.', Comment = 'is-IS=Prentunin er alltaf dregin til baka.';

    trigger OnRun()
    begin
        RenderPdf();
        Rendered := true;
        Error(RollbackErr);
    end;

    /// <summary>Sets what the next Run renders.</summary>
    /// <param name="ReportId">The report to render.</param>
    /// <param name="TableNo">The table of the document.</param>
    /// <param name="DocumentId">SystemId of the document.</param>
    internal procedure Setup(ReportId: Integer; TableNo: Integer; DocumentId: Guid)
    begin
        ReportIdValue := ReportId;
        TableNoValue := TableNo;
        DocumentIdValue := DocumentId;
        Rendered := false;
        Clear(PdfBlob);
    end;

    /// <summary>Returns whether the report produced a PDF before the rollback error.</summary>
    /// <returns>True when a non-empty PDF was captured.</returns>
    internal procedure HasPdf(): Boolean
    begin
        exit(Rendered and PdfBlob.HasValue());
    end;

    /// <summary>Returns the rendered PDF.</summary>
    /// <param name="Pdf">Receives the PDF.</param>
    internal procedure GetPdf(var Pdf: Codeunit "Temp Blob")
    begin
        Pdf := PdfBlob;
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    local procedure RenderPdf()
    var
        RecordReference: RecordRef;
        PdfStream: OutStream;
    begin
        RecordReference.Open(TableNoValue);
        RecordReference.ReadIsolation := IsolationLevel::ReadCommitted;
        if not RecordReference.GetBySystemId(DocumentIdValue) then
            Error(RollbackErr);
        RecordReference.SetRecFilter();
        PdfBlob.CreateOutStream(PdfStream);
        Report.SaveAs(ReportIdValue, '', ReportFormat::Pdf, PdfStream, RecordReference);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse.-Printed", 'OnBeforeOnRun', '', false, false)]
    local procedure SuppressPrintedCommit(var WarehouseActivityHeader: Record "Warehouse Activity Header"; var SuppressCommit: Boolean)
    begin
        SuppressCommit := true;
    end;

    /// <summary>
    /// The pick, put-away and movement reports skip Whse.-Printed while an e-mail body is being produced. Answering yes
    /// during our own render means no print count is written, so the caller needs no write access on the activity (#158).
    /// Manual binding keeps this to the render; Business Central's own printing counts as before.
    /// </summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Mail Management", 'OnSetIsHandlingGetEmailBodyCustomer', '', false, false)]
    local procedure SkipPrintCount(var Result: Boolean)
    begin
        Result := Result;
    end;
}
