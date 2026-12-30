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
/// Stands for a read user's own Business Central role (#110, #158): read warehouse document, setup and master tables,
/// execute the print reports; no write access and no Origo object. Pick, put-away and movement PDFs (also inventory)
/// need nothing more. Only a chosen report that writes needs write access (97073 Whse PrtMod Tst ori).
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
                  report "Put-away List" = X,
                  report "Movement List" = X,
                  report "Whse Print Change Tst ori" = X,
                  report "Whse Print Fail Tst ori" = X,
                  report "Whse Print Error Tst ori" = X,
                  report "Whse. - Shipment" = X;
}
