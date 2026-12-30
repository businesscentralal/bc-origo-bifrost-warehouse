namespace Origo.Bifrost.Warehouse;

using Origo.Bifrost;

/// <summary>Adds Warehouse setup under Setup on the Bifröst menu bar, preserving the existing action (#165).</summary>
pageextension 10078470 "Whse Bifrost Page ori" extends "Bifrost ori"
{
    actions
    {
        addafter(BifrostSetup)
        {
            action(WhseSetupWizard)
            {
                ApplicationArea = All;
                Caption = 'Warehouse Setup', Comment = 'is-IS=Uppsetning vöruhúss';
                ToolTip = 'Open the setup guide of Bifrost Warehouse: Warehouse operations and user access.', Comment = 'is-IS=Opna uppsetningarleiðsögn Bifröst vöruhúss: vöruhúsaaðgerðir og aðgang notenda.';
                Image = Setup;
                RunObject = page "Whse Setup Wizard ori";
            }
        }
        addlast(Category_Setup)
        {
            actionref(WhseSetupWizard_Promoted; WhseSetupWizard)
            {
            }
        }
    }
}
