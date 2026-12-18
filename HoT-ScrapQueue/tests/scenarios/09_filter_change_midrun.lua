-- A filter ticked while a batch is being scrapped applies to the next batches.
W.load()
for i = 1, 14 do W.put(1, i, {catalyst = i <= 7 and "Bastion" or "Bandit"}) end
W.pickAll()
W.open()
W.run(0.4)
check("first batch loaded", #W.scrapList, 9)
CraftingScrapBtn:Click()
W.tickCatalyst("Bandit", true)                 -- while batch 1 is being scrapped
W.run(30)
check("the 5 Bandits that were not yet loaded were kept", W.remaining(1, 1, 14), "10,11,12,13,14")
