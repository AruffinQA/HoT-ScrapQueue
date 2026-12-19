# Changelog

## 1.4.2
- Much faster refills: the next batch is loaded and Scrap re-clicked about 0.1 s after the previous one
  finishes (was roughly 1 s). The engine now checks progress 30 times a second, the pause between batches
  is 0.05 s and the re-click is immediate.
- `/scrapq timing` prints, for each batch, how long the game took to scrap it and how long the addon took
  to refill and re-click.

## 1.4.1
- Fixed Artifact items not being protected: this server reports Artifact as rarity 7 (stock 3.3.5 uses 6),
  so the rule now protects every rarity from 5 up, and also any item whose tooltip says "Artifact" or
  "Legendary". `/scrapq scan` shows the tooltip rarity word.

## 1.4
- Always-on protections: Artifact and Legendary items are never scrapped, and neither are items with
  no item level or an item level below 10. Grey items, shirts and the Ornate Spyglass are exempt from
  that last rule (edit `EXEMPT_NAMES` to change the list).
- `/scrapq scan` also prints rarity and slot type.

## 1.3
- Filters and picks apply immediately. Changing the keep list or the picked slots while the scrapper is
  loaded (and Scrap hasn't been clicked) empties and refills it under the new rules. Changes are
  debounced by 0.4 s so typing an item level is one update.
- Clearer "nothing to scrap" message when everything queued is on the keep list.
- `/scrapq remove` to test emptying the scrapper.

## 1.2.1
- Fixed a crash in `/scrapq scan` on items that are not on the keep list.

## 1.2
- Keep List panel: protect items by catalyst (Bastion, Champion, Warden, Grove, Crusader, Spellbreaker,
  Physician, Hierophant, Bandit, Skirmisher, Marauder, Soldier, Prophet, Sorcerer) and by item level
  (`230`, `230+`, `225-240`). Kept items show with a blue border.
- `/scrapq scan <bag> <slot>` shows what the keep list reads from an item.

## 1.1
- A whole batch of 9 is loaded in one pass instead of one item at a time; shorter pauses between batches.
- Slow clients are handled by confirming a single add before continuing.

## 1.0
- Queue panel next to the Item Scrapper: bag-slot picker, 9x9 queue grid, auto-fill on open, and
  automatic re-fill / re-click until the picked slots are empty.
