namespace Origo.Bifrost.Warehouse;

using Origo.Bifrost;
using System.Security.AccessControl;
using System.Security.User;

/// <summary>Explains Warehouse operations, that no outbound HTTP is needed, and the permissions administrators assign.</summary>
page 10078385 "Whse Setup Wizard ori"
{
    PageType = NavigatePage;
    Extensible = false;
    ApplicationArea = All;
    InsertAllowed = false;
    DeleteAllowed = false;
    ContextSensitiveHelpPage = 'warehouse-setup-wizard';
    Caption = 'Set up Bifrost Warehouse', Comment = 'is-IS=Setja upp Bifröst vöruhús';

    layout
    {
        area(Content)
        {
            group(Welcome)
            {
                Visible = CurrentStep = 1;
                Caption = 'Welcome to Bifrost Warehouse', Comment = 'is-IS=Velkomin í Bifröst vöruhús';
                InstructionalText = 'Warehouse adds bin content and open warehouse activities, receipts and shipments from creation through preview to posting, and picks and put-aways from creation to registering, in the Warehouse domain.', Comment = 'is-IS=Vöruhús bætir við hólfainnihaldi og opnum vöruhúsaaðgerðum, móttökum og afhendingum frá stofnun, í gegnum forskoðun, til bókunar og tínslum og frágangi frá stofnun til skráningar á sviðinu Warehouse.';
                group(AssistantAccess)
                {
                    ShowCaption = false;
                    InstructionalText = 'AI assistants and other systems reach these operations through Bifrost, as the signed-in user and within their permissions. Installed operations are listed on the Bifrost Message Types page.', Comment = 'is-IS=Gervigreindaraðstoð og önnur kerfi nálgast þessar aðgerðir í gegnum Bifröst í nafni innskráðs notanda og innan heimilda hans. Uppsettar aðgerðir eru skráðar á síðunni Skilaboðategundir Bifröst.';
                }
            }
            group(Http)
            {
                Visible = CurrentStep = 2;
                Caption = 'Outbound HTTP not needed', Comment = 'is-IS=HTTP út á við er óþarft';
                InstructionalText = 'Bifrost Warehouse makes no outbound HTTP calls of its own, so Allow HttpClient Requests does not have to be enabled for it.', Comment = 'is-IS=Bifröst vöruhús sendir engar eigin HTTP-beiðnir út á við, svo ekki þarf að virkja Leyfa HttpClient-beiðnir fyrir það.';
            }
            group(Access)
            {
                Visible = CurrentStep = 3;
                Caption = 'User access', Comment = 'is-IS=Aðgangur notenda';
                InstructionalText = 'Users also need the Foundation Bifrost permission sets, and Business Central permissions for the warehouse tables they work with. Assign sets to users directly or through a Microsoft Entra security group. This wizard does not assign permissions.', Comment = 'is-IS=Notendur þurfa einnig Bifröst-heimildasamstæður grunnkerfisins og Business Central heimildir að þeim vöruhúsatöflum sem þeir vinna með. Úthlutaðu samstæðum beint til notenda eða í gegnum Microsoft Entra öryggishóp. Þessi leiðsögn úthlutar ekki heimildum.';
                group(PostingAccess)
                {
                    ShowCaption = false;
                    InstructionalText = 'BIFROST WhsePost ori: allows warehouse posting and activity registration.', Comment = 'is-IS=BIFROST WhsePost ori: heimilar bókun vöruhúss og skráningu vöruhúsaaðgerða.';
                }
                group(InvoiceAccess)
                {
                    ShowCaption = false;
                    InstructionalText = 'BIFROST WhseInv ori: additionally allows invoicing when a warehouse shipment is posted.', Comment = 'is-IS=BIFROST WhseInv ori: heimilar einnig reikningsfærslu þegar vöruhúsaafhending er bókuð.';
                }
            }
            group(Summary)
            {
                Visible = CurrentStep = 4;
                Caption = 'Ready to finish', Comment = 'is-IS=Tilbúið til að ljúka';
                InstructionalText = 'Review the summary. Finish marks this assisted setup complete. You can run the wizard again later.', Comment = 'is-IS=Farðu yfir yfirlitið. Ljúka merkir þessa leiðsögn sem lokið. Þú getur keyrt leiðsögnina aftur síðar.';
                field(WelcomeSummary; DoneLbl)
                {
                    Caption = 'Warehouse operations', Comment = 'is-IS=Vöruhúsaaðgerðir';
                    ToolTip = 'Confirms that the Warehouse operations have been described.', Comment = 'is-IS=Staðfestir að vöruhúsaaðgerðunum hafi verið lýst.';
                    Editable = false;
                }
                field(AccessSummary; DoneLbl)
                {
                    Caption = 'Access guidance', Comment = 'is-IS=Leiðbeiningar um aðgang';
                    ToolTip = 'Confirms that the permission sets and assignment options have been described.', Comment = 'is-IS=Staðfestir að heimildasamstæðum og úthlutunarmöguleikum hafi verið lýst.';
                    Editable = false;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Back)
            {
                Caption = 'Back', Comment = 'is-IS=Til baka';
                ToolTip = 'Go to the previous step.', Comment = 'is-IS=Fara í fyrra skref.';
                Image = PreviousRecord;
                InFooterBar = true;
                Visible = CurrentStep > 1;

                trigger OnAction()
                begin
                    CurrentStep -= 1;
                end;
            }
            action(Next)
            {
                Caption = 'Next', Comment = 'is-IS=Áfram';
                ToolTip = 'Go to the next step.', Comment = 'is-IS=Fara í næsta skref.';
                Image = NextRecord;
                InFooterBar = true;
                Visible = CurrentStep < 4;

                trigger OnAction()
                begin
                    CurrentStep += 1;
                end;
            }
            action(Finish)
            {
                Caption = 'Finish', Comment = 'is-IS=Ljúka';
                ToolTip = 'Mark the Warehouse assisted setup complete.', Comment = 'is-IS=Merkja leiðsögn Vöruhúss sem lokið.';
                Image = Approve;
                InFooterBar = true;
                Visible = CurrentStep = 4;

                trigger OnAction()
                begin
                    WizardMgt.Finish();
                    CurrPage.Close();
                end;
            }
            action(ShowOperations)
            {
                Caption = 'Show operations', Comment = 'is-IS=Sýna aðgerðir';
                ToolTip = 'Open the installed Bifrost operations.', Comment = 'is-IS=Opna uppsettar Bifröst-aðgerðir.';
                Image = List;
                InFooterBar = true;
                Visible = CurrentStep = 1;

                trigger OnAction()
                begin
                    Page.RunModal(Page::"Message Type List ori");
                end;
            }
            action(Documentation)
            {
                Caption = 'Documentation', Comment = 'is-IS=Skjölun';
                ToolTip = 'Open the Warehouse documentation.', Comment = 'is-IS=Opna skjölun Vöruhúss.';
                Image = Help;
                InFooterBar = true;
                Visible = CurrentStep = 1;

                trigger OnAction()
                begin
                    Hyperlink(WizardMgt.GetDocumentationUrl());
                end;
            }
            action(OpenUsers)
            {
                Caption = 'Open Users', Comment = 'is-IS=Opna notendur';
                ToolTip = 'Open the standard Users page to manage user access.', Comment = 'is-IS=Opna staðlaða notendasíðu til að stjórna aðgangi.';
                Image = Users;
                InFooterBar = true;
                Visible = CurrentStep = 3;

                trigger OnAction()
                begin
                    Page.RunModal(Page::Users);
                end;
            }
            action(OpenPermissionSets)
            {
                Caption = 'Open Permission Sets', Comment = 'is-IS=Opna heimildasamstæður';
                ToolTip = 'Open the standard Permission Sets page.', Comment = 'is-IS=Opna staðlaða síðu heimildasamstæðna.';
                Image = Setup;
                InFooterBar = true;
                Visible = CurrentStep = 3;

                trigger OnAction()
                begin
                    Page.RunModal(Page::"Permission Sets");
                end;
            }
        }
    }

    var
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        CurrentStep: Integer;
        DoneLbl: Label 'Done', Comment = 'is-IS=Lokið';

    trigger OnOpenPage()
    begin
        CurrentStep := 1;
    end;
}
