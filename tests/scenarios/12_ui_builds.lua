-- The panels build, show every catalyst, and the grid reflects the queue.
W.load()
for _, name in ipairs({"Bastion", "Champion", "Warden", "Grove", "Crusader", "Spellbreaker", "Physician",
        "Hierophant", "Bandit", "Skirmisher", "Marauder", "Soldier", "Prophet", "Sorcerer"}) do
    check("catalyst checkbox exists: " .. name, _G["HoTScrapQueueKeep" .. name] ~= nil, true)
end
check("item level box exists", HoTScrapQueueIlvlBox ~= nil, true)
check("slash command registered", type(SlashCmdList.HOTSCRAPQ), "function")
SlashCmdList.HOTSCRAPQ("")                      -- prints help, must not error
SlashCmdList.HOTSCRAPQ("debug")
W.put(0, 1, {catalyst = "Bastion", ilvl = 230})
SlashCmdList.HOTSCRAPQ("scan 0 1")             -- must not error on an item that isn't kept
check("scan reports the catalyst", chatHas("catalyst: Bastion"), true)
check("scan reports the item level", chatHas("item level: 230"), true)
