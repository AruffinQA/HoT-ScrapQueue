-- 20 picked items go through the scrapper as 9 + 9 + 2, and a full batch is loaded in one pass.
W.load()
for s = 1, 16 do W.put(0, s) end
for s = 1, 4 do W.put(1, s) end
W.pickAll()
W.open()
W.run(0.3)
check("whole first batch loaded within 0.3s", #W.scrapList, 9)
check("nothing destroyed before Scrap is clicked", W.bagCount(), 20)
CraftingScrapBtn:Click()           -- the player clicks Scrap
W.run(60)
check("every picked item scrapped", W.bagCount(), 0)
check("three batches", W.counts.clicks, 3)
check("each item added exactly once", W.counts.add, 20)
check("final message", chatHas("Done - 20 items scrapped."), true)
