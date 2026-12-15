namespace Origo.Bifrost.Warehouse.Test;

using System.Environment.Configuration;
using Microsoft.Utilities;

/// <summary>Platform-only page notification reads for the Full and Read action tests.</summary>
permissionset 97075 "Whse Page Plat ori"
{
    Access = Internal;
    Assignable = true;
    Caption = 'Warehouse page platform test', Locked = true;
    IncludedPermissionSets = "Whse Test Plat ori";
    Permissions = tabledata "My Notifications" = R,
                  codeunit "Instruction Mgt." = X;
}
