-- If the cursor method does nothing, the addon falls back to a right-click style add and remembers it.
W.load()
W.addMode = "use"
for s = 1, 12 do W.put(1, s) end
W.pickAll()
W.open()
W.run(8)
check("9 loaded through UseContainerItem", #W.scrapList, 9)
CraftingScrapBtn:Click()
W.run(40)
check("all 12 scrapped", W.bagCount(), 0)
