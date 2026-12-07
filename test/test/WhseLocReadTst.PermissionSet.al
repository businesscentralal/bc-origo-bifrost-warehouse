namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Inventory.Location;
using Origo.Bifrost.Warehouse;

/// <summary>Allows the location reader to read locations without warehouse employee access.</summary>
permissionset 97066 "Whse LocRead Tst ori"
{
    Assignable = true;
    Caption = 'Whse Location Read Test', MaxLength = 30;
    Permissions = tabledata Location = R,
                  codeunit "Whse Location Get Impl ori" = X;
}
