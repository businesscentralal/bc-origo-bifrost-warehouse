namespace Origo.Bifrost.Warehouse.Test;

using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.TestLibraries.Utilities;

/// <summary>Issue #131: the Warehouse setup is linked in Related on the Bifröst page, after Bifrost Setup.</summary>
codeunit 97036 "Whse Bifrost Page Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    /// <summary>AC03: the action exists on the Bifröst page and is enabled and visible.</summary>
    [Test]
    [HandlerFunctions('SetupWizardHandler')]
    procedure AC03_BifrostPageActionOpensWarehouseSetup()
    var
        Assert: Codeunit "Library Assert";
        BifrostPage: TestPage "Bifrost ori";
    begin
        // [GIVEN] The Bifröst page is open with this app installed.
        BifrostPage.OpenView();
        // [THEN] The Warehouse setup action is available.
        Assert.IsTrue(BifrostPage.WhseSetupWizard.Visible(), 'The Warehouse setup action must be visible.');
        Assert.IsTrue(BifrostPage.WhseSetupWizard.Enabled(), 'The Warehouse setup action must be enabled.');
        // [WHEN] The action is invoked.
        WizardOpened := false;
        BifrostPage.WhseSetupWizard.Invoke();
        // [THEN] The setup wizard opened (checked in the handler).
        Assert.IsTrue(WizardOpened, 'The Warehouse setup wizard must open from the Bifröst page.');
        BifrostPage.Close();
    end;

    [ModalPageHandler]
    procedure SetupWizardHandler(var SetupWizard: TestPage "Whse Setup Wizard ori")
    begin
        WizardOpened := true;
        SetupWizard.Close();
    end;

    var
        WizardOpened: Boolean;
}
