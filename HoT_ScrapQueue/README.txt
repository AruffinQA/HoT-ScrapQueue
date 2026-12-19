HoT Scrap Queue 1.4.2  (WoW 3.3.5a / ChromieCraft)

Two panels attach to the Item Scrapper window (Scrapping tab): the queue on its right and the
Keep List on its left.

How it works
  1. Open the Item Scrapper. The panel appears on its right.
  2. In the lower part ("Your bags"), click bag slots to queue them (gold border =
     queued). Click a bag label (BP, 1-4) to queue every item in that bag;
     right-click the label to clear that bag. Your picks are remembered per character.
  3. The 9x9 grid above shows the queue: white border = waiting, gold = loaded in
     the scrapper, green with a tick = scrapped, red = the scrapper refused it.
  4. When the scrapper opens, the first 9 queued items are loaded all at once
     (turn this off with "Fill automatically when the scrapper opens").
  5. Click the game's Scrap button. When that batch is finished the addon loads the
     next 9 at once and clicks Scrap again, until every queued item is gone.
     ("Keep going after I click Scrap" turns the automatic re-click off; the addon
     then only refills and you click Scrap yourself each time.)

Keep List (left panel)
  * Tick any catalysts you want to protect: Bastion, Champion, Warden, Grove, Crusader,
    Spellbreaker (tanks); Physician, Hierophant (healers); Bandit, Skirmisher, Marauder,
    Soldier (melee DPS); Prophet, Sorcerer (casters).
  * "Item levels to keep" takes single levels, ranges and open ranges, separated by commas
    or spaces:  230 = exactly 230,  230+ = 230 and above,  225-240 = 225 to 240 inclusive.
    e.g.  230, 225-228, 245+   (to keep "200 and up", type 200+)
  * An item matching ANY ticked catalyst OR any listed item level is skipped: it is never put
    into the scrapper. Kept items show with a blue border in the queue grid and in your bag map.
  * The addon reads each item's tooltip (the catalyst line under the name and the Item Level
    line) the same way HoT Stat Weights does, with the Alt-info switched on.
  * Safe by default: if an item's tooltip can't be read within 2 seconds while a filter is on,
    the item is kept, not scrapped. Changing a filter mid-run applies to everything not yet loaded.

Always kept (no setup needed)
  * Artifact and Legendary items are never scrapped (any rarity from 5 up, or a tooltip that says
    "Artifact" / "Legendary").
  * Items with NO item level, or an item level BELOW 10, are never scrapped - except grey
    items, shirts and the Ornate Spyglass, which are allowed through that rule.
  * These show with a blue border like any other kept item; hover it to see why.
  * To change the exempt item names, edit EXEMPT_NAMES in HoT_ScrapQueue.lua.
  * Items whose tooltip has no "Item Level" line take about 2 seconds to be judged, because the
    addon first waits to make sure the line isn't just slow to load.

Safety
  * A run only continues if the batch you scrapped came from the queue. Scrapping
    things by hand never starts the queue.
  * Items are matched by what was in the slot when the run started. A new item that
    lands in an already-emptied queued slot is never scrapped.
  * "Stop" ends the run at once. Closing the scrapper also stops it. If a batch
    doesn't finish within 10 seconds the run stops by itself.
  * It never touches an item while you are holding something on the cursor.

Buttons: Refill = rebuild the queue from your picked slots and fill the scrapper.
         Stop = end the run.  Clear picks = unqueue everything.

Commands: /scrapq timing    show per-batch timing (game vs addon)
          /scrapq clear     clear picked slots
          /scrapq scan <bag> <slot>   show what the Keep List reads from an item (bag 0 = backpack)
          /scrapq debug     print what the scrapper reports (useful if something misbehaves)

1.1: a batch is now loaded in a single pass instead of one item at a time, and the pauses
     between batches are shorter. If your client ever registers an add slowly, the addon
     automatically confirms that item before adding more.

1.2: Keep List (catalyst + item level filters).
1.2.1: fixed a crash in /scrapq scan on items that are not on the keep list.
1.3: Filters and picks now apply immediately. If you tick a catalyst, edit the item levels, or
     pick/unpick a slot while the scrapper is already loaded (before you click Scrap), the
     scrapper is emptied and refilled under the new rules a moment later. If your client can't
     empty it automatically you'll be told to switch tabs or click Refill.
     /scrapq remove  tests whether the addon can empty the scrapper by itself.
1.4: Always-on protections: Artifact / Legendary items, and items with no item level or below 10
     (grey items, shirts and the Ornate Spyglass exempt). /scrapq scan now also shows rarity and slot type.
1.4.1: fixed Artifact items not being protected (this server reports them as rarity 7).
1.4.2: near-instant refills between batches (see CHANGELOG).
