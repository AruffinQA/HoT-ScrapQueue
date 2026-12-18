-- Scrapping something by hand must never start the queue.
W.load()
for s = 7, 12 do W.put(0, s) end
HoTScrapQueueDB.autoFill = false
W.open()
W.run(1)
-- the player puts one item in by hand
PickupContainerItem(0, 7); CraftingAddCursorScrapItem(); ClearCursor()
-- the queue has other picks, but none of them were loaded by the addon
for s = 8, 12 do W.pick(0, s) end
CraftingScrapBtn:Click()
W.run(10)
check("one manual scrap", W.counts.clicks, 1)
check("the queued items were left alone", W.remaining(0, 7, 12), "8,9,10,11,12")
