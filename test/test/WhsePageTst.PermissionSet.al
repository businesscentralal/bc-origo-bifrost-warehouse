namespace Origo.Bifrost.Warehouse.Test;

using Origo.Bifrost;
using System.Environment.Configuration;

/// <summary>Test-only Bifröst access without execute permission on the Warehouse setup wizard.</summary>
permissionset 97074 "Whse Page Tst ori"
{
    Access = Internal;
    Assignable = true;
    Caption = 'Warehouse page-only test', Locked = true;
    IncludedPermissionSets = "BIFROST LicAdm ori", "Whse Test Plat ori";
    Permissions = tabledata "My Notifications" = R;
}
