do -- Core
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
end

do -- Media
--[[
    OGSG Quality of Life - Media
    One sound and font service for every module (LibSharedMedia when present).
    Sound keys:  file:Name  (included)   kit:ID  (game)   lsm:Name  (SharedMedia)
                 custom:    (your own file, see the Media folder)
                 plain name = LibSharedMedia name
]]

local ADDON, WF = ...
local Media = {}
WF.Media = Media

local FOLDER = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
Media.CHANNELS = { "Master", "SFX", "Dialog", "Ambience" }

-- ======================================================================================
--  CREDIT: LibSharedMedia-3.0
--
--  Sounds, fonts and bar textures from LibSharedMedia-3.0 are listed through its public API (List / Fetch /
--  Register). https://www.curseforge.com/wow/addons/libsharedmedia-3-0
-- ======================================================================================
local function LSM()
    return _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true) or nil
end
Media.LSM = LSM

local GAME = {
    { key = "kit:8959",  name = "Raid Warning" },
    { key = "kit:8960",  name = "Ready Check" },
    { key = "kit:12889", name = "Alarm Clock" },
    { key = "kit:3175",  name = "Map Ping" },
}
local INCLUDED = {
    { key = "file:VoidBell",   name = "Void Bell" },
    { key = "file:TriplePing", name = "Triple Ping" },
}

-- Every named game sound (the SOUNDKIT table the client provides), built once on first use.
local kitList, kitNames
local function Humanize(n)
    n = n:gsub("^IG_", ""):gsub("_", " "):lower()
    return (n:gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end))
end
local function GameKits()
    if kitList then return kitList end
    kitList, kitNames = {}, {}
    local t = _G.SOUNDKIT
    if type(t) ~= "table" then return kitList end
    local names = {}
    for name, id in pairs(t) do
        if type(name) == "string" and type(id) == "number" then names[#names + 1] = name end
    end
    table.sort(names)
    local seen = {}
    for _, name in ipairs(names) do
        local id = t[name]
        if not seen[id] then
            seen[id] = true
            kitList[#kitList + 1] = { key = "kit:" .. id, name = Humanize(name) }
            kitNames[id] = Humanize(name)
        end
    end
    table.sort(kitList, function(a, b) return a.name < b.name end)
    return kitList
end

function Media.Normalize(key)
    if type(key) ~= "string" then return "None" end
    if key == "None" or key:find(":", 1, true) then return key end
    return "lsm:" .. key
end

-- items for the list picker: headers + { text, value }
function Media.SoundItems(customFile)
    local items = { { text = "None", value = "None" }, { header = true, text = "Included" } }
    for _, e in ipairs(INCLUDED) do items[#items + 1] = { text = e.name, value = e.key } end
    if customFile and customFile ~= "" then
        items[#items + 1] = { text = customFile .. "  (your file)", value = "custom:" }
    end
    local lib = LSM()
    if lib then
        items[#items + 1] = { header = true, text = "SharedMedia" }
        for _, name in ipairs(lib:List("sound")) do
            if name ~= "None" then items[#items + 1] = { text = name, value = "lsm:" .. name } end
        end
    end
    return items
end

-- Blizzard (game) sounds are not listed. They are found by typing a name or an ID:
-- returns a list of list items, or nil.
function Media.SoundSearch(q)
    q = strtrim(q or "")
    if q == "" then return nil end
    local id = tonumber(q)
    if id then
        if id > 0 and id < 1000000 then
            return { { text = "Use game sound ID " .. id, value = "kit:" .. id } }
        end
        return nil
    end
    if #q < 3 then return nil end
    local want = q:lower():gsub("[%s_]+", " ")
    local out = { { header = true, text = "Game sounds matching \"" .. q .. "\"" } }
    for _, e in ipairs(GameKits()) do
        if e.name:lower():find(want, 1, true) then
            out[#out + 1] = { text = e.name .. "   |cff808080" .. e.key:gsub("^kit:", "") .. "|r", value = e.key }
            if #out > 25 then break end
        end
    end
    return #out > 1 and out or nil
end

function Media.SoundName(key)
    key = Media.Normalize(key)
    if key == "None" then return "None" end
    for _, e in ipairs(INCLUDED) do if e.key == key then return e.name end end
    for _, e in ipairs(GAME) do if e.key == key then return e.name end end
    local kind, value = key:match("^(%a+):(.*)$")
    if kind == "lsm" then return value end
    if kind == "custom" then return "Your file" end
    if kind == "kit" then
        GameKits()
        local n = kitNames and kitNames[tonumber(value)]
        if n then return n end
        return "Game sound " .. tostring(value)
    end
    return key
end

local function PathFor(key, customFile)
    local kind, value = key:match("^(%a+):(.*)$")
    if kind == "file" then return FOLDER .. value .. ".ogg" end
    if kind == "custom" then
        if not customFile or customFile == "" then return nil end
        if customFile:lower():match("^interface[\\/]") then return customFile end
        return FOLDER .. customFile
    end
    if kind == "lsm" then
        local lib = LSM()
        return lib and lib:Fetch("sound", value, true)
    end
end

-- Returns true if the client accepted the sound.
function Media.Play(key, channel, customFile)
    key = Media.Normalize(key)
    if key == "None" then return false end
    channel = channel or "Master"
    local kit = tonumber(key:match("^kit:(%d+)$"))
    local ok, willPlay
    if kit then
        ok, willPlay = pcall(PlaySound, kit, channel)
    else
        local path = PathFor(key, customFile)
        if not path then return false end
        ok, willPlay = pcall(PlaySoundFile, path, channel)
    end
    return ok and willPlay and true or false
end

-- Fonts that ship with the game, always offered (with or without LibSharedMedia).
-- Game font globals are added when they exist, so a localised client still lists
-- the font it actually uses.
local BUILTIN_FONTS = {
    { "Friz Quadrata TT", "Fonts\\FRIZQT__.TTF" },
    { "Arial Narrow",     "Fonts\\ARIALN.TTF" },
    { "Morpheus",         "Fonts\\MORPHEUS.TTF" },
    { "Skurri",           "Fonts\\SKURRI.TTF" },
    { "2002",             "Fonts\\2002.TTF" },
    { "2002 Bold",        "Fonts\\2002B.TTF" },
    { "Nimrod MT",        "Fonts\\NIM_____.ttf" },
}
local GAME_FONT_GLOBALS = {
    { "Game Default Font", "STANDARD_TEXT_FONT" },
    { "Damage Font",       "DAMAGE_TEXT_FONT" },
    { "Unit Name Font",    "UNIT_NAME_FONT" },
}

local fontPaths   -- [name] = path, rebuilt on every FontList call

function Media.FontList()
    local paths, list, seen = {}, {}, {}
    local function Add(name, path)
        if type(name) == "string" and name ~= "" and not seen[name] then
            seen[name] = true
            list[#list + 1] = name
            paths[name] = path
        end
    end
    for _, f in ipairs(BUILTIN_FONTS) do Add(f[1], f[2]) end
    for _, g in ipairs(GAME_FONT_GLOBALS) do
        local p = _G[g[2]]
        if type(p) == "string" and p ~= "" then Add(g[1], p) end
    end
    local lib = LSM()
    if lib then
        for _, name in ipairs(lib:List("font")) do Add(name, nil) end   -- path comes from LibSharedMedia
    end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    fontPaths = paths
    return list
end

function Media.ResolveFont(name)
    local lib = LSM()
    if lib and name then
        local path = lib:Fetch("font", name, true)
        if path then return path end
    end
    if name then
        if not fontPaths then Media.FontList() end
        if fontPaths[name] then return fontPaths[name] end
    end
    return STANDARD_TEXT_FONT
end

-- Bar textures: "Solid" (a flat colour), two game textures, and every LibSharedMedia
-- "statusbar" texture (ElvUI, EllesmereUI, SharedMedia packs ...).
local BUILTIN_BARS = {
    { "Blizzard",          "Interface\\TargetingFrame\\UI-StatusBar" },
    { "Blizzard Raid Bar", "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
}

function Media.StatusbarList()
    local list, seen = { "Solid" }, { Solid = true }
    local function Add(n) if type(n) == "string" and n ~= "" and not seen[n] then seen[n] = true; list[#list + 1] = n end end
    for _, b in ipairs(BUILTIN_BARS) do Add(b[1]) end
    local lib = LSM()
    if lib then for _, n in ipairs(lib:List("statusbar")) do Add(n) end end
    table.sort(list, function(a, b)
        if a == "Solid" then return b ~= "Solid" end
        if b == "Solid" then return false end
        return a:lower() < b:lower()
    end)
    return list
end

-- nil = flat colour
function Media.ResolveStatusbar(name)
    if not name or name == "" or name == "Solid" then return nil end
    local lib = LSM()
    if lib then
        local p = lib:Fetch("statusbar", name, true)
        if p then return p end
    end
    for _, b in ipairs(BUILTIN_BARS) do if b[1] == name then return b[2] end end
    return nil
end

-- Offer the sounds shipped with this addon to every other addon that uses SharedMedia.
function Media.RegisterWithLSM()
    local lib = LSM()
    if not lib or Media.registered then return end
    Media.registered = true
    for _, e in ipairs(INCLUDED) do
        local file = e.key:match("^file:(.*)$")
        if file then pcall(lib.Register, lib, "sound", "OGSG " .. e.name, FOLDER .. file .. ".ogg") end
    end
end

Media.TEXTURES = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
end

do -- CDM
--[[
    OGSG Quality of Life - Cooldown Manager access (shared, strictly read-only)
    Blizzard's Cooldown Manager is read by several modules. They all go through
    this file, which never hooks, overrides or writes anything on those frames
    (that is what causes taint) and reuses its tables instead of allocating new
    ones on every pass.
]]

local _, WF = ...
local CDM = {}
WF.CDM = CDM
local Plain = WF.Plain

CDM.VIEWERS = {
    essential = "EssentialCooldownViewer",
    utility   = "UtilityCooldownViewer",
    buffIcon  = "BuffIconCooldownViewer",
    buffBar   = "BuffBarCooldownViewer",
}

function CDM.Available()
    return _G.C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo
        and _G.Enum and Enum.CooldownViewerCategory and true or false
end

local function Walk(pool, fn, arg)
    for frame in pool:EnumerateActive() do
        local id = Plain(frame.cooldownID, "number")
        if id then fn(frame, id, arg) end
    end
end

-- Calls fn(frame, cooldownID, arg) for each active item of a viewer.
-- No closure is created, so calling this every tick produces no garbage.
function CDM.Each(viewerName, fn, arg)
    local viewer = _G[viewerName]
    local pool = viewer and viewer.itemFramePool
    if pool then pcall(Walk, pool, fn, arg) end
end

function CDM.Info(cooldownID)
    local ok, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
    if ok and not WF.issecret(info) and type(info) == "table" then return info end
end

function CDM.DisplaySpell(info)
    local linked = info.linkedSpellIDs
    return Plain(info.overrideTooltipSpellID, "number")
        or Plain(info.overrideSpellID, "number")
        or Plain(info.spellID, "number")
        or (type(linked) == "table" and Plain(linked[1], "number"))
        or 0
end

function CDM.CategoryIDs(category)
    if not (C_CooldownViewer and category) then return {} end
    -- false: only what this character has learned.
    local ok, ids = pcall(C_CooldownViewer.GetCooldownViewerCategorySet, category, false)
    if ok and type(ids) == "table" and not WF.issecret(ids) then return ids end
    return {}
end
end

do -- Conflicts
--[[
    OGSG Quality of Life - Conflicts
    Looks at the addons that are loaded and reports the ones that overlap with a
    module. Two kinds of finding:
      duplicate - another addon with the same job as one of these modules is loaded, so it
                  would run twice (two alerts, two sounds, two glows). Certain.
      overlap   - another addon that probably does something similar, found by name.
                  A hint only; it may be harmless.
    Nothing here changes any setting. It runs once and the result is cached.
]]

local _, WF = ...
local Conflicts = {}
WF.Conflicts = Conflicts

-- Separate addons that do the same job as one of this addon's modules.
local DUPLICATES = {
    { addon = "NoTargetAlert",              modules = { "nta" },
      why = "does the same no-target message and range warning, so you would get every alert and sound twice" },
    { addon = "ResourceGlow",               modules = { "rglow" },
      why = "does the same job for the resource bars, so both would drive the same bars" },
    { addon = "EllesmereUI_CDMResourceDim", modules = { "cdmres" },
      why = "fades the same Cooldown Manager icons, so the two fight over their opacity" },
    { addon = "EllesmereUI_QoLPlus",        modules = { "gossip", "bank" },
      why = "has the same gossip exclusions and Warband Bank gold feature, so both would act on every NPC and bank visit" },
}

-- Name fragments (lower case) of other addons that tend to overlap with a module.
-- An addon is listed only when it is loaded and its folder name or title contains one.
local OVERLAPS = {
    { modules = { "nta" }, fragments = { "rangedisplay", "rangecheck", "rangey", "rangebar", "targetrange", "notarget", "targetalert" },
      why = "also shows target range or a no-target warning. Two range readouts or two warning sounds can be confusing; keep only one" },
    { modules = { "gossip" }, fragments = { "immersion", "dialogueui", "gossip", "autoquest", "autoturnin" },
      why = "changes or automates NPC dialogs. A replacement dialog can hide the \"don't auto-select\" box, and two automations can pick different options" },
    { modules = { "cdmres", "rglow" }, fragments = { "cooldownmanager", "cdmtweak", "cdmcentered", "bettercooldown", "cooldowngroups" },
      skipPrefix = { "EllesmereUI", "OGSGQualityOfLife" },
      why = "also restyles or moves Cooldown Manager icons. Icon opacity, glows and visibility can be overwritten by whichever addon runs last" },
    { modules = { "bank" }, fragments = { "warbandbank", "autobank", "bankgold", "goldkeeper", "goldbalance" },
      why = "also moves gold in and out of the bank. Two addons doing this can undo each other" },
}

local function LowerHas(text, frag)
    return text and text:lower():find(frag, 1, true) ~= nil
end

local function ModuleNames(keys)
    local out = {}
    for _, k in ipairs(keys) do
        local m = WF.Modules.Get(k)
        out[#out + 1] = m and m.name or k
    end
    return table.concat(out, ", ")
end

local function Loaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, v = pcall(C_AddOns.IsAddOnLoaded, name)
        return ok and v and true or false
    end
    return false
end

-- Returns { {kind, addon, modules="Name, Name", why} ... }. Cached.
function Conflicts.Scan(force)
    if Conflicts.result and not force then return Conflicts.result end
    local out = {}

    for _, d in ipairs(DUPLICATES) do
        if Loaded(d.addon) then
            out[#out + 1] = { kind = "duplicate", addon = d.addon, modules = ModuleNames(d.modules), why = d.why }
        end
    end

    if C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetAddOnInfo then
        local seen, isDup = {}, {}
        for _, d in ipairs(DUPLICATES) do isDup[d.addon] = true end
        for i = 1, C_AddOns.GetNumAddOns() do
            local ok, name, title = pcall(C_AddOns.GetAddOnInfo, i)
            if ok and type(name) == "string" and Loaded(name) and name ~= "OGSGQualityOfLife" and not isDup[name] then
                title = type(title) == "string" and title or name
                for _, o in ipairs(OVERLAPS) do
                    local skip = false
                    for _, p in ipairs(o.skipPrefix or {}) do
                        if name:sub(1, #p) == p then skip = true end
                    end
                    if not skip then
                        for _, f in ipairs(o.fragments) do
                            if LowerHas(name, f) or LowerHas(title, f) then
                                local key = name .. "|" .. o.modules[1]
                                if not seen[key] then
                                    seen[key] = true
                                    out[#out + 1] = { kind = "overlap", addon = name, title = title,
                                        modules = ModuleNames(o.modules), why = o.why }
                                end
                                break
                            end
                        end
                    end
                end
            end
        end
    end
    Conflicts.result = out
    return out
end

local function Plain(c)
    local label = c.title and c.title ~= c.addon and (c.title .. " (" .. c.addon .. ")") or c.addon
    if c.kind == "duplicate" then
        return string.format("%s is loaded and %s. Disable one of the two.", label, c.why)
    end
    return string.format("%s may overlap with %s: it %s.", label, c.modules, c.why)
end
Conflicts.Describe = Plain

-- Runs at every login and reload. Everything found is listed in chat and in one
-- popup, a few seconds in so the chat window is ready and the player sees it.
local function Show(list)
    WF.Print(#list .. (#list == 1 and " addon conflict was" or " addon conflicts were")
        .. " found. Duplicates will run twice; type /ogsg conflicts to see this list again.")
    for _, c in ipairs(list) do
        print("  " .. (c.kind == "duplicate" and "|cffff6040Duplicate|r  " or "|cffffd100Possible overlap|r  ") .. Plain(c))
    end
    if not (WF.UI and WF.UI.Confirm) then return end
    local lines = { "|cffffd100OGSG Quality of Life|r\n\nOther addons overlap with this one:\n" }
    for i, c in ipairs(list) do
        if i > 5 then lines[#lines + 1] = "\n+" .. (#list - 5) .. " more"; break end
        local label = (c.kind == "duplicate") and "|cffff6040Duplicate:|r " or "|cffffd100Possible overlap:|r "
        lines[#lines + 1] = "\n" .. label .. (c.title or c.addon)
    end
    lines[#lines + 1] = "\n\nDisable duplicates to avoid double alerts, sounds and glows."
    WF.UI.Confirm(table.concat(lines), function() WF.UI.Open("overview") end, "Show details", "Close")
end

function Conflicts.Announce()
    local list = Conflicts.Scan(true)
    if #list == 0 then return end
    if C_Timer and C_Timer.After then
        C_Timer.After(4, function() Show(list) end)
    else
        Show(list)
    end
end

function Conflicts.Print()
    local list = Conflicts.Scan(true)
    WF.Print("addon compatibility")
    if #list == 0 then print("  No overlapping addons found.") return end
    for _, c in ipairs(list) do
        print("  " .. (c.kind == "duplicate" and "|cffff6040Duplicate|r  " or "|cffffd100Possible overlap|r  ") .. Plain(c))
    end
end
end
