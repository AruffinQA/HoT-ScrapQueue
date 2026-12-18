-- If an item's tooltip can't be read, it is kept to be safe.
W.load()
for s = 1, 4 do W.put(1, s) end
W.unreadable["1:2"] = true
W.pickAll()
W.open()
W.run(4)
check("the unreadable item is not loaded", W.loaded(), "1:1,1:3,1:4")
CraftingScrapBtn:Click()
W.run(20)
check("the unreadable item is still in the bag", W.remaining(1, 1, 4), "2")
check("the player was told", chatHas("keeping it to be safe"), true)
