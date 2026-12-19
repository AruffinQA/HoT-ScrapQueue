# HoT Scrap Queue

A World of Warcraft 3.3.5a addon for the **ChromieCraft / HoT** client. Pick bag slots once and they are
fed into the Item Scrapper 9 at a time until they are all gone, with a keep list so the good items are
never scrapped.

## Install

Copy the `HoT_ScrapQueue` folder into `World of Warcraft\Interface\AddOns\`, then log in (or `/reload`
if the game is already running). Open the Item Scrapper (the **Scrapping** tab of the crafting window).

## What it does

Two panels attach to the Item Scrapper:

**Scrap Queue** (right)
- A bag map: click slots to queue them (click a bag label to queue the whole bag, right-click it to clear).
- A 9x9 grid showing the queue and progress: white = waiting, gold = in the scrapper, green tick = scrapped,
  red = refused by the scrapper, blue = kept by a filter.
- When the scrapper opens, the first 9 items are loaded at once. Click the game's **Scrap** button and the
  addon keeps refilling and re-clicking until every queued slot is empty.
- Stop / Refill / Clear picks buttons; options to turn off auto-fill and auto-click.

**Keep List** (left)
- Tick catalysts to protect: Bastion, Champion, Warden, Grove, Crusader, Spellbreaker (tanks);
  Physician, Hierophant (healers); Bandit, Skirmisher, Marauder, Soldier (melee DPS); Prophet, Sorcerer (casters).
- Item levels to keep: `230` = exactly 230, `230+` = 230 and above, `225-240` = a range; combine with commas.
- Always kept, no setup: Artifact and Legendary items, and items with no item level or below 10
  (grey items, shirts and the Ornate Spyglass are exempt from that last rule).
- Changes apply immediately, even if the scrapper is already loaded.

## Safety

- A run only continues if the batch you scrapped came from the queue. Scrapping by hand never starts it.
- Only the items that were in your chosen slots when the run started are touched, and only while the slot
  still holds the same item. New loot landing in an emptied slot is never scrapped.
- If a tooltip can't be read, the item is kept. Stop ends a run at once; closing the scrapper stops it too.

## Commands

| Command | What it does |
| --- | --- |
| `/scrapq clear` | Clear the picked slots |
| `/scrapq debug` | Print what the scrapper's functions report |
| `/scrapq scan <bag> <slot>` | Show the catalyst, item level, rarity and keep decision read from an item (bag 0 = backpack) |
| `/scrapq timing` | Toggle per-batch timing: how long the game took to scrap, and how long the addon took to refill |
| `/scrapq remove` | Test whether the addon can empty the scrapper by itself |

## How it talks to the game

The scrapper is part of the client's built-in crafting window (frames `CraftingFrame`,
`CraftingScrapFrame`, `CraftingScrapButton1-9`, `CraftingScrapBtn`). The addon uses its client functions
`CraftingAddCursorScrapItem`, `CraftingGetNumScrapItems`, `CraftingGetScrapItem` and `CraftingRemoveScrapItem`,
falling back to a right-click style add if the cursor method doesn't work. Catalyst and item level are read
from a hidden tooltip with the Alt-info switch on, the same way HoT Stat Weights does.

`tools/HoT_ScrapProbe` is the diagnostic addon that was used to discover all of this (`/sprobe scan`,
`/sprobe focus`, `/sprobe log`). It is only needed if the client changes.

## Development

The addon is a single Lua file. Tests run it against a fake WoW API (bags, tooltips, a simulated scrapper)
with no game needed:

```
pip install lupa
python tests/run_tests.py          # all scenarios
python tests/run_tests.py keep     # scenarios whose name contains "keep"
```

See `tests/scenarios/` for what is covered. Not covered, because it needs the real client: the exact
behaviour of the scrapper's own functions, and how the panels look. Please report anything odd with the
output of `/scrapq debug` and `/scrapq scan`.
