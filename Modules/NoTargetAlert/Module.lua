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
