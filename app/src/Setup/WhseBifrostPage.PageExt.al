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
                Caption = 'Set up Bifrost Warehouse', Comment = 'is-IS=Setja upp Bifröst vöruhús';
                ToolTip = 'Open the setup of Bifrost Warehouse: HTTP through Bifrost Setup and user access.', Comment = 'is-IS=Opna uppsetningu Bifröst vöruhúss: HTTP í gegnum Bifröst uppsetningu og aðgang notenda.';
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
