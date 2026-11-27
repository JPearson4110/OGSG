--[[
    OGSG Quality of Life - Media
    One sound and font service for every module (LibSharedMedia when present).
    Sound keys:  file:Name  (included)   kit:ID  (game)   lsm:Name  (SharedMedia)
                 custom:    (your own file, see Media\Sounds)
                 plain name = LibSharedMedia name
]]

local ADDON, WF = ...
local Media = {}
WF.Media = Media

local FOLDER = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Sounds\\"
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

Media.TEXTURES = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\"
