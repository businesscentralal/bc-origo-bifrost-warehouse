namespace Origo.Bifrost.Warehouse.Test;

using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>Checks that the renamed Warehouse Setup action opens the same guide under three effective permission profiles (#165, #219).</summary>
codeunit 97074 "Whse Setup Action Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Assert: Codeunit "Library Assert";
        WizardOpened: Boolean;

    /// <summary>The Full role opens the same setup wizard in both languages.</summary>
    [Test]
    [HandlerFunctions('SetupWizardHandler')]
    procedure FullRoleOpensSetup()
    begin
        AssertSetupAction('BIFROST Full ori', true);
    end;

    /// <summary>The Read role retains its existing wizard access in both languages.</summary>
    [Test]
    [HandlerFunctions('SetupWizardHandler')]
    procedure ReadRoleOpensSetup()
    begin
        AssertSetupAction('BIFROST Read ori', true);
    end;

    /// <summary>A Bifröst-only role cannot open the Warehouse setup wizard in either language.</summary>
    [Test]
    procedure PageOnlyRoleCannotOpenSetup()
    begin
        AssertSetupAction('Whse Page Tst ori', false);
    end;

    local procedure AssertSetupAction(PermissionSet: Code[20]; CanOpenSetup: Boolean)
    var
        BifrostSetup: Record "Setup ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        BifrostPage: TestPage "Bifrost ori";
        PreviousLanguage: Integer;
        LanguageIndex: Integer;
        PermissionsLowered: Boolean;
        ActionVisible: Boolean;
        ActionEnabled: Boolean;
        VisibilityError: Text;
        EnabledError: Text;
    begin
        // [GIVEN] The same Foundation build and setup, with an explicitly lowered role.
        BifrostSetup.InsertIfNotExists();
        PreviousLanguage := GlobalLanguage();
        for LanguageIndex := 0 to 1 do begin
            GlobalLanguage(1033 + LanguageIndex * 6);
            LowerPermissions.StartLoggingNAVPermissions();
            LowerPermissions.SetExactPermissionSet(PermissionSet);
            if CanOpenSetup then
                LowerPermissions.AddPermissionSet('Whse Page Plat ori');
            PermissionsLowered := LowerPermissions.HasChangedPermissions();
            BifrostPage.OpenView();
            // TestPage exposes the original action; actionrefs inherit its permissions.
            WizardOpened := false;
            if CanOpenSetup then begin
                ActionVisible := BifrostPage.WhseSetupWizard.Visible();
                ActionEnabled := BifrostPage.WhseSetupWizard.Enabled();
                // [WHEN] Invoke the action wherever the platform enables it.
                if ActionVisible and ActionEnabled then
                    BifrostPage.WhseSetupWizard.Invoke();
            end else begin
                // BC omits the unauthorized RunObject action from TestPage entirely.
                asserterror ActionVisible := BifrostPage.WhseSetupWizard.Visible();
                VisibilityError := GetLastErrorText();
                asserterror ActionEnabled := BifrostPage.WhseSetupWizard.Enabled();
                EnabledError := GetLastErrorText();
            end;
            BifrostPage.Close();
            LowerPermissions.StopLoggingNAVPermissions();
            // [THEN] Assert outside the restricted role; product calls above stay restricted.
            Assert.IsTrue(PermissionsLowered, 'The permission mock must be active.');
            if CanOpenSetup then begin
                Assert.IsTrue(ActionVisible, 'The setup action must remain visible for Full and Read.');
                Assert.IsTrue(ActionEnabled, 'The setup action must remain enabled for Full and Read.');
                Assert.IsTrue(WizardOpened, 'The action must open Whse Setup Wizard ori.');
            end else begin
                Assert.IsTrue(StrPos(VisibilityError, '1353316741') > 0, 'The existing setup action must remain absent without wizard execute permission.');
                Assert.IsTrue(StrPos(EnabledError, '1353316741') > 0, 'The omitted setup action must not expose an enabled control.');
                Assert.IsFalse(WizardOpened, 'The page-only role must not open the Warehouse setup wizard.');
            end;
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Identifies the exact existing setup destination and closes without saving.</summary>
    [ModalPageHandler]
    procedure SetupWizardHandler(var SetupWizard: TestPage "Whse Setup Wizard ori")
    begin
        WizardOpened := true;
        SetupWizard.Close();
    end;
}
