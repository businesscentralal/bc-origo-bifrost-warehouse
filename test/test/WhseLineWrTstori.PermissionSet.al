namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;

/// <summary>
/// Write access to warehouse activity headers and lines, without read access to the warehouse employees (#241).
/// Assigned next to BIFROST Read ori and Whse DocRead Tst ori.
/// </summary>
permissionset 97069 "Whse LineWr Tst ori"
{
    Assignable = true;
    Caption = 'Whse Test Activity Write', MaxLength = 30;

    Permissions =
        tabledata "Warehouse Activity Header" = RIMD,
        tabledata "Warehouse Activity Line" = RIMD;
}
