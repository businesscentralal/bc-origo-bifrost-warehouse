namespace Origo.Bifrost.Warehouse.Test;

/// <summary>Execute access to the #186 test objects, with no product or table write grants.</summary>
permissionset 97050 "Whse RollbackTst ori"
{
    Access = Internal;
    Assignable = true;
    Caption = 'Inventory rollback tests', Locked = true;
    Permissions =
        codeunit "Whse Create Rollback Tests ori" = X,
        codeunit "Whse Create Fault ori" = X;
}
