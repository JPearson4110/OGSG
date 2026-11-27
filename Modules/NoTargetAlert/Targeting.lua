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
