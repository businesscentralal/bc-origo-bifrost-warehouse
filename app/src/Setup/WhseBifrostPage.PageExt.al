namespace Origo.Bifrost.Warehouse;

using Origo.Bifrost;

/// <summary>Adds the Warehouse setup to Related on the Bifröst page, right after Bifrost Setup (#131).</summary>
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
    }
}
