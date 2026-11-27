--[[
    No Target Alert - Placement
    Anchors our frames to the screen or to any other frame (ElvUI, EllesmereUI,
    Blizzard, any addon), with a 9-point anchor on each side and exact offsets.

    Position mode: close the settings window, drag elements, snap to nearby
    frames on drop, select an element and nudge it with the arrow keys.
    Frames from other UI suites are discovered at runtime from loaded globals,
    so nothing here depends on guessed frame names.
]]

local _, WF = ...
local ns = WF.ModNS("nta")
local UI = ns.UI
local C = UI.colors
local P = {}
ns.Placement = P

local entries, order = {}, {}
P.selected = nil

local function Round(v) return math.floor(v + 0.5) end

---------------------------------------------------------------------------
-- Frame helpers
---------------------------------------------------------------------------
local function IsUsable(f)
    if type(f) ~= "table" or not f.GetObjectType or not f.GetCenter then return false end
    local ok, forbidden = pcall(function() return f.IsForbidden and f:IsForbidden() end)
    return ok and not forbidden
end

function P.Resolve(name)
    if not name or name == "" or name == "UIParent" then return UIParent end
    local f = _G[name]
    if IsUsable(f) then return f end
    return nil
end

-- Absolute screen position (effective-scale space) of one of a frame's 9 points.
local function PointXY(f, point)
    local ok, l, r, t, b = pcall(function() return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom() end)
    if not ok then return nil end
    l, r, t, b = ns.Clean(l), ns.Clean(r), ns.Clean(t), ns.Clean(b)
    if not (l and r and t and b) then return nil end
    local s = f:GetEffectiveScale()
    local x = point:find("LEFT") and l or (point:find("RIGHT") and r or (l + r) / 2)
    local y = point:find("TOP") and t or (point:find("BOTTOM") and b or (t + b) / 2)
    return x * s, y * s
end
P.PointXY = PointXY

local function Rect(f)
    local l, t = PointXY(f, "TOPLEFT")
    local r, b = PointXY(f, "BOTTOMRIGHT")
    if l and r then return l, r, t, b end
end

---------------------------------------------------------------------------
-- Entries (movable elements)
---------------------------------------------------------------------------
local function MakeBorder(f)
    local edges = {}
    for i = 1, 4 do edges[i] = f:CreateTexture(nil, "OVERLAY") end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(2)
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(2)
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(2)
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(2)
    return edges
end

local function Paint(entry, selected)
    local hl, bd = entry.hl, entry.border
    if selected then
        hl:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.28)
        for _, e in ipairs(bd) do e:SetColorTexture(C.edgeHi[1], C.edgeHi[2], C.edgeHi[3], 1) end
        entry.tag:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    else
        hl:SetColorTexture(0.1, 0.5, 0.9, 0.22)
        for _, e in ipairs(bd) do e:SetColorTexture(0.2, 0.6, 1, 0.9) end
        entry.tag:SetTextColor(0.8, 0.9, 1)
    end
end

local function UpdateFallback(entry)
    if InCombatLockdown() then return end
    local f, pos = entry.frame, entry.getPos()
    local fx, fy = PointXY(f, "CENTER")
    local ux, uy = PointXY(UIParent, "CENTER")
    if fx and ux then
        local s = f:GetEffectiveScale()
        pos.fx, pos.fy = Round((fx - ux) / s), Round((fy - uy) / s)
    end
end

-- Size: manual width/height, or matched to another frame (any frame the anchor
-- picker lists, EllesmereUI's included). Read-only on the other frame.
local function MatchDim(entry, v, getter)
    if type(v) ~= "string" or v == "" then return nil end
    local name = v
    if v == "@anchor" then name = entry.getPos().rel end
    if not name or name == "" then return nil end
    local src = P.Resolve(name)
    if not src or src == entry.frame or src == UIParent then return nil end
    local ok, n = pcall(src[getter], src)
    n = ok and WF.Plain(n, "number") or nil
    if n and n >= 4 then return n end
end

function P.ApplySize(entry)
    if not entry.baseSize then return false end
    local d = entry.sizeDB()
    local bw, bh = entry.baseSize()
    local w = MatchDim(entry, d.matchW, "GetWidth") or bw
    local h = MatchDim(entry, d.matchH, "GetHeight") or bh
    local f = entry.frame
    if math.abs(f:GetWidth() - w) > 0.01 or math.abs(f:GetHeight() - h) > 0.01 then
        f:SetSize(w, h)
        return true
    end
    return false
end

-- Poll only while something is actually matched.
function P.RefreshMatchPoll()
    local want = false
    for _, key in ipairs(order) do
        local e = entries[key]
        if e.sizeDB then
            local d = e.sizeDB()
            if (d.matchW or "") ~= "" or (d.matchH or "") ~= "" then want = true end
        end
    end
    if want then
        WF.Tick.Add("nta-match", 0.5, function()
            for _, key in ipairs(order) do
                local e = entries[key]
                if e.sizeDB and P.ApplySize(e) and e.onResize then e.onResize() end
            end
        end)
    else
        WF.Tick.Remove("nta-match")
    end
end

function P.Apply(entry)
    P.ApplySize(entry)
    local f, pos = entry.frame, entry.getPos()
    local rel = P.Resolve(pos.rel)
    f:ClearAllPoints()
    local ok = false
    if rel and rel ~= f then
        ok = pcall(f.SetPoint, f, pos.point, rel, pos.relPoint, pos.x, pos.y)
    end
    if not ok then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", pos.fx or 0, pos.fy or 0)
    else
        UpdateFallback(entry)
    end
end

function P.ApplyAll()
    for _, key in ipairs(order) do P.Apply(entries[key]) end
end

function P.Get(key) return entries[key] end

local function WouldCycle(entry, relName)
    local name = relName
    for _ = 1, 12 do
        if not name or name == "" then return false end
        local found
        for _, e in pairs(entries) do
            if e.frame:GetName() == name then found = e end
        end
        if not found then return false end
        if found == entry then return true end
        name = found.getPos().rel
    end
    return true
end

function P.Notify()
    if P.UpdateReadout then P.UpdateReadout() end
    if ns.Options and ns.Options.RefreshAll then ns.Options.RefreshAll() end
end

-- Re-anchor while keeping the element exactly where it is on screen.
function P.Reanchor(entry, relName, point, relPoint)
    local f, pos = entry.frame, entry.getPos()
    if relName ~= "" and WouldCycle(entry, relName) then
        ns.Print("That frame is already anchored to this element. Pick another.")
        return
    end
    local rel = P.Resolve(relName)
    if not rel then relName, rel = "", UIParent end

    local wasShown = f:IsShown()
    if not wasShown then f:Show() end
    local ox, oy = PointXY(f, point)
    local rx, ry = PointXY(rel, relPoint)
    if not wasShown then f:Hide() end

    pos.rel, pos.point, pos.relPoint = relName, point, relPoint
    if ox and rx then
        local s = f:GetEffectiveScale()
        pos.x, pos.y = Round((ox - rx) / s), Round((oy - ry) / s)
    else
        pos.x, pos.y = 0, 0
    end
    P.Apply(entry)
    P.Notify()
end

function P.SetOffset(entry, x, y)
    local pos = entry.getPos()
    pos.x, pos.y = x, y
    P.Apply(entry)
    P.Notify()
end

function P.Reset(entry)
    local d = entry.defaults()
    local pos = entry.getPos()
    for k, v in pairs(d) do pos[k] = v end
    P.Apply(entry)
    P.Notify()
end

---------------------------------------------------------------------------
-- Frame discovery (ElvUI, EllesmereUI, Blizzard, ours)
---------------------------------------------------------------------------
local SUITES = {
    { label = "ElvUI", patterns = { "^ElvUF_", "^ElvUI_", "^ElvAB_", "^ElvUIParent$" } },
}
local EXCLUDE = { "Button%d*$", "Texture", "Text$", "Border", "Cooldown$", "Icon$", "Backdrop",
                  "Highlight", "Glow", "UnitButton", "Tooltip", "Popup", "Dialog$" }
local BLIZZARD = {
    "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "MinimapCluster", "Minimap",
    "ObjectiveTrackerFrame", "BuffFrame", "DebuffFrame", "ChatFrame1", "PlayerCastingBarFrame",
    "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer",
    "BuffBarCooldownViewer", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "StatusTrackingBarManager", "MicroMenu", "BagsBar", "ExtraActionBarFrame",
}

local cache, cacheTime
function P.ScanFrames(force)
    if cache and not force and (GetTime() - cacheTime) < 5 then return cache end
    local groups = {}
    for _, s in ipairs(SUITES) do groups[#groups + 1] = { label = s.label, names = {}, patterns = s.patterns } end
    local blizz = { label = "Blizzard", names = {} }
    local ours  = { label = "No Target Alert", names = {} }

    pcall(function()
        for name, obj in pairs(_G) do
            if type(name) == "string" and type(obj) == "table" and not name:find("^OGSGQoL") then
                for _, g in ipairs(groups) do
                    if #g.names < 400 then
                        for _, pat in ipairs(g.patterns) do
                            if name:find(pat) then
                                local bad = false
                                for _, ex in ipairs(EXCLUDE) do if name:find(ex) then bad = true; break end end
                                if not bad and IsUsable(obj) then g.names[#g.names + 1] = name end
                                break
                            end
                        end
                    end
                end
            end
        end
    end)
    for _, g in ipairs(groups) do table.sort(g.names) end
    for _, name in ipairs(BLIZZARD) do
        if IsUsable(_G[name]) then blizz.names[#blizz.names + 1] = name end
    end
    for _, key in ipairs(order) do
        local n = entries[key].frame:GetName()
        if n then ours.names[#ours.names + 1] = n end
    end
    groups[#groups + 1] = blizz
    groups[#groups + 1] = ours
    cache, cacheTime = groups, GetTime()
    return groups
end

---------------------------------------------------------------------------
-- Snap on drop
---------------------------------------------------------------------------
function P.FindSnap(entry)
    local f = entry.frame
    local ol, orr, ot, ob = Rect(f)
    if not ol then return end
    local thr = (ns.db.snapDistance or 40) * UIParent:GetEffectiveScale()
    local best, bestGap, bestName

    for _, g in ipairs(P.ScanFrames(true)) do
        for _, name in ipairs(g.label == "No Target Alert" and {} or g.names) do
            local c = _G[name]
            if c and c ~= f and c ~= UIParent and IsUsable(c) and c:IsVisible() and not WouldCycle(entry, name) then
                local cl, cr, ct, cb = Rect(c)
                if cl and (cr - cl) > 8 and (ct - cb) > 8 then
                    local dx = math.max(cl - orr, ol - cr, 0)
                    local dy = math.max(cb - ot, ob - ct, 0)
                    local gap = math.sqrt(dx * dx + dy * dy)
                    if gap <= thr and (not bestGap or gap < bestGap) then
                        best, bestGap, bestName = c, gap, name
                    end
                end
            end
        end
    end
    if not best then return end

    local cl, cr, ct, cb = Rect(best)
    local ocx, ocy = (ol + orr) / 2, (ot + ob) / 2
    local point, relPoint
    if ocy > ct then point, relPoint = "BOTTOM", "TOP"
    elseif ocy < cb then point, relPoint = "TOP", "BOTTOM"
    elseif ocx < cl then point, relPoint = "RIGHT", "LEFT"
    elseif ocx > cr then point, relPoint = "LEFT", "RIGHT"
    else point, relPoint = "CENTER", "CENTER" end
    return bestName, point, relPoint
end

local function Magnet(entry)
    local pos = entry.getPos()
    local vertical = (pos.point == "TOP" or pos.point == "BOTTOM") and pos.point ~= pos.relPoint
    if vertical then
        if math.abs(pos.x) <= 8 then pos.x = 0 end
        if math.abs(pos.y) <= 3 then pos.y = 0 end
    elseif pos.point == "LEFT" or pos.point == "RIGHT" then
        if math.abs(pos.y) <= 8 then pos.y = 0 end
        if math.abs(pos.x) <= 3 then pos.x = 0 end
    end
    P.Apply(entry)
end

local function OnDropped(entry)
    local pos = entry.getPos()
    if ns.db.snapEnabled and not IsAltKeyDown() then
        -- Snapping on: attach to a nearby frame, or pull away from it to detach.
        local name, point, relPoint = P.FindSnap(entry)
        if name then
            P.Reanchor(entry, name, point, relPoint)
            Magnet(entry)
            P.Notify()
        else
            P.Reanchor(entry, "", "CENTER", "CENTER")
        end
        return
    end
    -- Snapping off: keep the current anchor and just update the offsets.
    local relName = pos.rel
    if relName ~= "" and P.Resolve(relName) then
        P.Reanchor(entry, relName, pos.point, pos.relPoint)
    else
        P.Reanchor(entry, "", "CENTER", "CENTER")
    end
end

---------------------------------------------------------------------------
-- Registration / selection
---------------------------------------------------------------------------
function P.Select(entry)
    P.selected = entry
    for _, key in ipairs(order) do Paint(entries[key], entries[key] == entry) end
    P.Notify()
end

-- entry = { key, label, frame, getPos(), defaults() }
function P.Register(entry)
    entries[entry.key] = entry
    order[#order + 1] = entry.key
    local f = entry.frame
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")

    entry.hl = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    entry.hl:SetAllPoints()
    entry.border = MakeBorder(f)
    entry.tag = f:CreateFontString(nil, "OVERLAY")
    entry.tag:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    entry.tag:SetPoint("BOTTOM", f, "BOTTOM", 0, 3)
    entry.tag:SetText(entry.label)
    Paint(entry, false)
    entry.hl:Hide()
    for _, e in ipairs(entry.border) do e:Hide() end
    entry.tag:Hide()

    f:SetScript("OnMouseDown", function() if ns.state.unlocked then P.Select(entry) end end)
    f:SetScript("OnDragStart", function(self)
        if ns.state.unlocked and not InCombatLockdown() then
            P.Select(entry)
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        OnDropped(entry)
    end)
end

function P.Nudge(dx, dy)
    local entry = P.selected
    if not entry or InCombatLockdown() then return end
    local pos = entry.getPos()
    P.SetOffset(entry, pos.x + dx, pos.y + dy)
end

---------------------------------------------------------------------------
-- Settings window hand-off
---------------------------------------------------------------------------
function P.HideSettings()
    local w = _G.OGSGQualityOfLifeWindow
    if w and w:IsShown() then
        P.reopen = true
        w:Hide()
    end
end

function P.ShowSettings()
    if not P.reopen then return end
    P.reopen = false
    if WF.UI and WF.UI.Open then WF.UI.Open("nta") end
end

---------------------------------------------------------------------------
-- Position mode toolbar
---------------------------------------------------------------------------
local toolbar

local function BuildToolbar()
    toolbar = UI.NewFrame(UIParent, C.bg, C.edgeHi, "OGSGQoLPositionMode")
    toolbar:SetSize(580, 130)
    toolbar:SetPoint("TOP", UIParent, "TOP", 0, -70)
    toolbar:SetFrameStrata("FULLSCREEN_DIALOG")
    toolbar:SetClampedToScreen(true)
    toolbar:EnableMouse(true)
    toolbar:EnableKeyboard(true)
    toolbar:Hide()
    tinsert(UISpecialFrames, "OGSGQoLPositionMode")

    local title = toolbar:CreateFontString(nil, "OVERLAY")
    UI.HeadingFont(title, 22)
    title:SetPoint("TOPLEFT", 24, -18)
    title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    title:SetText("Position Mode")
    toolbar.title = title
    UI.Divider(toolbar, -46, 22)

    local hint = toolbar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 24, -54)
    hint:SetPoint("TOPRIGHT", -24, -54)
    hint:SetJustifyH("LEFT")
    hint:SetText("Drag an element to move it. Click one to select it, then use the arrow keys to nudge (Shift = 10 px). Dropping near an ElvUI frame snaps to it; pulling away detaches it. Hold ALT to place freely.")
    hint:SetWordWrap(true)

    toolbar.readout = toolbar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    toolbar.readout:SetPoint("BOTTOMLEFT", 24, 20)

    local done = UI.Button(toolbar, "Done", 90, 26)
    done:SetPoint("BOTTOMRIGHT", -22, 16)
    done:SetScript("OnClick", function() P.SetPositionMode(false) end)
    local reset = UI.Button(toolbar, "Reset selected", 110, 26)
    reset:SetPoint("RIGHT", done, "LEFT", -8, 0)
    reset:SetScript("OnClick", function() if P.selected then P.Reset(P.selected) end end)

    toolbar:SetScript("OnKeyDown", function(self, key)
        local step = IsShiftKeyDown() and 10 or 1
        if key == "UP" then P.Nudge(0, step)
        elseif key == "DOWN" then P.Nudge(0, -step)
        elseif key == "LEFT" then P.Nudge(-step, 0)
        elseif key == "RIGHT" then P.Nudge(step, 0)
        else self:SetPropagateKeyboardInput(true); return end
        self:SetPropagateKeyboardInput(false)
    end)
    toolbar:SetScript("OnHide", function()
        if ns.state.unlocked then P.SetPositionMode(false) end
    end)
end

function P.UpdateReadout()
    if not toolbar or not toolbar:IsShown() then return end
    local e = P.selected
    if not e then toolbar.readout:SetText("") return end
    local pos = e.getPos()
    local relText = (pos.rel == "" or not P.Resolve(pos.rel)) and "Screen" or pos.rel
    toolbar.readout:SetText(string.format("Selected: |cffffd100%s|r   X %d   Y %d   anchored to %s",
        e.label, pos.x, pos.y, relText))
end

-- Is this element being edited / previewed right now? (our position mode, or
-- EllesmereUI's Unlock Mode)
function P.IsEditing(key)
    if ns.state.ellesmere then return true end
    if not ns.state.unlocked then return false end
    return (not ns.state.editKey) or ns.state.editKey == key
end

local function RefreshEditVisuals()
    for _, key in ipairs(order) do
        local e = entries[key]
        local active = ns.state.unlocked and ((not ns.state.editKey) or ns.state.editKey == key)
        active = active and true or false
        e.frame:EnableMouse(active)
        e.hl:SetShown(active)
        e.tag:SetShown(active)
        for _, b in ipairs(e.border) do b:SetShown(active) end
    end
end

-- key = optional: move only that element (the Targeting / Distance pages use this)
function P.SetPositionMode(on, key)
    on = on and true or false
    if key and not entries[key] then key = nil end
    if on and InCombatLockdown() then
        ns.Print("Position mode is not available in combat.")
        return
    end
    if on == ns.state.unlocked and (not on or key == ns.state.editKey) then return end
    if not toolbar then BuildToolbar() end

    ns.state.unlocked = on
    ns.state.editKey = on and key or nil
    RefreshEditVisuals()
    if on then
        P.HideSettings()
        toolbar.title:SetText(key and ("Position Mode - " .. entries[key].label) or "Position Mode")
        toolbar:Show()
        P.Select(entries[key] or P.selected or entries[order[1]])
    else
        P.selected = nil
        toolbar:Hide()
        P.ShowSettings()
    end
    ns.UpdatePoller()
    ns.Evaluate()
end

---------------------------------------------------------------------------
-- Mouse frame picker (hover a frame, press CTRL)
---------------------------------------------------------------------------
local picker

local function NamedFrameUnderMouse()
    local f
    if GetMouseFoci then
        local foci = GetMouseFoci()
        f = foci and foci[1]
    elseif GetMouseFocus then
        f = GetMouseFocus()
    end
    for _ = 1, 25 do
        if not f then return nil end
        local name = f.GetName and f:GetName()
        if name and name ~= "" and name ~= "WorldFrame" and name ~= "UIParent"
           and not name:find("^OGSGQoL") and IsUsable(f) then
            return f, name
        end
        f = f.GetParent and f:GetParent()
    end
end

local function BuildPicker()
    picker = UI.NewFrame(UIParent, C.bg, C.edgeHi, "OGSGQoLFramePicker")
    picker:SetSize(540, 74)
    picker:SetPoint("TOP", UIParent, "TOP", 0, -70)
    picker:SetFrameStrata("TOOLTIP")
    picker:Hide()
    tinsert(UISpecialFrames, "OGSGQoLFramePicker")

    picker.title = picker:CreateFontString(nil, "OVERLAY")
    UI.HeadingFont(picker.title, 18)
    picker.title:SetPoint("TOPLEFT", 24, -14)
    picker.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    picker.title:SetText("Pick a frame")
    picker.info = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    picker.info:SetPoint("TOPLEFT", 24, -40)
    picker.info:SetPoint("TOPRIGHT", -24, -40)
    picker.info:SetJustifyH("LEFT")

    picker.hl = UI.FlatFrame(UIParent, { C.gold[1], C.gold[2], C.gold[3], 0.18 }, C.edgeHi)
    picker.hl:SetFrameStrata("TOOLTIP")
    picker.hl:Hide()

    picker:SetScript("OnShow", function(self) self.armed = GetTime() + 0.4; self.cur = nil end)
    picker:SetScript("OnUpdate", function(self)
        local f, name = NamedFrameUnderMouse()
        self.cur = name
        if f then
            self.hl:ClearAllPoints()
            self.hl:SetAllPoints(f)
            self.hl:Show()
            self.info:SetText("Hovering |cffffd100" .. name .. "|r  -  press CTRL to select, ESC to cancel")
        else
            self.hl:Hide()
            self.info:SetText("Hover over a UI element, then press CTRL to select it. ESC cancels.")
        end
        if name and GetTime() > self.armed and IsControlKeyDown() then
            local cb = self.onPick
            self.onPick = nil
            self:Hide()
            P.ShowSettings()
            if cb then cb(name) end
        end
    end)
    picker:SetScript("OnHide", function(self)
        self.hl:Hide()
        if self.onPick then self.onPick = nil; P.ShowSettings() end
    end)
end

function P.PickFrame(onPick)
    if InCombatLockdown() then ns.Print("Cannot pick frames in combat."); return end
    if not picker then BuildPicker() end
    P.HideSettings()
    picker.onPick = onPick
    picker:Show()
end

---------------------------------------------------------------------------
-- EllesmereUI Unlock Mode
--
-- EllesmereUI exposes EllesmereUI:RegisterUnlockElements({ ... }). Registering
-- our elements there makes them show up as movers in its Unlock Mode, next to
-- its own elements, with its own snapping and anchoring. Positions are stored
-- relative to the screen centre, exactly as Unlock Mode hands them to us.
---------------------------------------------------------------------------
-- ======================================================================================
--  CREDIT: EllesmereUI
--
--  Everything below until the end of the Unlock Mode section uses EllesmereUI's Unlock Mode API:
--  EllesmereUI:RegisterUnlockElements, :UnregisterUnlockElement and :IsUnlockModeActive, and the element table
--  shape (key, label, order, getFrame, getSize, loadPosition, savePosition, clearPosition, applyPosition) that
--  EllesmereUI defines. Moving and snapping our elements in Unlock Mode is EllesmereUI's feature.
--  
--  EllesmereUI: https://ellesmereui.com/  |  Discord: https://discord.com/invite/FtCsUSC
--  Source: https://github.com/EllesmereGaming/EllesmereUI
-- ======================================================================================
local EKEY = "OGSGQoL_"

local function EllesmereTable()
    local E = _G.EllesmereUI
    if type(E) == "table" and type(E.RegisterUnlockElements) == "function" then return E end
end

local function EllesmereActive()
    local E = _G.EllesmereUI
    if type(E) == "table" and type(E.IsUnlockModeActive) == "function" then
        local ok, v = pcall(E.IsUnlockModeActive)
        return ok and v and true or false
    end
    return false
end

function P.EllesmereStatus()
    if type(_G.EllesmereUI) ~= "table" then return "missing" end
    if not EllesmereTable() then return "noapi" end
    if not ns.db.ellesmere then return "off" end
    return P.ellesmereRegistered and "on" or "pending"
end

function P.RegisterEllesmere()
    local E = EllesmereTable()
    if not E or not ns.db or not ns.db.ellesmere or P.ellesmereRegistered then return false end

    local els = {}
    for i, key in ipairs(order) do
        local entry = entries[key]
        els[#els + 1] = {
            key = EKEY .. key,
            label = "No Target Alert: " .. entry.label,
            order = 1100 + i,
            -- Resizable in Unlock Mode: the size it hands us becomes this element's manual
            -- size (and any "match" setting for that dimension is cleared so it sticks).
            noResize = false,
            setSize = function(_, w, h)
                local d = entry.sizeDB and entry.sizeDB()
                if not d then return end
                if w then d.width = math.floor(w + 0.5); d.matchW = "" end
                if h then d.height = math.floor(h + 0.5); d.matchH = "" end
                P.Apply(entry)
                if entry.onResize then entry.onResize() end
                P.RefreshMatchPoll()
                P.Notify()
            end,
            setWidth = function(_, w) local d = entry.sizeDB and entry.sizeDB(); if d and w then d.width = math.floor(w + 0.5); d.matchW = ""; P.Apply(entry); if entry.onResize then entry.onResize() end; P.RefreshMatchPoll(); P.Notify() end end,
            setHeight = function(_, h) local d = entry.sizeDB and entry.sizeDB(); if d and h then d.height = math.floor(h + 0.5); d.matchH = ""; P.Apply(entry); if entry.onResize then entry.onResize() end; P.RefreshMatchPoll(); P.Notify() end end,
            getFrame = function() return entry.frame end,
            getSize = function() return entry.frame:GetWidth(), entry.frame:GetHeight() end,
            loadPosition = function()
                local pos = entry.getPos()
                if pos.rel == "" then
                    return { point = pos.point, relPoint = pos.relPoint, x = pos.x, y = pos.y }
                end
                -- anchored to another frame: hand Unlock Mode the equivalent screen position
                return { point = "CENTER", relPoint = "CENTER", x = pos.fx or 0, y = pos.fy or 0 }
            end,
            savePosition = function(_, point, relPoint, x, y)
                local pos = entry.getPos()
                pos.rel = ""
                pos.point, pos.relPoint = point or "CENTER", relPoint or "CENTER"
                pos.x, pos.y = x or 0, y or 0
                P.Apply(entry)
                P.Notify()
            end,
            clearPosition = function() P.Reset(entry) end,
            applyPosition = function() P.Apply(entry) end,
        }
    end

    local ok = pcall(E.RegisterUnlockElements, E, els)
    if not ok then return false end
    P.ellesmereRegistered = true

    -- Show the elements while Unlock Mode is open so there is something to move.
    WF.Tick.Add("nta-ellesmere", 0.5, P.PollEllesmere)
    return true
end

function P.PollEllesmere()
    local active = P.ellesmereRegistered and EllesmereActive() or false
    if active ~= (ns.state.ellesmere and true or false) then
        ns.state.ellesmere = active
        ns.UpdatePoller()
        ns.Evaluate()
    end
end

function P.UnregisterEllesmere()
    local E = _G.EllesmereUI
    if P.ellesmereRegistered and type(E) == "table" then
        if type(E.UnregisterUnlockElement) == "function" then
            for _, key in ipairs(order) do pcall(E.UnregisterUnlockElement, E, EKEY .. key) end
        else
            WF.NeedReload("EllesmereUI keeps the No Target Alert movers in Unlock Mode until a reload")
        end
    end
    P.ellesmereRegistered = false
    WF.Tick.Remove("nta-ellesmere")
    if ns.state.ellesmere then
        ns.state.ellesmere = false
        ns.UpdatePoller()
        ns.Evaluate()
    end
end

function P.SetEllesmere(on)
    ns.db.ellesmere = on and true or false
    if on then P.RegisterEllesmere() else P.UnregisterEllesmere() end
end
