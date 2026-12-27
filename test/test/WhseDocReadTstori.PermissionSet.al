namespace Origo.Bifrost.Warehouse.Test;

using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Activity.History;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using Microsoft.Warehouse.Structure;
using Origo.Bifrost;
using System.Environment;
using System.Environment.Configuration;

/// <summary>
/// Read access to the warehouse documents and no write access: the user who may only read (#188, #190).
/// Assigned next to BIFROST Read ori. The dispatcher reads Company and NAV App Setting and stores the message.
/// </summary>
permissionset 97079 "Whse DocRead Tst ori"
{
    Assignable = true;
    Caption = 'Whse Test Document Read', MaxLength = 30;

    Permissions =
        tabledata Company = r,
        tabledata "NAV App Setting" = r,
        tabledata "Message Argument ori" = RIMD,
        tabledata "Bin Content" = R,
        tabledata "Posted Whse. Receipt Header" = R,
        tabledata "Posted Whse. Receipt Line" = R,
        tabledata "Posted Whse. Shipment Header" = R,
        tabledata "Posted Whse. Shipment Line" = R,
        tabledata "Registered Whse. Activity Hdr." = R,
        tabledata "Registered Whse. Activity Line" = R,
        tabledata "Warehouse Activity Header" = R,
        tabledata "Warehouse Activity Line" = R,
        tabledata "Warehouse Receipt Header" = R,
        tabledata "Warehouse Receipt Line" = R,
        tabledata "Warehouse Shipment Header" = R,
        tabledata "Warehouse Shipment Line" = R;
}
