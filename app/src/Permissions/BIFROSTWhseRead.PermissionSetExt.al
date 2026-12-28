namespace Origo.Bifrost.Warehouse;

using Origo.Bifrost;

/// <summary>
/// Extends Foundation read permissions with Warehouse message-type execution rights.
/// </summary>
permissionsetextension 10078394 "BIFROST Whse - Read ori" extends "BIFROST Read ori"
{
    Permissions =
        codeunit "Whse Location Get Impl ori" = X,
        codeunit "Whse Rcpt CrossDock Impl ori" = X,
        page "Whse Setup Wizard ori" = X,
        codeunit "Whse Wizard Reg. ori" = X,
        codeunit "Whse Wizard Mgt ori" = X,
        codeunit "Whse App Status ori" = X,
        codeunit "Warehouse Install ori" = X,
        codeunit "Warehouse Upgrade ori" = X,
        codeunit "Whse BinContent Get Impl ori" = X,
        codeunit "Whse Activity Get Impl ori" = X,
        codeunit "Whse Shipment Create Impl ori" = X,
        codeunit "Whse Shipment Post Impl ori" = X,
        codeunit "Whse Ship. Prev. Post Impl ori" = X,
        codeunit "Whse Receipt Create Impl ori" = X,
        codeunit "Whse Receipt Post Impl ori" = X,
        codeunit "Whse Rcpt Post Prev. Impl ori" = X,
        codeunit "Whse Pick Create Impl ori" = X,
        codeunit "Whse Pick Create Process ori" = X,
        codeunit "Whse Nothing Handled ori" = X,
        codeunit "Whse Pick Register Impl ori" = X,
        codeunit "Whse Putaway Create Impl ori" = X,
        codeunit "Whse Putaway Create Proc. ori" = X,
        codeunit "Whse Putaway Register Impl ori" = X,
        codeunit "Whse Bin Get Impl ori" = X,
        codeunit "Whse Availability Get Impl ori" = X,
        codeunit "Whse Request Get Impl ori" = X,
        codeunit "Whse PostedDoc Get Impl ori" = X,
        codeunit "Whse Document Get Impl ori" = X,
        codeunit "Whse Document Print Impl ori" = X,
        codeunit "Whse Print Render ori" = X,
        codeunit "Whse RegActivity Get Impl ori" = X,
        codeunit "Whse Write Context ori" = X,
        codeunit "Whse Doc Line Qty ori" = X,
        codeunit "Whse Data Restrict ori" = X;
}