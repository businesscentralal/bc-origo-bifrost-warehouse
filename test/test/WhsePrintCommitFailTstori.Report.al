namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;

/// <summary>Test report for #110: changes External Document No. of the printed activity, calls Commit, then raises an error (nothing may be kept).</summary>
report 97072 "Whse Print CommitFail Tst ori"
{
    Caption = 'Whse Print Test', MaxLength = 30;
    UsageCategory = None;
    DefaultRenderingLayout = TestLayout;

    dataset
    {
        dataitem(ActivityHeader; "Warehouse Activity Header")
        {
            column(No_; "No.")
            {
            }

            trigger OnAfterGetRecord()
            var
                Changed: Record "Warehouse Activity Header";
            begin
                Changed.Get(ActivityHeader.Type, ActivityHeader."No.");
                Changed."External Document No." := 'XWH110-CHANGED';
                Changed.Modify();
                Commit();
                Error('XWH110-RENDER-FAILED');
            end;
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/WhsePrintCommitFail.rdlc';
        }
    }
}
