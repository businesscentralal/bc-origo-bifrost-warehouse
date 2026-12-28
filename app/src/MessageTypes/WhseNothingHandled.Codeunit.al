namespace Origo.Bifrost.Warehouse;

using Microsoft.Warehouse.Activity;

/// <summary>
/// Remembers that "Create Pick" found nothing to handle, so the refusal is recognised without comparing error texts.
/// Bound manually around one Codeunit.Run; the value survives the rollback of that run.
/// </summary>
codeunit 10078473 "Whse Nothing Handled ori"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        NothingHandled: Boolean;

    /// <summary>Returns whether "Create Pick" had nothing to handle while this subscriber was bound.</summary>
    /// <returns>True when nothing could be handled.</returns>
    procedure WasNothingHandled(): Boolean
    begin
        exit(NothingHandled);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Pick", 'OnCreateWhseDocumentOnBeforeShowError', '', false, false)]
    local procedure RememberNothingHandled()
    begin
        NothingHandled := true;
    end;
}
