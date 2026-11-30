do -- Glows
--[[
    Resource Glow - procedural glow renderer for wide, thin bars.
    It only touches frames this module created (pooled textures, one OnUpdate
    per visible glow), so EllesmereUI updates cannot break the animations.
]]

local _, WF = ...
local ns = WF.ModNS("rglow")

-- Self-contained glow renderer made for wide, thin bars. It only touches frames
-- that this addon created, so EllesmereUI updates cannot break the animations.

local Glows = {}
ns.Glows = Glows

Glows.STYLES = {
    { key = "pixel",   label = "Pixel",   uses = { thickness = true, speed = true, lines = true, length = true } },
    { key = "solid",   label = "Solid",   uses = { thickness = true } },
    { key = "pulse",   label = "Pulse",   uses = { thickness = true, speed = true } },
    { key = "halo",    label = "Halo",    uses = { thickness = true, speed = true } },
    { key = "sparkle", label = "Sparkle", uses = { speed = true, lines = true, sparkleSize = true } },
}

local SPARKLE_TEXTURE = "Interface\\Cooldown\\star4"
local TWO_PI = math.pi * 2
local floor, min, max, cos, sin = math.floor, math.min, math.max, math.cos, math.sin
local issecret = WF.issecret

local data = setmetatable({}, { __mode = "k" })

local function GetData(holder)
    local d = data[holder]
    if not d then
        local canvas = CreateFrame("Frame", nil, holder)
        canvas:SetAllPoints(holder)
        d = { canvas = canvas, pool = {}, used = 0 }
        data[holder] = d
    end
    return d
end

local function NextTexture(d)
    d.used = d.used + 1
    local t = d.pool[d.used]
    if not t then
        t = d.canvas:CreateTexture(nil, "OVERLAY")
        d.pool[d.used] = t
    end
    t:ClearAllPoints()
    t:Show()
    return t
end

local function HideFrom(d, first)
    for i = first, #d.pool do d.pool[i]:Hide() end
end

local function Solid(t, c, alpha)
    t:SetBlendMode("BLEND")
    t:SetTexCoord(0, 1, 0, 1)
    t:SetColorTexture(c.r, c.g, c.b, alpha)
end

-- One rectangular ring, `size` thick, starting `offset` outside the holder.
local function Ring(d, c, alpha, offset, size)
    local canvas, outer = d.canvas, offset + size
    local top = NextTexture(d)
    Solid(top, c, alpha)
    top:SetPoint("TOPLEFT", canvas, "TOPLEFT", -outer, outer)
    top:SetPoint("BOTTOMRIGHT", canvas, "TOPRIGHT", outer, offset)

    local bottom = NextTexture(d)
    Solid(bottom, c, alpha)
    bottom:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", -outer, -offset)
    bottom:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", outer, -outer)

    local left = NextTexture(d)
    Solid(left, c, alpha)
    left:SetPoint("TOPLEFT", canvas, "TOPLEFT", -outer, offset)
    left:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMLEFT", -offset, -offset)

    local right = NextTexture(d)
    Solid(right, c, alpha)
    right:SetPoint("TOPLEFT", canvas, "TOPRIGHT", offset, offset)
    right:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", outer, -offset)
end

local function CanvasSize(d)
    local w, h = d.canvas:GetSize()
    if issecret(w) or issecret(h) or not w or not h or w <= 0 or h <= 0 then return nil end
    return w, h
end

-- Pixel segments walk a rectangle whose corners are (0,0) top-left and (W,-H)
-- bottom-right. `pos` is the distance travelled clockwise from the top-left.
local function DrawPixels(d, cfg)
    local w, h = CanvasSize(d)
    if not w then HideFrom(d, 1) return end
    local th = cfg.thickness
    local W, H = w + th * 2, h + th * 2
    local perimeter = 2 * (W + H)
    local count = cfg.lines
    local length = min(cfg.length, perimeter / count * 0.85)
    d.used = 0
    for i = 1, count do
        local pos = ((d.phase + (i - 1) / count) % 1) * perimeter
        local remaining = length
        -- A segment can wrap several corners on a thin bar.
        for _ = 1, 6 do
            if remaining <= 0.01 then break end
            pos = pos % perimeter
            local x, y, sw, sh, piece
            if pos < W then
                piece = min(remaining, W - pos)
                x, y, sw, sh = pos, 0, piece, th
            elseif pos < W + H then
                local along = pos - W
                piece = min(remaining, H - along)
                x, y, sw, sh = W - th, -along, th, piece
            elseif pos < 2 * W + H then
                local along = pos - W - H
                piece = min(remaining, W - along)
                x, y, sw, sh = W - along - piece, -(H - th), piece, th
            else
                local along = pos - 2 * W - H
                piece = min(remaining, H - along)
                x, y, sw, sh = 0, -(H - along - piece), th, piece
            end
            if piece <= 0.01 then
                pos = pos + 0.02
            else
                local t = NextTexture(d)
                Solid(t, cfg.color, cfg.color.a)
                t:SetSize(sw, sh)
                t:SetPoint("TOPLEFT", d.canvas, "TOPLEFT", x - th, y + th)
                pos = pos + piece
                remaining = remaining - piece
            end
        end
    end
    HideFrom(d, d.used + 1)
end

local function PointOnPerimeter(pos, W, H)
    if pos < W then return pos, 0 end
    if pos < W + H then return W, -(pos - W) end
    if pos < 2 * W + H then return W - (pos - W - H), -H end
    return 0, -(H - (pos - 2 * W - H))
end

local function DrawSparkles(d, cfg)
    local w, h = CanvasSize(d)
    if not w then HideFrom(d, 1) return end
    local perimeter = 2 * (w + h)
    local count = cfg.lines
    local c = cfg.color
    d.used = 0
    for i = 1, count do
        local frac = (i - 1) / count
        local x, y = PointOnPerimeter(((d.phase + frac) % 1) * perimeter, w, h)
        local twinkle = 0.75 + 0.25 * sin((d.clock * 6) + i * 1.7)
        local size = cfg.sparkleSize * ((i % 2 == 0) and 0.7 or 1) * twinkle
        local t = NextTexture(d)
        t:SetTexture(SPARKLE_TEXTURE)
        t:SetBlendMode("ADD")
        t:SetVertexColor(c.r, c.g, c.b, c.a)
        t:SetSize(size * 1.6, size * 1.6)
        t:SetPoint("CENTER", d.canvas, "TOPLEFT", x, y)
    end
    HideFrom(d, d.used + 1)
end

local function OnUpdate(holder, elapsed)
    local d = data[holder]
    local cfg = d and d.cfg
    if not cfg then return end
    d.clock = d.clock + elapsed
    d.accum = d.accum + elapsed
    if d.accum < 0.016 then return end
    local step = d.accum
    d.accum = 0
    if d.style == "pixel" then
        d.phase = (d.phase + step * cfg.speed * 0.25) % 1
        DrawPixels(d, cfg)
    elseif d.style == "sparkle" then
        d.phase = (d.phase + step * cfg.speed * 0.2) % 1
        DrawSparkles(d, cfg)
    else
        local wave = 0.5 + 0.5 * cos(d.clock * cfg.speed * TWO_PI)
        local floorAlpha = (d.style == "halo") and 0.45 or 0.2
        d.canvas:SetAlpha(floorAlpha + (1 - floorAlpha) * wave)
    end
end

local function Signature(cfg)
    local c = cfg.color
    return table.concat({ cfg.style, c.r, c.g, c.b, c.a, cfg.thickness, cfg.speed,
        cfg.lines, cfg.length, cfg.sparkleSize }, "|")
end

-- Safe to call repeatedly: the animation only restarts when settings change.
function Glows.Apply(holder, cfg)
    local d = GetData(holder)
    local signature = Signature(cfg)
    d.cfg = cfg
    if d.signature == signature then return end
    d.signature = signature
    d.style = cfg.style
    d.phase, d.clock, d.accum, d.used = 0, 0, 0, 0
    d.canvas:SetAlpha(1)
    HideFrom(d, 1)

    local c = cfg.color
    if cfg.style == "solid" or cfg.style == "pulse" then
        Ring(d, c, c.a, 0, cfg.thickness)
    elseif cfg.style == "halo" then
        local layers = max(3, floor(cfg.thickness * 2))
        Ring(d, c, c.a, 0, 1)
        for i = 1, layers do
            local fade = 1 - i / (layers + 1)
            Ring(d, c, c.a * 0.7 * fade * fade, i, 1)
        end
    elseif cfg.style == "pixel" then
        DrawPixels(d, cfg)
    else
        DrawSparkles(d, cfg)
    end

    if cfg.style == "solid" then
        holder:SetScript("OnUpdate", nil)
    else
        holder:SetScript("OnUpdate", OnUpdate)
    end
end

function Glows.Stop(holder)
    local d = data[holder]
    if not d or not d.signature then return end
    holder:SetScript("OnUpdate", nil)
    d.signature, d.cfg = nil, nil
    HideFrom(d, 1)
end
end

do -- Module
--[[
    OGSG Quality of Life - Resource Glow (module, Ellesmere Tweaks)
    Glows EllesmereUI's resource / power bars from Cooldown Manager buffs and
    spell procs. Cooldown Manager data is read only (see Core\CDM.lua).
]]

local _, WF = ...
local ns = WF.ModNS("rglow")
local Plain = WF.Plain
local CDM = WF.CDM

-- EllesmereUI Resource Bars frame names. If an EllesmereUI update renames them, edit here.
local BARS = {
-- ======================================================================================
--  CREDIT: EllesmereUI Resource Bars
--
--  ERB_SecondaryFrame and ERB_PrimaryBar are the resource and power bar frames created by EllesmereUI's
--  Resource Bars module. The glows are drawn on top of them; the bars are EllesmereUI's work.
--  
--  EllesmereUI: https://ellesmereui.com/  |  Discord: https://discord.com/invite/FtCsUSC
--  Source: https://github.com/EllesmereGaming/EllesmereUI
-- ======================================================================================
    { key = "resource", frame = "ERB_SecondaryFrame", label = "Resource bar" },
    { key = "power",    frame = "ERB_PrimaryBar",     label = "Power bar" },
}
ns.BARS = BARS

local TRACKER_DEFAULTS = {
    enabled = true, kind = "none", cooldownID = 0, spellID = 0,
    when = "active", show = "always", spec = 0, target = "resource",
    style = "pixel", color = { r = 0.64, g = 0.30, b = 1.00, a = 1.00 },
    thickness = 2, padding = 1, speed = 1.0, lines = 8, length = 16, sparkleSize = 12,
}

function ns.Print(msg) print("|cff9d7bffResource Glow|r: " .. tostring(msg)) end

local holders = {}      -- [bar frame] = our overlay frame (weak: never keeps a bar alive)
setmetatable(holders, { __mode = "k" })
local drawnBy = {}      -- [bar key] = tracker currently drawn there (reused)
local procs = {}        -- [spellID] = true while the game highlights that spell
local seenProcs = {}    -- highlighted this session, newest first (bounded to 20)
local previewTracker    -- forced on for testing; never saved
local debugOn = false
local selected          -- tracker open in the editor

---------------------------------------------------------------------------
-- Trackers
---------------------------------------------------------------------------
local function Trackers() return ns.db.trackers end

function ns.IndexOf(tracker)
    for i, t in ipairs(Trackers()) do if t == tracker then return i end end
end

function ns.AddTracker(source)
    local tracker = source and WF.DeepCopy(source) or WF.DeepCopy(TRACKER_DEFAULTS)
    if not source then tracker.spec = WF.Player.specID or 0 end
    table.insert(Trackers(), tracker)
    ns.Refresh()
    return tracker
end

function ns.RemoveTracker(tracker)
    local i = ns.IndexOf(tracker)
    if not i then return end
    if previewTracker == tracker then previewTracker = nil end
    table.remove(Trackers(), i)
    ns.Refresh()
end

-- Trackers higher in the list win when two want the same bar.
function ns.MoveTracker(tracker, delta)
    local i = ns.IndexOf(tracker)
    local j = i and (i + delta)
    local list = Trackers()
    if not j or j < 1 or j > #list then return end
    list[i], list[j] = list[j], list[i]
    ns.Refresh()
end

function ns.TrackerName(t)
    if t.kind == "none" or t.spellID <= 0 then return "New tracker" end
    return WF.SpellName(t.spellID)
end

---------------------------------------------------------------------------
-- Proc highlights
---------------------------------------------------------------------------
local function QueryOverlay(spellID)
    local api = C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed
    if not api then return nil end
    local ok, on = pcall(api, spellID)
    return ok and Plain(on, "boolean") or nil
end

function ns.SeedProc(spellID)
    if spellID and spellID > 0 then
        local on = QueryOverlay(spellID)
        if on ~= nil then procs[spellID] = on or nil end
    end
end

local function SeedAllProcs()
    wipe(procs)
    for _, t in ipairs(Trackers()) do
        if t.kind == "proc" then ns.SeedProc(t.spellID) end
    end
end

local function RememberProc(spellID)
    for i, id in ipairs(seenProcs) do
        if id == spellID then table.remove(seenProcs, i) break end
    end
    table.insert(seenProcs, 1, spellID)
    seenProcs[21] = nil
end

local function OnOverlay(m, event, spellID)
    spellID = Plain(spellID, "number")
    if not spellID then return end
    local on = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
    procs[spellID] = on or nil
    if on then RememberProc(spellID) end
    if debugOn then
        ns.Print((on and "highlight ON  " or "highlight OFF ") .. spellID .. " " .. WF.SpellName(spellID))
    end
    ns.Refresh()
end

---------------------------------------------------------------------------
-- Cooldown Manager buff state (pooled; rebuilt at most once per pass)
---------------------------------------------------------------------------
local BUFF_VIEWERS = {
    { name = CDM.VIEWERS.buffIcon, source = "Tracked Buff" },
    { name = CDM.VIEWERS.buffBar,  source = "Tracked Bar" },
}
local items = {}          -- [cooldownID] = { frame, viewer, source, gen }  (entries reused)
local pass, scannedPass = 0, -1
local scanArg = {}

local function Visit(frame, id, arg)
    local e = items[id]
    if not e then e = {}; items[id] = e end
    e.frame, e.viewer, e.source, e.gen = frame, arg.viewer, arg.source, pass
end

local function LiveItems()
    if scannedPass ~= pass then
        scannedPass = pass
        for _, v in ipairs(BUFF_VIEWERS) do
            scanArg.viewer, scanArg.source = _G[v.name], v.source
            if scanArg.viewer then CDM.Each(v.name, Visit, scanArg) end
        end
        scanArg.viewer = nil
    end
    return items
end

local function ReadItem(item)
    local frame = item.frame
    -- A hidden viewer stops receiving aura events, so its items go stale.
    if Plain(item.viewer:IsVisible(), "boolean") == false then
        return nil, "Cooldown Manager buffs are hidden"
    end
    local active = Plain(frame.isActive, "boolean")
    if active ~= nil then return active end
    if Plain(frame.allowHideWhenInactive, "boolean") and Plain(frame.hideWhenInactive, "boolean")
        and not (CooldownViewerSettings and CooldownViewerSettings:IsVisible()) then
        local shown = Plain(frame:IsShown(), "boolean")
        if shown ~= nil then return shown end
    end
    if type(frame.auraInstanceID) ~= "nil" or type(frame.totemData) ~= "nil" then return true end
    return nil, "The game is hiding this buff's state"
end

local function BuffState(cooldownID)
    local item = LiveItems()[cooldownID]
    if not item or item.gen ~= pass then return nil, "Not in Tracked Buffs or Tracked Bars" end
    local ok, active, reason = pcall(ReadItem, item)
    if not ok then return nil, "Could not read this buff" end
    return active, reason
end

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------
local function TriggerState(t)
    if t.kind == "buff" then return BuffState(t.cooldownID) end
    if t.kind == "proc" and t.spellID > 0 then return procs[t.spellID] == true end
    return nil, "No spell selected"
end

local function LoadedForSpec(t, spec) return t.spec == 0 or t.spec == spec end

-- Returns whether the tracker wants its glow, a short status line, and whether the state is unknown.
function ns.Evaluate(t, spec, inCombat, dead)
    if not t.enabled then return false, "Disabled" end
    if not LoadedForSpec(t, spec) then return false, "Other specialization" end
    local active, reason = TriggerState(t)
    if active == nil then return false, reason or "State unknown", true end
    local stateText = active and "Active" or "Inactive"
    if dead then return false, stateText end
    if t.show == "combat" and not inCombat then return false, stateText .. ", waiting for combat" end
    if t.show == "nocombat" and inCombat then return false, stateText .. ", hidden in combat" end
    return (t.when == "active") == active, stateText
end

local function Covers(t, key) return t.target == "both" or t.target == key end

local function GetHolder(bar)
    local h = holders[bar]
    if not h then
        -- A child of the bar, so it moves, scales, fades and hides with it.
        h = CreateFrame("Frame", nil, bar)
        h:EnableMouse(false)
        h:Hide()
        holders[bar] = h
    end
    return h
end

local usedHolders = {}
function ns.Refresh()
    if not ns.db then return end
    local list = Trackers()
    if #list == 0 and not previewTracker and not ns.anyDrawn then return end
    pass = pass + 1
    local spec = WF.Player.specID or 0
    local inCombat = UnitAffectingCombat("player") and true or false
    local dead = UnitIsDeadOrGhost("player") and true or false

    wipe(drawnBy)
    if previewTracker then
        for _, info in ipairs(BARS) do
            if Covers(previewTracker, info.key) then drawnBy[info.key] = previewTracker end
        end
    end
    for _, t in ipairs(list) do
        if ns.Evaluate(t, spec, inCombat, dead) then
            for _, info in ipairs(BARS) do
                if not drawnBy[info.key] and Covers(t, info.key) then drawnBy[info.key] = t end
            end
        end
    end

    wipe(usedHolders)
    local any = false
    for _, info in ipairs(BARS) do
        local t = drawnBy[info.key]
        local bar = _G[info.frame]
        if t and bar then
            local h = GetHolder(bar)
            local pad = t.padding
            if h.pad ~= pad or h.bar ~= bar then   -- re-anchor only when something changed
                h.pad, h.bar = pad, bar
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", bar, "TOPLEFT", -pad, pad)
                h:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", pad, -pad)
                h:SetFrameLevel(bar:GetFrameLevel() + 25) -- above EllesmereUI border and text
            end
            h:Show()
            ns.Glows.Apply(h, t)
            usedHolders[h] = true
            any = true
        end
    end
    for _, h in pairs(holders) do
        if not usedHolders[h] and h:IsShown() then
            ns.Glows.Stop(h)
            h:Hide()
        end
    end
    ns.anyDrawn = any
end

function ns.SetPreview(t) previewTracker = t; ns.Refresh() end
function ns.GetPreview() return previewTracker end

---------------------------------------------------------------------------
-- Picker lists
---------------------------------------------------------------------------
local function ListBuffs()
    pass = pass + 1
    local live = LiveItems()
    local seen, tracked, other = {}, {}, {}
    local function Add(id, source, isTracked)
        if seen[id] then return end
        local info = CDM.Info(id)
        if not info then return end
        local spellID = CDM.DisplaySpell(info)
        if spellID <= 0 then return end
        seen[id] = true
        local into = isTracked and tracked or other
        into[#into + 1] = { kind = "buff", cooldownID = id, spellID = spellID,
            name = WF.SpellName(spellID), source = source }
    end
    for id, item in pairs(live) do
        if item.gen == pass then Add(id, item.source, true) end
    end
    local cats = Enum and Enum.CooldownViewerCategory
    if cats then
        for _, key in ipairs({ "TrackedBuff", "TrackedBar" }) do
            for _, id in ipairs(CDM.CategoryIDs(cats[key])) do Add(id, "not added to Cooldown Manager", false) end
        end
    end
    local function ByName(a, b) return a.name < b.name end
    table.sort(tracked, ByName); table.sort(other, ByName)
    return tracked, other
end

local function ListProcs()
    local seen, out = {}, {}
    local function Add(spellID, source)
        if not spellID or spellID <= 0 or seen[spellID] then return end
        seen[spellID] = true
        out[#out + 1] = { kind = "proc", cooldownID = 0, spellID = spellID,
            name = WF.SpellName(spellID), source = source }
    end
    for _, id in ipairs(seenProcs) do Add(id, "seen this session") end
    local cats = Enum and Enum.CooldownViewerCategory
    if cats then
        for _, key in ipairs({ "Essential", "Utility" }) do
            for _, id in ipairs(CDM.CategoryIDs(cats[key])) do
                local info = CDM.Info(id)
                if info then
                    Add(Plain(info.spellID, "number"), key .. " cooldown")
                    Add(Plain(info.overrideSpellID, "number"), key .. " cooldown")
                end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Editor page
---------------------------------------------------------------------------
local UI = WF.UI
local specNames = {}
local function SpecName(id)
    if not id or id == 0 then return "All specs" end
    local n = specNames[id]
    if not n then
        local _, name = GetSpecializationInfoByID(id)
        n = Plain(name, "string") or ("Spec " .. id)
        specNames[id] = n
    end
    return n
end

local function Changed() ns.Refresh(); WF.UI.RefreshWindow() end
local function Set(key, value)
    if selected then selected[key] = value; Changed() end
end
local function Sel(key, default)
    if selected then return selected[key] end
    return default
end

local function Status(t)
    local want, text, unknown = ns.Evaluate(t, WF.Player.specID or 0,
        UnitAffectingCombat("player") and true or false, UnitIsDeadOrGhost("player"))
    if want then return text .. "  -  glowing", "|cff33ff66" end
    if unknown then return text, "|cffffa040" end
    return text, "|cffb0b0b0"
end

local function Choose(entry)
    if not selected then return end
    selected.kind, selected.cooldownID, selected.spellID = entry.kind, entry.cooldownID, entry.spellID
    if entry.kind == "proc" then ns.SeedProc(entry.spellID) end
    Changed()
end

local function OpenBuffList()
    if not selected then return end
    local tracked, other = ListBuffs()
    local out = {}
    local function Push(header, list)
        if #list == 0 then return end
        out[#out + 1] = { header = true, text = header }
        for _, e in ipairs(list) do
            out[#out + 1] = { text = e.name .. "   |cff909090ID " .. e.spellID .. "  -  " .. e.source .. "|r",
                value = e, icon = WF.SpellIcon(e.spellID) }
        end
    end
    Push("On your Cooldown Manager", tracked)
    Push("Not added yet (add it in Cooldown Manager settings first)", other)
    if #out == 0 then out[1] = { header = true, text = "No Cooldown Manager buffs found" } end
    UI.OpenList({ title = "Choose a buff", items = out, onPick = function(e) Choose(e) end,
        hint = "Buffs must be in Tracked Buffs or Tracked Bars to be readable." })
end

local function OpenProcList()
    if not selected then return end
    local out = {}
    for _, e in ipairs(ListProcs()) do
        out[#out + 1] = { text = e.name .. "   |cff909090ID " .. e.spellID .. "  -  " .. e.source .. "|r",
            value = e, icon = WF.SpellIcon(e.spellID) }
    end
    UI.OpenList({
        title = "Choose a proc highlight", items = out,
        hint = "Not listed? Trigger the highlight once and reopen, or type its spell ID in the search box.",
        allowCustom = function(q)
            local id = tonumber(q)
            if id and id > 0 and id < 10000000 then
                return { text = "Use spell ID " .. id .. "  (" .. WF.SpellName(id) .. ")",
                    value = { kind = "proc", cooldownID = 0, spellID = id }, icon = WF.SpellIcon(id) }
            end
        end,
        onPick = function(e) Choose(e) end,
    })
end

local PRESETS = { { 0.64, 0.30, 1 }, { 0.20, 0.85, 1 }, { 0.25, 0.95, 0.45 },
                  { 1, 0.82, 0.10 }, { 1, 0.45, 0.10 }, { 1, 0.20, 0.25 }, { 1, 1, 1 } }


local function BuildTrackers(page)
    page:Pin(84, function(row)
        local sample = CreateFrame("Frame", nil, row)
        sample:SetSize(300, 18)
        sample:SetPoint("CENTER", row, "CENTER", 0, 4)
        local bg = sample:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.04, 0.04, 0.06, 1)
        local fill = sample:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 1, -1); fill:SetSize(215, 16); fill:SetColorTexture(0.27, 0.30, 0.42, 1)
        local cap = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cap:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 6)
        cap:SetText("live preview")
        local glow = CreateFrame("Frame", nil, sample)
        glow:SetFrameLevel(sample:GetFrameLevel() + 5)
        row.Refresh = function()
            if not selected then ns.Glows.Stop(glow) glow:Hide() return end
            glow:Show()
            local pad = selected.padding
            glow:ClearAllPoints()
            glow:SetPoint("TOPLEFT", sample, "TOPLEFT", -pad, pad)
            glow:SetPoint("BOTTOMRIGHT", sample, "BOTTOMRIGHT", pad, -pad)
            ns.Glows.Apply(glow, selected)
        end
        row:SetScript("OnHide", function() ns.Glows.Stop(glow) end)  -- no animation when not visible
        row:SetScript("OnShow", function() row.Refresh() end)
    end)

    local sec = page:Section("Trackers", "the one at the top has priority")
    sec:Custom(38, function(row)
        local l = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        l:SetPoint("LEFT", 16, 0); l:SetText("Editing")
        local b = UI.Button(row, "", 300, 26)
        b:SetPoint("LEFT", row, "LEFT", UI.LABEL_W, 0)
        local fs = b:GetFontString()
        if fs then fs:ClearAllPoints(); fs:SetPoint("LEFT", 12, 0); fs:SetPoint("RIGHT", -12, 0); fs:SetJustifyH("LEFT") end
        b:SetScript("OnClick", function()
            local out = {}
            for i, t in ipairs(Trackers()) do
                out[#out + 1] = { text = i .. ".  " .. ns.TrackerName(t) .. (t.enabled and "" or "  |cff909090(off)|r"),
                    value = t, icon = WF.SpellIcon(t.kind ~= "none" and t.spellID or 0) }
            end
            if #out == 0 then out[1] = { header = true, text = "No trackers yet. Use New tracker." } end
            UI.OpenList({ title = "Trackers", items = out, current = selected,
                onPick = function(t) if t then ns.SetPreview(nil); selected = t; WF.UI.RefreshWindow() end end })
        end)
        row.Refresh = function()
            if selected and not ns.IndexOf(selected) then selected = nil end
            selected = selected or Trackers()[1]
            b:SetText(selected and (ns.IndexOf(selected) .. " of " .. #Trackers() .. "   " .. ns.TrackerName(selected))
                or "No trackers yet")
            UI.FitWidth(b, 180, 360, 30)
        end
    end)
    sec:Buttons({
        { text = "New tracker", width = 110, fn = function()
            ns.SetPreview(nil); selected = ns.AddTracker()
            WF.UI.RefreshWindow(); OpenBuffList()
        end },
        { text = "Duplicate", width = 90, fn = function()
            if selected then selected = ns.AddTracker(selected); WF.UI.RefreshWindow() end
        end },
        { text = "Up", width = 50, fn = function() if selected then ns.MoveTracker(selected, -1); WF.UI.RefreshWindow() end end },
        { text = "Down", width = 60, fn = function() if selected then ns.MoveTracker(selected, 1); WF.UI.RefreshWindow() end end },
        { text = "Delete", width = 80, tip = "Asks first.", fn = function()
            local t = selected
            if not t then return end
            UI.Confirm("|cffffd100Delete this tracker?|r\n\n\"" .. ns.TrackerName(t)
                .. "\" will be removed. This cannot be undone.", function()
                if not ns.IndexOf(t) then return end
                local i = ns.IndexOf(t)
                ns.RemoveTracker(t)
                selected = Trackers()[math.min(i or 1, #Trackers())]
                WF.UI.RefreshWindow()
            end, "Delete")
        end },
    })
    sec:Info("Create a tracker, pick a Cooldown Manager buff or a proc highlight, then choose which bar glows.", 1)

    sec = page:Section("Glow look", "style, colour and size")
    local styles = {}
    for _, s in ipairs(ns.Glows.STYLES) do styles[#styles + 1] = { text = s.label, value = s.key, width = 88 } end
    sec:Segmented("Style", nil, styles, function() return Sel("style") end, function(v) Set("style", v) end)
    sec:Custom(36, function(row)
        local l = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        l:SetPoint("LEFT", 16, 0); l:SetText("Colour presets")
        local x = row.lw
        for _, p in ipairs(PRESETS) do
            local sw = CreateFrame("Button", nil, row)
            sw:SetSize(22, 22); sw:SetPoint("LEFT", row, "LEFT", x, 0); x = x + 28
            local fill = sw:CreateTexture(nil, "ARTWORK"); fill:SetAllPoints(); fill:SetColorTexture(p[1], p[2], p[3], 1)
            local hl = sw:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.25)
            sw:SetScript("OnClick", function()
                if selected then local c = selected.color; c.r, c.g, c.b = p[1], p[2], p[3]; Changed() end
            end)
        end
        local cls = UI.Button(row, "Class", 56, 22)
        cls:SetPoint("LEFT", row, "LEFT", x + 4, 0)
        cls:SetScript("OnClick", function()
            local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[WF.Player.class or ""]
            if selected and cc then local c = selected.color; c.r, c.g, c.b = cc.r, cc.g, cc.b; Changed() end
        end)
    end)
    local function S(label, tip, key, lo, hi, step)
        sec:Slider(label, tip, lo, hi, step,
            function() return Sel(key, lo) or lo end, function(v) Set(key, v) end)
    end
    sec:Cols(function()
        sec:Color("Colour", nil,
            function() return selected and selected.color or { r = 1, g = 1, b = 1, a = 1 } end,
            function(r, g, b, a) if selected then local c = selected.color; c.r, c.g, c.b, c.a = r, g, b, a; Changed() end end)
        sec:Checkbox("Test on my real bars", "Ends when combat starts or this window closes.",
            function() return selected ~= nil and ns.GetPreview() == selected end,
            function(v) ns.SetPreview(v and selected or nil) end)
        S("Thickness", "Thickness or glow size.", "thickness", 1, 12, 1)
        S("Distance", "Distance from the bar. Negative values draw inside the bar.", "padding", -6, 20, 1)
        S("Anim. speed", "Has no effect on the Solid style.", "speed", 0.2, 3, 0.1)
        S("Lines", "Number of lines or sparkles (Pixel and Sparkle styles).", "lines", 2, 20, 1)
        S("Line length", "Pixel style.", "length", 4, 60, 1)
        S("Sparkle size", "Sparkle style.", "sparkleSize", 4, 30, 1)
    end)

    sec = page:Section("Trigger")
    sec:Checkbox("Tracker enabled", nil,
        function() return Sel("enabled", false) end, function(v) Set("enabled", v) end)
    sec:Custom(48, function(row)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(34, 34); icon:SetPoint("LEFT", 16, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
        local detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        detail:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 2)
        local b1 = UI.Button(row, "Choose buff", 100, 24)
        b1:SetPoint("RIGHT", row, "RIGHT", -120, 0)
        b1:SetScript("OnClick", OpenBuffList)
        local b2 = UI.Button(row, "Choose proc", 100, 24)
        b2:SetPoint("RIGHT", row, "RIGHT", -14, 0)
        b2:SetScript("OnClick", OpenProcList)
        row.Refresh = function()
            local t = selected
            local has = t and t.kind ~= "none" and t.spellID > 0
            icon:SetTexture(WF.SpellIcon(has and t.spellID or 0))
            name:SetText(has and WF.SpellName(t.spellID) or "No spell selected")
            if not has then detail:SetText("Pick a Cooldown Manager buff or a proc highlight.")
            elseif t.kind == "buff" then detail:SetText("CDM buff  -  spell " .. t.spellID .. "  -  entry " .. t.cooldownID)
            else detail:SetText("Proc highlight  -  spell " .. t.spellID) end
        end
    end)
    sec:Cols(function()
        sec:Segmented("Glow when", nil, { { text = "Active", value = "active" }, { text = "Inactive", value = "inactive" } },
            function() return Sel("when") end, function(v) Set("when", v) end)
        sec:Segmented("Load for", nil, { { text = "All specs", value = 0 }, { text = "This spec", value = 1, width = 90 } },
            function() return (Sel("spec", 0) or 0) == 0 and 0 or 1 end,
            function(v) Set("spec", v == 0 and 0 or (WF.Player.specID or 0)) end)
    end)
    sec:Segmented("Show", nil, { { text = "Always", value = "always" }, { text = "In combat", value = "combat" },
        { text = "Out of combat", value = "nocombat", width = 120 } },
        function() return Sel("show") end, function(v) Set("show", v) end)
    sec:Segmented("Bars", nil, { { text = "Resource bar", value = "resource", width = 120 },
        { text = "Power bar", value = "power" }, { text = "Both", value = "both", width = 80 } },
        function() return Sel("target") end, function(v) Set("target", v) end)
    sec:Custom(58, function(row)
        local st = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        st:SetPoint("TOPLEFT", 16, -8)
        local bars = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        bars:SetPoint("TOPLEFT", 16, -34)
        row.Refresh = function()
            if not selected then st:SetText("No tracker selected") bars:SetText("") return end
            local text, color = Status(selected)
            st:SetText(color .. text .. "|r")
            local n = SpecName(selected.spec ~= 0 and selected.spec or (WF.Player.specID or 0))
            local parts = { n .. (selected.spec ~= 0 and " only" or " (all specs)") }
            for _, info in ipairs(BARS) do parts[#parts + 1] = info.label .. (_G[info.frame] and " found" or " NOT FOUND") end
            bars:SetText(table.concat(parts, "    "))
        end
        local wait = 0
        row:SetScript("OnUpdate", function(_, e)   -- live status; only runs while visible
            wait = wait + e
            if wait > 0.35 then wait = 0; row.Refresh() end
        end)
    end)
    sec:Info("If a state cannot be read, nothing glows, including in Inactive mode. When two trackers want the same bar, the one higher in the list wins.", 2)
end

---------------------------------------------------------------------------
-- Registration
---------------------------------------------------------------------------
local function OnSpec(m)
    previewTracker = nil
    SeedAllProcs()
    ns.Refresh()
end

local function OnDead() wipe(procs); ns.Refresh() end

WF.Modules.Register({
    key = "rglow", name = "Resource Glow", group = "ellesmere", scope = "char",
    icon = "Interface\\Icons\\Spell_Holy_PowerInfusion",
    desc = "Glow EllesmereUI's resource and power bars from Cooldown Manager buffs and spell procs.",
    defaults = { trackers = {} },
    requires = function()
        if not CDM.Available() then return false, "needs the Cooldown Manager" end
        if not (_G.EllesmereUI or _G.ERB_SecondaryFrame or _G.ERB_PrimaryBar
            or (C_AddOns and C_AddOns.IsAddOnLoaded and (C_AddOns.IsAddOnLoaded("EllesmereUIResourceBars")))) then
            return false, "needs EllesmereUI Resource Bars"
        end
        return true
    end,
    pages = { { key = "trackers", name = "Trackers", desc = "Cooldown Manager and proc glows for your bars", build = BuildTrackers } },
    OnLoad = function(m)
        ns.db = m.db
        if type(ns.db.trackers) ~= "table" then ns.db.trackers = {} end
        for _, t in ipairs(ns.db.trackers) do WF.FillDefaults(t, TRACKER_DEFAULTS) end
        selected = ns.db.trackers[1]
    end,
    OnEnable = function(m)
        WF.Events.On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", m, OnOverlay)
        WF.Events.On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", m, OnOverlay)
        WF.Events.On("PLAYER_ENTERING_WORLD", m, function() SeedAllProcs(); ns.Refresh() end)
        WF.Events.On("PLAYER_SPECIALIZATION_CHANGED", m, OnSpec, "player")
        WF.Events.On("PLAYER_DEAD", m, OnDead)
        WF.Events.On("PLAYER_REGEN_DISABLED", m, function() previewTracker = nil; ns.Refresh() end)
        SeedAllProcs()
        -- Blizzard updates its buff items after UNIT_AURA and EllesmereUI can rebuild
        -- bars at any time, so a short poll is the reliable option. Cheap when idle.
        WF.Tick.Add("rglow", 0.1, ns.Refresh)
        ns.Refresh()
    end,
    OnDisable = function(m)
        previewTracker = nil
        for _, h in pairs(holders) do ns.Glows.Stop(h); h:Hide() end
        ns.anyDrawn = false
    end,
    OnWindowHidden = function(m) if previewTracker then ns.SetPreview(nil) end end,
    OnSlash = function(m, msg)
        msg = (msg or ""):lower():match("^%s*(.-)%s*$")
        if msg == "status" then
            for _, info in ipairs(BARS) do ns.Print(info.label .. ": " .. (_G[info.frame] and "found" or "NOT FOUND")) end
            pass = pass + 1
            local inCombat = UnitAffectingCombat("player") and true or false
            for i, t in ipairs(Trackers()) do
                local want, text = ns.Evaluate(t, WF.Player.specID or 0, inCombat, UnitIsDeadOrGhost("player"))
                ns.Print(string.format("%d. %s (cdm %d, spell %d): %s%s", i, ns.TrackerName(t),
                    t.cooldownID, t.spellID, text, want and " > glowing" or ""))
            end
            return true
        elseif msg == "debug" then
            debugOn = not debugOn
            ns.Print("highlight logging " .. (debugOn and "ON" or "OFF"))
            return true
        end
        return false
    end,
})
end
