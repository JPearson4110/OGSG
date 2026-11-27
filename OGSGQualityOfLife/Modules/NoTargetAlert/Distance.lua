--[[
    No Target Alert - Distance
    Exact distance is not available to addons, so this probes range checks the
    game itself answers (your own spells, each with a known max range) and
    narrows the target down to a band, e.g. "between 25 and 30 yd". Only ranges
    that answer true/false for the current target are drawn as marks, so every
    mark on the bar is a distance we can confirm. Secret values are discarded.
]]

local _, WF = ...
local ns = WF.ModNS("nta")
local D = {}
ns.Distance = D
local Clean = ns.Clean

local function DB() return ns.db.range end

-- The bar always covers 0..40 yd.
D.MAX = 40

-- Three blocks left to right: safe, warning (the last few yards before the
-- limit) and alert (past it). In "within" mode the order is reversed.
local ZONE_KEYS = { beyond = { "safe", "warn", "alert" }, within = { "alert", "warn", "safe" } }
local zoneBuf = { { }, { }, { } }
function D.Zones(B)
    local db = DB()
    B = math.max(0, math.min(B or D.MAX, D.MAX))
    local m = math.max(0, db.warnMargin or 5)
    local keys = db.mode == "within" and ZONE_KEYS.within or ZONE_KEYS.beyond
    local a, b
    if db.mode == "within" then a, b = B, math.min(D.MAX, B + m)
    else a, b = math.max(0, B - m), B end
    local z = zoneBuf
    z[1].key, z[1].from, z[1].to = keys[1], 0, a
    z[2].key, z[2].from, z[2].to = keys[2], a, b
    z[3].key, z[3].from, z[3].to = keys[3], b, D.MAX
    return z
end

local ZONE_COLOR = { safe = "colSafe", warn = "colWarn", alert = "colAlert" }

-- The bar has exactly three colours (in range, warning, out of range). Everything
-- else is a fixed neutral so the bar always reads the same way.
D.FIXED = {
    bg     = { r = 0,    g = 0,    b = 0,    a = 0.75 },
    border = { r = 0.75, g = 0.62, b = 0.25, a = 0.95 },
    tick   = { r = 1,    g = 1,    b = 1,    a = 0.45 },
}

-- Range text takes the colour of the block the target is in, or one colour of your choice.
function D.TextColor(zone)
    local db = DB()
    local c = (db.textMatch == false and db.textColor) or db[ZONE_COLOR[zone] or "colSafe"]
    return c.r, c.g, c.b, 1
end

-- Which block the target is in, from the measured band (lo, hi].
function D.CurrentZone(lo, hi, B, alerting)
    if alerting then return "alert" end
    local m = math.max(0, DB().warnMargin or 5)
    if DB().mode == "within" then
        return (lo < B + m) and "warn" or "safe"
    end
    return (hi and hi > B - m) and "warn" or "safe"
end

-- Two ticks only: the warning point and the limit.
function D.PaintTicks(ticks, holder, W, H, B)
    local z = D.Zones(B)
    local pos = { z[1].to, z[2].to }
    local n = 0
    for i = 1, 2 do
        local p = pos[i]
        if p > 0 and p < D.MAX and (i == 1 or p ~= pos[1]) then
            n = n + 1
            local t = ticks[n]
            if not t then t = holder:CreateTexture(nil, "OVERLAY"); ticks[n] = t end
            local tk = D.FIXED.tick
            t:SetColorTexture(tk.r, tk.g, tk.b, tk.a)
            t:ClearAllPoints()
            t:SetSize(1, H)
            t:SetPoint("TOP", holder, "TOPLEFT", p / D.MAX * W, 0)
            t:Show()
        end
    end
    for i = n + 1, #ticks do ticks[i]:Hide() end
end

-- Paints the three blocks into `texs` (created on demand) inside `holder`.
function D.PaintZones(texs, holder, W, B, current)
    local db = DB()
    local z = D.Zones(B)
    local path = WF.Media.ResolveStatusbar(db.barTexture)
    for i = 1, 3 do
        local t = texs[i]
        if not t then t = holder:CreateTexture(nil, "ARTWORK"); texs[i] = t end
        local e = z[i]
        local x1, x2 = e.from / D.MAX * W, e.to / D.MAX * W
        -- Warning and out of range fill the whole bar with their colour.
        local whole = current == "warn" or current == "alert"
        if whole then x1, x2 = 0, (i == 1) and W or 0 end
        if x2 - x1 < 0.5 then
            t:Hide()
        else
            -- Out of range: the whole bar is the alert colour, solid, not just its last block.
            local out = whole
            local c = db[ZONE_COLOR[whole and current or e.key]]
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", holder, "TOPLEFT", x1, 0)
            t:SetPoint("BOTTOMRIGHT", holder, "BOTTOMLEFT", x2, 0)
            local a = (c.a or 1) * ((out or e.key == current) and 1 or 0.25)
            if path then
                if t._path ~= path then t:SetTexture(path); t._path = path end
                t:SetVertexColor(c.r, c.g, c.b, a)
            else
                t._path = nil
                t:SetColorTexture(c.r, c.g, c.b, a)
            end
            t:Show()
        end
    end
end

---------------------------------------------------------------------------
-- Class / spec default range
---------------------------------------------------------------------------
local CLASS_RANGE = {
    WARRIOR = 5, ROGUE = 5, DEATHKNIGHT = 5, DEMONHUNTER = 5, MONK = 5, PALADIN = 5,
    HUNTER = 40, MAGE = 40, WARLOCK = 40, PRIEST = 40, SHAMAN = 40, DRUID = 40,
    EVOKER = 25,
}
local SPEC_RANGE = {
    [255]  = 5,    -- Survival Hunter (melee)
    [263]  = 5,    -- Enhancement Shaman
    [103]  = 5,    -- Feral Druid
    [104]  = 5,    -- Guardian Druid
    [270]  = 40,   -- Mistweaver Monk
    [65]   = 30,   -- Holy Paladin
    [1480] = 25,   -- Devourer Demon Hunter
}

-- returns specialization index, id and name (any may be nil)
local function GetSpec()
    local getIdx  = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
    local getInfo = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
    if not (getIdx and getInfo) then return nil end
    local ok, idx = pcall(getIdx)
    if not ok or not idx then return nil end
    local ok2, id, name = pcall(getInfo, idx)
    if ok2 then return idx, id, name end
    return idx
end

-- Talents that lengthen spell range. The extra yards are added to the spell marks and
-- to the default range of the specialization (ranged spells only, never the 5 yd melee check).
local RANGE_TALENTS = {
    { class = "DRUID", spec = 102, spell = 197524, name = "Astral Influence", bonus = 3 },   -- Balance
}

local function Knows(spellID)
    if IsPlayerSpell and IsPlayerSpell(spellID) then return true end
    local SB = C_SpellBook
    if SB and SB.IsSpellKnown and SB.IsSpellKnown(spellID) then return true end
    return false
end

-- yards, talent name  (0 when no selected talent changes range)
function D.RangeBonus()
    local _, token = UnitClass("player")
    local _, id = GetSpec()
    for _, t in ipairs(RANGE_TALENTS) do
        if t.class == token and (not t.spec or t.spec == id) and Knows(t.spell) then
            return t.bonus, t.name
        end
    end
    return 0
end

function D.ClassDefaultRange()
    local _, token = UnitClass("player")
    local idx, id, name = GetSpec()
    -- Devourer is the Demon Hunter's third specialization; it fights at 25 yd max.
    -- (Detected by position and name as well as id, so it does not depend on one number.)
    if token == "DEMONHUNTER" and (idx == 3 or name == "Devourer") then return 25 end
    local r = (id and SPEC_RANGE[id]) or CLASS_RANGE[token] or 40
    if r > 5 then r = r + (D.RangeBonus()) end
    return r
end

function D.WarnRange()
    local db = DB()
    local r = db.useDefault and D.ClassDefaultRange() or db.custom
    return math.max(5, math.min(D.MAX, r or D.MAX))
end

---------------------------------------------------------------------------
-- Range marks (from the spellbook)
---------------------------------------------------------------------------
-- ======================================================================================
--  CREDIT: LibRangeCheck-3.0
--
--  The item IDs below are the well-known item range checks that LibRangeCheck-3.0 uses, and the fallback
--  further down reads LibRangeCheck when another addon provides it.
--  https://www.curseforge.com/wow/addons/librangecheck-3-0
-- ======================================================================================
local ITEM_CHECKS = {
    { 5, 37727 }, { 8, 34368 }, { 10, 32321 }, { 15, 33069 }, { 20, 10645 },
    { 25, 24268 }, { 30, 835 }, { 35, 24269 }, { 40, 28767 }, { 45, 23836 },
    { 60, 32825 }, { 80, 35278 }, { 100, 33119 },
}

local rangeMap, rangeList = {}, {}
local pending, queued = false, false
D.marks = rangeList

function D.pendingRescan() return pending end

local function AddCandidate(range, kind, id)
    local e = rangeMap[range]
    if not e then
        e = { range = range, spells = {}, items = {} }
        rangeMap[range] = e
    end
    local list = (kind == "spell") and e.spells or e.items
    if #list < 6 then list[#list + 1] = id end
end

function D.Rescan()
    pending = false
    wipe(rangeMap)
    wipe(rangeList)
    local bonus = D.RangeBonus()

    pcall(function()
        local SB = C_SpellBook
        if SB and SB.GetNumSpellBookSkillLines and C_Spell and C_Spell.GetSpellInfo then
            local bank = Enum.SpellBookSpellBank.Player
            local seen = {}
            for line = 1, SB.GetNumSpellBookSkillLines() do
                local li = SB.GetSpellBookSkillLineInfo(line)
                if li and not li.offSpecID then
                    for slot = li.itemIndexOffset + 1, li.itemIndexOffset + li.numSpellBookItems do
                        local item = SB.GetSpellBookItemInfo(slot, bank)
                        local id = item and item.spellID
                        if id and not seen[id] and not item.isPassive and not item.isOffSpec
                           and item.itemType == Enum.SpellBookItemType.Spell then
                            seen[id] = true
                            if C_Spell.SpellHasRange(id) then
                                local harmful = true
                                if C_Spell.IsSpellHarmful then
                                    local ok, h = pcall(C_Spell.IsSpellHarmful, id)
                                    if ok and h ~= nil then harmful = h and true or false end
                                end
                                local si = C_Spell.GetSpellInfo(id)
                                local maxR = si and Clean(si.maxRange)
                                local minR = (si and Clean(si.minRange)) or 0
                                -- skip helpful-only spells and spells with a minimum range
                                if harmful and maxR and minR == 0 then
                                    -- melee-style spells (range 0-5) only mean something to melee classes
                                    local r
                                    if maxR <= 5 then
                                        if D.ClassDefaultRange() <= 5 then r = 5 end
                                    else
                                        r = math.floor(maxR + 0.5) + bonus
                                    end
                                    if r and r <= 100 then AddCandidate(r, "spell", id) end
                                end
                            end
                        end
                    end
                end
            end
        end
    end)

    if ns.db and DB().steps ~= false then
        for _, it in ipairs(ITEM_CHECKS) do AddCandidate(it[1], "item", it[2]) end
    end
    for r in pairs(rangeMap) do rangeList[#rangeList + 1] = r end
    table.sort(rangeList)
    if ns.Options and ns.Options.RefreshAll then ns.Options.RefreshAll() end
end

function D.RequestRescan()
    if InCombatLockdown() then pending = true; return end
    if queued then return end
    queued = true
    C_Timer.After(0.5, function()
        queued = false
        if InCombatLockdown() then pending = true else D.Rescan() end
    end)
end

---------------------------------------------------------------------------
-- Measuring
---------------------------------------------------------------------------
local function ToBool(v)
    v = Clean(v)
    if v == nil then return nil end
    if type(v) == "number" then return v ~= 0 end
    return v and true or false
end

-- true = within this range, false = beyond it, nil = cannot tell
-- Item checks come first: they are exact distances (5, 10, 15 ... yards). Spell ranges
-- fill in the marks the items cannot give.
local function Probe(e)
    if DB().steps ~= false and C_Item and C_Item.IsItemInRange then
        for _, id in ipairs(e.items) do
            local ok, res = pcall(C_Item.IsItemInRange, id, "target")
            if ok then
                res = ToBool(res)
                if res ~= nil then return res end
            end
        end
    end
    for _, id in ipairs(e.spells) do
        local ok, res = pcall(C_Spell.IsSpellInRange, id, "target")
        if ok then
            res = ToBool(res)
            if res ~= nil then return res end
        end
    end
    return nil
end

-- lo < distance <= hi   (hi nil = beyond every mark)
local measureTicks, measureRes = {}, {}
local function Measure()
    local lo, hi = 0, nil
    local ticks, res = wipe(measureTicks), wipe(measureRes)
    for _, r in ipairs(rangeList) do
        if r <= D.MAX then
            local inside = Probe(rangeMap[r])
            if inside ~= nil then
                ticks[#ticks + 1] = r
                res[#ticks] = inside
            end
        end
    end
    -- Readings must agree with each other: a target inside a mark is inside every larger
    -- mark. Work down from the farthest mark: "in range" readings that run unbroken from
    -- there are trusted and the nearest of them is the upper end. The first "not in
    -- range" reading stops it, so one stray reading from a near mark cannot pin the text.
    for i = #ticks, 1, -1 do
        if res[i] then hi = ticks[i] else break end
    end
    for i, r in ipairs(ticks) do
        if not res[i] and (not hi or r < hi) and r > lo then lo = r end
    end
    return lo, hi, ticks
end

local function HostileTarget()
    if not Clean(UnitExists("target")) then return false end
    if not Clean(UnitCanAttack("player", "target")) then return false end
    if Clean(UnitIsDead("target")) then return false end
    return true
end

local function SnapToTick(T, ticks)
    local best, bd
    for _, r in ipairs(ticks) do
        local d = math.abs(r - T)
        if not bd or d < bd or (d == bd and r > best) then best, bd = r, d end
    end
    return best
end

local function EvalRange(lo, hi, snap)
    if not snap then return false end
    if DB().mode == "within" then return hi ~= nil and hi <= snap end
    return lo >= snap
end

-- Optional fallback when the spellbook gives no marks: LibRangeCheck, if some
-- other addon provides it.
local function LibRangeFallback()
    local lib = _G.LibStub and _G.LibStub("LibRangeCheck-3.0", true)
    if not lib or not lib.GetRange then return nil end
    local ok, minR, maxR = pcall(lib.GetRange, lib, "target")
    if not ok then return nil end
    minR, maxR = Clean(minR), Clean(maxR)
    if type(minR) ~= "number" and type(maxR) ~= "number" then return nil end
    return (type(minR) == "number" and minR or 0), (type(maxR) == "number" and maxR or nil)
end

local reason = "Not evaluated yet."
function D.Reason() return reason end

---------------------------------------------------------------------------
-- Range bar
---------------------------------------------------------------------------
local bar = CreateFrame("Frame", "OGSGQoLRangeBar", UIParent)
bar:SetFrameStrata("HIGH")
bar:Hide()
D.frame = bar

bar.edge = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
bar.edge:SetPoint("TOPLEFT", -1, 1)
bar.edge:SetPoint("BOTTOMRIGHT", 1, -1)
bar.edge:SetColorTexture(0.75, 0.62, 0.25, 0.95)
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0, 0, 0, 0.7)
bar.text = bar:CreateFontString(nil, "OVERLAY")
bar.text:SetPoint("BOTTOM", bar, "TOP", 0, 6)
bar.ticks = {}

-- Where the "25-30 yd" range text sits relative to a bar frame.
local TEXT_POS = {
    ABOVE     = { "BOTTOM", "TOP", 0, 6 },
    BELOW     = { "TOP", "BOTTOM", 0, -6 },
    LEFT_IN   = { "LEFT", "LEFT", 6, 0 },
    CENTER_IN = { "CENTER", "CENTER", 0, 0 },
    RIGHT_IN  = { "RIGHT", "RIGHT", -6, 0 },
    LEFT_OUT  = { "RIGHT", "LEFT", -8, 0 },
    RIGHT_OUT = { "LEFT", "RIGHT", 8, 0 },
}
D.TEXT_POS_CHOICES = {
    { "Above", "ABOVE" }, { "Below", "BELOW" }, { "Inside left", "LEFT_IN" },
    { "Inside centre", "CENTER_IN" }, { "Inside right", "RIGHT_IN" },
    { "Left of bar", "LEFT_OUT" }, { "Right of bar", "RIGHT_OUT" },
}
function D.PlaceText(fs, frame, db)
    -- The range text is always shown; an unknown or old "hidden" setting falls back to Above.
    local p = TEXT_POS[db.textPos] or TEXT_POS.ABOVE
    fs:Show()
    fs:ClearAllPoints()
    fs:SetPoint(p[1], frame, p[2], p[3] + (db.textX or 0), p[4] + (db.textY or 0))
end

function D.Apply()
    if not ns.db then return end
    local db = DB()
    bar:SetSize(DB().width, DB().height)
    local function Col(tex, c) tex:SetColorTexture(c.r, c.g, c.b, c.a or 1) end
    Col(bar.bg, D.FIXED.bg)
    Col(bar.edge, D.FIXED.border)
    bar.edge:SetShown(db.borderOn and true or false)
    bar.text:SetFont(ns.ResolveFont(db.fontName), db.textSize, "OUTLINE")
    D.PlaceText(bar.text, bar, db)
    if D.entry then ns.Placement.Apply(D.entry) end
    if ns.Options and ns.Options.Preview then ns.Options.Preview() end
end

local barZones = {}

local function Draw(lo, hi, B, alerting)
    local db = DB()
    local W, H = bar:GetWidth(), bar:GetHeight()
    local current = D.CurrentZone(lo, hi, B, alerting)
    D.PaintZones(barZones, bar, W, B, current)

    D.PaintTicks(bar.ticks, bar, W, H, B)

    -- Only the block the target is in; never the selected distance.
    local est
    if hi and lo > 0 then est = string.format("%d-%d yd", math.floor(lo), math.floor(hi))
    elseif hi then est = string.format("0-%d yd", math.floor(hi))
    elseif lo > 0 then est = string.format("%d+ yd", math.floor(lo))
    else est = "range unknown" end
    if est ~= bar.shownText then bar.shownText = est; bar.text:SetText(est) end
    bar.text:SetTextColor(D.TextColor(current))
    return current
end

local lastSound, since, alerting = 0, nil, false
local outUntil          -- the bar keeps its out-of-range look this long after the last out-of-range reading

local function Hide()
    if bar:IsShown() then bar:Hide() end
    since, alerting, outUntil = nil, false, nil
end

local function SetReason(text)
    if text ~= reason then
        reason = text
        if ns.Options and ns.Options.RefreshAll then ns.Options.RefreshAll() end
    end
end

function D.Update()
    local db = DB()
    if not ns.db.enabled or not db.enabled then
        SetReason("Range warning is turned off.")
        Hide()
        return
    end

    local preview  = ns.Placement.IsEditing("range")
    local inCombat = ns.InCombat()
    local zone     = ns.ZoneAllowed()
    local hostile  = HostileTarget()
    -- The bar shows in combat (or out of combat if you ask for it) with a hostile
    -- target. The sound is always combat-only.
    -- The bar always follows your target (0-40 yd). Only the sound is limited to
    -- combat inside instances (or the open world if enabled).
    local live = hostile
    local canSound = zone and inCombat

    if not hostile then SetReason("Hidden: no attackable target.")
    elseif #rangeList == 0 then SetReason("Showing, but no range marks were found in your spellbook.")
    elseif not canSound then SetReason("Showing. The sound only plays in combat" .. (ns.db.world and "." or " inside instances."))
    else SetReason("Showing.") end

    local T = D.WarnRange()
    local barMax = D.MAX

    local lo, hi, ticks
    if live then
        if #rangeList > 0 then
            lo, hi, ticks = Measure()
        else
            local flo, fhi = LibRangeFallback()
            lo, hi, ticks = flo or 0, fhi, wipe(measureTicks)
            if flo and flo > 0 then ticks[#ticks + 1] = flo end
            if fhi then ticks[#ticks + 1] = fhi end
        end
    elseif preview then
        -- Position mode: your real marks with a simulated moving target.
        ticks = wipe(measureTicks)
        for _, r in ipairs(rangeList) do ticks[#ticks + 1] = r end
        local d = (math.sin(GetTime() * 0.7) + 1) / 2 * barMax
        lo, hi = 0, nil
        if #ticks == 0 then for _, r in ipairs({ 5, 10, 15, 20, 25, 30, 35, 40 }) do ticks[#ticks + 1] = r end end
        for _, r in ipairs(ticks) do
            if r < d then lo = r else hi = r; break end
        end
    else
        Hide()
        return
    end

    local snap = SnapToTick(T, ticks)
    local isAlert = EvalRange(lo, hi, snap or T)

    -- Out of range stays out of range: a single unreadable or borderline reading must
    -- not flick the bar back to the safe colour.
    local nowT = GetTime()
    if isAlert then outUntil = nowT + 0.35 end
    local out = isAlert or (outUntil ~= nil and nowT < outUntil)

    -- The range text follows the target whenever there is one. "Show the bar" only
    -- controls the bar itself: off keeps the text and hides the blocks, ticks and border.
    local visual = db.showBar or preview
    if not bar:IsShown() then bar:Show() end
    bar.bg:SetShown(visual and true or false)
    bar.edge:SetShown(visual and db.borderOn and true or false)
    Draw(lo, hi, snap or T, out)
    if not visual then
        for _, t in ipairs(barZones) do t:Hide() end
        for _, t in ipairs(bar.ticks) do t:Hide() end
    end

    -- Sound: real combat conditions only.
    if live and canSound and isAlert and db.sound then
        local now = GetTime()
        since = since or now
        if now - since >= 0.3 then
            if not alerting then
                alerting = true
                lastSound = now
                ns.PlaySoundByName(db.soundName)
            elseif db.repeatSecs > 0 and (now - lastSound) >= db.repeatSecs then
                lastSound = now
                ns.PlaySoundByName(db.soundName)
            end
        end
    else
        since, alerting = nil, false
    end
end

function D.Disable()
    Hide()
end

-- Plain-language report for the options page: which spells measure range, and how far.
function D.RangeReport()
    local lines = {}
    local _, token = UnitClass("player")
    local className = UnitClass("player") or token or "?"
    local _, _, specName = GetSpec()
    local bonus, talent = D.RangeBonus()
    lines[#lines + 1] = "Specialization: |cffffd100" .. (specName and (specName .. " ") or "") .. className .. "|r"
    local def = D.ClassDefaultRange()
    local inUse = D.WarnRange()
    lines[#lines + 1] = string.format("Default range: |cffffd100%d yd|r.  In use: |cffffd100%d yd|r%s.",
        def, inUse, DB().useDefault and "" or " (custom)")
    if bonus > 0 then
        lines[#lines + 1] = string.format("Talent: |cff33ff66%s|r is selected, +%d yd on ranged spells.", talent, bonus)
    else
        lines[#lines + 1] = "Talent: none of your selected talents change spell range."
    end
    if #rangeList == 0 then
        lines[#lines + 1] = "No ranged spells found in your spellbook yet."
    else
        local snap = SnapToTick(inUse, rangeList)
        local used = snap and rangeMap[snap] and rangeMap[snap].spells[1]
        if used then
            lines[#lines + 1] = string.format("Spell used for your limit: |cffffd100%s|r (%d yd).", WF.SpellName(used), snap)
        end
        local shown = 0
        for i = #rangeList, 1, -1 do
            local r = rangeList[i]
            local e = rangeMap[r]
            if shown < 6 then
                local names = {}
                for _, id in ipairs(e.spells) do
                    if #names < 3 then names[#names + 1] = WF.SpellName(id) end
                end
                if #names == 0 then names[1] = "range item" end
                lines[#lines + 1] = string.format("  %d yd   %s", r, table.concat(names, ", "))
                shown = shown + 1
            end
        end
        if #rangeList > shown then lines[#lines + 1] = "  +" .. (#rangeList - shown) .. " more marks" end
    end
    return table.concat(lines, "\n")
end

function D.Debug()
    ns.Print("range debug")
    print(string.format("  bar shown=%s  barSettingOn=%s", tostring(bar:IsShown()), tostring(DB().showBar)))
    print("  status: " .. reason)
    print(string.format("  warning range: %d yd (class default %d yd)", D.WarnRange(), D.ClassDefaultRange()))
    local idx, id, name = GetSpec()
    print(string.format("  spec: index=%s id=%s name=%s", tostring(idx), tostring(id), tostring(name)))
    print(string.format("  inCombat=%s zoneAllowed=%s hostileTarget=%s",
        tostring(ns.InCombat()), tostring(ns.ZoneAllowed()), tostring(HostileTarget())))
    if #rangeList == 0 then
        print("  marks: none found. The spellbook scan returned no ranged spells.")
    else
        print("  marks: " .. table.concat(rangeList, ", ") .. " yd")
        for _, r in ipairs(rangeList) do
            local e = rangeMap[r]
            local res = HostileTarget() and Probe(e) or nil
            print(string.format("    %3d yd -> %s   (spells %s)", r,
                res == nil and "unknown" or tostring(res), table.concat(e.spells, ",")))
        end
        local first = rangeMap[rangeList[1]] and rangeMap[rangeList[1]].spells[1]
        if first and HostileTarget() then
            local ok, raw = pcall(C_Spell.IsSpellInRange, first, "target")
            local isSecret = _G.issecretvalue and ok and _G.issecretvalue(raw)
            print(string.format("  raw IsSpellInRange(%s): ok=%s secret=%s", tostring(first), tostring(ok), tostring(isSecret and true or false)))
        end
    end
end

function D.OnInit()
    D.entry = {
        key = "range", label = "Distance bar", frame = bar,
        sizeDB = DB, baseSize = function() return DB().width, DB().height end,
        onResize = function() D.Apply() end,
        getPos = function() return ns.db.range.pos end,
        defaults = function() return ns.DEFAULTS.range.pos end,
    }
    ns.Placement.Register(D.entry)
    D.Apply()
    ns.Placement.RefreshMatchPoll()
end
