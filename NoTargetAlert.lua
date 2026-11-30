do -- Placement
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
end

do -- Targeting
--[[
    No Target Alert - Targeting
    Message + sound when you are in combat without an attackable target.
]]

local _, WF = ...
local ns = WF.ModNS("nta")
local T = {}
ns.Targeting = T
local Clean = ns.Clean

local frame = CreateFrame("Frame", "OGSGQoLTargetFrame", UIParent)
frame:SetFrameStrata("HIGH")
frame:Hide()
local label = frame:CreateFontString(nil, "OVERLAY")
label:SetPoint("CENTER")
T.frame = frame

local function DB() return ns.db.target end

local function HasAttackableTarget()
    local exists = Clean(UnitExists("target"))
    if exists == nil then return true end      -- unknown -> do not nag
    if not exists then return false end
    local canAttack = Clean(UnitCanAttack("player", "target"))
    if canAttack == nil then return true end
    if not canAttack then return false end
    if Clean(UnitIsDead("target")) then return false end
    return true
end

function T.BaseSize()
    local db = DB()
    local w = (db.width or 0) > 0 and db.width or math.max(label:GetStringWidth() + 24, 60)
    local h = (db.height or 0) > 0 and db.height or math.max(label:GetStringHeight() + 16, 30)
    return w, h
end

function T.Apply()
    if not ns.db then return end
    local db = DB()
    local c = db.color
    -- "Overall scale" scales the text itself; the frame stays at scale 1 so every
    -- offset is in plain UI units (also what EllesmereUI's Unlock Mode expects).
    label:SetFont(ns.ResolveFont(db.fontName), math.max(6, math.floor(db.fontSize * db.scale + 0.5)), db.outline)
    label:SetText(db.text ~= "" and db.text or " ")
    label:SetTextColor(c.r, c.g, c.b, c.a or 1)
    frame:SetScale(1)
    frame:SetSize(T.BaseSize())
    if T.entry then ns.Placement.Apply(T.entry) end
    if ns.Options and ns.Options.Preview then ns.Options.Preview() end
end

local function ShouldAlert()
    if not ns.db.enabled or not DB().enabled then return false end
    if Clean(UnitIsDeadOrGhost("player")) then return false end
    if not ns.InCombat() then return false end
    if not ns.ZoneAllowed() then return false end
    if HasAttackableTarget() then return false end
    return true
end

local alertActive, lastSound = false, 0

function T.Update()
    local db = DB()
    local real = ShouldAlert()
    local show = real or (db.enabled and ns.Placement.IsEditing("target"))

    if show then
        if not frame:IsShown() then frame:Show() end
    elseif frame:IsShown() then
        frame:Hide()
    end

    -- Sound: real condition only, never for the position-mode preview.
    if real then
        local now = GetTime()
        if not alertActive then
            alertActive = true
            lastSound = now
            if db.soundEnabled then ns.PlaySoundByName(db.soundName) end
        elseif db.repeatSecs > 0 and (now - lastSound) >= db.repeatSecs then
            lastSound = now
            if db.soundEnabled then ns.PlaySoundByName(db.soundName) end
        end
    else
        alertActive = false
    end
end

function T.Disable()
    if frame:IsShown() then frame:Hide() end
    alertActive = false
end

function T.Debug()
    local db = DB()
    ns.Print("targeting debug")
    print(string.format("  addon enabled=%s  message enabled=%s  open world=%s",
        tostring(ns.db.enabled), tostring(db.enabled), tostring(ns.db.world)))
    print(string.format("  inCombat=%s  zoneAllowed=%s  hasAttackableTarget=%s  playerDead=%s",
        tostring(ns.InCombat()), tostring(ns.ZoneAllowed()), tostring(HasAttackableTarget()),
        tostring(Clean(UnitIsDeadOrGhost("player")) and true or false)))
    local path = ns.LSM and ns.LSM:Fetch("sound", db.soundName, true)
    print(string.format("  sound enabled=%s name=%s resolved=%s", tostring(db.soundEnabled),
        tostring(db.soundName), tostring(path or "(built-in fallback)")))
    print("  alert would fire now: " .. tostring(ShouldAlert()) .. "   frame shown: " .. tostring(frame:IsShown()))
end

function T.TestSound()
    ns.PlaySoundByName(DB().soundName)
end

function T.OnInit()
    T.entry = {
        key = "target", label = "Targeting message", frame = frame,
        sizeDB = DB, baseSize = T.BaseSize,
        getPos = function() return ns.db.target.pos end,
        defaults = function() return ns.DEFAULTS.target.pos end,
    }
    ns.Placement.Register(T.entry)
    T.Apply()
    ns.Placement.RefreshMatchPoll()
end
end

do -- Distance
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
end

do -- Options
--[[
    No Target Alert - Options
    Three settings pages: General, Targeting, Distance.
]]

local _, WF = ...
local ns = WF.ModNS("nta")
local UI = ns.UI
local P = ns.Placement
local O = {}
ns.Options = O

function O.RefreshAll()
    if WF.UI and WF.UI.RefreshWindow then WF.UI.RefreshWindow() end
end

local function Open(key)
    if WF.UI then WF.UI.Open("nta", key) end
end
O.Open = Open

---------------------------------------------------------------------------
-- Shared: position section
---------------------------------------------------------------------------
local function AnchorItems()
    local items = { { text = "Screen (UIParent)", value = "" } }
    for _, g in ipairs(P.ScanFrames(true)) do
        if #g.names > 0 then
            items[#items + 1] = { header = true, text = g.label .. "  (" .. #g.names .. ")" }
            for _, n in ipairs(g.names) do items[#items + 1] = { text = n, value = n } end
        end
    end
    return items
end

local function MatchItems()
    local items = {
        { text = "Off (use the sizes above)", value = "" },
        { text = "The frame it is anchored to", value = "@anchor" },
    }
    for _, g in ipairs(P.ScanFrames(true)) do
        if #g.names > 0 then
            items[#items + 1] = { header = true, text = g.label .. "  (" .. #g.names .. ")" }
            for _, n in ipairs(g.names) do items[#items + 1] = { text = n, value = n } end
        end
    end
    return items
end

local function MatchRow(sec, key, label, tip, field)
    local row = sec:NewRow(30, label, tip)
    local btn = UI.Button(row, "", 260, 24)
    btn:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    local bfs = btn:GetFontString()
    if bfs then
        bfs:ClearAllPoints(); bfs:SetPoint("LEFT", 10, 0); bfs:SetPoint("RIGHT", -10, 0); bfs:SetJustifyH("LEFT"); bfs:SetWordWrap(false)
    end
    local function d() return P.Get(key).sizeDB() end
    btn:SetScript("OnClick", function()
        UI.OpenList({
            title = label, items = MatchItems(), current = d()[field],
            hint = "Pick a frame to copy its size from, or type an exact frame name.",
            allowCustom = function(q)
                if q ~= "" and P.Resolve(q) and q ~= "UIParent" then return { text = "Use frame: " .. q, value = q } end
            end,
            onPick = function(v)
                d()[field] = v
                P.Apply(P.Get(key)); P.RefreshMatchPoll(); P.Notify()
            end,
        })
    end)
    row.Refresh = function()
        local v = d()[field] or ""
        if v == "" then btn:SetText("Off")
        elseif v == "@anchor" then
            local r = P.Get(key).getPos().rel
            btn:SetText(r ~= "" and ("Anchored frame: " .. r) or "Anchored frame (anchor to a frame first)")
        elseif not P.Resolve(v) then btn:SetText(v .. "  (not loaded)")
        else btn:SetText(v) end
        UI.FitWidth(btn, 100, row.half and 220 or 340, 28)
    end
end

local function AddElementSection(page, key, title, minW, minH, autoNote)
    local function d() return P.Get(key).sizeDB() end
    local function reapply() P.Apply(P.Get(key)); if P.Get(key).onResize then P.Get(key).onResize() end; P.Notify() end
    local function E() return P.Get(key) end
    local function pos() return E().getPos() end
    local sec = page:Section(title, "size, anchor and offsets")

    sec:Cols(function()
        sec:Slider("Width", "Width in UI units." .. (autoNote or ""), minW, 800, 1,
            function() return d().width end, function(v) d().width = v; reapply() end)
        sec:Slider("Height", "Height in UI units." .. (autoNote or ""), minH, 200, 1,
            function() return d().height end, function(v) d().height = v; reapply() end)
        MatchRow(sec, key, "Match width", "Copy the width of another frame (for example an EllesmereUI unit frame or action bar) and follow it when it changes. Overrides the width above.", "matchW")
        MatchRow(sec, key, "Match height", "Copy the height of another frame and follow it. Overrides the height above.", "matchH")
    end)

    local row = sec:NewRow(42, "Anchor to",
        "Attach to the screen, or to any frame from ElvUI, EllesmereUI, Blizzard or another addon. The element then moves with that frame. Use Pick on screen, or type a frame name in the list.")
    local btn = UI.Button(row, "", 220, 26)
    btn:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    local bfs = btn:GetFontString()
    if bfs then
        bfs:ClearAllPoints()
        bfs:SetPoint("LEFT", 12, 0)
        bfs:SetPoint("RIGHT", -12, 0)
        bfs:SetJustifyH("LEFT")
    end
    btn:SetScript("OnClick", function()
        UI.OpenList({
            title = "Anchor to frame",
            items = AnchorItems(),
            current = pos().rel,
            hint = "Type to search, or type an exact frame name to use it.",
            allowCustom = function(q)
                if q ~= "" and P.Resolve(q) and q ~= "UIParent" then
                    return { text = "Use frame: " .. q, value = q }
                end
            end,
            onPick = function(v) P.Reanchor(E(), v, pos().point, pos().relPoint) end,
        })
    end)
    local pick = UI.Button(row, "Pick on screen", 110, 26)
    pick:SetPoint("LEFT", btn, "RIGHT", 8, 0)
    pick:SetScript("OnClick", function()
        P.PickFrame(function(name) P.Reanchor(E(), name, pos().point, pos().relPoint) end)
    end)
    row.Refresh = function()
        local r = pos().rel
        if r == "" then btn:SetText("Screen (UIParent)")
        elseif not P.Resolve(r) then btn:SetText(r .. "  (not loaded)")
        else btn:SetText(r) end
        UI.FitWidth(btn, 140, 320, 30)
    end

    sec:PointGrids("Anchor points",
        "Which point of this element attaches to which point of the anchor frame. Changing a point keeps the element where it is on screen.",
        "This element", function() return pos().point end,
        function(p) P.Reanchor(E(), pos().rel, p, pos().relPoint) end,
        "Anchor frame", function() return pos().relPoint end,
        function(p) P.Reanchor(E(), pos().rel, pos().point, p) end)

    sec:Cols(function()
        sec:Stepper("X offset", "Horizontal offset in UI units. Shift = 10, mouse wheel works too.", -3000, 3000, 1,
            function() return pos().x end, function(v) P.SetOffset(E(), v, pos().y) end)
        sec:Stepper("Y offset", "Vertical offset in UI units. Shift = 10, mouse wheel works too.", -3000, 3000, 1,
            function() return pos().y end, function(v) P.SetOffset(E(), pos().x, v) end)
    end)

    sec:Buttons({
        { text = "Move & preview", width = 150,
          tip = "Closes this window so you can drag just this element, snap it to nearby ElvUI frames, and nudge it with the arrow keys. Hold ALT while dropping to skip snapping.",
          fn = function()
              if ns.db[key].enabled then P.SetPositionMode(true, key) else ns.Print("This feature is turned off.") end
          end },
        { text = "Reset position", width = 130, fn = function() P.Reset(E()) end },
    })
end

---------------------------------------------------------------------------
-- Live previews (inside the Targeting / Distance pages)
---------------------------------------------------------------------------
local previews = {}
function O.Preview()
    for _, fn in ipairs(previews) do pcall(fn) end
end

local function MessagePreview(page)
    page:Pin(88, function(row)
        local bg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        bg:SetPoint("TOPLEFT", 16, -6); bg:SetPoint("BOTTOMRIGHT", -16, 6)
        bg:SetColorTexture(0.02, 0.03, 0.05, 0.9)
        local fs = row:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("CENTER", bg, "CENTER")
        local cap = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cap:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -6, 4)
        cap:SetText("live preview")
        local function Update()
            local db = ns.db.target
            local size = math.min(70, math.max(10, db.fontSize * db.scale))
            fs:SetFont(ns.ResolveFont(db.fontName), size, db.outline)
            fs:SetText(db.text ~= "" and db.text or " ")
            fs:SetTextColor(db.color.r, db.color.g, db.color.b, db.color.a or 1)
        end
        row.Refresh = Update
        previews[#previews + 1] = function() if row:IsVisible() then Update() end end
    end)
end

local function BarPreview(page)
    page:Pin(100, function(row)
        local D = ns.Distance
        local holder = CreateFrame("Frame", nil, row)
        holder:SetPoint("TOP", row, "TOP", 0, -44)
        holder:SetSize(300, 16)
        local edge = holder:CreateTexture(nil, "BACKGROUND", nil, -1)
        edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
        local bgt = holder:CreateTexture(nil, "BACKGROUND")
        bgt:SetAllPoints()
        local info = row:CreateFontString(nil, "OVERLAY")
        local cap = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cap:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -20, 6)
        cap:SetText("sample - the bar always covers 0-40 yd")
        local zones, pticks = {}, {}

        local function Update()
            local db = ns.db.range
            local W = holder:GetWidth()
            local B = D.WarnRange()
            local function Col(tex, c) tex:SetColorTexture(c.r, c.g, c.b, c.a or 1) end
            Col(bgt, D.FIXED.bg); Col(edge, D.FIXED.border); edge:SetShown(db.borderOn and true or false)
            info:SetFont(ns.ResolveFont(db.fontName), math.min(db.textSize, 22), "OUTLINE")
            D.PlaceText(info, holder, db)
            -- a sample target sweeping through the blocks
            local d = (math.sin(GetTime() * 0.8) + 1) / 2 * D.MAX
            local lo = math.floor(d / 5) * 5
            local hi = lo + 5
            local alerting = (db.mode == "within") and hi <= B or (db.mode ~= "within") and lo >= B
            local current = D.CurrentZone(lo, hi, B, alerting)
            D.PaintZones(zones, holder, W, B, current)
            D.PaintTicks(pticks, holder, W, holder:GetHeight(), B)
            info:SetTextColor(D.TextColor(current))
            info:SetText(string.format("%d-%d yd", lo, hi))
        end
        row.Refresh = Update
        row:SetScript("OnUpdate", function(self, e)
            self.acc = (self.acc or 0) + e
            if self.acc > 0.1 then self.acc = 0; Update() end
        end)
        holder:SetWidth(300)
    end)
end

---------------------------------------------------------------------------
-- Main page: lock / unlock / preview, placement, status
---------------------------------------------------------------------------
local function SuiteLine(label)
    for _, g in ipairs(P.ScanFrames()) do
        if g.label == label then
            if #g.names > 0 then
                return "|cff33ff66Detected|r  -  " .. #g.names .. " frames available to anchor and snap to."
            end
            return "|cff9a9a9aNot detected|r"
        end
    end
    return ""
end

local function EllesmereLine()
    local st = P.EllesmereStatus()
    if st == "on" then
        return "|cff33ff66Connected|r  -  move these in EllesmereUI's Unlock Mode (look for \"No Target Alert\")."
    elseif st == "pending" then
        return "|cffffd100Waiting|r  -  EllesmereUI found, registering..."
    elseif st == "off" then
        return "|cff9a9a9aOff|r  -  tick the box above to use EllesmereUI's Unlock Mode."
    elseif st == "noapi" then
        return "|cffff8040Found, but this version has no Unlock Mode API|r  -  use the unlock button above instead."
    end
    return "|cff9a9a9aNot detected|r"
end

local function BuildGeneral(page)
    local sec = page:Section("Features", "turn each part on or off on its own")
    sec:Cols(function()
        sec:Checkbox("Targeting alert",
            "A message and sound when you are in combat with no attackable target. Independent of the range bar.",
            function() return ns.db.target.enabled end,
            function(v) ns.SetFeature("target", v) end)
        sec:Checkbox("Range bar",
            "The distance bar and range warning. Turn it off for classes that do not need range. Independent of the targeting alert.",
            function() return ns.db.range.enabled end,
            function(v) ns.SetFeature("range", v) end)
    end)
    sec:Info("Each feature has its own settings page. A feature that is off shows nothing, plays nothing and is skipped when you place things.", 2)

    sec = page:Section("Lock & preview", "move and see everything on screen")
    sec:Info("Unlock to drag the message and the distance bar where you want them. While unlocked, each feature that is on is visible as a preview, with a simulated moving target on the bar.", 2)
    sec:Buttons({
        { text = "Unlock & move all", primary = true, width = 170,
          tip = "Closes this window and shows the elements that are on so you can drag them. Click Done (or press ESC) to lock again.",
          fn = function()
              local t, r = ns.db.target.enabled, ns.db.range.enabled
              if t and not r then P.SetPositionMode(true, "target")
              elseif r and not t then P.SetPositionMode(true, "range")
              elseif t or r then P.SetPositionMode(true)
              else ns.Print("Turn on the targeting alert or the range bar first.") end
          end },
        { text = "Reset all positions", width = 170,
          fn = function() P.Reset(P.Get("target")); P.Reset(P.Get("range")) end },
    })
    sec:Cols(function()
        for _, e in ipairs({ { "target", "Message" }, { "range", "Distance bar" } }) do
            sec:Custom(32, function(row)
                local l = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                l:SetPoint("LEFT", 16, 0); l:SetText(e[2])
                local b = UI.Button(row, "Move & preview", 124, 24)
                b:SetPoint("LEFT", row, "LEFT", row.lw, 0)
                b:SetScript("OnClick", function()
                    if ns.db[e[1]].enabled then P.SetPositionMode(true, e[1]) else ns.Print(e[2] .. " is turned off.") end
                end)
                local r = UI.Button(row, "Reset", 60, 24)
                r:SetPoint("LEFT", b, "RIGHT", 6, 0)
                r:SetScript("OnClick", function() P.Reset(P.Get(e[1])) end)
            end, e[2], "Move " .. e[2]:lower() .. " on screen, or put it back where it started.")
        end
    end)

    sec = page:Section("Status")
    sec:Checkbox("Also work in the open world",
        "Off: only inside instances (delves, Mythic+, dungeons, scenarios, lairs, raids). On: also while out in the world.",
        function() return ns.db.world end,
        function(v) ns.db.world = v; ns.Evaluate() end)
    sec:Info("The message only appears in combat. The range bar follows any attackable target.", 1)


    sec = page:Section("Snapping and EllesmereUI", "ElvUI frames, Unlock Mode")
    sec:Cols(function()
    sec:Checkbox("Snap to nearby frames",
        "When you drop an element close to an ElvUI (or Blizzard) frame, it attaches to it above, below, beside or centred, and follows it from then on. Pull it away to detach. Hold ALT while dropping to place freely.",
        function() return ns.db.snapEnabled end,
        function(v) ns.db.snapEnabled = v end)
    sec:Slider("Snap distance", "How close (in UI units) an element must be to a frame to snap.", 10, 120, 5,
        function() return ns.db.snapDistance end,
        function(v) ns.db.snapDistance = v end)
    end)
    sec:Checkbox("Show in EllesmereUI's Unlock Mode",
        "Registers the targeting message and the distance bar with EllesmereUI, so you can move, snap and anchor them there like any EllesmereUI element.",
        function() return ns.db.ellesmere end,
        function(v) P.SetEllesmere(v) end)
    sec:Info(function()
        return "ElvUI:  " .. SuiteLine("ElvUI") .. "\nEllesmereUI:  " .. EllesmereLine()
    end, 2)

    sec = page:Section("Help")
    sec:Buttons({
        { text = "Test targeting sound", width = 170, fn = function() ns.Targeting.TestSound() end },
        { text = "Print diagnostics", width = 170, tip = "Prints what the addon sees (combat, zone, target, sound, range marks) to chat. Useful if something does not trigger.",
          fn = function() ns.Targeting.Debug(); ns.Distance.Debug() end },
    })
    sec:Info("Commands:  /ogsg nta (open)   /ogsg nta move   /ogsg nta world   /ogsg nta alert   /ogsg nta range   /ogsg nta sound   /ogsg nta debug   /ogsg nta toggle   /ogsg nta reset", 2)
end

---------------------------------------------------------------------------
-- Targeting
---------------------------------------------------------------------------
local function BuildTargeting(page)
    local function db() return ns.db.target end

    MessagePreview(page)

    -- Look first (right under the preview), then behaviour, then size and position.
    local sec = page:Section("Message", "text, font and colour")
    sec:Cols(function()
        sec:Input("Message text", "The text shown. Default is No Target.",
            function() return db().text end,
            function(v) db().text = v; ns.Targeting.Apply() end, 80)
        sec:Color("Text colour", "Click to choose colour and opacity.",
            function() return db().color end,
            function(r, g, b, a) local c = db().color; c.r, c.g, c.b, c.a = r, g, b, a; ns.Targeting.Apply() end)
        sec:Picker("Font", "The game fonts are always listed, and every font from SharedMedia too.", "font",
            function() return db().fontName end,
            function(v) db().fontName = v; ns.Targeting.Apply() end)
        sec:Segmented("Outline", "Text outline style.", {
            { text = "None", value = "" }, { text = "Outline", value = "OUTLINE" },
            { text = "Thick", value = "THICKOUTLINE" } },
            function() return db().outline end,
            function(v) db().outline = v; ns.Targeting.Apply() end)
        sec:Slider("Font size", "Size of the message text.", 10, 150, 1,
            function() return db().fontSize end,
            function(v) db().fontSize = v; ns.Targeting.Apply() end)
        sec:Slider("Overall scale", "Scales the whole message.", 0.5, 3, 0.05,
            function() return db().scale end,
            function(v) db().scale = v; ns.Targeting.Apply() end)
    end)

    AddElementSection(page, "target", "Size and position", 0, 0, " 0 sizes the frame to the text.")

    sec = page:Section("Alert and sound", "when it appears and what plays")
    sec:Checkbox("Enable the no-target alert",
        "Show the message and play the sound when you are in combat without an attackable target. Independent of the range bar.",
        function() return db().enabled end,
        function(v) ns.SetFeature("target", v) end)
    sec:Sound("Play a sound", "Plays when the alert appears. Click the sound to search by name; type a game sound name or ID to use a Blizzard sound; right-click a sound in the list to preview it.",
        function() return db().soundEnabled end, function(v) db().soundEnabled = v end,
        function() return db().soundName end, function(v) db().soundName = v end)
    sec:Slider("Repeat every (s)", "0 plays once each time the alert appears; above 0 repeats while it stays up.", 0, 15, 1,
        function() return db().repeatSecs end,
        function(v) db().repeatSecs = v end)
end

---------------------------------------------------------------------------
-- Distance
---------------------------------------------------------------------------
local function BuildDistance(page)
    local function db() return ns.db.range end
    local D = ns.Distance

    BarPreview(page)

    -- Everything that changes how the bar looks sits right under the preview.
    local function ColorItem(label, key)
        return { label = label, get = function() return db()[key] end,
                 set = function(r, g, b, a) local c = db()[key]; c.r, c.g, c.b, c.a = r, g, b, a; D.Apply() end }
    end
    local sec = page:Section("Bar", "how the bar looks")
    sec:Colors("Colours", "The three colours of the bar, opacity included. The whole bar turns the out of range colour when the target is out of range.", {
        ColorItem("In range", "colSafe"), ColorItem("Warning", "colWarn"), ColorItem("Out of range", "colAlert") })
    sec:Cols(function()
        sec:Picker("Bar texture", "Solid is a flat colour. Textures from SharedMedia (ElvUI, EllesmereUI and others) are listed too.", "statusbar",
            function() return db().barTexture or "Solid" end,
            function(v) db().barTexture = v; D.Apply() end)
        sec:Slider("Warning block (yd)", "How many yards before the limit the bar turns to the warning colour. 0 = no warning block.", 0, 15, 1,
            function() return db().warnMargin end,
            function(v) db().warnMargin = v; D.Apply() end)
        sec:Checkbox("Border around the bar", nil,
            function() return db().borderOn end,
            function(v) db().borderOn = v; D.Apply() end)
        sec:Buttons({ { text = "Reset colours", width = 120, fn = function()
            for _, k in ipairs({ "colSafe", "colWarn", "colAlert" }) do
                db()[k] = ns.DeepCopy(ns.DEFAULTS.range[k])
            end
            D.Apply(); page:Refresh()
        end } })
    end)

    sec = page:Section("Range text", "always shows the distance to your target, for example 20-25 yd")
    local function Choice(label, tip, list, get, set)
        sec:Custom(30, function(row)
            local b = UI.Button(row, "", 150, 24)
            b:SetPoint("LEFT", row, "LEFT", row.lw, 0)
            local fs = b:GetFontString()
            if fs then fs:ClearAllPoints(); fs:SetPoint("LEFT", 10, 0); fs:SetPoint("RIGHT", -10, 0); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end
            local l = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            l:SetPoint("LEFT", 16, 0); l:SetText(label)
            local function name() for _, c in ipairs(list) do if c[2] == get() then return c[1] end end return "?" end
            b:SetScript("OnClick", function()
                local items = {}
                for _, c in ipairs(list) do items[#items + 1] = { text = c[1], value = c[2] } end
                UI.OpenList({ title = label, items = items, current = get(),
                    onPick = function(v) set(v); row:Refresh() end })
            end)
            row.Refresh = function() b:SetText(name()); UI.FitWidth(b, 90, 170, 28) end
        end, label, tip)
    end
    sec:Cols(function()
        sec:Checkbox("Text uses the block colour", "On: the text turns the in range, warning or out of range colour with the bar. Off: it always uses the colour chosen next to it.",
            function() return db().textMatch ~= false end,
            function(v) db().textMatch = v; D.Apply(); page:Refresh() end)
        sec:Colors("Text colour", "Used when the text does not follow the block colour.", {
            { label = "Text", get = function() return db().textColor end,
              set = function(r, g, b, a) local c = db().textColor; c.r, c.g, c.b, c.a = r, g, b, a; D.Apply() end } })
        Choice("Text position", "Where the yardage text sits relative to the bar.", D.TEXT_POS_CHOICES,
            function() return db().textPos end, function(v) db().textPos = v; D.Apply() end)
        sec:Picker("Text font", "The game fonts are always listed, and every font from SharedMedia too.", "font",
            function() return db().fontName end, function(v) db().fontName = v; D.Apply() end)
        sec:Slider("Text size", "Font size of the range text.", 8, 40, 1,
            function() return db().textSize end, function(v) db().textSize = v; D.Apply() end)
        sec:Slider("Text X", "Fine-tune the range text sideways.", -200, 200, 1,
            function() return db().textX end, function(v) db().textX = v; D.Apply() end)
        sec:Slider("Text Y", "Fine-tune the range text up or down.", -100, 100, 1,
            function() return db().textY end, function(v) db().textY = v; D.Apply() end)
    end)

    AddElementSection(page, "range", "Size and position", 120, 8)

    sec = page:Section("Range", "how far counts as in range, and when to warn")
    sec:Cols(function()
        sec:Checkbox("Use class default",
            "Typical max engagement range for your class and spec: 5 yd melee, 40 yd most casters, 25 yd Evoker and Devourer, 30 yd Holy Paladin.",
            function() return db().useDefault end,
            function(v) db().useDefault = v; ns.Evaluate(); O.Preview() end)
        sec:Slider("Custom (yards)", "Used when the class default is off (5-40). Snaps to the nearest confirmed mark.", 5, 40, 1,
            function() return db().custom end,
            function(v) db().custom = v; ns.Evaluate(); O.Preview() end)
    end)
    sec:Segmented("Warn when target is",
        "Beyond: warn once the target is past the range, meaning you are out of range. Within: warn once the target is inside it.", {
        { text = "Beyond range", value = "beyond" }, { text = "Within range", value = "within" } },
        function() return db().mode end,
        function(v) db().mode = v; ns.Evaluate(); O.Preview() end)

    sec = page:Section("Alert and sound", "what plays when the target crosses the range")
    sec:Cols(function()
        sec:Checkbox("Enable range bar",
            "The bar follows any attackable target. The warning sound only plays in combat inside instances (or anywhere if open world is enabled).",
            function() return db().enabled end,
            function(v) ns.SetFeature("range", v) end)
        sec:Checkbox("Show the bar", "Off hides the bar itself. The range text still shows the distance to your target, and the warning sound still plays.",
            function() return db().showBar end,
            function(v) db().showBar = v; ns.Evaluate() end)
    end)
    sec:Sound("Play warning sound", "Plays when the target crosses the range. Click the sound to search by name; type a game sound name or ID to use a Blizzard sound; right-click a sound in the list to preview it.",
        function() return db().sound end, function(v) db().sound = v end,
        function() return db().soundName end, function(v) db().soundName = v end)
    sec:Slider("Repeat every (s)", "0 plays once each time you cross the range; above 0 repeats while it applies.", 0, 10, 1,
        function() return db().repeatSecs end,
        function(v) db().repeatSecs = v end)
    sec:Checkbox("Exact 5-yard steps (item checks)",
        "Uses well-known range items so the range text can show 20-25, 25-30, 30-35 and 35-40 yd. Turn off to use only the ranges of your own spells.",
        function() return db().steps ~= false end,
        function(v) db().steps = v; D.RequestRescan() end)

    -- Reference information last.
    sec = page:Section("Spell info", "what is measuring your range right now")
    sec:Info(function()
        local def = "Your class default: |cffffd100" .. D.ClassDefaultRange() .. " yd|r.  "
        if #D.marks == 0 then
            return def .. "No range marks found yet for this character and spec. They are read from your spellbook."
        end
        return def .. "Marks available: |cffffd100" .. table.concat(D.marks, ", ")
            .. " yd|r. The warning snaps to the nearest mark."
    end, 2)
    sec:Info(function() return "Status: |cffffd100" .. D.Reason() .. "|r" end, 1)
    sec:Info(function() return D.RangeReport() end, 11)
end

---------------------------------------------------------------------------
-- Pages handed to the window
---------------------------------------------------------------------------
O.pages = {
    { key = "general",   name = "Setup", desc = "Features, lock and preview, snapping",
      build = function(page) BuildGeneral(page) end },
    { key = "targeting", name = "Targeting", desc = "Message, sound, size and position",
      build = function(page) BuildTargeting(page) end },
    { key = "distance",  name = "Distance", desc = "Range bar, warning, size and position",
      build = function(page) BuildDistance(page) end },
}

-- Slash commands: /ogsg nta world|range|sound|debug|toggle|reset|move ; anything else opens the page.
function O.Slash(_, msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "move" or msg == "unlock" or msg == "test" then
        P.SetPositionMode(not ns.state.unlocked)
    elseif msg == "world" then
        ns.db.world = not ns.db.world; ns.Evaluate()
        ns.Print("open world " .. (ns.db.world and "enabled" or "disabled"))
    elseif msg == "alert" then
        ns.SetFeature("target", not ns.db.target.enabled)
        ns.Print("targeting alert " .. (ns.db.target.enabled and "enabled" or "disabled"))
    elseif msg == "range" then
        ns.SetFeature("range", not ns.db.range.enabled)
        ns.Print("range warning " .. (ns.db.range.enabled and "enabled" or "disabled"))
    elseif msg == "debug" then
        ns.Targeting.Debug(); ns.Distance.Debug()
    elseif msg == "sound" then
        ns.Targeting.TestSound()
    elseif msg == "toggle" then
        WF.Modules.SetEnabled(WF.Modules.Get("nta"), not ns.db.enabled)
        ns.Print(ns.db.enabled and "enabled" or "disabled")
    elseif msg == "reset" then
        P.Reset(P.Get("target")); P.Reset(P.Get("range"))
        ns.Print("positions reset")
    else
        return false
    end
    return true
end
end

do -- Module
--[[
    OGSG Quality of Life - No Target Alert (module)
    Message + sound when you are in combat without an attackable target, plus a
    range warning bar. Movable, snaps to ElvUI / Blizzard frames and appears in
    EllesmereUI's Unlock Mode.

    Midnight "secret value" compliance: only the combat flag, target existence /
    attackability, instance type, own death state and spell range answers are
    read, each through WF.Clean (a secret is discarded, never compared).
]]

local _, WF = ...
local ns = WF.ModNS("nta")
ns.state = { unlocked = false }          -- unlocked = position mode (drag + preview)
local Clean = WF.Clean

local function NewPos(y)
    return { point = "CENTER", rel = "", relPoint = "CENTER", x = 0, y = y, fx = 0, fy = y }
end

local DEFAULTS = {
    enabled      = true,
    world        = false,       -- also active in the open world
    snapEnabled  = true,        -- snap to nearby frames when dropping in position mode
    snapDistance = 40,
    ellesmere    = true,        -- register elements in EllesmereUI's Unlock Mode

    target = {
        enabled      = true,
        text         = "No Target",
        fontName     = "Friz Quadrata TT",
        fontSize     = 36,
        outline      = "OUTLINE",
        color        = { r = 1, g = 0.15, b = 0.15, a = 1 },
        scale        = 1,
        width        = 0,           -- 0 = size to the text
        height       = 0,
        matchW       = "",          -- "" off, "@anchor", or a frame name
        matchH       = "",
        soundEnabled = true,
        soundName    = "file:TriplePing",
        repeatSecs   = 0,
        pos          = NewPos(150),
    },

    range = {
        enabled    = true,
        showBar    = true,
        sound      = true,
        mode       = "beyond",    -- "beyond" or "within"
        useDefault = true,
        custom     = 40,
        barTexture = "Solid",   -- "Solid" or any SharedMedia bar texture
        warnMargin = 5,        -- yards of "warning" block before the limit
        soundName  = "file:VoidBell",
        repeatSecs = 0,
        width      = 240,
        height     = 16,
        matchW     = "",
        matchH     = "",
        steps      = true,
        -- the three bar colours
        colSafe    = { r = 0.2,  g = 0.85, b = 0.3,  a = 0.9 },   -- safe block
        colWarn    = { r = 1,    g = 0.75, b = 0.1,  a = 0.9 },   -- warning block (just before the limit)
        colAlert   = { r = 1,    g = 0.2,  b = 0.2,  a = 0.9 },   -- alert block (past the limit)
        fontName   = "Friz Quadrata TT",
        textPos    = "ABOVE",     -- ABOVE BELOW LEFT_IN CENTER_IN RIGHT_IN LEFT_OUT RIGHT_OUT
        textSize   = 14,
        textMatch  = true,       -- text takes the block colour
        textColor  = { r = 1, g = 1, b = 1, a = 1 },
        textX      = 0,
        textY      = 0,
        borderOn   = true,
        pos        = NewPos(90),
    },
}

ns.DEFAULTS = DEFAULTS

function ns.PlaySoundByName(key) WF.Media.Play(key) end
function ns.ResolveFont(name) return WF.Media.ResolveFont(name) end

function ns.InCombat() return WF.InCombat() end

function ns.ZoneAllowed()
    if ns.db.world then return true end
    local inInstance = Clean(IsInInstance())
    return inInstance and true or false
end

function ns.Print(msg)
    print("|cffffd100No Target Alert:|r " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Evaluation: the modules run isolated, so one failing never silences the other
---------------------------------------------------------------------------
function ns.Evaluate()
    if not ns.db then return end
    WF.Try("targeting", ns.Targeting.Update)
    WF.Try("distance", ns.Distance.Update)
end

-- The poll only runs while the message or the range bar is on (or while placing them),
-- so a class that turns the range bar off and has no use for the alert costs nothing.
function ns.UpdatePoller()
    if not (ns.db and ns.module and ns.module.active) then return end
    if ns.db.target.enabled or ns.db.range.enabled or ns.state.unlocked then
        WF.Tick.Add("nta", 0.2, ns.Evaluate)
    else
        WF.Tick.Remove("nta")
        ns.Targeting.Update(); ns.Distance.Update()   -- hide whatever was showing
    end
end

-- Turns the targeting message or the range bar on or off on its own.
function ns.SetFeature(which, on)
    local db = ns.db and ns.db[which]
    if not db then return end
    db.enabled = on and true or false
    ns.UpdatePoller()
    ns.Evaluate()
    if ns.Options and ns.Options.RefreshAll then ns.Options.RefreshAll() end
end

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------
local EVENTS = {
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "ZONE_CHANGED_NEW_AREA",
}
local RESCAN = { "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED" }

local function Reapply()
    WF.Try("nta placement", ns.Placement.ApplyAll)
    WF.Try("nta ellesmere", ns.Placement.RegisterEllesmere)
end

local function OnCombatEvent(m, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if ns.state.unlocked then ns.Placement.SetPositionMode(false) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.Distance.pendingRescan() then ns.Distance.RequestRescan() end
        WF.Try("nta placement", ns.Placement.ApplyAll)
    end
    ns.Evaluate()
end

local function OnWorld(m, event)
    Reapply()
    C_Timer.After(1.5, Reapply)
    C_Timer.After(5, Reapply)
    ns.Distance.RequestRescan()
    ns.Evaluate()
end

local function OnRescan() ns.Distance.RequestRescan() end

local mod
mod = WF.Modules.Register({
    key = "nta", name = "No Target Alert", group = "combat",
    icon = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
    desc = "Message and sound when you are in combat with no attackable target, plus a range warning bar.",
    enabledField = "enabled",
    defaults = DEFAULTS,
    pages = ns.Options.pages,
    requires = function()
        if not (C_Spell and C_Spell.IsSpellInRange) then
            -- targeting alert still works; only the range bar needs this
            return true
        end
        return true
    end,

    Rebind = function(m)
        ns.db = m.db
        ns.Targeting.Apply()
        ns.Distance.Apply()
        ns.Placement.ApplyAll()
        ns.Placement.RefreshMatchPoll()
    end,

    OnLoad = function(m)
        ns.db = m.db
        ns.Targeting.OnInit()
        ns.Distance.OnInit()
        ns.Placement.ApplyAll()
    end,

    OnEnable = function(m)
        for _, e in ipairs(EVENTS) do WF.Events.On(e, m, OnCombatEvent) end
        WF.Events.On("PLAYER_ENTERING_WORLD", m, OnWorld)
        for _, e in ipairs(RESCAN) do WF.Events.On(e, m, OnRescan) end
        WF.Events.On("PLAYER_SPECIALIZATION_CHANGED", m, OnRescan, "player")
        -- Range changes continuously and has no event, so it is polled; 5 times a second.
        Reapply()
        ns.UpdatePoller()
        ns.Distance.RequestRescan()
        ns.Evaluate()
    end,

    OnDisable = function(m)
        if ns.state.unlocked then ns.Placement.SetPositionMode(false) end
        ns.Targeting.Disable()
        ns.Distance.Disable()
    end,

    Debug = function(m) ns.Targeting.Debug(); ns.Distance.Debug() end,
    OnSlash = function(m, msg) return ns.Options.Slash(m, msg) end,
})
ns.module = mod
end
