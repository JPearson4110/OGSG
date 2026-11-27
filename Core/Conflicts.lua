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
