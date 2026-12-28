namespace Origo.Bifrost.Warehouse.Test;

/// <summary>
/// #193: a role with no execute right on any object of the Warehouse app, used on top of Foundation's
/// BIFROST DashView ori to raise the data guard events.
/// </summary>
permissionset 97048 "Whse GuardRd Tst ori"
{
    Assignable = true;
    Access = Internal;
    Caption = 'Whse guard read test', Locked = true;

    Permissions =
        // Execute on table objects only, for Foundation's and Business Central's own triggers. It gives no data and no codeunit.
        table * = X,
        codeunit "Library - Lower Permissions" = X,
        codeunit System.TestLibraries.Utilities."Library Assert" = X,
        codeunit System.TestLibraries.Security.AccessControl."Permissions Mock" = X;
}
