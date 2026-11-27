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
