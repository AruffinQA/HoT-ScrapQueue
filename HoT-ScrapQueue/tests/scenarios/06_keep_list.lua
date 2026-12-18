-- Catalyst and item level filters: matching items are never loaded or scrapped.
W.load()
local cats  = {"Bastion", "Bandit", "Prophet", "Bastion", "Champion", "Sorcerer", "Bandit", "Warden", "Prophet", "Bastion", "Soldier", "Grove"}
local ilvls = {230, 230, 225, 240, 245, 230, 250, 238, 228, 232, 225, 230}
for i = 1, 12 do W.put(1, i, {catalyst = cats[i], ilvl = ilvls[i]}) end
W.pickAll()
W.tickCatalyst("Bastion", true)
W.tickCatalyst("Prophet", true)
W.setIlvl("225-228, 245+")
W.open()
W.run(1)
check("only unprotected items are loaded", W.loaded(), "1:12,1:2,1:6,1:8")
CraftingScrapBtn:Click()
W.run(30)
-- kept: Bastion 1,4,10  Prophet 3,9  item level 225-228: 3,11 (and 9)  item level 245+: 5,7
check("exactly the protected items remain", W.remaining(1, 1, 12), "1,3,4,5,7,9,10,11")
check("message reports the kept items", chatHas("8 kept by your filters"), true)
