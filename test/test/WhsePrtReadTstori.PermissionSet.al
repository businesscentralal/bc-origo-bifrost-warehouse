namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Foundation.Company;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Reports;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;

/// <summary>
/// Restrictive read-only set for #110: read warehouse document, setup and master tables,
/// execute the pick and shipment reports; no write access and no Origo object.
/// Pick, put-away and movement prints (including inventory activities) count prints and need
/// Warehouse Activity Header write access from the user's own role (97073 Whse PrtMod Tst ori).
/// Without that access, Warehouse.Document.Print refuses with PermissionDenied before rendering.
/// </summary>
permissionset 97068 "Whse PrtRead Tst ori"
{
    Assignable = true;
    Caption = 'Whse Print Read Test', MaxLength = 30;
    Permissions = tabledata "Warehouse Activity Header" = R,
                  tabledata "Warehouse Activity Line" = R,
                  tabledata "Warehouse Shipment Header" = R,
                  tabledata "Warehouse Shipment Line" = R,
                  tabledata "Report Selection Warehouse" = R,
                  tabledata "Inventory Setup" = R,
                  tabledata "Company Information" = R,
                  tabledata Location = R,
                  tabledata Item = R,
                  tabledata "Item Variant" = R,
                  tabledata "Item Unit of Measure" = R,
                  tabledata "Unit of Measure" = R,
                  tabledata Bin = R,
                  tabledata Zone = R,
                  tabledata "Warehouse Setup" = R,
                  report "Picking List" = X,
                  report "Whse. - Shipment" = X;
}
