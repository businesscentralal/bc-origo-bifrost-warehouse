namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;

/// <summary>
/// Write access to the warehouse document headers only. The lines stay read only with Whse DocRead Tst ori, so the
/// tests can prove that a create or a preview also needs write access to the lines (#190).
/// </summary>
permissionset 97096 "Whse HdrWr Tst ori"
{
    Assignable = true;
    Caption = 'Whse Test Header Write', MaxLength = 30;

    Permissions =
        tabledata "Warehouse Activity Header" = RIMD,
        tabledata "Warehouse Receipt Header" = RIMD,
        tabledata "Warehouse Shipment Header" = RIMD;
}
