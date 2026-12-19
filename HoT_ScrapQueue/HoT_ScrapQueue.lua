-- HoT Scrap Queue
-- Choose bag slots in the panel next to the Item Scrapper. When the scrapper opens, those items are
-- loaded into its 9 slots. When you click Scrap, the addon keeps refilling the scrapper (and clicking
-- Scrap again) until every chosen slot has been emptied. The 9x9 grid is just a view of the queue.

local ADDON = "HoT_ScrapQueue"
local MAX_SCRAP = 9          -- the real scrapper holds 9 items per batch
local GRID_N, CELL, GAP = 9, 25, 2
local SEL_COLS, SEL_CELL = 16, 17
local TICK = 0.03         -- how often the engine checks progress (seconds)
local SETTLE = 0.05       -- pause between a finished batch and loading the next one
local BATCH_TIMEOUT = 10     -- seconds to wait for a scrap to finish before giving up
local GOLD = {1, 0.82, 0.35}

local db
local panel, ui = nil, {}
local selCells, gridCells, bagLabels = {}, {}, {}
local layoutSig = ""
local installed, dirty = false, true
local session = {entries = {}, loaded = {}, skip = {}, scrapped = 0}
local engine = {state = "idle"}
local skipMsgs = 0

-- Called whenever the picks or the keep list change. The change is applied a moment later (so a burst
-- of clicks or typing becomes one update): see replan().
local function requestReplan()
    engine.replanAt = GetTime() + 0.4
    dirty = true
end

local BOX = {bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    insets = {left = 1, right = 1, top = 1, bottom = 1}}
local PANEL_BACKDROP = {bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14, insets = {left = 3, right = 3, top = 3, bottom = 3}}

local function msg(text) DEFAULT_CHAT_FRAME:AddMessage("|cffffd166Scrap Queue:|r " .. text) end

------------------------------------------------------------------------------------------------
-- the scrapper (client functions found by the probe: CraftingAddCursorScrapItem, CraftingScrap, ...)
------------------------------------------------------------------------------------------------
local function scrapperOpen()
    return CraftingScrapFrame and CraftingScrapFrame:IsVisible() and true or false
end

local function scrapCount()
    if CraftingGetNumScrapItems then
        local n = CraftingGetNumScrapItems()
        if type(n) == "number" then return n end
    end
    local c = 0
    if CraftingGetScrapItem then
        for i = 1, MAX_SCRAP do
            local v = CraftingGetScrapItem(i)
            if v and v ~= 0 and v ~= "" then c = c + 1 end
        end
    end
    return c
end

------------------------------------------------------------------------------------------------
-- keep list: catalysts and item levels that must never be scrapped
------------------------------------------------------------------------------------------------
local CATALYST_GROUPS = {
    {"Tank", {"Bastion", "Champion", "Warden", "Grove", "Crusader", "Spellbreaker"}},
    {"Healer", {"Physician", "Hierophant"}},
    {"Melee DPS", {"Bandit", "Skirmisher", "Marauder", "Soldier"}},
    {"Caster DPS", {"Prophet", "Sorcerer"}},
}
local CATALYST_BY_LOWER = {}
for _, group in ipairs(CATALYST_GROUPS) do
    for _, name in ipairs(group[2]) do CATALYST_BY_LOWER[name:lower()] = name end
end

-- Items without an item level (or below 10) are always kept, except grey items, shirts and these:
local EXEMPT_NAMES = {["ornate spyglass"] = true}

local scanCache = {}
local filterVersion = 1       -- bumped whenever a filter changes, so queued items get re-checked
local ilvlRanges, ilvlBad = {}, {}
local scanTip

-- Same switch HoT Stat Weights uses to show the Alt-only tooltip info all the time.
local function rangesShown()
    if GetItemRollRangesAlwaysShown then return GetItemRollRangesAlwaysShown() and true or false end
    local ok, value = pcall(GetCVar, "itemRollRangesAlwaysShown")
    return ok and tostring(value) == "1"
end

local function setRangesShown(on)
    if SetItemRollRangesAlwaysShown then
        SetItemRollRangesAlwaysShown(on)
    else
        pcall(SetCVar, "itemRollRangesAlwaysShown", on and "1" or "0")
    end
end

-- Reads an item's tooltip: its catalyst (the green line under the name) and its item level.
-- info.loaded is false while the tooltip data hasn't arrived yet.
local function scanItem(bag, slot, link, force)
    local key = bag .. ":" .. slot
    local cached = scanCache[key]
    if not force and cached and cached.link == link and GetTime() - cached.t < 30 then return cached end
    scanTip = scanTip or CreateFrame("GameTooltip", "HoTScrapQueueScanner", UIParent, "GameTooltipTemplate")
    local was = rangesShown()
    if not was then setRangesShown(true) end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:ClearLines()
    local ok = pcall(scanTip.SetBagItem, scanTip, bag, slot)
    if not was then setRangesShown(false) end
    local info = {link = link, t = GetTime(), lines = {}}
    local count = ok and scanTip:NumLines() or 0
    for i = 1, count do
        local fs = _G["HoTScrapQueueScannerTextLeft" .. i]
        local text = fs and fs:GetText()
        if text then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
            text = text:gsub("|r", "")
            text = text:gsub("^%s+", "")
            text = text:gsub("%s+$", "")
            info.lines[#info.lines + 1] = text
            if i >= 2 then
                if not info.rarityLine then
                    local word = text:lower()
                    if word == "artifact" or word == "legendary" then info.rarityLine = word end
                end
                if not info.catalyst then
                    local lower = text:lower()
                    info.catalyst = CATALYST_BY_LOWER[lower]
                        or CATALYST_BY_LOWER[lower:match("^catalyst:%s*(.+)$") or ""]
                        or CATALYST_BY_LOWER[lower:match("^(.-)%s+catalyst$") or ""]
                end
                if not info.ilvl then
                    local n = text:match("^Item Level%s+(%d+)")
                    if n then info.ilvl = tonumber(n) end
                end
            end
        end
    end
    scanTip:Hide()
    local itemName, _, quality, _, _, _, _, _, equipLoc = GetItemInfo(link)
    local linkName = link:match("%[(.-)%]")
    info.quality, info.equipLoc = quality, equipLoc
    info.exempt = (quality == 0) or (equipLoc == "INVTYPE_BODY")
        or (itemName ~= nil and EXEMPT_NAMES[itemName:lower()] == true)
        or (linkName ~= nil and EXEMPT_NAMES[linkName:lower()] == true)
    info.basic = (count >= 2) and itemName ~= nil           -- the ordinary tooltip is there
    info.loaded = info.basic and (info.ilvl ~= nil or info.exempt) -- ...and so is everything we need
    scanCache[key] = info
    return info
end

-- "230", "225-240" and "245+" separated by commas or spaces
local function parseIlvl(text)
    local ranges, bad = {}, {}
    for token in (text or ""):gmatch("[^,;%s]+") do
        local a, b = token:match("^(%d+)%-(%d+)$")
        if a then
            a, b = tonumber(a), tonumber(b)
            if a > b then a, b = b, a end
            ranges[#ranges + 1] = {a, b}
        else
            local lo = token:match("^(%d+)%+$")
            if lo then
                ranges[#ranges + 1] = {tonumber(lo), math.huge}
            elseif token:match("^%d+$") then
                local n = tonumber(token)
                ranges[#ranges + 1] = {n, n}
            else
                bad[#bad + 1] = token
            end
        end
    end
    return ranges, bad
end

local function ilvlLabel(r)
    if r[2] == math.huge then return r[1] .. "+" end
    if r[1] == r[2] then return tostring(r[1]) end
    return r[1] .. "-" .. r[2]
end

-- Always on: Artifact and Legendary items (rarity 5 and up), and anything without an item level (or below 10) unless
-- it is a grey item, a shirt or an exempt name. After those, your own keep list.
local function protectReason(info)
    -- This server reports Legendary as rarity 5 and Artifact as 7 (stock 3.3.5 uses 6), so protect
    -- everything from 5 up, and also go by the word in the tooltip.
    if info.quality == 5 or info.rarityLine == "legendary" then return "Legendary rarity" end
    if (info.quality and info.quality >= 6) or info.rarityLine == "artifact" then return "Artifact rarity" end
    if info.catalyst and db.keepCat[info.catalyst] then return info.catalyst .. " catalyst" end
    if info.ilvl then
        for _, r in ipairs(ilvlRanges) do
            if info.ilvl >= r[1] and info.ilvl <= r[2] then return "item level " .. info.ilvl end
        end
    end
    if not info.exempt then
        if not info.ilvl then return "no item level" end
        if info.ilvl < 10 then return "item level below 10" end
    end
end

-- for display only: uses the cache and never waits
local function cachedReason(bag, slot, link)
    if not link then return nil end
    local info = scanItem(bag, slot, link, false)
    if not (info.loaded or info.basic) then return nil end
    return protectReason(info)
end

------------------------------------------------------------------------------------------------
-- the queue
------------------------------------------------------------------------------------------------
local function collectEntries()
    local list = {}
    for key in pairs(db.sel) do
        local b, s = key:match("^(%d+):(%d+)$")
        b, s = tonumber(b), tonumber(s)
        if b and s then
            local link = GetContainerItemLink(b, s)
            if link then
                local tex, count, _, quality = GetContainerItemInfo(b, s)
                list[#list + 1] = {bag = b, slot = s, link = link, key = key, tex = tex, count = count, quality = quality}
            end
        end
    end
    table.sort(list, function(a, c)
        if a.bag ~= c.bag then return a.bag < c.bag end
        return a.slot < c.slot
    end)
    return list
end

-- A run works from a snapshot, and only touches a slot while it still holds the very same item.
-- Loot that lands in an emptied slot later is never scrapped.
local function snapshot()
    session.entries = collectEntries()
    session.loaded, session.skip, session.scrapped = {}, {}, 0
    skipMsgs = 0
end

-- Decide whether a queued item is on the keep list. Fresh data is read from the tooltip; if it
-- hasn't loaded after 2 seconds the item is kept, to be safe.
local function resolve(e)
    e.protect = nil
    local info = scanItem(e.bag, e.slot, e.link, true)
    if info.loaded then
        e.protect = protectReason(info)
        e.checked = filterVersion
        return
    end
    e.readStart = e.readStart or GetTime()
    if GetItemStatGroup then pcall(GetItemStatGroup, e.link) end
    if GetTime() - e.readStart > 2 then
        if info.basic then
            -- the tooltip is there but has no item level line: that is an item without an item level
            e.protect = protectReason(info)
        else
            e.protect = "couldn't read its tooltip"
            if skipMsgs < 5 then
                skipMsgs = skipMsgs + 1
                msg("Couldn't read " .. e.link .. " - keeping it to be safe.")
            end
        end
        e.checked = filterVersion
    end
end

local function entryStatus(e)
    if GetContainerItemLink(e.bag, e.slot) ~= e.link then return "done" end
    if session.skip[e.key] then return "skipped" end
    if session.loaded[e.key] then return "loaded" end
    if e.protect then return "protected" end
    return "waiting"
end

-- returns the next item to scrap, or nil plus true if some items are still being read
local function nextWaiting()
    local pending
    for _, e in ipairs(session.entries) do
        local st = entryStatus(e)
        if st == "waiting" or st == "protected" then
            if e.checked ~= filterVersion then
                resolve(e)
                st = entryStatus(e)
            end
            if st == "waiting" then
                if e.checked == filterVersion then return e end
                pending = true
            end
        end
    end
    return nil, pending
end

local function hasMore()
    local e, pending = nextWaiting()
    return e ~= nil or pending == true
end

local function loadedGone()
    for _, e in ipairs(session.entries) do
        if session.loaded[e.key] and GetContainerItemLink(e.bag, e.slot) == e.link then return false end
    end
    return true
end

local function countStatus(which)
    local n = 0
    for _, e in ipairs(session.entries) do
        if entryStatus(e) == which then n = n + 1 end
    end
    return n
end

------------------------------------------------------------------------------------------------
-- engine
------------------------------------------------------------------------------------------------
local function setStatus(text)
    engine.statusText = text
    dirty = true
end

local function stopEngine(reason)
    if engine.pending then
        if CursorHasItem() then ClearCursor() end
        engine.pending = nil
    end
    engine.state, engine.running, engine.autoClick = "idle", false, false
    session.loaded = {}
    setStatus(reason or "Stopped.")
end

local function startFill(autoClick, running)
    engine.state, engine.autoClick, engine.running, engine.t = "fill", autoClick, running, GetTime()
    setStatus("Filling the scrapper...")
end

-- Re-reads the picks, then makes the scrapper match them and the keep list.
local function rebuildEntries()
    session.entries = collectEntries()
    for key in pairs(session.skip) do
        if not db.sel[key] then session.skip[key] = nil end
    end
end

-- true if something already loaded in the scrapper is no longer allowed (unpicked, or now on the keep list)
local function loadedConflict()
    for key in pairs(session.loaded) do
        if not db.sel[key] then return true end
    end
    for _, e in ipairs(session.entries) do
        if session.loaded[e.key] then
            resolve(e)
            if e.protect then return true end
        end
    end
    return false
end

local function startPurge()
    engine.state, engine.t, engine.purgeTries = "purge", GetTime(), 1
    if CraftingRemoveScrapItem then
        for i = MAX_SCRAP, 1, -1 do pcall(CraftingRemoveScrapItem, i) end
    end
end

local function replan()
    local st = engine.state
    if st == "scrapwait" or st == "gap" or st == "purge" then return end -- a batch is in flight; later batches use the new rules
    if st == "idle" then
        if not db.autoFill or scrapCount() > 0 then return end
        snapshot()
        engine.batch = 1
        if hasMore() then
            startFill(false, false)
        elseif #session.entries > 0 then
            setStatus("Nothing to scrap - everything queued is on your keep list.")
        end
        return
    end
    -- filling or ready: the batch hasn't been started yet, so it can still be changed
    if engine.pending then
        if CursorHasItem() then ClearCursor() end
        engine.pending = nil
    end
    rebuildEntries()
    if loadedConflict() then
        setStatus("Keep list changed - reloading the scrapper...")
        startPurge()
    else
        engine.state, engine.t = "fill", GetTime() -- top up with anything newly picked
        setStatus("Filling the scrapper...")
    end
end

-- Two ways to add an item; whichever works is remembered for the rest of the run.
local function methodFor(e)
    local first = session.method or "cursor"
    if (e.attempt or 1) <= 1 then return first end
    return first == "cursor" and "use" or "cursor"
end

-- returns true when an add was attempted, false when it couldn't be tried, nil when the cursor is busy
local function addToScrapper(e)
    if CursorHasItem() then return nil end -- you're holding something; don't touch it
    local method = methodFor(e)
    if method == "cursor" then
        PickupContainerItem(e.bag, e.slot)
        if not CursorHasItem() then return false end
        CraftingAddCursorScrapItem()
        if CursorHasItem() then ClearCursor() end
    else
        UseContainerItem(e.bag, e.slot)
    end
    e.method = method
    return true
end

local function clickScrap()
    local btn = CraftingScrapBtn
    if not btn then stopEngine("Scrap button not found.") return end
    if btn.IsEnabled and not btn:IsEnabled() then
        if GetTime() - engine.t > 4 then stopEngine("The Scrap button stayed disabled.") end
        return
    end
    engine.clicking = true
    local ok, err = pcall(btn.Click, btn)
    engine.clicking = false
    if not ok then stopEngine("Couldn't click Scrap: " .. tostring(err)) return end
    engine.state, engine.t = "scrapwait", GetTime()
    engine.clickedAt = engine.t
    if engine.timing and engine.doneAt then
        msg(string.format("addon: refilled and re-clicked Scrap %.2fs after the batch finished", engine.t - engine.doneAt))
    end
    setStatus("Scrapping... (batch " .. (engine.batch or 1) .. ")")
end

local function batchDone()
    session.loaded = {}
    engine.doneAt = GetTime()
    if engine.timing and engine.clickedAt then
        msg(string.format("batch %d: the game took %.2fs to scrap it", engine.batch or 1, engine.doneAt - engine.clickedAt))
    end
    if hasMore() then
        engine.state, engine.nextAt = "gap", GetTime() + SETTLE
        engine.batch = (engine.batch or 1) + 1
        setStatus("Next batch...")
    else
        local done, skipped, kept = countStatus("done"), countStatus("skipped"), countStatus("protected")
        local text = "Done - " .. done .. " item" .. (done == 1 and "" or "s") .. " scrapped."
        if done == 0 and kept > 0 then
            text = "Nothing to scrap - all " .. kept .. " queued item" .. (kept == 1 and " is" or "s are") .. " on your keep list."
        elseif kept > 0 then
            text = text .. " " .. kept .. " kept by your filters."
        end
        if skipped > 0 then text = text .. " " .. skipped .. " couldn't be added." end
        stopEngine(text)
        msg(text)
    end
end

local function finishFill()
    local n = scrapCount()
    if n == 0 then
        if nextWaiting() then
            stopEngine("Nothing could be added to the scrapper.")
        else
            batchDone()
        end
        return
    end
    engine.state, engine.t = "ready", GetTime()
    if engine.autoClick then
        setStatus("Starting scrap...")
        clickScrap() -- straight away; if the button is still busy the "ready" state keeps retrying
    else
        setStatus("Loaded " .. n .. " - click Scrap.")
    end
end

local function tick()
    if engine.replanAt and GetTime() >= engine.replanAt then
        engine.replanAt = nil
        if scrapperOpen() then replan() end
    end
    if engine.state == "idle" then
        -- if the scrapper is empty nothing is loaded, whatever we remembered
        if next(session.loaded) and scrapCount() == 0 then session.loaded = {} end
        return
    end
    if not scrapperOpen() then
        stopEngine("Scrapper closed.")
        return
    end
    local now, s = GetTime(), engine.state
    if s == "fill" then
        -- Add everything that fits in one go. If the client registers each add immediately (the normal
        -- case) the whole batch is loaded within a single tick; any add that doesn't register at once
        -- is confirmed on its own before continuing.
        local count = scrapCount()
        while count < MAX_SCRAP do
            local e, pendingRead = nextWaiting()
            if not e then
                if pendingRead then return end -- still reading some tooltips; try again next tick
                break
            end
            local tried = addToScrapper(e)
            if tried == nil then return end -- cursor busy, try again next tick
            if not tried then
                e.attempt = (e.attempt or 1) + 1
                if e.attempt > 2 then session.skip[e.key] = true else return end
            else
                local after = scrapCount()
                if after > count then
                    session.loaded[e.key] = true
                    session.method = session.method or e.method
                    count = after
                else
                    -- not registered yet: confirm this one before adding more
                    engine.pending, engine.before, engine.t, engine.state = e, count, now, "addwait"
                    setStatus("Filling the scrapper... (" .. count + 1 .. "/" .. MAX_SCRAP .. ")")
                    return
                end
            end
        end
        finishFill()
    elseif s == "addwait" then
        local e = engine.pending
        if scrapCount() > engine.before then
            session.loaded[e.key] = true
            session.method = session.method or e.method
            engine.pending, engine.state = nil, "fill"
        elseif now - engine.t > 0.8 then
            engine.pending, engine.state = nil, "fill"
            e.attempt = (e.attempt or 1) + 1
            if e.attempt > 2 then
                session.skip[e.key] = true
                if skipMsgs < 5 then
                    skipMsgs = skipMsgs + 1
                    msg("The scrapper wouldn't take " .. e.link .. " - skipping it.")
                end
            end
        end
    elseif s == "ready" then
        if scrapCount() == 0 then
            stopEngine("The scrapper was emptied.")
        elseif engine.autoClick then
            clickScrap()
        end
    elseif s == "gap" then
        if now >= engine.nextAt then startFill(engine.running and db.autoContinue, engine.running) end
    elseif s == "purge" then
        if scrapCount() == 0 then
            session.loaded = {}
            startFill(engine.autoClick, engine.running)
        elseif now - engine.t > 0.8 then
            if (engine.purgeTries or 1) >= 2 then
                stopEngine("Couldn't empty the scrapper. Switch tabs and back, or click Refill.")
                msg("Couldn't empty the scrapper by itself. Switch tabs and back, or click Refill.")
            else
                engine.purgeTries, engine.t = 2, now
                if CraftingRemoveScrapItem then
                    for _ = 1, scrapCount() do pcall(CraftingRemoveScrapItem, 1) end
                end
            end
        end
    elseif s == "scrapwait" then
        if scrapCount() == 0 and loadedGone() then
            batchDone()
        elseif now - engine.t > BATCH_TIMEOUT then
            stopEngine("The scrapper didn't finish. If your clicks are needed for each batch, turn off Auto-continue.")
        end
    end
end

-- You pressed the real Scrap button. A run only starts when the batch came from the queue, so
-- scrapping something by hand can never kick off the queue.
local function onScrapClicked()
    if engine.clicking or not db then return end
    if not next(session.loaded) then return end
    if engine.pending then
        if CursorHasItem() then ClearCursor() end
        engine.pending = nil
    end
    engine.running, engine.batch = true, engine.batch or 1
    engine.state, engine.t = "scrapwait", GetTime()
    engine.clickedAt = engine.t
    setStatus("Scrapping... (batch " .. engine.batch .. ")")
end

local function onOpen()
    dirty = true
    if engine.state ~= "idle" then return end
    if db.autoFill and scrapCount() == 0 then
        snapshot()
        engine.batch = 1
        if hasMore() then
            startFill(false, false)
        elseif #session.entries > 0 then
            setStatus("Nothing to scrap - everything queued is on your keep list.")
        end
    end
end

local function onClose()
    if engine.state ~= "idle" then stopEngine("Scrapper closed.") end
end

local function manualRefill()
    if not scrapperOpen() then msg("Open the Item Scrapper first.") return end
    if engine.state ~= "idle" then stopEngine("Restarted.") end
    snapshot()
    engine.batch = 1
    if hasMore() then
        startFill(false, false)
    elseif #session.entries > 0 then
        setStatus("Nothing to scrap - everything queued is on your keep list.")
    else
        setStatus("Nothing queued - pick some bag slots below.")
    end
end

------------------------------------------------------------------------------------------------
-- UI
------------------------------------------------------------------------------------------------
local function tipItem(self, bag, slot, link)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if bag and GetContainerItemLink(bag, slot) then
        GameTooltip:SetBagItem(bag, slot)
    elseif link then
        GameTooltip:SetHyperlink(link)
    else
        GameTooltip:SetText("Empty slot", 0.7, 0.7, 0.7)
    end
end

local function makeGridCell(parent, index)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(CELL, CELL)
    c:SetBackdrop(BOX)
    c:SetBackdropColor(0.04, 0.04, 0.05, 1)
    c:SetBackdropBorderColor(0.2, 0.2, 0.22, 1)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.count = c:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    c.count:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.check = c:CreateTexture(nil, "OVERLAY")
    c.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    c.check:SetPoint("CENTER")
    c.check:SetSize(CELL, CELL)
    c.check:Hide()
    c:SetScript("OnEnter", function(self)
        if self.entry then
            tipItem(self, self.entry.bag, self.entry.slot, self.entry.link)
            if self.entry.protect then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Kept: " .. self.entry.protect, 0.4, 0.7, 1)
            end
            GameTooltip:Show()
        end
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

local function toggleSlot(bag, slot)
    local key = bag .. ":" .. slot
    if db.sel[key] then db.sel[key] = nil else db.sel[key] = true end
    requestReplan()
end

local function makeSelCell(parent)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(SEL_CELL - 1, SEL_CELL - 1)
    c:SetBackdrop(BOX)
    c:SetBackdropColor(0.04, 0.04, 0.05, 1)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.mark = c:CreateTexture(nil, "OVERLAY")
    c.mark:SetTexture(0.2, 1, 0.3, 0.28)
    c.mark:SetAllPoints()
    c:RegisterForClicks("LeftButtonUp")
    c:SetScript("OnClick", function(self) toggleSlot(self.bag, self.slot) end)
    c:SetScript("OnEnter", function(self)
        tipItem(self, self.bag, self.slot)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to " .. (db.sel[self.bag .. ":" .. self.slot] and "remove from" or "add to") .. " the scrap queue.", 0.6, 0.9, 0.6)
        if db.sel[self.bag .. ":" .. self.slot] then
            local reason = cachedReason(self.bag, self.slot, GetContainerItemLink(self.bag, self.slot))
            if reason then GameTooltip:AddLine("Kept (never scrapped): " .. reason, 0.4, 0.7, 1) end
        end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

local function selectBag(bag, on)
    for slot = 1, GetContainerNumSlots(bag) do
        local key = bag .. ":" .. slot
        if on then
            if GetContainerItemLink(bag, slot) then db.sel[key] = true end
        else
            db.sel[key] = nil
        end
    end
    requestReplan()
end

local function makeBagLabel(parent)
    local l = CreateFrame("Button", nil, parent)
    l:SetSize(22, SEL_CELL - 1)
    l.fs = l:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l.fs:SetPoint("LEFT")
    l:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    l:SetScript("OnClick", function(self, button) selectBag(self.bag, button ~= "RightButton") end)
    l:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Bag " .. self.bag, 1, 1, 1)
        GameTooltip:AddLine("Click: queue every item in this bag", 0.6, 0.9, 0.6)
        GameTooltip:AddLine("Right-click: clear this bag", 0.9, 0.7, 0.7)
        GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return l
end

local function layoutSignature()
    local t = {}
    for b = 0, 4 do t[#t + 1] = tostring(GetContainerNumSlots(b)) end
    return table.concat(t, ",")
end

local SEL_TOP, CONTROLS_H = 350, 96

local function buildSelector()
    local sig = layoutSignature()
    if sig == layoutSig then return end
    layoutSig = sig
    for _, c in ipairs(selCells) do c:Hide() end
    for _, l in ipairs(bagLabels) do l:Hide() end
    local used, row = 0, 0
    for bag = 0, 4 do
        local n = GetContainerNumSlots(bag) or 0
        if n > 0 then
            local label = bagLabels[bag + 1]
            if not label then label = makeBagLabel(ui.selTop) bagLabels[bag + 1] = label end
            label.bag = bag
            label.fs:SetText(bag == 0 and "BP" or tostring(bag))
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", ui.selTop, "TOPLEFT", 0, -row * SEL_CELL)
            label:Show()
            for slot = 1, n do
                used = used + 1
                local c = selCells[used]
                if not c then c = makeSelCell(ui.selTop) selCells[used] = c end
                c.bag, c.slot = bag, slot
                local col = (slot - 1) % SEL_COLS
                local r = row + math.floor((slot - 1) / SEL_COLS)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", ui.selTop, "TOPLEFT", 24 + col * SEL_CELL, -r * SEL_CELL)
                c:Show()
            end
            row = row + math.ceil(n / SEL_COLS)
        end
    end
    panel:SetHeight(SEL_TOP + row * SEL_CELL + 12 + CONTROLS_H)
end

local function updateSelector()
    for _, c in ipairs(selCells) do
        if c:IsShown() then
            local link = GetContainerItemLink(c.bag, c.slot)
            local tex = link and GetContainerItemInfo(c.bag, c.slot)
            local sel = db.sel[c.bag .. ":" .. c.slot]
            if tex then c.icon:SetTexture(tex) c.icon:Show() else c.icon:Hide() end
            c.icon:SetAlpha(sel and 1 or 0.5)
            local reason = sel and cachedReason(c.bag, c.slot, link)
            if reason then
                c:SetBackdropBorderColor(0.35, 0.65, 1, 1)
                c.mark:SetTexture(0.3, 0.6, 1, 0.3)
                c.mark:Show()
            elseif sel then
                c:SetBackdropBorderColor(1, 0.82, 0, 1)
                c.mark:SetTexture(0.2, 1, 0.3, 0.28)
                c.mark:Show()
            else
                c:SetBackdropBorderColor(0.22, 0.22, 0.25, 1)
                c.mark:Hide()
            end
        end
    end
end

local function updateGrid()
    local running = engine.state ~= "idle"
    local list = running and session.entries or collectEntries()
    local kept = 0
    if not running then
        for _, e in ipairs(list) do
            e.protect = cachedReason(e.bag, e.slot, e.link)
            if e.protect then kept = kept + 1 end
        end
    else
        kept = countStatus("protected")
    end
    for i = 1, GRID_N * GRID_N do
        local c = gridCells[i]
        local e = list[i]
        c.entry = e
        if e then
            local status
            if running then
                if e.checked ~= filterVersion then
                    local st0 = entryStatus(e)
                    if st0 == "waiting" or st0 == "protected" then
                        e.protect = cachedReason(e.bag, e.slot, e.link) -- preview; the real check happens at fill time
                    end
                end
                status = entryStatus(e)
            else
                status = e.protect and "protected" or "waiting"
            end
            c.icon:SetTexture(e.tex or "Interface\\Icons\\INV_Misc_QuestionMark")
            c.icon:Show()
            c.count:SetText((e.count and e.count > 1) and tostring(e.count) or "")
            c.icon:SetAlpha(status == "done" and 0.35 or (status == "protected" and 0.6 or 1))
            if status == "done" then c.check:Show() else c.check:Hide() end
            if status == "loaded" then c:SetBackdropBorderColor(1, 0.82, 0, 1)
            elseif status == "done" then c:SetBackdropBorderColor(0.3, 0.9, 0.4, 1)
            elseif status == "skipped" then c:SetBackdropBorderColor(0.9, 0.25, 0.25, 1)
            elseif status == "protected" then c:SetBackdropBorderColor(0.35, 0.65, 1, 1)
            else c:SetBackdropBorderColor(0.45, 0.45, 0.5, 1) end
            c:Show()
        else
            c.icon:Hide()
            c.count:SetText("")
            c.check:Hide()
            c:SetBackdropBorderColor(0.14, 0.14, 0.16, 1)
        end
    end
    local total = #list
    local keptText = kept > 0 and (", " .. kept .. " kept") or ""
    if running then
        kept = countStatus("protected")
        keptText = kept > 0 and (", " .. kept .. " kept") or ""
        ui.gridHeader:SetText(string.format("Queue: %d / %d scrapped%s", countStatus("done"), total - kept, keptText))
    else
        local n = total - kept
        ui.gridHeader:SetText(string.format("Queue: %d to scrap%s", n, keptText))
    end
    if ui.keepSummary then
        ui.keepSummary:SetText(string.format("Keeping %d of your %d picked items", kept, total))
    end
    if total > GRID_N * GRID_N then
        ui.more:SetText("+" .. (total - GRID_N * GRID_N) .. " more not shown")
    else
        ui.more:SetText("")
    end
end

local function refreshUI()
    if not panel or not panel:IsShown() then return end
    buildSelector()
    updateSelector()
    updateGrid()
    ui.status:SetText(engine.statusText or "Ready.")
end

local function makeCheck(name, text, y, key)
    local cb = CreateFrame("CheckButton", name, panel, "UICheckButtonTemplate")
    cb:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, y)
    cb:SetSize(24, 24)
    _G[name .. "Text"]:SetText(text)
    cb:SetChecked(db[key] and true or false)
    cb:SetScript("OnClick", function(self) db[key] = self:GetChecked() and true or false end)
    return cb
end

local function makeButton(text, x, onClick)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(92, 22)
    b:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", x, 12)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function updateIlvlInfo()
    if #ilvlBad > 0 then
        ui.ilvlInfo:SetText("|cffff6666Can't read: " .. table.concat(ilvlBad, " ") .. "|r")
    elseif #ilvlRanges == 0 then
        ui.ilvlInfo:SetText("230 = exactly 230    230+ = 230 and above    225-240 = a range")
    else
        local parts = {}
        for _, r in ipairs(ilvlRanges) do parts[#parts + 1] = ilvlLabel(r) end
        ui.ilvlInfo:SetText("Keeping item level " .. table.concat(parts, ", ") .. "  (N+ means N and above)")
    end
end

local function filterChanged()
    filterVersion = filterVersion + 1
    requestReplan()
end

local function buildFilterPanel()
    local fp = CreateFrame("Frame", "HoTScrapQueueFilterPanel", CraftingScrapFrame)
    fp:SetSize(250, 526)
    fp:SetPoint("TOPRIGHT", CraftingFrame, "TOPLEFT", 2, -18)
    fp:SetBackdrop(PANEL_BACKDROP)
    fp:SetBackdropColor(0.025, 0.067, 0.072, 0.95)
    fp:SetBackdropBorderColor(0.82, 0.65, 0.36)
    fp:EnableMouse(true)

    local title = fp:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", fp, "TOPLEFT", 14, -12)
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    title:SetText("Keep List")
    local sub = fp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", fp, "TOPLEFT", 14, -36)
    sub:SetSize(222, 26)
    sub:SetJustifyH("LEFT")
    sub:SetJustifyV("TOP")
    sub:SetText("Items with a ticked catalyst, or a listed item level, are skipped and never scrapped.")

    ui.cats = {}
    local y = -72
    for _, group in ipairs(CATALYST_GROUPS) do
        local label = fp:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", fp, "TOPLEFT", 14, y)
        label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        label:SetText(group[1])
        y = y - 16
        for i, name in ipairs(group[2]) do
            local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
            local cbName = "HoTScrapQueueKeep" .. name
            local cb = CreateFrame("CheckButton", cbName, fp, "UICheckButtonTemplate")
            cb:SetSize(22, 22)
            cb:SetPoint("TOPLEFT", fp, "TOPLEFT", 10 + col * 114, y - row * 22)
            _G[cbName .. "Text"]:SetText(name)
            cb:SetChecked(db.keepCat[name] and true or false)
            cb:SetScript("OnClick", function(self)
                db.keepCat[name] = self:GetChecked() and true or nil
                filterChanged()
            end)
            ui.cats[name] = cb
        end
        y = y - math.ceil(#group[2] / 2) * 22 - 6
    end

    local ilvlLabelFs = fp:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ilvlLabelFs:SetPoint("TOPLEFT", fp, "TOPLEFT", 14, y - 2)
    ilvlLabelFs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    ilvlLabelFs:SetText("Item levels to keep")
    y = y - 22
    local box = CreateFrame("EditBox", "HoTScrapQueueIlvlBox", fp, "InputBoxTemplate")
    box:SetSize(206, 20)
    box:SetPoint("TOPLEFT", fp, "TOPLEFT", 22, y)
    box:SetAutoFocus(false)
    box:SetMaxLetters(80)
    box:SetText(db.keepIlvlText or "")
    ui.ilvlInfo = fp:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.ilvlInfo:SetPoint("TOPLEFT", fp, "TOPLEFT", 14, y - 24)
    ui.ilvlInfo:SetSize(222, 36)
    ui.ilvlInfo:SetJustifyH("LEFT")
    ui.ilvlInfo:SetJustifyV("TOP")
    updateIlvlInfo()
    box:SetScript("OnTextChanged", function(self)
        db.keepIlvlText = self:GetText()
        ilvlRanges, ilvlBad = parseIlvl(db.keepIlvlText)
        updateIlvlInfo()
        filterChanged()
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    ui.ilvlBox = box

    local always = fp:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    always:SetPoint("BOTTOMLEFT", fp, "BOTTOMLEFT", 14, 64)
    always:SetSize(222, 48)
    always:SetJustifyH("LEFT")
    always:SetJustifyV("BOTTOM")
    always:SetText("Always kept: Artifact and Legendary items, and items with no item level or below 10 (grey items, shirts and the Ornate Spyglass are exempt from that last rule).")
    ui.keepSummary = fp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.keepSummary:SetPoint("BOTTOMLEFT", fp, "BOTTOMLEFT", 14, 44)
    ui.keepSummary:SetSize(222, 14)
    ui.keepSummary:SetJustifyH("LEFT")

    local clear = CreateFrame("Button", nil, fp, "UIPanelButtonTemplate")
    clear:SetSize(110, 22)
    clear:SetPoint("BOTTOMLEFT", fp, "BOTTOMLEFT", 14, 14)
    clear:SetText("Clear filters")
    clear:SetScript("OnClick", function()
        db.keepCat = {}
        for _, cb in pairs(ui.cats) do cb:SetChecked(false) end
        ui.ilvlBox:SetText("")
        filterChanged()
    end)
end

local function buildPanel()
    panel = CreateFrame("Frame", "HoTScrapQueuePanel", CraftingScrapFrame)
    panel:SetSize(330, SEL_TOP + 150 + CONTROLS_H)
    panel:SetPoint("TOPLEFT", CraftingFrame, "TOPRIGHT", -2, -18)
    panel:SetBackdrop(PANEL_BACKDROP)
    panel:SetBackdropColor(0.025, 0.067, 0.072, 0.95)
    panel:SetBackdropBorderColor(0.82, 0.65, 0.36)
    panel:EnableMouse(true)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -12)
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    title:SetText("Scrap Queue")
    ui.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.status:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -36)
    ui.status:SetSize(302, 24)
    ui.status:SetJustifyH("LEFT")
    ui.status:SetJustifyV("TOP")

    ui.gridHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.gridHeader:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -64)
    ui.more = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.more:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -66)
    local gridWidth = GRID_N * CELL + (GRID_N - 1) * GAP
    local gx = (330 - gridWidth) / 2
    for i = 1, GRID_N * GRID_N do
        local c = makeGridCell(panel, i)
        local col, row = (i - 1) % GRID_N, math.floor((i - 1) / GRID_N)
        c:SetPoint("TOPLEFT", panel, "TOPLEFT", gx + col * (CELL + GAP), -84 - row * (CELL + GAP))
        gridCells[i] = c
    end

    local selHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    selHeader:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -(SEL_TOP - 22))
    selHeader:SetText("Your bags - click slots to queue them")
    ui.selTop = CreateFrame("Frame", nil, panel)
    ui.selTop:SetSize(1, 1)
    ui.selTop:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -SEL_TOP)

    makeCheck("HoTScrapQueueAutoFill", "Fill automatically when the scrapper opens", 62, "autoFill")
    makeCheck("HoTScrapQueueAutoContinue", "Keep going after I click Scrap (auto-click)", 40, "autoContinue")
    makeButton("Refill", 12, manualRefill)
    makeButton("Stop", 119, function() stopEngine("Stopped.") end)
    makeButton("Clear picks", 226, function()
        db.sel = {}
        requestReplan()
    end)
    buildFilterPanel()
end

------------------------------------------------------------------------------------------------
-- hooking into the game's scrapper
------------------------------------------------------------------------------------------------
local function tryInstall()
    if installed or not db then return installed end
    if not (CraftingFrame and CraftingScrapFrame and CraftingScrapBtn and CraftingAddCursorScrapItem) then
        return false
    end
    buildPanel()
    CraftingScrapFrame:HookScript("OnShow", onOpen)
    CraftingScrapFrame:HookScript("OnHide", onClose)
    CraftingScrapBtn:HookScript("OnClick", onScrapClicked)
    installed = true
    if CraftingScrapFrame:IsVisible() then onOpen() end
    return true
end

SLASH_HOTSCRAPQ1 = "/scrapq"
SlashCmdList.HOTSCRAPQ = function(arg)
    arg = (arg or ""):lower()
    if arg:match("^debug") then
        msg("scrapper functions: Add=" .. type(CraftingAddCursorScrapItem) .. " Scrap=" .. type(CraftingScrap)
            .. " Num=" .. type(CraftingGetNumScrapItems) .. " Get=" .. type(CraftingGetScrapItem))
        if CraftingGetNumScrapItems then msg("CraftingGetNumScrapItems() -> " .. tostring(CraftingGetNumScrapItems())) end
        if CraftingGetScrapItem then
            for i = 1, MAX_SCRAP do
                local r = {CraftingGetScrapItem(i)}
                local parts = {}
                for j = 1, math.max(#r, 1) do parts[j] = tostring(r[j]) end
                msg("CraftingGetScrapItem(" .. i .. ") -> " .. table.concat(parts, ", "))
            end
        end
        msg("engine state: " .. engine.state .. "  method: " .. tostring(session.method))
    elseif arg:match("^scan") then
        local b, sl = arg:match("scan%s+(%d+)%s+(%d+)")
        if not b then msg("usage: /scrapq scan <bag> <slot>   (bag 0 is the backpack)") return end
        b, sl = tonumber(b), tonumber(sl)
        local link = GetContainerItemLink(b, sl)
        if not link then msg("that slot is empty") return end
        local info = scanItem(b, sl, link, true)
        for i, line in ipairs(info.lines) do msg(i .. ": " .. line) end
        msg("-> rarity: " .. tostring(info.quality) .. "   tooltip rarity word: " .. tostring(info.rarityLine) .. "   slot type: " .. tostring(info.equipLoc)
            .. "   exempt from the no-item-level rule: " .. tostring(info.exempt))
        msg("-> catalyst: " .. tostring(info.catalyst) .. "   item level: " .. tostring(info.ilvl)
            .. "   readable: " .. tostring(info.loaded) .. "   kept: " .. tostring((protectReason(info))))
    elseif arg:match("^timing") then
        engine.timing = not engine.timing
        msg("Timing messages " .. (engine.timing and "ON: each batch now reports how long the game and the addon took." or "off."))
    elseif arg:match("^remove") then
        msg("scrapper holds " .. scrapCount() .. " item(s); trying CraftingRemoveScrapItem...")
        if not CraftingRemoveScrapItem then msg("CraftingRemoveScrapItem doesn't exist.") return end
        for i = MAX_SCRAP, 1, -1 do
            local ok, err = pcall(CraftingRemoveScrapItem, i)
            if not ok then msg("remove(" .. i .. ") error: " .. tostring(err)) break end
        end
        msg("now holds " .. scrapCount() .. " (it may take a moment to update)")
    elseif arg:match("^clear") then
        db.sel = {}
        dirty = true
        msg("Selection cleared.")
    else
        msg("Open the Item Scrapper; the queue panel appears on its right.")
        msg("/scrapq clear - clear picked slots    /scrapq debug - print what the scrapper reports")
        msg("/scrapq scan <bag> <slot> - show what the keep list reads from an item")
        msg("/scrapq timing - toggle per-batch timing messages")
    end
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("BAG_UPDATE")
driver:RegisterEvent("ITEM_LOCK_CHANGED")
driver:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        HoTScrapQueueDB = HoTScrapQueueDB or {}
        db = HoTScrapQueueDB
        db.sel = db.sel or {}
        db.keepCat = db.keepCat or {}
        db.keepIlvlText = db.keepIlvlText or ""
        ilvlRanges, ilvlBad = parseIlvl(db.keepIlvlText)
        if db.autoFill == nil then db.autoFill = true end
        if db.autoContinue == nil then db.autoContinue = true end
    else
        dirty = true
        if event == "PLAYER_LOGIN" then tryInstall() end
    end
end)

local acc, uiAcc, pollAcc = 0, 0, 0
driver:SetScript("OnUpdate", function(_, elapsed)
    if not db then return end
    if not installed then
        pollAcc = pollAcc + elapsed
        if pollAcc >= 1 then pollAcc = 0 tryInstall() end
        return
    end
    acc, uiAcc = acc + elapsed, uiAcc + elapsed
    if acc >= TICK then
        acc = 0
        local ok, err = pcall(tick)
        if not ok then
            stopEngine("Error: " .. tostring(err))
        end
    end
    if dirty and uiAcc >= 0.15 then
        uiAcc, dirty = 0, false
        refreshUI()
    end
end)
