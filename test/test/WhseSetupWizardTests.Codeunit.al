namespace Origo.Bifrost.Warehouse.Test;

using Origo.Bifrost;
using Origo.Bifrost.Warehouse;
using System.Environment.Configuration;
using System.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #83: verifies the assisted setup lifecycle and outbound-HTTP and access guidance.</summary>
codeunit 97003 "Whse Setup Wizard Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        ExpectedTitle: Text;

    /// <summary>AC01: the real registration event creates an incomplete Warehouse assisted setup.</summary>
    [Test]
    procedure AC01_RegistrationCreatesIncompleteSetup()
    var
        Assert: Codeunit "Library Assert";
        GuidedExperience: Codeunit "Guided Experience";
    begin
        // [GIVEN] This application's assisted setup has no previous completion.
        RegisterWizard();
        // [WHEN] The platform inspects assisted setups registered for the Warehouse extension.
        // [THEN] Registration exists and does not complete the setup.
        Assert.IsTrue(GuidedExperience.Exists(Enum::"Guided Experience Type"::"Assisted Setup", ObjectType::Page, Page::"Whse Setup Wizard ori"), 'Warehouse assisted setup must be registered.');
        Assert.IsFalse(GuidedExperience.IsAssistedSetupComplete(ObjectType::Page, Page::"Whse Setup Wizard ori"), 'Registration must leave the setup incomplete.');
    end;

    /// <summary>AC03: Foundation's real registry includes Warehouse and marks it as needing no outbound HTTP (#172), in 1033 and 1039.</summary>
    [Test]
    procedure AC03_FoundationRegistryIncludesWarehouse()
    var
        TempApps: Record "Registered App ori" temporary;
        AppRegistry: Codeunit "App Registry ori";
        Assert: Codeunit "Library Assert";
        WarehouseAppId: Guid;
        LanguageId: Integer;
        OriginalLanguage: Integer;
    begin
        // [GIVEN] Installed Warehouse and Foundation, without writing HTTP or licence settings.
        WarehouseAppId := '47acac54-3873-496f-9e88-157f36413e89';
        OriginalLanguage := GlobalLanguage();
        foreach LanguageId in Languages() do begin
            GlobalLanguage(LanguageId);
            TempApps.Reset();
            TempApps.DeleteAll();
            // [WHEN] Foundation builds its registry through the actual integration event.
            AppRegistry.GetApps(TempApps);
            GlobalLanguage(OriginalLanguage);
            // [THEN] Foundation lists the owning Warehouse module with its setup page and no HTTP requirement.
            Assert.IsTrue(TempApps.Get(WarehouseAppId), 'Foundation must include Warehouse in its application list.');
            Assert.AreEqual('Bifrost Warehouse', TempApps."App Name", 'The registry must name the Warehouse module.');
            Assert.AreEqual(Page::"Whse Setup Wizard ori", TempApps."Setup Page Id", 'Warehouse setup must open its own wizard.');
            Assert.IsFalse(TempApps."Http Required", 'Warehouse makes no outbound HTTP calls of its own.');
        end;
    end;

    /// <summary>AC03: the status reader reflects this application's actual setting, with no test write.</summary>
    [Test]
    procedure AC03_HttpStatusReadsWarehouseOnly()
    var
        AppSetting: Record "NAV App Setting";
        Assert: Codeunit "Library Assert";
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        ExpectedEnabled: Boolean;
        WarehouseAppId: Guid;
    begin
        // [GIVEN] The current platform setting; fixtures never create or modify it.
        WarehouseAppId := '47acac54-3873-496f-9e88-157f36413e89';
        if AppSetting.Get(WarehouseAppId) then
            ExpectedEnabled := AppSetting."Allow HttpClient Requests"
        else
            ExpectedEnabled := false;
        // [WHEN] Warehouse reads its status.
        // [THEN] The actual owning application setting is used.
        Assert.AreEqual(ExpectedEnabled, WizardMgt.IsHttpEnabled(), 'HTTP status must match Warehouse rather than the test app or Foundation.');
        Assert.AreEqual(AppSetting.WritePermission(), WizardMgt.CanEnableHttp(), 'The wizard must report the actual platform settings permission.');
    end;

    /// <summary>AC04: access guidance lists exactly the two installed assignable Warehouse sets.</summary>
    [Test]
    procedure AC04_PermissionSetsMatchInstalledMetadata()
    var
        PermissionSet: Record "Aggregate Permission Set";
        Assert: Codeunit "Library Assert";
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        PermissionSets: List of [Code[20]];
        RoleId: Code[20];
        WarehouseAppId: Guid;
    begin
        // [GIVEN] Warehouse's installed permission-set metadata.
        WarehouseAppId := '47acac54-3873-496f-9e88-157f36413e89';
        PermissionSet.SetRange("App ID", WarehouseAppId);
        PermissionSet.SetRange(Scope, PermissionSet.Scope::System);
        // [WHEN] The wizard supplies its access guidance.
        PermissionSets := WizardMgt.GetPermissionSets();
        // [THEN] Every actual assignable set is listed exactly once; no Foundation grants are assigned here.
        Assert.AreEqual(2, PermissionSets.Count(), 'Only the two Warehouse gates are assignable sets.');
        Assert.AreEqual(PermissionSet.Count(), PermissionSets.Count(), 'The list must match installed assignable permission sets.');
        foreach RoleId in PermissionSets do begin
            PermissionSet.SetRange("Role ID", RoleId);
            Assert.IsFalse(PermissionSet.IsEmpty(), 'The described set must belong to the Warehouse app: ' + RoleId);
        end;
    end;

    /// <summary>AC05: a complete page click-through marks assisted setup complete only on Finish.</summary>
    [Test]
    procedure AC05_FinishCompletesSetup()
    var
        Assert: Codeunit "Library Assert";
        GuidedExperience: Codeunit "Guided Experience";
        Wizard: TestPage "Whse Setup Wizard ori";
    begin
        // [GIVEN] A newly registered incomplete wizard.
        RegisterWizard();
        Wizard.OpenView();
        // [WHEN] The user visits each step and chooses Finish.
        Wizard.Next.Invoke();
        Wizard.Next.Invoke();
        Wizard.Next.Invoke();
        Assert.IsFalse(GuidedExperience.IsAssistedSetupComplete(ObjectType::Page, Page::"Whse Setup Wizard ori"), 'Visiting the summary is not completion.');
        Wizard.Finish.Invoke();
        // [THEN] Only the explicit Finish command completes setup.
        Assert.IsTrue(GuidedExperience.IsAssistedSetupComplete(ObjectType::Page, Page::"Whse Setup Wizard ori"), 'Finish must complete Warehouse assisted setup.');
    end;

    /// <summary>AC05: cancelling after navigating backward does not complete the setup or change HTTP.</summary>
    [Test]
    procedure AC05_EarlyCloseLeavesSetupIncomplete()
    var
        Assert: Codeunit "Library Assert";
        GuidedExperience: Codeunit "Guided Experience";
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        Wizard: TestPage "Whse Setup Wizard ori";
        PreviousHttpEnabled: Boolean;
    begin
        // [GIVEN] The existing HTTP setting and an incomplete wizard.
        RegisterWizard();
        PreviousHttpEnabled := WizardMgt.IsHttpEnabled();
        Wizard.OpenView();
        // [WHEN] The user visits the HTTP information, navigates back and closes early.
        Wizard.Next.Invoke();
        Wizard.Back.Invoke();
        Wizard.Close();
        // [THEN] Neither completion nor HTTP is changed.
        Assert.IsFalse(GuidedExperience.IsAssistedSetupComplete(ObjectType::Page, Page::"Whse Setup Wizard ori"), 'An early close must leave assisted setup incomplete.');
        Assert.AreEqual(PreviousHttpEnabled, WizardMgt.IsHttpEnabled(), 'Opening, verifying and cancelling must not change HTTP.');
    end;

    /// <summary>AC05 edge: rerunning and cancelling a completed wizard preserves its completed state.</summary>
    [Test]
    procedure AC05_ReopenPreservesPreviousCompletion()
    var
        Assert: Codeunit "Library Assert";
        GuidedExperience: Codeunit "Guided Experience";
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        Wizard: TestPage "Whse Setup Wizard ori";
    begin
        // [GIVEN] A previously completed setup.
        RegisterWizard();
        WizardMgt.Finish();
        // [WHEN] The administrator reopens and closes it.
        Wizard.OpenView();
        Wizard.Close();
        // [THEN] Reopening never resets a previous completion.
        Assert.IsTrue(GuidedExperience.IsAssistedSetupComplete(ObjectType::Page, Page::"Whse Setup Wizard ori"), 'A repeat visit must preserve existing completion.');
    end;

    /// <summary>AC01: the registered item is visible in the platform Extensions group.</summary>
    [Test]
    [HandlerFunctions('AssistedSetupHandler')]
    procedure AC01_RegistrationIsInExtensionsGroup()
    var
        GuidedExperience: Codeunit "Guided Experience";
        OriginalLanguage: Integer;
    begin
        // The platform stores the title in the language of the registration, so each language registers again.
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        ExpectedTitle := 'Set up Bifrost Warehouse';
        RegisterWizard();
        GuidedExperience.OpenAssistedSetup(Enum::"Assisted Setup Group"::Extensions);
        GlobalLanguage(1039);
        ExpectedTitle := 'Setja upp Bifröst vöruhús';
        RegisterWizard();
        GuidedExperience.OpenAssistedSetup(Enum::"Assisted Setup Group"::Extensions);
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>Checks the actual platform page after it filters the Extensions group.</summary>
    [ModalPageHandler]
    procedure AssistedSetupHandler(var AssistedSetup: TestPage "Assisted Setup")
    var
        Assert: Codeunit "Library Assert";
    begin
        AssistedSetup.Filter.SetFilter(Title, ExpectedTitle);
        Assert.IsTrue(AssistedSetup.First(), 'Warehouse must be listed in Extensions.');
        AssistedSetup.Completed.AssertEquals(false);
    end;

    /// <summary>AC02: the operations action opens the Foundation operations page.</summary>
    [Test]
    [HandlerFunctions('OperationsHandler')]
    procedure AC02_ShowOperationsOpensFoundationList()
    var
        Wizard: TestPage "Whse Setup Wizard ori";
    begin
        RegisterWizard();
        Wizard.OpenView();
        Wizard.ShowOperations.Invoke();
        Wizard.Close();
    end;

    /// <summary>Receives the actual operations page opened by the wizard action.</summary>
    [ModalPageHandler]
    procedure OperationsHandler(var Operations: TestPage "Message Type List ori")
    var
        Assert: Codeunit "Library Assert";
    begin
        Assert.IsTrue(Operations.First(), 'Installed Bifrost operations must be shown.');
    end;

    local procedure Languages() LanguageIds: List of [Integer]
    begin
        LanguageIds.Add(1033);
        LanguageIds.Add(1039);
    end;

    local procedure RegisterWizard()
    var
        Assert: Codeunit "Library Assert";
        GuidedExperience: Codeunit "Guided Experience";
        WarehouseAppId: Guid;
    begin
        // Story #83 | Time: independent of Today/WorkDate | Risk: own assisted setup only; no HTTP, consent or licensing writes.
        WarehouseAppId := '47acac54-3873-496f-9e88-157f36413e89';
        GuidedExperience.Remove(Enum::"Guided Experience Type"::"Assisted Setup", ObjectType::Page, Page::"Whse Setup Wizard ori");
        Assert.IsTrue(GuidedExperience.SetupForExtensionExists(WarehouseAppId), 'The platform event must register Warehouse setup.');
    end;
}
