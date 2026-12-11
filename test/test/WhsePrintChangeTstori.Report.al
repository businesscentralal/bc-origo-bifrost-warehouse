namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;

/// <summary>Test report for #110: changes External Document No. of the printed activity (nothing may be kept).</summary>
report 97069 "Whse Print Change Tst ori"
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
            end;
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/WhsePrintChange.rdlc';
        }
    }
}
