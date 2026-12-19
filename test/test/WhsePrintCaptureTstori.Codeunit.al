namespace Origo.Bifrost.Warehouse.Test;

using Origo.Bifrost.Warehouse;
using System.Text;
using System.Utilities;

/// <summary>Observer for #170: copies the PDF of each Warehouse.Document.Print invocation just before it is staged or encoded inline.</summary>
codeunit 97077 "Whse Print Capture Tst ori"
{
    EventSubscriberInstance = Manual;

    var
        CapturedPdf: Codeunit "Temp Blob";
        CaptureCount: Integer;
        CapturedStaged: Boolean;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse Document Print Impl ori", 'OnBeforeOutputPdf', '', false, false)]
    local procedure CaptureOnBeforeOutputPdf(Pdf: Codeunit "Temp Blob"; Staged: Boolean)
    var
        Source: InStream;
        Target: OutStream;
    begin
        CaptureCount += 1;
        CapturedStaged := Staged;
        Clear(CapturedPdf);
        Pdf.CreateInStream(Source);
        CapturedPdf.CreateOutStream(Target);
        CopyStream(Target, Source);
    end;

    /// <summary>Forgets earlier captures.</summary>
    procedure Reset()
    begin
        Clear(CapturedPdf);
        CaptureCount := 0;
        CapturedStaged := false;
    end;

    /// <summary>Returns how many PDFs were captured.</summary>
    procedure Count(): Integer
    begin
        exit(CaptureCount);
    end;

    /// <summary>Returns whether the last captured PDF was about to be staged.</summary>
    procedure WasStaged(): Boolean
    begin
        exit(CapturedStaged);
    end;

    /// <summary>Returns the captured byte length.</summary>
    procedure Length(): Integer
    begin
        exit(CapturedPdf.Length());
    end;

    /// <summary>True when every byte of the captured PDF equals the given blob (same length, same bytes through EOF).</summary>
    procedure EqualsBlob(var Other: Codeunit "Temp Blob"): Boolean
    var
        Base64Convert: Codeunit "Base64 Convert";
        MineStream: InStream;
        OtherStream: InStream;
    begin
        if CapturedPdf.Length() <> Other.Length() then
            exit(false);
        CapturedPdf.CreateInStream(MineStream);
        Other.CreateInStream(OtherStream);
        exit(Base64Convert.ToBase64(MineStream) = Base64Convert.ToBase64(OtherStream));
    end;

    /// <summary>True when the captured PDF equals the decoded base64 text.</summary>
    procedure EqualsBase64(Encoded: Text): Boolean
    var
        Base64Convert: Codeunit "Base64 Convert";
        MineStream: InStream;
    begin
        CapturedPdf.CreateInStream(MineStream);
        exit(Base64Convert.ToBase64(MineStream) = Encoded);
    end;
}
