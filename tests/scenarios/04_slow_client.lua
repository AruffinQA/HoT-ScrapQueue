-- If adds register slowly, the addon confirms them one at a time and still finishes.
W.load()
W.slowAdd = 0.2
for s = 1, 12 do W.put(1, s) end
W.pickAll()
W.open()
W.run(8)
check("9 loaded despite the slow client", #W.scrapList, 9)
CraftingScrapBtn:Click()
W.run(40)
check("all 12 scrapped", W.bagCount(), 0)
