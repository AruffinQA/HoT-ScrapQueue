-- Changing filters or picks while the scrapper is already loaded reloads it under the new rules.
W.load()
for i = 1, 12 do W.put(1, i, {catalyst = i <= 6 and "Bastion" or "Bandit", ilvl = i <= 6 and 230 or 240}) end
W.pickAll()
W.open()
W.run(0.5)
check("auto-filled on open", W.loaded(), "1:1,1:2,1:3,1:4,1:5,1:6,1:7,1:8,1:9")

W.tickCatalyst("Bastion", true)               -- ticked AFTER the scrapper was filled
W.run(0.3)
check("changes are debounced (nothing yet at 0.3s)", W.loaded(), "1:1,1:2,1:3,1:4,1:5,1:6,1:7,1:8,1:9")
W.run(3)
check("Bastion items removed from the scrapper", W.loaded(), "1:10,1:11,1:12,1:7,1:8,1:9")

-- typing an item level, one character at a time, is one update
W.setIlvl("2"); W.setIlvl("24"); W.setIlvl("240+")
W.run(3)
check("everything is now kept, scrapper is empty", W.loaded(), "")

W.tickCatalyst("Bastion", false)
W.setIlvl("")
W.run(3)
check("clearing the filters refills the scrapper", #W.scrapList, 9)

-- picks change too
W.reopen()
HoTScrapQueueDB.sel = {}
for i = 1, 3 do W.pick(1, i) end
W.run(3)
W.clickSlot(1, 4)                              -- pick slot 4
W.clickSlot(1, 2)                              -- unpick slot 2
W.run(3)
check("picked slot added, unpicked slot removed", W.loaded(), "1:1,1:3,1:4")
CraftingScrapBtn:Click()
W.run(20)
check("the unpicked slot was never scrapped", W.has(1, 2), true)
