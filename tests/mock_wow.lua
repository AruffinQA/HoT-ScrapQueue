-- A small fake of the WoW 3.3.5a API: just enough for HoT_ScrapQueue.lua to run outside the game.
-- It simulates bags, tooltips and the Item Scrapper (9 slots, a Scrap button that destroys the
-- loaded items after a delay). Each scenario gets a fresh Lua state, so nothing leaks between them.
--
-- Scenarios use the global table W (the fake world) and check(label, actual, expected).

W = {
    now = 100,
    sizes = {[0] = 16, [1] = 18, [2] = 0, [3] = 0, [4] = 0},
    bags = {[0] = {}, [1] = {}, [2] = {}, [3] = {}, [4] = {}},
    scrapList = {},        -- items currently in the scrapper: {b =, s =}
    cursor = nil,
    n = 0,                 -- item counter
    counts = {add = 0, use = 0, clicks = 0},
    addMode = "cursor",    -- "cursor": CraftingAddCursorScrapItem works; "use": only UseContainerItem works
    slowAdd = nil,         -- seconds before an add registers (simulates a slow client)
    pendingAdds = {},
    rejectLink = nil,      -- an item the scrapper refuses
    scrapDelay = 1.5,      -- seconds before a scrapped item disappears from the bag
    tooltips = {}, unreadable = {},
    itemQ = {}, itemEquip = {}, itemName = {},
    chat = {},
}
RESULTS, FAILS = 0, {}

function check(label, actual, expected)
    RESULTS = RESULTS + 1
    if actual ~= expected then
        FAILS[#FAILS + 1] = string.format("%s: got %s, expected %s", label, tostring(actual), tostring(expected))
    end
end

function chatHas(text)
    for _, line in ipairs(W.chat) do
        if line:find(text, 1, true) then return true end
    end
    return false
end

------------------------------------------------------------------------------------------------
-- fake frames
------------------------------------------------------------------------------------------------
created = {}
local MT = {}
MT.__index = function(t, k)
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    local special = rawget(MT, "m_" .. k)
    if special then return special end
    if k:sub(1, 3) == "Get" then return function() return 10 end end
    return function(self) return self end
end
local function new(kind, name, parent)
    local o = setmetatable({_kind = kind, _name = name, _parent = parent, _scripts = {}, _hooks = {},
        _shown = true, _enabled = true}, MT)
    if name then _G[name] = o end
    created[#created + 1] = o
    return o
end
local function fire(self, n, ...)
    if self._scripts[n] then self._scripts[n](self, ...) end
    for _, h in ipairs(self._hooks[n] or {}) do h(self, ...) end
end
MT.m_GetName = function(self) return self._name end
MT.m_SetScript = function(self, n, fn) self._scripts[n] = fn; return self end
MT.m_GetScript = function(self, n) return self._scripts[n] end
MT.m_HookScript = function(self, n, fn) self._hooks[n] = self._hooks[n] or {}; table.insert(self._hooks[n], fn) end
MT.m_Click = function(self) fire(self, "OnClick", "LeftButton") end
MT.m_IsEnabled = function(self) return self._enabled and 1 or nil end
MT.m_IsShown = function(self) return self._shown end
MT.m_IsVisible = function(self) return self._shown and (not self._parent or self._parent:IsVisible()) end
MT.m_Show = function(self) if not self._shown then self._shown = true; fire(self, "OnShow") end end
MT.m_Hide = function(self) if self._shown then self._shown = false; fire(self, "OnHide") end end
MT.m_SetText = function(self, t) self._text = t end
MT.m_GetText = function(self) return self._text end
MT.m_SetChecked = function(self, v) self._checked = v end
MT.m_GetChecked = function(self) return self._checked and 1 or nil end
MT.m_CreateFontString = function(self) return new("FontString", nil, self) end
MT.m_CreateTexture = function(self) return new("Texture", nil, self) end
function CreateFrame(kind, name, parent, tmpl)
    local o = new(kind, name, parent)
    if tmpl == "UICheckButtonTemplate" then new("FontString", name .. "Text", o) end
    return o
end
UIParent = new("Frame", "UIParent")
GameTooltip = new("GameTooltip", "GameTooltip")
DEFAULT_CHAT_FRAME = {AddMessage = function(_, m)
    W.chat[#W.chat + 1] = (m:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end}
SlashCmdList = {}
tinsert = table.insert

-- tooltips: SetBagItem fills the hidden scanner tooltip from W.tooltips
local GT = getmetatable(GameTooltip)
GT.__index = (function(old) return function(t, k)
    if k == "SetBagItem" then return function(self, b, s)
        self._lines = {}
        local key = b .. ":" .. s
        local lines = (not W.unreadable[key]) and (W.tooltips[key] or {"Item", "Item Level 200"}) or nil
        for i, text in ipairs(lines or {}) do
            _G[(self._name or "") .. "TextLeft" .. i] = {GetText = function() return text end}
            self._lines[i] = text
        end
    end end
    if k == "NumLines" then return function(self) return #(rawget(self, "_lines") or {}) end end
    if k == "ClearLines" then return function(self) self._lines = {} end end
    return old(t, k)
end end)(GT.__index)

------------------------------------------------------------------------------------------------
-- fake world: bags, items, scrapper
------------------------------------------------------------------------------------------------
function GetTime() return W.now end
function GetCVar() return "0" end
function SetCVar() end

-- opts: quality (default 3), rarityLine (e.g. "Artifact"), equip (default INVTYPE_TRINKET), name, catalyst, ilvl (default 200), noIlvl
function W.put(b, s, opts)
    opts = opts or {}
    W.n = W.n + 1
    local id = 1000 + W.n
    local name = opts.name or ("Item " .. W.n)
    W.bags[b][s] = {link = "|Hitem:" .. id .. "|h[" .. name .. "]|h", tex = "tex" .. id, count = 1}
    W.itemQ[id], W.itemEquip[id], W.itemName[id] = opts.quality or 3, opts.equip or "INVTYPE_TRINKET", name
    local lines = {name}
    if opts.rarityLine then lines[#lines + 1] = opts.rarityLine end
    if opts.catalyst then lines[#lines + 1] = opts.catalyst end
    lines[#lines + 1] = "Soulbound"
    if not opts.noIlvl then lines[#lines + 1] = "Item Level " .. (opts.ilvl or 200) end
    W.tooltips[b .. ":" .. s] = lines
    return W.bags[b][s].link
end

function GetContainerNumSlots(b) return W.sizes[b] or 0 end
function GetContainerItemLink(b, s) local it = W.bags[b] and W.bags[b][s]; return it and it.link end
function GetContainerItemInfo(b, s)
    local it = W.bags[b] and W.bags[b][s]
    if it then return it.tex, it.count, false, 1 end
end
function GetItemInfo(link)
    local id = tonumber(link:match("item:(%d+)"))
    return W.itemName[id] or "Item", link, W.itemQ[id] or 3, 200, 0, "Armor", "Cloth", 1, W.itemEquip[id] or "INVTYPE_TRINKET"
end

function PickupContainerItem(b, s)
    if W.cursor then return end
    if W.bags[b][s] then W.cursor = {b = b, s = s} end
end
function CursorHasItem() return W.cursor ~= nil end
function ClearCursor() W.cursor = nil end

local function addToScrapper(b, s)
    if #W.scrapList >= 9 then return end
    if W.bags[b][s].link == W.rejectLink then return end
    W.scrapList[#W.scrapList + 1] = {b = b, s = s}
end
local function scheduleAdd(b, s)
    if W.slowAdd then
        W.pendingAdds[#W.pendingAdds + 1] = {t = W.now + W.slowAdd, b = b, s = s}
    else
        addToScrapper(b, s)
    end
end
function CraftingAddCursorScrapItem()
    W.counts.add = W.counts.add + 1
    if W.addMode == "cursor" and W.cursor then scheduleAdd(W.cursor.b, W.cursor.s) end
end
function UseContainerItem(b, s)
    W.counts.use = W.counts.use + 1
    if W.addMode == "use" and W.bags[b][s] then scheduleAdd(b, s) end
end
function CraftingGetNumScrapItems() return #W.scrapList end
function CraftingGetScrapItem(i) return W.scrapList[i] and W.scrapList[i].b end
function CraftingRemoveScrapItem(i) if W.scrapList[i] then table.remove(W.scrapList, i) end end

-- frames of the game's own scrapper UI
CraftingFrame = new("Frame", "CraftingFrame", UIParent)
CraftingScrapFrame = new("Frame", "CraftingScrapFrame", CraftingFrame)
CraftingScrapFrame._shown = false
-- switching away from the Scrapping tab empties the scrapper (that is how the real client behaves)
CraftingScrapFrame._scripts.OnHide = function() W.scrapList = {} end
CraftingScrapBtn = new("Button", "CraftingScrapBtn", CraftingScrapFrame)
-- the real Scrap button empties the list at once and destroys the items a moment later
CraftingScrapBtn._scripts.OnClick = function()
    if #W.scrapList == 0 then return end
    W.counts.clicks = W.counts.clicks + 1
    W.clickTimes = W.clickTimes or {}
    W.clickTimes[#W.clickTimes + 1] = W.now
    W.destroying, W.scrapList, W.destroyAt = W.scrapList, {}, W.now + W.scrapDelay
end

------------------------------------------------------------------------------------------------
-- helpers for scenarios
------------------------------------------------------------------------------------------------
function W.advance(dt)
    W.now = W.now + dt
    for i = #W.pendingAdds, 1, -1 do
        local p = W.pendingAdds[i]
        if W.now >= p.t then
            addToScrapper(p.b, p.s)
            table.remove(W.pendingAdds, i)
        end
    end
    if W.destroyAt and W.now >= W.destroyAt then
        for _, it in ipairs(W.destroying) do W.bags[it.b][it.s] = nil end
        W.destroyAt, W.destroying = nil, nil
    end
    local d = W.driver
    if d._scripts.OnUpdate then d._scripts.OnUpdate(d, dt) end
end
function W.run(seconds) for _ = 1, math.floor(seconds / 0.05) do W.advance(0.05) end end

function W.bagCount()
    local c = 0
    for b = 0, 4 do for s = 1, W.sizes[b] do if W.bags[b][s] then c = c + 1 end end end
    return c
end
function W.has(b, s) return W.bags[b][s] ~= nil end

-- which bag slots currently sit in the scrapper, e.g. "1:2,1:6"
function W.loaded()
    local t = {}
    for _, it in ipairs(W.scrapList) do t[#t + 1] = it.b .. ":" .. it.s end
    table.sort(t)
    return table.concat(t, ",")
end
-- which slots (of bag b, from..to) still hold an item, e.g. "1,3,4"
function W.remaining(b, from, to)
    local t = {}
    for s = from, to do if W.bags[b][s] then t[#t + 1] = s end end
    return table.concat(t, ",")
end

function W.load()
    assert(loadstring(ADDON_SRC, "HoT_ScrapQueue"))()
    for _, f in ipairs(created) do
        if f._scripts.OnEvent and f._scripts.OnUpdate then W.driver = f end
    end
    W.driver._scripts.OnEvent(W.driver, "ADDON_LOADED", "HoT_ScrapQueue")
    W.driver._scripts.OnEvent(W.driver, "PLAYER_LOGIN")
    assert(HoTScrapQueuePanel, "the queue panel was not built")
    assert(HoTScrapQueueFilterPanel, "the keep-list panel was not built")
end

function W.pick(b, s) HoTScrapQueueDB.sel[b .. ":" .. s] = true end
function W.pickAll()
    for b = 0, 4 do for s = 1, W.sizes[b] do if W.bags[b][s] then W.pick(b, s) end end end
end
function W.open() CraftingScrapFrame:Show() end
function W.reopen() CraftingScrapFrame:Hide(); CraftingScrapFrame:Show() end

-- clicking things in the addon's own UI
function W.tickCatalyst(name, on)
    local cb = _G["HoTScrapQueueKeep" .. name]
    cb._checked = on and true or false
    cb._scripts.OnClick(cb)
end
function W.setIlvl(text)
    local box = HoTScrapQueueIlvlBox
    box._text = text
    box._scripts.OnTextChanged(box)
end
function W.clickSlot(b, s)
    for _, c in ipairs(created) do
        if c.bag == b and c.slot == s and c._scripts.OnClick then c._scripts.OnClick(c) return end
    end
    error("no selector cell for " .. b .. ":" .. s)
end
