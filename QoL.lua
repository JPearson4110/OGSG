do -- Gossip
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
end

do -- Bank
--[[
    OGSG Quality of Life - Warband Bank gold (module, Quality of Life)
    When the bank opens, deposit or withdraw so your bags hold a gold amount you
    choose. Only C_Bank calls are used; nothing is hooked.
]]

local _, WF = ...
local db
local mod

local function Say(msg) print("|cff0cd29fWarband Bank:|r " .. tostring(msg)) end

local DEFAULTS = {
    enabled = false,
    targetGold = 1000,
    mode = "balance",     -- "balance" | "deposit" (only move extra in) | "withdraw" (only top up)
    chat = true,
}

local COPPER_PER_GOLD = 10000
local bankOpen, bankDone = false, false
local session = 0         -- bumped on every open/close so stale retry timers do nothing

local function BankType() return Enum and Enum.BankType and Enum.BankType.Account end

local function GoldText(copper)
    local g = math.floor(copper / COPPER_PER_GOLD)
    return string.format("%s|cffffd100g|r", BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g))
end

local function BankSafe(fn, ...)
    local ok, v = pcall(fn, ...)
    if ok then return v end
    return nil
end

local TryTransfer

-- A single method call, so a retry does not build a new closure each time.
local retry = { attempt = 1, session = 0 }
local function RunRetry() TryTransfer(retry.attempt, retry.session) end
local function ScheduleRetry(attempt)
    if attempt < 6 then
        retry.attempt, retry.session = attempt + 1, session
        C_Timer.After(0.5, RunRetry)
    end
end

-- One transfer per visit. The bank's data can arrive a moment after it opens,
-- so a not-yet-ready bank is retried briefly.
function TryTransfer(attempt, forSession)
    if forSession and forSession ~= session then return end
    if not (db and mod.active and bankOpen) or bankDone then return end
    local bt, C = BankType(), _G.C_Bank
    if not (bt and C) then return end
    attempt = attempt or 1

    local target = db.targetGold * COPPER_PER_GOLD
    local money = GetMoney()
    local mode = db.mode

    if money > target and mode ~= "withdraw" then
        if not BankSafe(C.CanDepositMoney, bt) then return ScheduleRetry(attempt) end
        local amount = money - target
        bankDone = true
        C.DepositMoney(bt, amount)
        if db.chat then Say("deposited " .. GoldText(amount) .. " into the Warband Bank (keeping " .. GoldText(target) .. ").") end
    elseif money < target and mode ~= "deposit" then
        if not BankSafe(C.CanWithdrawMoney, bt) then return ScheduleRetry(attempt) end
        local banked = BankSafe(C.FetchDepositedMoney, bt) or 0
        local amount = math.min(target - money, banked)
        bankDone = true
        if amount > 0 then
            C.WithdrawMoney(bt, amount)
            if db.chat then Say("withdrew " .. GoldText(amount) .. " from the Warband Bank (target " .. GoldText(target) .. ").") end
        elseif db.chat then
            Say("the Warband Bank has no gold to withdraw.")
        end
    else
        bankDone = true
    end
end

local first = { session = 0 }
local function RunFirst() TryTransfer(1, first.session) end

local function Opened()
    bankOpen, bankDone = true, false
    session = session + 1
    first.session = session
    C_Timer.After(0.3, RunFirst)
end

local function Closed()
    bankOpen, bankDone = false, false
    session = session + 1
end

local function OnBankOpened() Opened() end
local function OnBankClosed() Closed() end

local function OnInteractionShow(_, _, interaction)
    local P = Enum and Enum.PlayerInteractionType
    if P and interaction == P.AccountBanker then Opened() end
end

local function OnInteractionHide(_, _, interaction)
    local P = Enum and Enum.PlayerInteractionType
    if P and (interaction == P.AccountBanker or interaction == P.Banker) then Closed() end
end

local function BuildPage(page)
    local sec = page:Section("Warband Bank gold", "when you open the bank")
    sec:Info("When you open the bank, gold is moved between your bags and the Warband Bank so your bags hold the amount below. Use the switch at the top of this page to turn it on.", 2)
    sec:Cols(function()
        sec:Input("Gold in bags", "The whole gold amount to keep in your bags.",
            function() return tostring(db.targetGold) end,
            function(text) db.targetGold = math.max(0, math.floor(tonumber(text) or 0)) end, 9)
        sec:Checkbox("Say in chat what was moved", nil,
            function() return db.chat end, function(v) db.chat = v end)
    end)
    sec:Segmented("Mode", nil, {
        { text = "Both ways", value = "balance", width = 110 },
        { text = "Only deposit extra", value = "deposit", width = 140 },
        { text = "Only top up", value = "withdraw", width = 110 } },
        function() return db.mode end, function(v) db.mode = v end)
end

local function Slash(m, msg)
    local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(%S*)")
    if cmd == "bank" and (arg == "on" or arg == "off") then
        WF.Modules.SetEnabled(m, arg == "on")
        Say("warband bank gold: " .. arg)
    elseif cmd == "gold" then
        local n = tonumber(arg)
        if n and n >= 0 then
            db.targetGold = math.floor(n)
            WF.UI.RefreshWindow()
            Say("keeping " .. db.targetGold .. " gold in your bags.")
        else
            Say("usage: /ogsg bank gold <amount>  (now " .. db.targetGold .. ")")
        end
    elseif cmd == "mode" and (arg == "balance" or arg == "deposit" or arg == "withdraw") then
        db.mode = arg
        WF.UI.RefreshWindow()
        Say("bank mode: " .. arg)
    else
        return false
    end
    return true
end

mod = WF.Modules.Register({
    key = "bank", name = "Warband Bank gold", group = "qol", scope = "account",
    icon = "Interface\\Icons\\INV_Misc_Coin_01",
    desc = "Keep a set amount of gold in your bags by depositing to or withdrawing from the Warband Bank.",
    enabledField = "enabled", defaults = DEFAULTS,
    requires = function()
        if not (Enum and Enum.BankType and Enum.BankType.Account) then return false, "no Warband Bank in this game" end
        if not (C_Bank and C_Bank.DepositMoney and C_Bank.WithdrawMoney) then return false, "bank API missing" end
        return true
    end,
    pages = { { key = "bank", name = "Gold", desc = "Warband Bank gold balance", build = BuildPage } },
    OnLoad = function(m)
        db = m.db
        db.targetGold = math.max(0, math.floor(tonumber(db.targetGold) or 0))
        if db.mode ~= "deposit" and db.mode ~= "withdraw" then db.mode = "balance" end
    end,
    OnEnable = function(m)
        WF.Events.On("BANKFRAME_OPENED", m, OnBankOpened)
        WF.Events.On("BANKFRAME_CLOSED", m, OnBankClosed)
        WF.Events.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", m, OnInteractionShow)
        WF.Events.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", m, OnInteractionHide)
    end,
    OnDisable = function(m) Closed() end,
    OnSlash = Slash,
})
end
