-- Always-on protections: Artifact / Legendary, and no item level or level below 10 (with exemptions).
W.load()
-- slot, label, options, should be scrapped
local cases = {
    {1,  "epic, item level 230",           {quality = 4, ilvl = 230},                         true},
    {2,  "ARTIFACT",                       {quality = 6, ilvl = 250},                         false},
    {3,  "LEGENDARY",                      {quality = 5, ilvl = 250},                         false},
    {13, "ARTIFACT as this server reports it (rarity 7, tooltip says Artifact)", {quality = 7, rarityLine = "Artifact", equip = "INVTYPE_FINGER", ilvl = 200}, false},
    {14, "rarity 6 (stock Artifact number)",                 {quality = 6, ilvl = 200},                          false},
    {15, "Artifact by tooltip word only (odd rarity number)", {quality = 3, rarityLine = "Artifact", ilvl = 200}, false},
    {16, "Legendary by tooltip word only",                   {quality = 3, rarityLine = "Legendary", ilvl = 200}, false},
    {4,  "green, no item level",           {quality = 2, equip = "INVTYPE_CHEST", noIlvl = true}, false},
    {5,  "green, item level 9",            {quality = 2, equip = "INVTYPE_CHEST", ilvl = 9},  false},
    {6,  "green, item level 10",           {quality = 2, equip = "INVTYPE_CHEST", ilvl = 10}, true},
    {7,  "grey, item level 5",             {quality = 0, equip = "INVTYPE_CHEST", ilvl = 5},  true},
    {8,  "grey, no item level",            {quality = 0, equip = "INVTYPE_CHEST", noIlvl = true}, true},
    {9,  "shirt, no item level",           {quality = 1, equip = "INVTYPE_BODY", noIlvl = true},  true},
    {10, "shirt, item level 1",            {quality = 1, equip = "INVTYPE_BODY", ilvl = 1},   true},
    {11, "Ornate Spyglass, no item level", {quality = 1, equip = "", name = "Ornate Spyglass", noIlvl = true}, true},
    {12, "white non-shirt, no item level", {quality = 1, equip = "INVTYPE_CHEST", noIlvl = true}, false},
}
for _, c in ipairs(cases) do W.put(1, c[1], c[3]) end
W.pickAll()
W.open()
W.run(4)                                       -- items without an item level line take ~2s to be judged
CraftingScrapBtn:Click()
W.run(30)
for _, c in ipairs(cases) do
    check(c[2] .. (c[4] and " is scrapped" or " is kept"), not W.has(1, c[1]), c[4])
end
