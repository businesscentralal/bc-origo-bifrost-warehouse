# Set up with the wizard

In **Assisted Setup**, open **Set up Bifrost Warehouse** in **Extensions**.

1. Review Warehouse operations: bin content, open activities, receipts and shipments, picks and put-aways. AI assistants and integrations use these operations as the signed-in user, within that user's permissions. **Show operations** opens Bifrost Message Types. **Documentation** opens the Icelandic Warehouse documentation when the session language is Icelandic (1039), and the English documentation for every other language.
2. Outbound HTTP is not needed. Bifrost Warehouse makes no outbound HTTP calls of its own, so **Allow HttpClient Requests** does not have to be enabled for it.
3. Review access. `BIFROST WhsePost ori` allows warehouse posting and activity registration; `BIFROST WhseInv ori` additionally allows invoicing a posted shipment. Users also need Foundation's Bifrost sets, and Business Central permissions for the warehouse tables they work with (the Bifrost sets give none). Assign permissions on **Users** or through an Entra security group. The wizard never assigns them.
4. Review the summary and choose **Finish** to mark this assisted setup complete. Closing early leaves completion unchanged. You may rerun the wizard later.

The **Read** help link in Assisted Setup remains English. Business Central stores one shared help URL for that entry, without translations; opening the wizard does not change that URL for other users.

Warehouse and its test app never write HTTP settings or record consent.

## Setja upp með leiðsögn

Í **Aðstoðaðri uppsetningu**, opnaðu **Setja upp Bifröst vöruhús** undir **Viðbætur**. Farðu yfir vöruhúsaaðgerðir og kynntu þér heimildasamstæðurnar. Bifröst vöruhús sendir engar eigin HTTP-beiðnir út á við, svo ekki þarf að virkja Leyfa HttpClient-beiðnir fyrir það. **BIFROST WhsePost ori** heimilar bókun og skráningu vöruhúsaaðgerða; **BIFROST WhseInv ori** heimilar einnig reikningsfærslu afhendinga. Notendur þurfa einnig heimildasamstæður grunnkerfisins. Veldu **Ljúka** til að merkja leiðsögnina sem lokið. Að loka fyrr breytir ekki fyrri lokastöðu. Leiðsögnin úthlutar hvorki heimildum né breytir HTTP-stillingum.
