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

/// <summary>Restrictive set for #110: only what printing a pick through its report selection needs; read only, no write, no Origo object. The No. Printed change is made through the render codeunit's indirect permission and rolled back.</summary>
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
