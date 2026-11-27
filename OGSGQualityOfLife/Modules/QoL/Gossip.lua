--[[
    OGSG Quality of Life - Gossip exclusions (module, Ellesmere Tweaks)
    Pick NPCs that EllesmereUI's "Auto Select Single Gossip" must leave alone.

    EllesmereUI's gossip handler lives in a private frame, so an exclusion cannot
    be added to it directly. This module asks EllesmereUI to stand down (its own
    setting is left exactly as the user set it) and does the same job itself,
    honouring its saved options and the exclusion list. Disabling the module
    hands gossip back to EllesmereUI. Only plain addon tables and C_GossipInfo
    calls are used: no Blizzard function is replaced or hooked.
]]

local _, WF = ...
local issecretvalue = WF.issecret
local db
local mod

local function Say(msg) print("|cff0cd29fGossip exclusions:|r " .. tostring(msg)) end

local tookOver = false     -- EllesmereUI has stopped handling gossip itself
local originalApply        -- EllesmereUI's own function, restored when this module is turned off
local currentNpc           -- { key, name } of the NPC whose gossip is open (or was last)
local picked = {}          -- page/option pairs chosen in this conversation: each only once
local gossipCheck          -- the "skip this NPC" check box on the gossip window

-- ======================================================================================
--  CREDIT: EllesmereUI
--
--  EllesmereUIDB (its saved settings, including autoGossip) and EllesmereUI._applyAutoGossip are defined by
--  EllesmereUI's "Auto Select Single Gossip" feature. TakeOver / GiveBack below read the setting and stand in
--  for that handler while this module is on, then hand it back. The auto-select behaviour itself is EllesmereUI's.
--  
--  EllesmereUI: https://ellesmereui.com/  |  Discord: https://discord.com/invite/FtCsUSC
--  Source: https://github.com/EllesmereGaming/EllesmereUI
-- ======================================================================================
local function EUIDB()
    local d = _G.EllesmereUIDB
    return type(d) == "table" and d or nil
end

-- "Creature:12345" for the NPC (or object) in the open dialog, plus its name.
local function NpcFromGossip()
    local guid = UnitGUID and UnitGUID("npc")
    if type(guid) ~= "string" or issecretvalue(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    id = tonumber(id)
    if not id or (kind ~= "Creature" and kind ~= "GameObject" and kind ~= "Vehicle") then return nil end
    local name = UnitName and UnitName("npc")
    if type(name) ~= "string" or issecretvalue(name) then name = nil end
    return kind .. ":" .. id, name
end

local function IsExcluded(key) return key ~= nil and db.excluded[key] ~= nil end

local function SetExcluded(key, name, on)
    if not key then return end
    if on then db.excluded[key] = name or key else db.excluded[key] = nil end
    if WF.UI then WF.UI.RefreshWindow() end
end

---------------------------------------------------------------------------
-- Right-click menu: an "exclude" entry on the unit menu of an NPC (target,
-- focus, boss frames, including EllesmereUI's unit frames). Uses Blizzard's
-- sanctioned Menu.ModifyMenu hook; it only adds a checkbox, it never replaces
-- anything. The callbacks cannot be removed, so they check that the module is on.
---------------------------------------------------------------------------
local MENU_TAGS = { "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS", "MENU_UNIT_BOSS", "MENU_UNIT_NPC" }
local menuHooked = false

local function NpcFromUnit(unit)
    if type(unit) ~= "string" then return nil end
    if UnitIsPlayer and UnitIsPlayer(unit) then return nil end
    local guid = UnitGUID and UnitGUID(unit)
    if type(guid) ~= "string" or issecretvalue(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    id = tonumber(id)
    if kind ~= "Creature" or not id then return nil end
    local name = UnitName and UnitName(unit)
    if type(name) ~= "string" or issecretvalue(name) then name = nil end
    return "Creature:" .. id, name
end

local function AddMenuEntry(_, root, context)
    if not (mod and mod.active and db) then return end
    local key, name = NpcFromUnit(context and context.unit)
    if not key then return end
    root:CreateDivider()
    root:CreateCheckbox("Skip auto gossip for this NPC",
        function() return IsExcluded(key) end,
        function() SetExcluded(key, name, not IsExcluded(key)) end)
end

local function HookMenus()
    if menuHooked or not (Menu and Menu.ModifyMenu) then return end
    menuHooked = true
    for _, tag in ipairs(MENU_TAGS) do
        pcall(Menu.ModifyMenu, tag, function(...) WF.Try("gossip menu", AddMenuEntry, ...) end)
    end
end

-- Make EllesmereUI's own gossip handler stand down, leaving its setting alone.
local function TakeOver()
    if tookOver then return true end
    local E = _G.EllesmereUI
    local apply = type(E) == "table" and E._applyAutoGossip
    local e = EUIDB()
    if type(apply) ~= "function" or not e then return false end
    local was = e.autoGossip
    e.autoGossip = false          -- ask it to unregister its events ...
    local ok = pcall(apply)
    e.autoGossip = was            -- ... then put the user's setting back
    if not ok then return false end
    originalApply = apply
    E._applyAutoGossip = function() end   -- its toggle no longer re-registers it; we read the setting live
    tookOver = true
    return true
end

local function GiveBack()
    if not tookOver then return end
    tookOver = false
    local E = _G.EllesmereUI
    if type(E) == "table" and originalApply then
        E._applyAutoGossip = originalApply
        -- EllesmereUI re-registers its own handler if its setting is on
        if not pcall(originalApply) then
            WF.NeedReload("EllesmereUI's own auto gossip could not be switched back on")
        end
    end
end

local function EnsureCheck()
    if gossipCheck or not _G.GossipFrame then return end
    local cb = CreateFrame("CheckButton", nil, _G.GossipFrame, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", _G.GossipFrame, "BOTTOMLEFT", 6, 2)
    local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    fs:SetText("Don't auto-select for this NPC")
    cb:SetScript("OnClick", function(self)
        if currentNpc then SetExcluded(currentNpc.key, currentNpc.name, self:GetChecked() and true or false) end
    end)
    cb:Hide()
    gossipCheck = cb
end

local function OnGossipShow()
    EnsureCheck()
    local key, name = NpcFromGossip()
    if key then
        currentNpc = currentNpc or {}
        currentNpc.key, currentNpc.name = key, name   -- reused table
    else
        currentNpc = nil
    end

    local e = EUIDB()
    if gossipCheck then
        if key and e and e.autoGossip then
            gossipCheck:SetChecked(IsExcluded(key))
            gossipCheck:Show()
        else
            gossipCheck:Hide()
        end
    end

    if not (tookOver and e and e.autoGossip) then return end
    if e.autoGossipShiftSkip ~= false and IsShiftKeyDown() then return end
    if e.autoGossipDisableInstance ~= false and IsInInstance() then return end
    if IsExcluded(key) then return end

    local options = C_GossipInfo.GetOptions()
    if type(options) ~= "table" or #options ~= 1 then return end
    local option = options[1]
    if option.status ~= Enum.GossipOptionStatus.Available then return end   -- locked: would only fail again

    local pageKey = (C_GossipInfo.GetText() or "") .. "\0" .. tostring(option.gossipOptionID or option.name)
    if picked[pageKey] then return end   -- two single-option pages leading to each other

    -- Leave alone any NPC that has a quest to offer or hand in.
    local ignoreTrivial = e.autoGossipIgnoreTrivial
    local qt = _G._EQT_DB
    qt = qt and qt.profile and qt.profile.questTracker
    if qt and qt.enabled ~= false and qt.autoAccept and not qt.autoAcceptIgnoreTrivial then
        ignoreTrivial = false   -- the quest tracker will take trivial quests, so they count
    end
    for _, quest in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
        if not (ignoreTrivial and quest.isTrivial) then return end
    end
    local active = C_GossipInfo.GetActiveQuests() or {}
    for _, quest in ipairs(active) do
        if quest.isComplete then return end
    end

    -- Blizzard already picks a lone option on its own in this case.
    if #active == 0 and C_GossipInfo.GetNumAvailableQuests() == 0
       and option.selectOptionWhenOnlyOption then return end

    picked[pageKey] = true
    C_GossipInfo.SelectOptionByIndex(option.orderIndex)
end

local function OnGossipClosed() wipe(picked) end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
local function Sorted()
    local list = {}
    for key, name in pairs(db.excluded) do list[#list + 1] = { key = key, name = name } end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
        return a.key < b.key
    end)
    return list
end

local MAXROWS = 12

local function BuildPage(page)
    local UI = WF.UI
    local sec = page:Section("Auto gossip", "works with EllesmereUI's Auto Select Single Gossip")
    sec:Info(function()
        local e = EUIDB()
        if not e then return "|cffff5050EllesmereUI was not found.|r Exclusions only apply to its Auto Select Single Gossip." end
        if not tookOver then return "|cffff8c00Could not take over EllesmereUI's gossip handler.|r Exclusions are not active." end
        if e.autoGossip then return "EllesmereUI Auto Select Single Gossip is |cff40ff40ON|r. Excluded NPCs are left alone." end
        return "|cffff5050OFF|r in EllesmereUI. Turn \"Auto Select Single Gossip\" on in EllesmereUI's options."
    end, 1)
    sec:Info("Right-click an NPC's unit frame (target, focus or boss) and tick \"Skip auto gossip for this NPC\". You can also tick the box under the dialog while it is open, or use /ogsg gossip then.", 2)

    sec = page:Section("Excluded NPCs")
    sec:Custom(MAXROWS * 26 + 40, function(row)
        local rows = {}
        local none = row:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        none:SetPoint("TOPLEFT", 16, -12)
        none:SetText("No NPCs excluded.")
        local more = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        more:SetPoint("BOTTOMLEFT", 16, 10)
        for i = 1, MAXROWS do
            local r = CreateFrame("Frame", nil, row)
            r:SetHeight(24)
            r:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -8 - (i - 1) * 26)
            r:SetPoint("TOPRIGHT", row, "TOPRIGHT", -16, -8 - (i - 1) * 26)
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.text:SetPoint("LEFT", 0, 0)
            r.btn = UI.Button(r, "Remove", 70, 20)
            r.btn:SetPoint("RIGHT", 0, 0)
            r.btn:SetScript("OnClick", function()
                local key, name = r.key, r.text:GetText() or "this NPC"
                if not key then return end
                UI.Confirm("|cffffd100Remove from the exclusion list?|r\n\n" .. name
                    .. "\n\nAuto gossip will act on this NPC again.", function()
                    SetExcluded(key, nil, false)
                end, "Remove")
            end)
            r:Hide()
            rows[i] = r
        end
        row.Refresh = function()
            if not db then return end
            local list = Sorted()
            for i = 1, MAXROWS do
                local r, e = rows[i], list[i]
                if e then
                    r.key = e.key
                    r.text:SetText(tostring(e.name) .. "  |cff909090(" .. e.key .. ")|r")
                    r:Show()
                else
                    r.key = nil; r:Hide()
                end
            end
            none:SetShown(#list == 0)
            more:SetText(#list > MAXROWS and ("+" .. (#list - MAXROWS) .. " more (remove some to see them)") or "")
        end
    end)
end

local function Slash(m, msg)
    local arg = (msg or ""):lower():match("^(%S*)")
    if arg == "list" then
        local list = Sorted()
        if #list == 0 then Say("no NPCs excluded.") end
        for _, v in ipairs(list) do Say(tostring(v.name) .. " (" .. v.key .. ")") end
    elseif currentNpc then
        local on = not IsExcluded(currentNpc.key)
        SetExcluded(currentNpc.key, currentNpc.name, on)
        if gossipCheck then gossipCheck:SetChecked(on) end
        Say((currentNpc.name or currentNpc.key) .. ": " .. (on and "excluded from auto gossip" or "auto gossip allowed again"))
    else
        Say("open an NPC's dialog first, then use /ogsg gossip.")
    end
    return true
end

mod = WF.Modules.Register({
    key = "gossip", name = "Gossip exclusions", group = "ellesmere", scope = "account",
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    desc = "Choose NPCs that EllesmereUI's Auto Select Single Gossip must leave alone.",
    defaults = { excluded = {} },
    requires = function()
        if not (C_GossipInfo and C_GossipInfo.GetOptions) then return false, "gossip API missing" end
        if not (type(_G.EllesmereUI) == "table" and _G.EllesmereUIDB) then return false, "needs EllesmereUI" end
        return true
    end,
    pages = { { key = "gossip", name = "Exclusions", desc = "NPCs left alone by auto gossip", build = BuildPage } },
    OnLoad = function(m)
        db = m.db
        if type(db.excluded) ~= "table" then db.excluded = {} end
        HookMenus()
    end,
    OnEnable = function(m)
        TakeOver()   -- every addon is loaded by now, so EllesmereUI's handler exists
        WF.Events.On("GOSSIP_SHOW", m, OnGossipShow)
        WF.Events.On("GOSSIP_CLOSED", m, OnGossipClosed)
    end,
    OnDisable = function(m)
        if gossipCheck then gossipCheck:Hide() end
        GiveBack()
        wipe(picked)
    end,
    OnSlash = Slash,
})
