namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Foundation.Company;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Reports;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;

/// <summary>Modify on the activity header is what Whse.-Printed needs for No. Printed inside the render (rolled back); see the PR note on the reader role. Restrictive set for #110: only what printing a pick through its report selection needs; no write, no Origo object.</summary>
permissionset 97068 "Whse PrtRead Tst ori"
{
    Assignable = true;
    Caption = 'Whse Print Read Test', MaxLength = 30;
    Permissions = tabledata "Warehouse Activity Header" = RM,
                  tabledata "Warehouse Activity Line" = R,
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
                  report "Picking List" = X;
}
