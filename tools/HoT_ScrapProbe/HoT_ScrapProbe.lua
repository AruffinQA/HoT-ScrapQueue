-- HoT Scrap Probe
-- A diagnostic addon. It finds the Item Scrapper UI inside the running game and writes down:
--   * which frames/buttons it is made of (names, sizes, scripts, custom fields)
--   * which global functions/tables relate to it
--   * (optional live log) which game API calls / addon messages happen when you use it
-- Everything shows up in a copy window (Ctrl+A, Ctrl+C) and is also saved to
-- WTF\Account\<ACCOUNT>\SavedVariables\HoT_ScrapProbe.lua on /reload or logout.

local ADDON = "HoT_ScrapProbe"
local db
local win
local MAXCHARS = 70000
local MAXLOG = 1000

local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cffffd166Scrap Probe:|r " .. text) end

------------------------------------------------------------------------------------------------
-- report buffer
------------------------------------------------------------------------------------------------
local function add(line)
    db.size = (db.size or 0) + #line + 1
    if db.size > MAXCHARS then
        if not db.truncated then
            db.truncated = true
            db.report[#db.report + 1] = "... report truncated (too long). Use /sprobe clear and capture less."
        end
        return
    end
    db.report[#db.report + 1] = line
end

local function cut(s, n)
    s = tostring(s)
    if #s > n then return s:sub(1, n) .. "..." end
    return s
end

------------------------------------------------------------------------------------------------
-- describing frames
------------------------------------------------------------------------------------------------
local SCRIPTS = {"OnClick", "OnShow", "OnHide", "OnEvent", "OnReceiveDrag", "OnDragStart",
    "OnMouseDown", "OnMouseUp", "OnEnter", "OnUpdate", "OnValueChanged", "OnTextChanged"}

local function scriptsOf(f)
    local t = {}
    for _, s in ipairs(SCRIPTS) do
        local ok, h = pcall(f.GetScript, f, s)
        if ok and h then t[#t + 1] = s end
    end
    return table.concat(t, ",")
end

local function nameOf(f)
    return f:GetName() or "<anon>"
end

local function chain(f)
    local t, p = {}, f
    while p and p ~= UIParent and #t < 14 do
        t[#t + 1] = nameOf(p) .. "(" .. p:GetObjectType() .. ")"
        p = p:GetParent()
    end
    return table.concat(t, " < ")
end

-- the key under which the parent's Lua table stores this frame (e.g. "StartButton" or "slots[3]")
local function fieldKey(f)
    local p = f:GetParent()
    if not p or p == UIParent then return nil end
    for k, v in pairs(p) do
        if v == f and type(k) == "string" then return k end
    end
    for k, v in pairs(p) do
        if type(v) == "table" and v[0] == nil and type(k) == "string" then
            local n = 0
            for k2, v2 in pairs(v) do
                n = n + 1
                if n > 200 then break end
                if v2 == f then return k .. "[" .. tostring(k2) .. "]" end
            end
        end
    end
end

-- custom fields the UI code stored on the frame (these are the handles other code uses)
local function fieldsOf(f)
    local vals, fns = {}, {}
    for k, v in pairs(f) do
        if type(k) == "string" then
            local tv = type(v)
            if tv == "function" then
                if #fns < 16 then fns[#fns + 1] = k end
            elseif tv == "number" or tv == "boolean" then
                if #vals < 16 then vals[#vals + 1] = k .. "=" .. tostring(v) end
            elseif tv == "string" then
                if #vals < 16 then vals[#vals + 1] = k .. '="' .. cut(v, 30) .. '"' end
            elseif tv == "table" then
                if #vals < 16 then vals[#vals + 1] = k .. ":" .. (v[0] and "frame" or "table") end
            end
        end
    end
    table.sort(vals); table.sort(fns)
    return table.concat(vals, " "), table.concat(fns, ",")
end

local function nodeLines(f, indent)
    local parts = {indent .. "[" .. f:GetObjectType() .. "] " .. nameOf(f)}
    local key = fieldKey(f)
    if key then parts[#parts + 1] = "field=" .. key end
    parts[#parts + 1] = f:IsShown() and "shown" or "hidden"
    parts[#parts + 1] = string.format("%.0fx%.0f", f:GetWidth() or 0, f:GetHeight() or 0)
    local id = f.GetID and f:GetID()
    if id and id ~= 0 then parts[#parts + 1] = "id=" .. id end
    local sc = scriptsOf(f)
    if sc ~= "" then parts[#parts + 1] = "scripts=" .. sc end
    if type(f.GetText) == "function" then
        local ok, tx = pcall(f.GetText, f)
        if ok and type(tx) == "string" and tx ~= "" then parts[#parts + 1] = 'text="' .. cut(tx, 60) .. '"' end
    end
    local lines = {table.concat(parts, "  ")}
    local vals, fns = fieldsOf(f)
    if vals ~= "" then lines[#lines + 1] = indent .. "   fields: " .. vals end
    if fns ~= "" then lines[#lines + 1] = indent .. "   functions: " .. fns end
    local shownTex = 0
    for _, r in ipairs({f:GetRegions()}) do
        local ot = r:GetObjectType()
        if ot == "FontString" then
            local tx = r:GetText()
            if tx and tx ~= "" then lines[#lines + 1] = indent .. '   (label) "' .. cut(tx, 60) .. '"' end
        elseif ot == "Texture" and shownTex < 2 then
            local tex = r:GetTexture()
            if type(tex) == "string" and tex ~= "" then
                shownTex = shownTex + 1
                lines[#lines + 1] = indent .. "   (texture) " .. cut(tex, 70)
            end
        end
    end
    return lines
end

local hooked = {}
local addLog -- forward
local HOOK_SCRIPTS = {"OnClick", "OnShow", "OnHide", "OnReceiveDrag", "OnMouseUp", "OnDragStart"}
local function hookFrame(f)
    if hooked[f] then return end
    hooked[f] = true
    local label = nameOf(f) .. "(" .. f:GetObjectType() .. ")"
    local key = fieldKey(f)
    if key then label = label .. " field=" .. key end
    for _, s in ipairs(HOOK_SCRIPTS) do
        local ok, has = pcall(f.GetScript, f, s)
        if ok and has then
            pcall(f.HookScript, f, s, function(_, a1)
                addLog("script", label .. " " .. s .. (a1 ~= nil and (" arg=" .. tostring(a1)) or ""))
            end)
        end
    end
end

local function dumpTree(f, depth, maxDepth, state, indent)
    if state.count >= state.limit then return end
    state.count = state.count + 1
    pcall(hookFrame, f)
    for _, line in ipairs(nodeLines(f, indent)) do add(line) end
    if depth >= maxDepth then return end
    for _, child in ipairs({f:GetChildren()}) do
        dumpTree(child, depth + 1, maxDepth, state, indent .. "  ")
        if state.count >= state.limit then
            add(indent .. "  ... node limit reached")
            return
        end
    end
end

local function rootOf(f)
    local p = f
    while p:GetParent() and p:GetParent() ~= UIParent do p = p:GetParent() end
    return p
end

------------------------------------------------------------------------------------------------
-- scan: find frames mentioning a word
------------------------------------------------------------------------------------------------
local function containsWord(text, pat)
    return type(text) == "string" and string.find(string.lower(text), pat, 1, true) ~= nil
end

local function isOwn(name)
    return type(name) == "string" and (name:find("^HoTScrapProbe") or name:find("^SLASH_SCRAPPROBE")) and true or false
end

local function whyHit(f, pat)
    if isOwn(f:GetName()) then return end
    if containsWord(f:GetName(), pat) then return "name" end
    if type(f.GetText) == "function" then
        local ok, tx = pcall(f.GetText, f)
        if ok and containsWord(tx, pat) then return "text" end
    end
    for _, r in ipairs({f:GetRegions()}) do
        if r:GetObjectType() == "FontString" and containsWord(r:GetText(), pat) then return "label" end
    end
end

local function runGlobals(pat)
    add("")
    add("== GLOBALS containing '" .. pat .. "' ==")
    local names = {}
    for k in pairs(_G) do
        if type(k) == "string" and not isOwn(k) and string.find(string.lower(k), pat, 1, true) then
            names[#names + 1] = k
        end
    end
    table.sort(names)
    for i, k in ipairs(names) do
        if i > 80 then add("... " .. (#names - 80) .. " more") break end
        local v = _G[k]
        local tv = type(v)
        if tv == "table" and v[0] == nil then
            local subs, n = {}, 0
            for k2, v2 in pairs(v) do
                n = n + 1
                if n <= 25 then subs[#subs + 1] = tostring(k2) .. "(" .. type(v2) .. ")" end
            end
            add(k .. " : table, " .. n .. " entries: " .. table.concat(subs, " "))
        elseif tv == "table" then
            add(k .. " : frame (" .. v:GetObjectType() .. ")")
        else
            add(k .. " : " .. tv)
        end
    end
    if #names == 0 then add("(none)") end
end

local function header()
    local version, build = GetBuildInfo()
    add("== HoT Scrap Probe report ==")
    add("client " .. tostring(version) .. " build " .. tostring(build) .. "  realm " .. tostring(GetRealmName()))
    local loaded = {}
    for i = 1, GetNumAddOns() do
        local name, _, _, enabled = GetAddOnInfo(i)
        if name and IsAddOnLoaded(i) then loaded[#loaded + 1] = name end
    end
    add("loaded addons: " .. table.concat(loaded, ", "))
end

local function runScan(pat)
    pat = string.lower(pat)
    header()
    add("")
    add("== SCAN for frames mentioning '" .. pat .. "' ==")
    local hits, isHit = {}, {}
    local f = EnumerateFrames()
    while f do
        local ok, why = pcall(whyHit, f, pat)
        if ok and why then
            hits[#hits + 1] = {f = f, why = why}
            isHit[f] = true
        end
        f = EnumerateFrames(f)
    end
    add(#hits .. " matching frames")
    for _, h in ipairs(hits) do
        add("  [" .. h.why .. "] " .. chain(h.f))
    end
    -- full detail only for the outermost matches
    local done, detailed = {}, 0
    for _, h in ipairs(hits) do
        local outer = true
        local p = h.f:GetParent()
        while p do
            if isHit[p] then outer = false break end
            p = p:GetParent()
        end
        if outer and detailed >= 14 then
            if detailed == 14 then add("") add("... more matches not detailed (use /sprobe focus on them)") end
            detailed = detailed + 1
        elseif outer then
            detailed = detailed + 1
            add("")
            add("-- detail: " .. chain(h.f))
            dumpTree(h.f, 0, 7, {count = 0, limit = 250}, "")
            local root = rootOf(h.f)
            if not done[root] then
                done[root] = true
                add("-- top-level owner: " .. nameOf(root) .. " (" .. root:GetObjectType() .. ")  children:")
                local vals, fns = fieldsOf(root)
                if vals ~= "" then add("   owner fields: " .. vals) end
                if fns ~= "" then add("   owner functions: " .. fns) end
                for i, c in ipairs({root:GetChildren()}) do
                    if i > 40 then add("   ...") break end
                    add(string.format("   %s [%s] %s %.0fx%.0f", nameOf(c), c:GetObjectType(),
                        c:IsShown() and "shown" or "hidden", c:GetWidth() or 0, c:GetHeight() or 0))
                end
            end
        end
    end
    runGlobals(pat)
    runGlobals("aio")
end

------------------------------------------------------------------------------------------------
-- focus: describe whatever is under the mouse (hover a slot / the Start button / the tab)
------------------------------------------------------------------------------------------------
local function dumpFocus()
    local f = GetMouseFocus()
    add("")
    add("== FOCUS (frame under the mouse) ==")
    if not f or f == WorldFrame then
        add("nothing useful under the mouse (the 3D world, or no frame).")
        return
    end
    add("chain: " .. chain(f))
    dumpTree(f, 0, 2, {count = 0, limit = 40}, "")
    local p = f:GetParent()
    if p and p ~= UIParent then
        add("-- parent: " .. nameOf(p) .. " (" .. p:GetObjectType() .. ")")
        local vals, fns = fieldsOf(p)
        if vals ~= "" then add("   parent fields: " .. vals) end
        if fns ~= "" then add("   parent functions: " .. fns) end
        add("-- siblings:")
        for i, c in ipairs({p:GetChildren()}) do
            if i > 40 then add("   ...") break end
            pcall(hookFrame, c)
            add(string.format("   %s [%s] field=%s %s %.0fx%.0f scripts=%s", nameOf(c), c:GetObjectType(),
                tostring(fieldKey(c)), c:IsShown() and "shown" or "hidden", c:GetWidth() or 0, c:GetHeight() or 0, scriptsOf(c)))
        end
    end
end

------------------------------------------------------------------------------------------------
-- live log
------------------------------------------------------------------------------------------------
local function stack()
    local ok, s = pcall(debugstack, 3, 4, 0)
    if not ok or type(s) ~= "string" then return "" end
    s = s:gsub("\n", " <- "):gsub("Interface\\AddOns\\", "")
    return s
end

local function argstr(...)
    local t = {}
    for i = 1, select("#", ...) do t[#t + 1] = cut(tostring((select(i, ...))), 60) end
    return table.concat(t, ", ")
end

addLog = function(kind, text, extra)
    if not db or not db.logging then return end
    if #db.log >= MAXLOG then return end
    local line = string.format("%.2f %-6s %s", GetTime(), kind, text)
    if extra and extra ~= "" then line = line .. "   @ " .. cut(extra, 240) end
    db.log[#db.log + 1] = line
end

local API = {"PickupContainerItem", "UseContainerItem", "SplitContainerItem", "PickupInventoryItem",
    "UseInventoryItem", "SendAddonMessage", "SendChatMessage", "SelectGossipOption", "RunMacroText",
    "DropItemOnUnit", "SpellTargetItem", "AutoStoreContainerItem"}
local function installHooks()
    for _, name in ipairs(API) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name, function(...)
                if db and db.logging then addLog("call", name .. "(" .. argstr(...) .. ")", stack()) end
            end)
        end
    end
end

------------------------------------------------------------------------------------------------
-- copy window
------------------------------------------------------------------------------------------------
local function buildWindow()
    win = CreateFrame("Frame", "HoTScrapProbeWindow", UIParent)
    win:SetSize(680, 460)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32, tile = true, tileSize = 32,
        insets = {left = 11, right = 12, top = 12, bottom = 11}})
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    tinsert(UISpecialFrames, "HoTScrapProbeWindow")
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", win, "TOP", 0, -16)
    title:SetText("Scrap Probe - click in the text, press Ctrl+A then Ctrl+C, then paste it to Claude")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -6)
    local sf = CreateFrame("ScrollFrame", "HoTScrapProbeScroll", win, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", win, "TOPLEFT", 18, -42)
    sf:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -38, 18)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(610)
    eb:SetMaxLetters(1000000)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function() win:Hide() end)
    sf:SetScrollChild(eb)
    win.edit = eb
end

local function showWindow()
    if not win then buildWindow() end
    local parts = {}
    for _, l in ipairs(db.report) do parts[#parts + 1] = l end
    if #db.log > 0 then
        parts[#parts + 1] = ""
        parts[#parts + 1] = "== LIVE LOG (" .. #db.log .. " entries) =="
        for _, l in ipairs(db.log) do parts[#parts + 1] = l end
    end
    local text = table.concat(parts, "\n")
    win.edit:SetText(text)
    local _, lines = text:gsub("\n", "\n")
    win.edit:SetHeight(math.max(400, (lines + 2) * 14))
    win:Show()
    win.edit:SetFocus()
    win.edit:HighlightText()
end

------------------------------------------------------------------------------------------------
-- commands and events
------------------------------------------------------------------------------------------------
local countdown
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, elapsed)
    if not countdown then return end
    countdown = countdown - elapsed
    if countdown <= 0 then
        countdown = nil
        local ok, err = pcall(dumpFocus)
        say(ok and "Captured. Hover something else and run /sprobe focus again, or /sprobe show when done."
            or ("capture failed: " .. tostring(err)))
    end
end)

local function help()
    say("commands:")
    say("/sprobe scan [word]  - find the Item Scrapper UI (default word: scrap) and open the report")
    say("/sprobe focus  - in 3 seconds, record the frame under your mouse (do this over a slot, the Start button, the tab)")
    say("/sprobe log  - start/stop recording game calls (stopping opens the report with the log)")
    say("/sprobe show  - open the report window     /sprobe clear  - wipe everything")
end

SLASH_SCRAPPROBE1 = "/sprobe"
SLASH_SCRAPPROBE2 = "/scrapprobe"
SlashCmdList.SCRAPPROBE = function(arg)
    local cmd, rest = (arg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "scan" then
        local ok, err = pcall(runScan, rest ~= "" and rest or "scrap")
        if not ok then add("scan error: " .. tostring(err)) end
        showWindow()
    elseif cmd == "focus" then
        countdown = 3
        say("Put your mouse over the thing you want recorded. Capturing in 3 seconds...")
    elseif cmd == "log" then
        db.logging = not db.logging
        if db.logging then
            say("Logging ON. Now use the Item Scrapper (put an item in, click Start, etc). Type /sprobe log again to stop.")
        else
            say("Logging OFF. " .. #db.log .. " entries recorded.")
            showWindow()
        end
    elseif cmd == "show" then
        showWindow()
    elseif cmd == "clear" then
        db.report, db.log, db.size, db.truncated = {}, {}, 0, nil
        say("Cleared.")
    else
        help()
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("CHAT_MSG_SYSTEM")
ev:RegisterEvent("UI_ERROR_MESSAGE")
ev:RegisterEvent("GOSSIP_SHOW")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        HoTScrapProbeDB = HoTScrapProbeDB or {}
        db = HoTScrapProbeDB
        db.report, db.log = db.report or {}, db.log or {}
        db.logging = false
    elseif event == "PLAYER_LOGIN" then
        installHooks()
        say("loaded. Type /sprobe for help.")
    elseif db and db.logging then
        if event == "CHAT_MSG_ADDON" then
            addLog("addon", "prefix=" .. tostring(a1) .. " channel=" .. tostring(a3) .. " from=" .. tostring(a4)
                .. " msg=" .. cut(a2, 200))
        else
            addLog("event", event .. " " .. argstr(a1, a2))
        end
    end
end)
