-- An item the scrapper refuses is skipped; everything else still goes through.
W.load()
for s = 1, 6 do W.put(0, s) end
W.rejectLink = W.bags[0][3].link
W.pickAll()
W.open()
W.run(6)
check("5 loaded, the refused one is not", #W.scrapList, 5)
CraftingScrapBtn:Click()
W.run(15)
check("only the refused item is left", W.remaining(0, 1, 6), "3")
check("message mentions the refused item", chatHas("1 couldn't be added"), true)
