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
