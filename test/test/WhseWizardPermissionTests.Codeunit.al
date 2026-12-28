namespace Origo.Bifrost.Warehouse.Test;

using Origo.Bifrost.Warehouse;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;

/// <summary>Verifies setup HTTP reads and the wizard walk-through with indirect read and no settings write access.</summary>
codeunit 97004 "Whse Wizard Permission Tests"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    /// <summary>#191 AC1: an Icelandic session receives the Icelandic documentation under restricted permissions.</summary>
    [Test]
    procedure Documentation_IcelandicSession()
    begin
        AssertDocumentationUrl(1039, 'https://docs.bifrost.origo.is/is-is/warehouse/');
    end;

    /// <summary>#191 AC1: an English session receives the English documentation under restricted permissions.</summary>
    [Test]
    procedure Documentation_EnglishSession()
    begin
        AssertDocumentationUrl(1033, 'https://docs.bifrost.origo.is/en-us/warehouse/');
    end;

    /// <summary>#191 AC1: another session language falls back to English under restricted permissions.</summary>
    [Test]
    procedure Documentation_OtherLanguageUsesEnglish()
    begin
        AssertDocumentationUrl(1031, 'https://docs.bifrost.origo.is/en-us/warehouse/');
    end;

    local procedure AssertDocumentationUrl(LanguageId: Integer; ExpectedUrl: Text)
    var
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        OriginalLanguage: Integer;
        ActualUrl: Text;
    begin
        // [GIVEN] A wizard-only caller; documentation needs no setup or settings write access.
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse Wizard Test ori');
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [WHEN] The wizard resolves its documentation for the current session.
        ActualUrl := WizardMgt.GetDocumentationUrl();
        GlobalLanguage(OriginalLanguage);
        // [THEN] Only Icelandic selects is-is; every other language selects en-us.
        Assert.AreEqual(ExpectedUrl, ActualUrl, 'Documentation must follow the session language with English fallback.');
    end;

    /// <summary>AC03: an indirect-read user sees the real HTTP state without receiving write access.</summary>
    [Test]
    procedure AC03_IndirectReadReportsActualHttpState()
    var
        AppSetting: Record "NAV App Setting";
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        WizardMgt: Codeunit "Whse Wizard Mgt ori";
        ExpectedEnabled: Boolean;
    begin
        // Story #83, AC03 | Time: independent of Today/WorkDate | Risk: read-only system setting; no fixture writes.
        // [GIVEN] The actual owning app setting, read before restricting the caller.
        if AppSetting.Get('47acac54-3873-496f-9e88-157f36413e89') then
            ExpectedEnabled := AppSetting."Allow HttpClient Requests";
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse Wizard Test ori');
        Assert.IsFalse(AppSetting.WritePermission(), 'The caller must not have settings write access.');
        // [WHEN] The management codeunit reads with its explicit system-table read permission.
        // [THEN] The status matches the actual setting and write access remains denied.
        Assert.AreEqual(ExpectedEnabled, WizardMgt.IsHttpEnabled(), 'Indirect-read user must see the actual Warehouse HTTP state.');
        Assert.IsFalse(WizardMgt.CanEnableHttp(), 'The read grant must not enable settings writes.');
    end;

    /// <summary>#172: a restricted caller reaches the summary with no HTTP step to complete and no settings write.</summary>
    [Test]
    procedure AC03_NoWriteReachesSummaryWithoutHttpSetup()
    var
        AppSetting: Record "NAV App Setting";
        Assert: Codeunit "Library Assert";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        Wizard: TestPage "Whse Setup Wizard ori";
    begin
        // Story #172 | Time: independent of Today/WorkDate | Risk: no setup, HTTP or permission-assignment writes.
        // [GIVEN] An indirect-read caller without permission to change extension settings.
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('Whse Wizard Test ori');
        Assert.IsFalse(AppSetting.WritePermission(), 'The caller must not have settings write access.');
        // [WHEN] The user walks through every step.
        Wizard.OpenView();
        Wizard.Next.Invoke();
        Wizard.Next.Invoke();
        Wizard.Next.Invoke();
        // [THEN] The summary can be finished without any HTTP action.
        Assert.IsTrue(Wizard.Finish.Visible(), 'No HTTP setup blocks the summary.');
        Wizard.Close();
    end;
}
