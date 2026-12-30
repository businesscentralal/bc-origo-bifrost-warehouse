namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;

/// <summary>Stands for the user's own Business Central warehouse role: write access to the activity header (insert, modify, delete: Record.WritePermission() answers true only with all three, so Modify alone is not enough), which a chosen report that writes to the activity needs; the standard reports need none during Warehouse.Document.Print (#110, #158).</summary>
permissionset 97073 "Whse PrtMod Tst ori"
{
    Assignable = true;
    Caption = 'Whse Print Modify Test', MaxLength = 30;
    Permissions = tabledata "Warehouse Activity Header" = IMD;
}
