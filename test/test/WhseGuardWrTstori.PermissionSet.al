namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Foundation.AuditCodes;
using Microsoft.Warehouse.Structure;

/// <summary>
/// #193: the right to write an unrelated table and two guarded tables. Used on top of Foundation's BIFROST API ori.
/// </summary>
permissionset 97049 "Whse GuardWr Tst ori"
{
    Assignable = true;
    Access = Internal;
    Caption = 'Whse guard write test', Locked = true;

    Permissions =
        tabledata "Reason Code" = RIMD,
        // Write rights on the guarded tables, so that only the guard can refuse the write.
        tabledata Bin = RIMD,
        tabledata "Bin Content" = RIMD,
        codeunit "Library - Lower Permissions" = X,
        codeunit System.TestLibraries.Utilities."Library Assert" = X,
        codeunit System.TestLibraries.Security.AccessControl."Permissions Mock" = X;
}
