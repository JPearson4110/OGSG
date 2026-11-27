--[[
    OGSG Quality of Life - Core
    One shared foundation for every module:
      * ONE event frame      (WF.Events)  - modules subscribe, nothing else listens
      * ONE update driver    (WF.Tick)    - runs only while a job exists
      * ONE secret-value gate (WF.Plain)  - the only place values are vetted
      * ONE module registry  (WF.Modules) - availability, enable/disable, saved data
    Every handler runs under pcall: a module that errors is reported once in
    chat and never stops the others.
]]

local ADDON, WF = ...

WF.key     = "core"
WF.name    = ADDON
WF.version = "1.0.0"

-- Where to find EllesmereUI (shown on the Overview page, to be copied from there).
WF.LINKS = {
    ellesmereSite    = "https://ellesmereui.com/",
    ellesmereDiscord = "https://discord.com/invite/FtCsUSC",
    ellesmereSource  = "https://github.com/EllesmereGaming/EllesmereUI",
    ellesmereCurse   = "https://www.curseforge.com/wow/addons/ellesmereui",
}

---------------------------------------------------------------------------
-- Secret-value helpers (Midnight). Nothing here ever compares a secret.
---------------------------------------------------------------------------
local issecret = _G.issecretvalue or function() return false end
WF.issecret = issecret

-- Returns v when it is readable (and of the wanted type), else nil.
function WF.Plain(v, kind)
    if issecret(v) then return nil end
    if type(kind) == "string" and type(v) ~= kind then return nil end
    return v
end
local Plain = WF.Plain

function WF.Clean(v)
    if issecret(v) then return nil end
    return v
end

---------------------------------------------------------------------------
-- Output and error reporting (errors are shown once, never spammed)
---------------------------------------------------------------------------
function WF.Print(msg)
    print("|cffffd100OGSG Quality of Life:|r " .. tostring(msg))
end

local reported, reportedN = {}, 0
function WF.Report(label, err)
    local key = label .. "\0" .. tostring(err)
    if reported[key] then return end
    if reportedN >= 40 then return end   -- bounded: a broken loop cannot grow this
    reported[key], reportedN = true, reportedN + 1
    WF.Print("|cffff5555error in " .. label .. ":|r " .. tostring(err))
end

function WF.Try(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then WF.Report(label, err) end
    return ok
end

---------------------------------------------------------------------------
-- Small shared utilities
---------------------------------------------------------------------------
function WF.DeepCopy(src)
    if type(src) ~= "table" then return src end
    local out = {}
    for k, v in pairs(src) do out[k] = WF.DeepCopy(v) end
    return out
end

-- Fills missing keys (and wrong-typed ones) from defaults, recursively.
function WF.FillDefaults(dst, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            WF.FillDefaults(dst[k], v)
        elseif type(dst[k]) ~= type(v) then
            dst[k] = v
        end
    end
end

function WF.InCombat()
    return UnitAffectingCombat("player") and true or false
end

---------------------------------------------------------------------------
-- Events: one frame for the whole addon
---------------------------------------------------------------------------
local Events = {}
WF.Events = Events

local evFrame = CreateFrame("Frame")
local handlers = {}      -- event -> array of { owner, fn, units, dead }
local depth, dirty = 0, {}

local function Sync(event)
    local list = handlers[event]
    local live, anyAll, unitSet, unitList = 0, false, nil, nil
    if list then
        for i = 1, #list do
            local h = list[i]
            if not h.dead then
                live = live + 1
                if h.units then
                    unitSet = unitSet or {}
                    unitList = unitList or {}
                    for _, u in ipairs(h.units) do
                        if not unitSet[u] then unitSet[u] = true; unitList[#unitList + 1] = u end
                    end
                else
                    anyAll = true
                end
            end
        end
    end
    pcall(evFrame.UnregisterEvent, evFrame, event)
    if live == 0 then return end
    if unitList and not anyAll then
        pcall(evFrame.RegisterUnitEvent, evFrame, event, unpack(unitList))
    else
        pcall(evFrame.RegisterEvent, evFrame, event)
    end
end

local function Compact(event)
    local list = handlers[event]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i].dead then table.remove(list, i) end
    end
    if #list == 0 then handlers[event] = nil end
    Sync(event)
end

-- fn(owner, event, ...)   (units optional: restricts UNIT_* events)
function Events.On(event, owner, fn, ...)
    local list = handlers[event]
    if not list then list = {}; handlers[event] = list end
    for i = 1, #list do
        local h = list[i]
        if h.owner == owner and h.fn == fn and not h.dead then return end
    end
    local units = select("#", ...) > 0 and { ... } or nil
    list[#list + 1] = { owner = owner, fn = fn, units = units }
    Sync(event)
end

function Events.Off(event, owner)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        if list[i].owner == owner then list[i].dead = true end
    end
    if depth > 0 then dirty[event] = true else Compact(event) end
end

function Events.OffAll(owner)
    local touched
    for event, list in pairs(handlers) do
        for i = 1, #list do
            if list[i].owner == owner then
                list[i].dead = true
                touched = touched or {}
                touched[#touched + 1] = event
            end
        end
    end
    if touched then
        for _, event in ipairs(touched) do
            if depth > 0 then dirty[event] = true else Compact(event) end
        end
    end
end

evFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    depth = depth + 1
    for i = 1, #list do
        local h = list[i]
        if h and not h.dead then
            local ok, err = pcall(h.fn, h.owner, event, ...)
            if not ok then WF.Report(tostring(h.owner and h.owner.key or h.owner) .. " / " .. event, err) end
        end
    end
    depth = depth - 1
    if depth == 0 and next(dirty) then
        for e in pairs(dirty) do dirty[e] = nil; Compact(e) end
    end
end)

---------------------------------------------------------------------------
-- Tick: one OnUpdate driver, shown only while at least one job exists
---------------------------------------------------------------------------
local Tick = {}
WF.Tick = Tick

local jobs, jobsDirty = {}, false
local ticking = 0
local driver = CreateFrame("Frame")
driver:Hide()

local function Reap()
    for i = #jobs, 1, -1 do
        if jobs[i].dead then table.remove(jobs, i) end
    end
    jobsDirty = false
    if #jobs == 0 then driver:Hide() end
end

-- fn(elapsedSinceLastRun). interval 0 = every frame.
function Tick.Add(key, interval, fn)
    for i = 1, #jobs do
        local j = jobs[i]
        if j.key == key and not j.dead then j.interval, j.fn = interval, fn; return end
    end
    jobs[#jobs + 1] = { key = key, interval = interval, fn = fn, acc = 0 }
    driver:Show()
end

function Tick.Remove(key)
    for i = 1, #jobs do
        if jobs[i].key == key then jobs[i].dead = true; jobsDirty = true end
    end
    if ticking == 0 and jobsDirty then Reap() end
end

driver:SetScript("OnUpdate", function(_, elapsed)
    ticking = 1
    for i = 1, #jobs do
        local j = jobs[i]
        if not j.dead then
            j.acc = j.acc + elapsed
            if j.acc >= j.interval then
                local dt = j.acc
                j.acc = 0
                local ok, err = pcall(j.fn, dt)
                if not ok then WF.Report("update " .. j.key, err) end
            end
        end
    end
    ticking = 0
    if jobsDirty then Reap() end
end)

---------------------------------------------------------------------------
-- Player facts every module needs, kept in one place
---------------------------------------------------------------------------
local Player = { specIndex = nil, specID = 0, specName = nil, class = nil }
WF.Player = Player

local function ReadSpec()
    local api = _G.C_SpecializationInfo
    local getIdx  = (api and api.GetSpecialization) or _G.GetSpecialization
    local getInfo = (api and api.GetSpecializationInfo) or _G.GetSpecializationInfo
    Player.specIndex, Player.specID, Player.specName = nil, 0, nil
    if not (getIdx and getInfo) then return end
    local ok, idx = pcall(getIdx)
    idx = ok and Plain(idx, "number") or nil
    if not idx then return end
    Player.specIndex = idx
    local ok2, id, name = pcall(getInfo, idx)
    if ok2 then
        Player.specID = Plain(id, "number") or 0
        Player.specName = Plain(name, "string")
    end
end

function WF.RefreshPlayer()
    local _, token = UnitClass("player")
    Player.class = token
    ReadSpec()
end

---------------------------------------------------------------------------
-- Spell name / icon cache (shared; bounded)
---------------------------------------------------------------------------
local nameCache, iconCache, nameN, iconN = {}, {}, 0, 0
function WF.SpellName(id)
    if not id or id <= 0 then return "Spell " .. tostring(id or 0) end
    local n = nameCache[id]
    if n then return n end
    local f = _G.C_Spell and C_Spell.GetSpellName
    local raw = f and f(id)
    n = Plain(raw, "string")
    if not n then return "Spell " .. tostring(id) end
    if nameN > 600 then wipe(nameCache); nameN = 0 end
    nameCache[id], nameN = n, nameN + 1
    return n
end

function WF.SpellIcon(id)
    if not id or id <= 0 then return 134400 end
    local t = iconCache[id]
    if t then return t end
    local f = _G.C_Spell and C_Spell.GetSpellTexture
    -- GetSpellTexture returns the icon and the original icon: keep only the first.
    local tex = f and f(id)
    t = Plain(tex)
    if not t then return 134400 end
    if iconN > 600 then wipe(iconCache); iconN = 0 end
    iconCache[id], iconN = t, iconN + 1
    return t
end

---------------------------------------------------------------------------
-- Per-module namespace: module files keep their own fields (ns.db, ns.state ...)
-- and fall through to the shared WF table for everything else.
---------------------------------------------------------------------------
local nsByKey = {}
function WF.ModNS(key)
    local t = nsByKey[key]
    if not t then
        t = setmetatable({ key = key }, { __index = WF })
        nsByKey[key] = t
    end
    return t
end

---------------------------------------------------------------------------
-- Modules
---------------------------------------------------------------------------
local Modules = { list = {}, byKey = {} }
WF.Modules = Modules

WF.GROUPS = {
    { key = "combat",    name = "Combat" },
    { key = "ellesmere", name = "Ellesmere Tweaks" },
    { key = "qol",       name = "Quality of Life" },
}

-- def: key, name, group, icon, desc, scope ("account"|"char"), defaults
--      (old saved-variable name), enabledField, requires()->ok,reason,
--      OnLoad(m) OnEnable(m) OnDisable(m), pages = { {key,name,build} }
function Modules.Register(def)
    def.scope = def.scope or "account"
    Modules.list[#Modules.list + 1] = def
    Modules.byKey[def.key] = def
    return def
end

function Modules.Get(key) return Modules.byKey[key] end

function Modules.Available(m)
    if m.availChecked then return m.avail, m.availReason end
    local ok, reason = true, nil
    if m.requires then
        local good, a, b = pcall(m.requires)
        if good then ok, reason = a and true or false, b else ok, reason = false, "check failed" end
    end
    m.avail, m.availReason, m.availChecked = ok, reason, true
    return ok, reason
end

local function EnabledRoot(m)
    return (Modules.Scope(m) == "char") and WF.char or WF.acct
end

function Modules.IsEnabled(m)
    if not m.db then return false end
    if m.enabledField then return m.db[m.enabledField] ~= false end
    return EnabledRoot(m).enabled[m.key] ~= false
end

local function Enable(m)
    if m.active or not m.db then return end
    if not Modules.Available(m) then return end
    m.active = true
    if m.OnEnable then WF.Try(m.key .. " enable", m.OnEnable, m) end
end

local function Disable(m)
    if not m.active then return end
    m.active = false
    if m.OnDisable then WF.Try(m.key .. " disable", m.OnDisable, m) end
    Events.OffAll(m)
    Tick.Remove(m.key)
end

function Modules.SetEnabled(m, on)
    on = on and true or false
    if m.enabledField then m.db[m.enabledField] = on else EnabledRoot(m).enabled[m.key] = on end
    if on then Enable(m) else Disable(m) end
    if WF.UI and WF.UI.RefreshWindow then WF.UI.RefreshWindow() end
end

---------------------------------------------------------------------------
-- Saved data (account + per character)
---------------------------------------------------------------------------
-- Where a module keeps its settings: "account" (shared by every character) or
-- "char" (this character only). Each character remembers its own choice;
-- the module's own default applies until one is made.
function Modules.Scope(m)
    local c = WF.char and WF.char.scope and WF.char.scope[m.key]
    if c == "account" or c == "char" then return c end
    return m.scope
end

local function RootFor(scope) return scope == "char" and WF.char or WF.acct end

local function ModuleDB(m, scope)
    local root = RootFor(scope or Modules.Scope(m))
    root.modules[m.key] = root.modules[m.key] or {}
    return root.modules[m.key]
end

local function InitSaved()
    _G.OGSGQoLDB = type(_G.OGSGQoLDB) == "table" and _G.OGSGQoLDB or {}
    _G.OGSGQoLCharDB = type(_G.OGSGQoLCharDB) == "table" and _G.OGSGQoLCharDB or {}
    WF.acct, WF.char = _G.OGSGQoLDB, _G.OGSGQoLCharDB
    for _, root in ipairs({ WF.acct, WF.char }) do
        root.modules  = root.modules  or {}
        root.enabled  = root.enabled  or {}
    end
    WF.char.scope = WF.char.scope or {}
    WF.acct.ui = WF.acct.ui or {}
    WF.FillDefaults(WF.acct.ui, { scale = 1, closeOutside = true })
    WF.acct.ui.minimap = type(WF.acct.ui.minimap) == "table" and WF.acct.ui.minimap or {}
    WF.FillDefaults(WF.acct.ui.minimap, { angle = 200, hide = false })

    for _, m in ipairs(Modules.list) do
        m.db = ModuleDB(m)
        if m.defaults then WF.FillDefaults(m.db, m.defaults) end
        if m.OnLoad then WF.Try(m.key .. " load", m.OnLoad, m) end
    end
end

---------------------------------------------------------------------------
-- Reload requests: for the rare change that cannot take effect without a UI
-- reload. Each reason is shown once; the window offers a "Reload UI" button.
---------------------------------------------------------------------------
WF.reloadReasons = {}
function WF.NeedReload(reason)
    for _, r in ipairs(WF.reloadReasons) do if r == reason then return end end
    WF.reloadReasons[#WF.reloadReasons + 1] = reason
    if WF.UI and WF.UI.ShowReload then pcall(WF.UI.ShowReload, reason) end
end

---------------------------------------------------------------------------
-- Scope switching
--   char -> account : this character reads the account values. Its own values
--                     stay stored, untouched, and are not used.
--   account -> char : this character starts from a copy of the current account
--                     values and keeps them until it changes them itself.
---------------------------------------------------------------------------
function Modules.SetScope(m, scope)
    if scope ~= "account" and scope ~= "char" then return false end
    if not m.db or Modules.Scope(m) == scope then return false end
    local wasActive = m.active
    if wasActive then Disable(m) end

    if scope == "char" then
        WF.char.modules[m.key] = WF.DeepCopy(WF.acct.modules[m.key] or {})
        WF.char.enabled[m.key] = WF.acct.enabled[m.key]
    elseif not next(WF.acct.modules[m.key] or {}) then
        WF.acct.modules[m.key] = WF.DeepCopy(WF.char.modules[m.key] or {})   -- nothing shared yet: start from this character
        if WF.acct.enabled[m.key] == nil then WF.acct.enabled[m.key] = WF.char.enabled[m.key] end
    end
    WF.char.scope[m.key] = scope
    m.db = ModuleDB(m)
    if m.defaults then WF.FillDefaults(m.db, m.defaults) end
    local rebind = m.Rebind or m.OnLoad
    if rebind then WF.Try(m.key .. " rebind", rebind, m) end

    if wasActive or (Modules.IsEnabled(m) and Modules.Available(m) and m.avail ~= false) then
        if Modules.IsEnabled(m) then Enable(m) end
    end
    if WF.UI and WF.UI.RefreshWindow then WF.UI.RefreshWindow() end
    return true
end

---------------------------------------------------------------------------
-- Boot
---------------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        WF.Try("saved data", InitSaved)
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        WF.RefreshPlayer()
        if WF.Media and WF.Media.RegisterWithLSM then WF.Try("media", WF.Media.RegisterWithLSM) end
        -- One shared subscription keeps the spec fact fresh for everyone.
        Events.On("PLAYER_SPECIALIZATION_CHANGED", WF, WF.RefreshPlayer, "player")
        Events.On("PLAYER_ENTERING_WORLD", WF, WF.RefreshPlayer)
        -- Every addon is loaded now, so "is X installed?" checks are reliable.
        for _, m in ipairs(Modules.list) do
            if m.db and Modules.IsEnabled(m) then Enable(m) end
        end
        if WF.UI and WF.UI.Setup then WF.Try("interface setup", WF.UI.Setup) end
        if WF.Conflicts then WF.Try("conflict check", WF.Conflicts.Announce) end
    end
end)
