namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;

/// <summary>Control report for #158: raises an error without writing anything.</summary>
report 97073 "Whse Print Error Tst ori"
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
            begin
                Error('XWH158-NO-WRITE');
            end;
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/WhsePrintError.rdlc';
        }
    }
}
