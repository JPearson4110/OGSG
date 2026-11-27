--[[
    OGSG Quality of Life - Window
    One settings window: a sidebar grouped by theme (Combat, Ellesmere
    Tweaks, Quality of Life) and a content area per module. Modules that cannot
    run in this game are shown greyed out with the reason and cannot be selected.
    Pages are built the first time they are opened, never at login.
]]

local _, WF = ...
local UI = WF.UI
local C = UI.colors
local Modules = WF.Modules

local SIDE_W = 196

-- The window fits the screen: as large as is useful (up to 1100 x 780), smaller on small
-- screens or at a large window scale, never below what the pages need.
local function WindowSize()
    local scale = (WF.acct and WF.acct.ui and WF.acct.ui.scale) or 1
    local aw = (tonumber(UIParent:GetWidth()) or 1920) / scale
    local ah = (tonumber(UIParent:GetHeight()) or 1080) / scale
    local w = math.max(780, math.min(1100, math.floor(aw * 0.82)))
    local h = math.max(520, math.min(780, math.floor(ah * 0.86)))
    return w, h
end

local window, sidebar, header, tabsHost
local lastW, lastH
local rows = {}                -- sidebar rows by key
local current                 -- { key, pageKey }
local overview

---------------------------------------------------------------------------
-- Overview page (module switches, interface options, about)
---------------------------------------------------------------------------
local function ScopeName(m) return Modules.Scope(m) == "char" and "This character" or "Account-wide" end

local function StatusText(m)
    local ok, reason = Modules.Available(m)
    if not ok then return "|cffff8040Unavailable|r  " .. (reason or "") end
    return Modules.IsEnabled(m) and "|cff33ff66Active|r" or "|cff9a9a9aOff|r"
end

-- Confirmation shown inside this window (a dimmed overlay with the question), so the
-- warning is where you are looking. With the window closed it covers the screen instead.
-- It is this addon's own frame; no game popup is used.
local dialog
local function Confirm(text, onAccept, acceptLabel, cancelLabel)
    local host = (window and window:IsShown()) and window or UIParent
    if not dialog then
        dialog = CreateFrame("Button", "OGSGQualityOfLifeConfirm", host)
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:EnableMouse(true)
        dialog.dim = dialog:CreateTexture(nil, "BACKGROUND")
        dialog.dim:SetAllPoints()
        dialog.dim:SetColorTexture(0, 0, 0, 0.6)
        dialog.box = UI.FlatFrame(dialog, C.card, C.edgeHi)
        dialog.box:SetWidth(440)
        dialog.box:SetPoint("CENTER", dialog, "CENTER", 0, 20)
        dialog.box:EnableMouse(true)          -- clicks on the box itself do not dismiss it
        dialog.text = dialog.box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        dialog.text:SetPoint("TOPLEFT", 22, -20)
        dialog.text:SetPoint("TOPRIGHT", -22, -20)
        dialog.text:SetJustifyH("LEFT")
        dialog.text:SetJustifyV("TOP")
        dialog.ok = UI.Button(dialog.box, "", 120, 26)
        dialog.ok:SetPoint("BOTTOMRIGHT", dialog.box, "BOTTOMRIGHT", -20, 16)
        dialog.cancel = UI.Button(dialog.box, "", 100, 26)
        dialog.cancel:SetPoint("RIGHT", dialog.ok, "LEFT", -8, 0)
        dialog.cancel:SetScript("OnClick", function() dialog:Hide() end)
        dialog:SetScript("OnClick", function() dialog:Hide() end)   -- click outside = cancel
        dialog:Hide()
    end
    dialog:SetParent(host)
    dialog:ClearAllPoints()
    dialog:SetAllPoints(host)
    dialog.ok:SetText(acceptLabel or (YES or "Yes"))
    dialog.cancel:SetText(cancelLabel or "Cancel")
    dialog.ok:SetScript("OnClick", function() dialog:Hide(); onAccept() end)
    dialog.text:SetText(text)
    local h = tonumber(dialog.text:GetStringHeight()) or 60
    dialog.box:SetHeight(math.max(120, h + 84))
    dialog:Show()
    dialog:Raise()
end
UI.Confirm = Confirm

function UI.RequestScope(m, scope)
    if Modules.Scope(m) == scope then return end
    if scope == "account" then
        Confirm("|cffffd100" .. m.name .. "|r\n\nUse the ACCOUNT-WIDE settings for this character?\n\n"
            .. "This character's own settings stay saved but will not be used. "
            .. "Changes you make from now on apply to every character that uses account-wide settings.",
            function() Modules.SetScope(m, "account") end)
    else
        Modules.SetScope(m, "char")
    end
end

local EUI_FALLBACK_ICON = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend"

local function LinkRow(sec, label, url)
    sec:Custom(28, function(row)
        local l = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        l:SetPoint("LEFT", 16, 0)
        l:SetText(label)
        local eb = UI.EditBox(row, 340, 22)
        eb:SetPoint("LEFT", row, "LEFT", UI.LABEL_W, 0)
        eb:SetText(url)
        eb:SetCursorPosition(0)
        -- Read-only: any edit snaps back; a click selects it all, ready for Ctrl+C.
        eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(url); self:HighlightText() end end)
        eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        local hint = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("LEFT", eb, "RIGHT", 10, 0)
        hint:SetText("click, then Ctrl+C to copy")
    end)
end

local function BuildOverview(page)
    local sec = page:Section("With thanks to EllesmereUI", "the Ellesmere Tweaks are built on its work")
    sec:Custom(86, function(row)
        local frame = UI.FlatFrame(row, { 0, 0, 0, 0 }, C.edgeHi)
        frame:SetSize(52, 52)
        frame:SetPoint("TOPLEFT", row, "TOPLEFT", 18, -12)
        local icon = frame:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 2, -2); icon:SetPoint("BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local tex
        if C_AddOns and C_AddOns.GetAddOnMetadata then
            local ok, v = pcall(C_AddOns.GetAddOnMetadata, "EllesmereUI", "IconTexture")
            if ok and type(v) == "string" and v ~= "" then tex = v end
        end
        icon:SetTexture(tex or EUI_FALLBACK_ICON)
        local t = row:CreateFontString(nil, "OVERLAY")
        UI.HeadingFont(t, 17)
        t:SetPoint("TOPLEFT", frame, "TOPRIGHT", 14, -2)
        t:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        t:SetText("Thank you, EllesmereUI")
        local d = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -6)
        d:SetPoint("RIGHT", row, "RIGHT", -18, 0)
        d:SetJustifyH("LEFT")
        d:SetJustifyV("TOP")
        d:SetText("The Ellesmere Tweaks in this addon are personal tweaks. They could not have been made without EllesmereUI and the hard work behind it. If you enjoy them, please support EllesmereUI.")
    end)

    sec:Buttons({
        { text = "Credits and links", width = 170, tip = "Opens the Commands & credits page.",
          fn = function() UI.Open("about") end },
    })

    sec = page:Section("Modules", "turn parts of the addon on or off")
    sec:Info("Every module is separate: a module that is off registers no events and uses no CPU. "
        .. "Modules this game cannot support are shown as unavailable.", 2)
    for _, group in ipairs(WF.GROUPS) do
        local any
        for _, m in ipairs(Modules.list) do if m.group == group.key then any = true end end
        if any then
            sec:Custom(26, function(row)
                local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                fs:SetPoint("LEFT", 16, -4)
                fs:SetText(group.name)
                fs:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
            end)
            for _, m in ipairs(Modules.list) do
                if m.group == group.key then
                    sec:Custom(30, function(row)
                        local cb = UI.Check(row, 16)
                        cb:SetPoint("LEFT", row, "LEFT", 24, 0)
                        local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                        name:SetPoint("LEFT", cb, "RIGHT", 8, 0)
                        name:SetText(m.name)
                        local status = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                        status:SetPoint("RIGHT", row, "RIGHT", -16, 0)
                        status:SetJustifyH("RIGHT")
                        local open = UI.Button(row, "Open", 52, 20)
                        open:SetPoint("RIGHT", status, "LEFT", -12, 0)
                        local scope = UI.Button(row, "", 104, 20)
                        scope:SetPoint("RIGHT", open, "LEFT", -8, 0)
                        scope:SetScript("OnClick", function()
                            UI.RequestScope(m, Modules.Scope(m) == "char" and "account" or "char")
                        end)
                        UI.Tip(scope, "Settings scope for " .. m.name,
                            "Account-wide: every character shares this module's settings and on/off state.\nThis character: only this character uses them.")
                        open:SetScript("OnClick", function() UI.Open(m.key) end)
                        cb:SetScript("OnClick", function(self)
                            Modules.SetEnabled(m, self:GetChecked() and true or false)
                        end)
                        row.Refresh = function()
                            local ok = Modules.Available(m)
                            cb:SetChecked(ok and Modules.IsEnabled(m))
                            cb:SetEnabled(ok)
                            open:SetEnabled(ok)
                            scope:SetEnabled(ok)
                            scope:SetText(ScopeName(m))
                            name:SetTextColor(ok and 1 or 0.5, ok and 1 or 0.5, ok and 1 or 0.5)
                            status:SetText(StatusText(m))
                        end
                    end)
                end
            end
        end
    end

    sec = page:Section("Compatibility", "other addons that overlap with this one")
    local found = WF.Conflicts and WF.Conflicts.Scan() or {}
    if #found == 0 then
        sec:Info("No overlapping addons found. Only loaded addons are checked, and only by name.", 1)
    else
        for _, c in ipairs(found) do
            local tag = c.kind == "duplicate" and "|cffff6040Duplicate|r  " or "|cffffd100Possible overlap|r  "
            sec:Info(tag .. WF.Conflicts.Describe(c), 3)
        end
        sec:Info("A duplicate is certain. A possible overlap is found by name only and may be harmless.", 1)
    end

    sec = page:Section("Interface")
    sec:Cols(function()
        sec:Slider("Window scale", "Size of this window. The window also shrinks to fit your screen at larger scales.", 0.7, 1.4, 0.05,
            function() return WF.acct.ui.scale end,
            function(v) WF.acct.ui.scale = v; if window then window:SetScale(v); UI.ApplySize() end end)
        sec:Checkbox("Show the minimap button", "A button on the minimap that opens this window. Drag it to move it around the minimap.",
            function() return not WF.acct.ui.minimap.hide end,
            function(v) WF.acct.ui.minimap.hide = not v; UI.UpdateMinimap() end)
    end)
    sec:Checkbox("Close this window when I click outside it",
        "Clicking empty screen closes the window. Turn off to keep it open while you play.",
        function() return WF.acct.ui.closeOutside ~= false end,
        function(v)
            WF.acct.ui.closeOutside = v and true or false
            if UI.catcher and window and window:IsShown() then UI.catcher:SetShown(v and true or false) end
        end)
    sec:Buttons({
        { text = "Print diagnostics", width = 170,
          tip = "Prints what every active module sees to chat. Useful when something does not trigger.",
          fn = function() UI.Debug() end },
    })

end

---------------------------------------------------------------------------
-- Commands and credits page
---------------------------------------------------------------------------
local COMMANDS = {
    { "/ogsg",                         "Opens this window." },
    { "/ogsg <module>",                "Opens a module: nta, rglow, cdmres, gossip, bank." },
    { "/ogsg <module> <command>",      "Runs a module command, for example /ogsg cdmres scope all." },
    { "/ogsg nta move",                "Unlocks the targeting message and range bar so you can place them." },
    { "/ogsg nta alert | range | world | sound | toggle | reset | debug", "Turns the targeting alert or range bar on or off, and other No Target Alert commands." },
    { "/ogsg debug",                   "Prints what every active module sees to chat." },
    { "/ogsg conflicts",               "Lists other addons that overlap with this one." },
}

local CREDITS = {
    { "LibSharedMedia-3.0", "Sounds, fonts and bar textures are listed from it when it is installed." },
    { "LibRangeCheck-3.0",  "The item range list and the optional fallback follow its approach." },
    { "LibDBIcon-1.0",      "The minimap button follows its standard layout (no library code included)." },
    { "ElvUI",              "Frame names it provides are offered for snapping and size matching." },
}

local function TwoColumn(sec, left, right, leftColour)
    sec:Custom(24, function(row)
        local a = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        a:SetPoint("LEFT", 16, 0)
        a:SetWidth(UI.LABEL_W + 70)
        a:SetJustifyH("LEFT")
        a:SetWordWrap(false)
        a:SetText(left)
        if leftColour then a:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
        local b = row:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        b:SetPoint("LEFT", a, "RIGHT", 12, 0)
        b:SetPoint("RIGHT", row, "RIGHT", -16, 0)
        b:SetJustifyH("LEFT")
        b:SetWordWrap(false)
        b:SetText(right)
    end)
end

local function BuildAbout(page)
    local sec = page:Section("Commands", "one slash command: /ogsg")
    for _, c in ipairs(COMMANDS) do TwoColumn(sec, c[1], c[2], true) end

    sec = page:Section("Credits", "OGSG Quality of Life is an original addon")
    sec:Info("Work it builds on or reads from is credited here. Nothing below is bundled except where stated.", 1)

    sec = page:Section("With thanks to EllesmereUI", "the Ellesmere Tweaks could not exist without it")
    sec:Info("The Ellesmere Tweaks are personal tweaks. They could not have been made without EllesmereUI and the hard work behind it. If you enjoy them, please support EllesmereUI.", 2)
    LinkRow(sec, "Website", WF.LINKS.ellesmereSite)
    LinkRow(sec, "Discord", WF.LINKS.ellesmereDiscord)
    LinkRow(sec, "Source", WF.LINKS.ellesmereSource)
    LinkRow(sec, "CurseForge", WF.LINKS.ellesmereCurse)

    sec = page:Section("Libraries and techniques")
    for _, c in ipairs(CREDITS) do TwoColumn(sec, c[1], c[2], false) end
end

---------------------------------------------------------------------------
-- Sidebar
---------------------------------------------------------------------------
local function MakeRow(parent, key, label, indent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(24)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 0.82, 0, 0.12)
    b.sel = b:CreateTexture(nil, "BACKGROUND")
    b.sel:SetAllPoints()
    b.sel:SetColorTexture(1, 0.82, 0, 0.22)
    b.sel:Hide()
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(3)
    b.bar:SetColorTexture(1, 0.82, 0, 1)
    b.bar:Hide()
    b.fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.fs:SetPoint("LEFT", b, "LEFT", indent or 12, 0)
    b.fs:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.fs:SetJustifyH("LEFT")
    b.fs:SetText(label)
    b.key = key
    return b
end

local function BuildSidebar()
    sidebar = CreateFrame("Frame", nil, window)
    sidebar:SetPoint("TOPLEFT", 22, -58)
    sidebar:SetPoint("BOTTOMLEFT", 22, 24)
    sidebar:SetWidth(SIDE_W)

    local div = window:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 6, 0)
    div:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMRIGHT", 6, 0)
    div:SetWidth(1)
    div:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.8)

    local y = 0
    local function Place(b, gap)
        b:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 4, -y)
        b:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -4, -y)
        y = y + 24 + (gap or 0)
    end

    local find = UI.Button(sidebar, "Search all settings", 100, 24)
    find:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 4, 0)
    find:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -4, 0)
    find:SetScript("OnClick", function() UI.SearchSettings() end)
    UI.Tip(find, "Search all settings", "Type part of a setting's name (sound, font, colour, width ...) to jump straight to it.")
    y = y + 32

    local ov = MakeRow(sidebar, "overview", "Overview", 12)
    ov:SetScript("OnClick", function() UI.Open("overview") end)
    rows.overview = ov
    Place(ov, 8)

    for _, group in ipairs(WF.GROUPS) do
        local hasAny
        for _, m in ipairs(Modules.list) do if m.group == group.key then hasAny = true end end
        if hasAny then
            local h = sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            h:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, -y - 4)
            h:SetText(string.upper(group.name))
            h:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
            local line = sidebar:CreateTexture(nil, "ARTWORK")
            line:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6, -y - 20)
            line:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -6, -y - 20)
            line:SetHeight(1)
            line:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.6)
            y = y + 26
            for _, m in ipairs(Modules.list) do
                if m.group == group.key then
                    local b = MakeRow(sidebar, m.key, m.name, 20)
                    b:SetScript("OnClick", function() UI.Open(m.key) end)
                    b:SetScript("OnEnter", function(self)
                        local ok, reason = Modules.Available(m)
                        if not ok then
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            GameTooltip:SetText(m.name, C.gold[1], C.gold[2], C.gold[3])
                            GameTooltip:AddLine("Unavailable: " .. (reason or "not supported here"), 1, 0.5, 0.25, true)
                            GameTooltip:Show()
                        end
                    end)
                    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    rows[m.key] = b
                    Place(b)
                end
            end
            y = y + 8
        end
    end

    local about = MakeRow(sidebar, "about", "Commands & credits", 12)
    about:SetScript("OnClick", function() UI.Open("about") end)
    rows.about = about
    Place(about)
end

local function RefreshSidebar()
    for key, b in pairs(rows) do
        local m = Modules.Get(key)
        local selected = current and current.key == key
        b.sel:SetShown(selected)
        b.bar:SetShown(selected)
        local ok = true
        if m then ok = Modules.Available(m) end
        if not ok then
            b.fs:SetTextColor(0.45, 0.45, 0.45)
            b.fs:SetText(m.name .. "  |cff884422(n/a)|r")
        elseif m and not Modules.IsEnabled(m) then
            b.fs:SetTextColor(0.6, 0.6, 0.6)
            b.fs:SetText(m.name)
        else
            b.fs:SetTextColor(selected and C.gold[1] or 0.95, selected and C.gold[2] or 0.93, selected and C.gold[3] or 0.85)
            b.fs:SetText(m and m.name or (b.key == "about" and "Commands & credits" or "Overview"))
        end
    end
end

---------------------------------------------------------------------------
-- Content: module header + page tabs + page panels
---------------------------------------------------------------------------
local function BuildHeader()
    header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 18, 0)
    header:SetPoint("TOPRIGHT", window, "TOPRIGHT", -24, -58)
    header:SetHeight(64)

    header.icon = header:CreateTexture(nil, "ARTWORK")
    header.icon:SetSize(44, 44)
    header.icon:SetPoint("TOPLEFT", 0, -2)
    header.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    header.ring = header:CreateTexture(nil, "OVERLAY")
    header.ring:SetSize(72, 72)
    header.ring:SetPoint("CENTER", header.icon, "CENTER")
    header.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    header.ring:SetBlendMode("ADD")

    header.title = header:CreateFontString(nil, "OVERLAY")
    UI.HeadingFont(header.title, 24)
    header.title:SetPoint("TOPLEFT", header.icon, "TOPRIGHT", 14, -1)
    header.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    header.desc = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    header.desc:SetPoint("TOPLEFT", header.title, "BOTTOMLEFT", 0, -4)
    header.desc:SetPoint("RIGHT", header, "RIGHT", -170, 0)
    header.desc:SetJustifyH("LEFT")
    header.desc:SetWordWrap(false)

    header.enable = UI.Check(header, 16)
    header.enable:SetPoint("TOPRIGHT", header, "TOPRIGHT", -72, -6)
    header.enableText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    header.enableText:SetPoint("LEFT", header.enable, "RIGHT", 6, 0)
    header.enableText:SetText("Enabled")
    header.enable:SetScript("OnClick", function(self)
        if current and Modules.Get(current.key) then
            Modules.SetEnabled(Modules.Get(current.key), self:GetChecked() and true or false)
        end
    end)

    header.scope = UI.Button(header, "", 170, 20)
    header.scope:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, -34)
    header.scope:SetScript("OnClick", function()
        local m = current and Modules.Get(current.key)
        if m then UI.RequestScope(m, Modules.Scope(m) == "char" and "account" or "char") end
    end)
    UI.Tip(header.scope, "Settings scope",
        "Account-wide: every character using this shares the settings.\nThis character: only this character uses them.\n"
        .. "Switching to this character starts from the current account-wide values. "
        .. "Switching back asks first and keeps this character's values stored.")

    UI.Divider(header, -64, 0)

    tabsHost = CreateFrame("Frame", nil, window)
    tabsHost:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
    tabsHost:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -6)
    tabsHost:SetHeight(28)
    tabsHost.buttons = {}
end

local function EnsurePages(entry)
    if entry.pages then return entry.pages end
    entry.pages = {}
    local defs = entry.defs
    for i, def in ipairs(defs) do
        local page = UI.NewPage(def.name, def.desc, function(p) def.build(p, entry.m) end, nil, true)
        page.panel:SetParent(window)
        page.panel:ClearAllPoints()
        page.panel:SetPoint("TOPLEFT", tabsHost, "BOTTOMLEFT", 0, -4)
        page.panel:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -24, 26)
        page.key = def.key
        entry.pages[i] = page
    end
    return entry.pages
end

local entries = {}
local function EntryFor(key)
    if entries[key] then return entries[key] end
    local e
    if key == "overview" then
        e = { defs = { { key = "main", name = "Overview", build = function(p) BuildOverview(p) end } } }
    elseif key == "about" then
        e = { defs = { { key = "main", name = "Commands & credits", build = function(p) BuildAbout(p) end } } }
    else
        local m = Modules.Get(key)
        if not m then return nil end
        e = { m = m, defs = m.pages or {} }
    end
    entries[key] = e
    return e
end

local unavailablePanel
local function ShowUnavailable(m)
    if not unavailablePanel then
        unavailablePanel = CreateFrame("Frame", nil, window)
        unavailablePanel:SetPoint("TOPLEFT", tabsHost, "BOTTOMLEFT", 0, -20)
        unavailablePanel:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -24, 26)
        unavailablePanel.fs = unavailablePanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        unavailablePanel.fs:SetPoint("TOP", 0, -40)
        unavailablePanel.fs:SetWidth(520)
        unavailablePanel.fs:SetJustifyH("CENTER")
    end
    local _, reason = Modules.Available(m)
    unavailablePanel.fs:SetText("|cffff8040Not available here|r\n\n|cffbbbbbb" .. (reason or "This game does not support it.") .. "|r")
    unavailablePanel:Show()
end

local function ShowPage(entry, pageKey)
    local pages = EnsurePages(entry)
    for _, b in ipairs(tabsHost.buttons) do b:Hide() end
    local x = 0
    for i, page in ipairs(pages) do
        local def = entry.defs[i]
        local b = tabsHost.buttons[i]
        if not b then
            b = UI.Button(tabsHost, "", 130, 26)
            tabsHost.buttons[i] = b
        end
        b:SetText(def.name)
        b:SetWidth(math.max(100, 14 + #def.name * 8))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", tabsHost, "TOPLEFT", x, 0)
        x = x + b:GetWidth() + 4
        b:SetScript("OnClick", function() UI.Open(current.key, def.key) end)
        b:SetShown(#pages > 1)
        b:SetSelected(def.key == pageKey)
    end
    tabsHost:SetHeight(#pages > 1 and 28 or 1)
    for _, page in ipairs(pages) do page.panel:SetShown(page.key == pageKey) end
end

local function HideAllPages()
    for _, e in pairs(entries) do
        if e.pages then for _, p in ipairs(e.pages) do p.panel:Hide() end end
    end
    if unavailablePanel then unavailablePanel:Hide() end
end

-- Sizes the window for this screen and scale, and re-flows every built page.
function UI.ApplySize()
    if not window then return end
    local w, h = WindowSize()
    if w == lastW and h == lastH then return end
    lastW, lastH = w, h
    window:SetSize(w, h)
    UI.contentW = w - SIDE_W - 68
    for _, page in ipairs(UI.pages) do
        if page.built then pcall(page.Relayout, page) end
    end
end

function UI.Open(key, pageKey)
    if not window then UI.Build() end
    key = key or "overview"      -- always opens on the Overview unless a page is asked for
    local entry = EntryFor(key)
    if not entry then key = "overview"; entry = EntryFor(key) end
    local m = entry.m
    if m and not Modules.Available(m) then
        HideAllPages()
        current = { key = key }
        header.icon:SetTexture(m.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        header.title:SetText(m.name)
        header.desc:SetText(m.desc or "")
        header.enable:Hide(); header.enableText:Hide(); header.scope:Hide()
        for _, b in ipairs(tabsHost.buttons) do b:Hide() end
        ShowUnavailable(m)
        RefreshSidebar()
        window:Show()
        return
    end
    pageKey = pageKey or (entry.defs[1] and entry.defs[1].key)
    HideAllPages()
    current = { key = key, pageKey = pageKey }

    if m then
        header.icon:SetTexture(m.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        header.title:SetText(m.name)
        header.desc:SetText(m.desc or "")
        header.enable:Show(); header.enableText:Show(); header.scope:Show()
    else
        header.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_11")
        if key == "about" then
            header.title:SetText("Commands & credits")
            header.desc:SetText("Slash commands, thanks and links.")
        else
            header.title:SetText("OGSG Quality of Life")
            header.desc:SetText("One addon for combat, EllesmereUI and quality-of-life tweaks.")
        end
        header.enable:Hide(); header.enableText:Hide(); header.scope:Hide()
    end
    ShowPage(entry, pageKey)
    RefreshSidebar()
    UI.RefreshWindow()
    window:Show()
    window:Raise()
end

---------------------------------------------------------------------------
-- Search every setting by name
---------------------------------------------------------------------------
local function SearchItems()
    local items, keys = {}, { "overview" }
    for _, m in ipairs(Modules.list) do keys[#keys + 1] = m.key end
    keys[#keys + 1] = "about"
    for _, key in ipairs(keys) do
        local e = EntryFor(key)
        local m = e and e.m
        if e and (not m or Modules.Available(m)) then
            local ok, pages = pcall(EnsurePages, e)
            if ok then
                for i, page in ipairs(pages) do
                    page:EnsureBuilt()
                    local def = e.defs[i]
                    local where = (m and m.name or (key == "about" and "Commands & credits" or "Overview"))
                    if #pages > 1 then where = where .. "  >  " .. def.name end
                    local seen = {}
                    for _, c in ipairs(page.controls) do
                        local label = rawget(c, "tipTitle")
                        if type(label) == "string" and label ~= "" and not seen[label] then
                            seen[label] = true
                            items[#items + 1] = { text = label .. "   |cff808080" .. where .. "|r",
                                sort = label:lower(), value = { key = key, page = page, pageKey = def.key, row = c } }
                        end
                    end
                    for _, sc in ipairs(page.sections or {}) do
                        if not seen[sc.title] then
                            seen[sc.title] = true
                            items[#items + 1] = { text = sc.title .. "   |cff808080" .. where .. "|r",
                                sort = sc.title:lower(), value = { key = key, page = page, pageKey = def.key, row = sc.card } }
                        end
                    end
                end
            end
        end
    end
    table.sort(items, function(a, b) return a.sort < b.sort end)
    return items
end

local function Reveal(t)
    UI.Open(t.key, t.pageKey)
    local function Go()
        pcall(function()
            local top, rt = t.page.content:GetTop(), t.row:GetTop()
            if top and rt then t.page.scroll:SetVerticalScroll(math.max(0, top - rt - 30)) end
            if t.row.hl then
                t.row.hl:SetColorTexture(1, 0.82, 0, 0.22); t.row.hl:Show()
                if C_Timer then C_Timer.After(1.6, function() t.row.hl:SetColorTexture(1, 0.9, 0.5, 0.05); t.row.hl:Hide() end) end
            end
        end)
    end
    if C_Timer then C_Timer.After(0.05, Go) else Go() end
end

function UI.SearchSettings()
    UI.OpenList({
        title = "Search all settings",
        items = SearchItems(),
        hint = "Pick a result to jump to it.",
        onPick = function(v) Reveal(v) end,
    })
end

function UI.Toggle()
    if window and window:IsShown() then window:Hide() else UI.Open() end
end

function UI.RefreshWindow()
    if not window or not window:IsShown() or not current then return end
    RefreshSidebar()
    local m = Modules.Get(current.key)
    if m and header.enable:IsShown() then
        header.enable:SetChecked(Modules.IsEnabled(m))
        header.scope:SetText("Settings: " .. ScopeName(m))
    end
    local e = entries[current.key]
    if e and e.pages then
        for _, p in ipairs(e.pages) do
            if p.panel:IsShown() and p.built then p:Refresh() end
        end
    end
end

local reloadBar

local function UpdateReloadBar()
    if not reloadBar then return end
    local list = WF.reloadReasons or {}
    if #list == 0 then reloadBar:Hide(); return end
    reloadBar.text:SetText("Reload needed: " .. table.concat(list, "; ") .. ".")
    reloadBar:Show()
end

-- Called when a change cannot take full effect without a reload.
function UI.ShowReload(reason)
    UpdateReloadBar()
    Confirm("|cffffd100OGSG Quality of Life|r\n\nA reload is needed: " .. tostring(reason)
        .. ".\n\nReload the interface now?", function() ReloadUI() end, "Reload now", "Later")
end

function UI.Build()
    window = UI.NewFrame(UIParent, nil, nil, "OGSGQualityOfLifeWindow")
    do
        local w, h = WindowSize()
        lastW, lastH = w, h
        window:SetSize(w, h)
        UI.contentW = w - SIDE_W - 68
    end
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:SetScale(WF.acct.ui.scale or 1)
    window:Hide()
    tinsert(UISpecialFrames, "OGSGQualityOfLifeWindow")

    local title = window:CreateFontString(nil, "OVERLAY")
    UI.HeadingFont(title, 20)
    title:SetPoint("TOPLEFT", 24, -18)
    title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    title:SetText("OGSG Quality of Life")

    local close = UI.CloseButton(window)
    close:SetPoint("TOPRIGHT", -12, -12)
    local topRule = window:CreateTexture(nil, "ARTWORK")
    topRule:SetPoint("TOPLEFT", 22, -48); topRule:SetPoint("TOPRIGHT", -22, -48)
    topRule:SetHeight(1)
    topRule:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.8)

    BuildSidebar()
    BuildHeader()

    reloadBar = UI.FlatFrame(window, { 0.22, 0.10, 0.03, 1 }, C.edge)
    reloadBar:SetPoint("BOTTOMLEFT", 22, 4)
    reloadBar:SetPoint("BOTTOMRIGHT", -22, 4)
    reloadBar:SetHeight(20)
    reloadBar:SetFrameLevel(window:GetFrameLevel() + 20)
    reloadBar.text = reloadBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reloadBar.text:SetPoint("LEFT", 8, 0)
    reloadBar.text:SetPoint("RIGHT", -96, 0)
    reloadBar.text:SetJustifyH("LEFT")
    local rb = UI.Button(reloadBar, "Reload UI", 80, 16)
    rb:SetPoint("RIGHT", -4, 0)
    rb:SetScript("OnClick", function() ReloadUI() end)
    reloadBar:Hide()
    UpdateReloadBar()

    -- A screen-sized catcher behind the window: clicking empty screen closes the window.
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("BACKGROUND")
    catcher:EnableMouse(true)
    catcher:RegisterForClicks("AnyDown")
    catcher:SetScript("OnClick", function() window:Hide() end)
    catcher:Hide()
    UI.catcher = catcher

    window:SetScript("OnShow", function()
        catcher:SetShown(WF.acct.ui.closeOutside ~= false)
        UI.ApplySize(); UI.RefreshWindow()
    end)
    window:SetScript("OnHide", function()
        catcher:Hide()
        -- Anything that was only a preview ends with the window.
        for _, m in ipairs(Modules.list) do
            if m.OnWindowHidden then WF.Try(m.key .. " hide", m.OnWindowHidden, m) end
        end
    end)
end

---------------------------------------------------------------------------
-- Diagnostics: every active module reports itself
---------------------------------------------------------------------------
function UI.Debug()
    WF.Print("diagnostics (" .. WF.version .. ")")
    for _, m in ipairs(Modules.list) do
        local ok, reason = Modules.Available(m)
        print(string.format("  %-22s %s", m.name,
            not ok and ("unavailable: " .. tostring(reason)) or (m.active and "active" or "off")))
        if ok and m.active and m.Debug then WF.Try(m.key .. " debug", m.Debug, m) end
    end
end

---------------------------------------------------------------------------
-- Entry points: Settings category, addon compartment, EllesmereUI sidebar,
-- slash commands. Registered once at login.
---------------------------------------------------------------------------
local function Launcher(parent, x, y)
    local box = CreateFrame("Frame", nil, parent)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetSize(520, 130)
    local t = box:CreateFontString(nil, "OVERLAY")
    UI.HeadingFont(t, 22)
    t:SetPoint("TOPLEFT", 0, 0)
    t:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    t:SetText("OGSG Quality of Life")
    local d = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    d:SetWidth(480)
    d:SetJustifyH("LEFT")
    d:SetText("Combat, EllesmereUI and quality-of-life modules in one place. You can also type /ogsg.")
    local b = UI.Button(box, "Open OGSG Quality of Life", 200, 28)
    b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -14)
    b:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
        UI.Open()
    end)
end

function UI.PrintConflicts() WF.Conflicts.Print() end

local function Slash(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local first, rest = msg:match("^(%S*)%s*(.*)$")
    if msg == "" then UI.Toggle(); return end
    if first == "debug" then UI.Debug(); return end
    if first == "conflicts" then UI.PrintConflicts(); return end
    local m = Modules.Get(first)
    if not m then UI.Open("overview"); return end
    if rest ~= "" and m.OnSlash and Modules.Available(m) and m.db then
        local ok, handled = pcall(m.OnSlash, m, rest)
        if not ok then WF.Report(m.key .. " slash", handled) end
        if ok and handled then return end
    end
    UI.Open(first)
end

function UI.Setup()
    if UI.BuildMinimap then pcall(UI.BuildMinimap) end
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local canvas = CreateFrame("Frame")
        canvas:Hide()
        local built = false
        canvas:SetScript("OnShow", function()
            if not built then built = true; Launcher(canvas, 20, -20) end
        end)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(canvas, "OGSG Quality of Life"))
    end

-- ======================================================================================
--  CREDIT: EllesmereUI
--
--  EllesmereUI.RegisterPlugin is EllesmereUI's plugin hook, which lets an addon add a page to its window.
--  
--  EllesmereUI: https://ellesmereui.com/  |  Discord: https://discord.com/invite/FtCsUSC
--  Source: https://github.com/EllesmereGaming/EllesmereUI
-- ======================================================================================
    local EUI = _G.EllesmereUI
    if type(EUI) == "table" and type(EUI.RegisterPlugin) == "function" then
        pcall(EUI.RegisterPlugin, "OGSGQualityOfLife", {
            label = "OGSG Quality of Life",
            modules = { {
                key = "General", title = "OGSG Quality of Life",
                description = "Combat, EllesmereUI and quality-of-life tweaks.",
                pages = { "Setup" }, searchPrebuild = false,
                buildPage = function(_, parent, yOffset)
                    Launcher(parent, 40, yOffset - 16)
                    return math.abs(yOffset - 16 - 130)
                end,
            } },
        })
    end

    -- One slash command only. Module commands are sub-commands: /ogsg nta move, /ogsg cdmres scope all ...
    SLASH_OGSGQOL1 = "/ogsg"
    SlashCmdList["OGSGQOL"] = Slash
end

function _G.OGSGQualityOfLife_OnCompartmentClick() UI.Toggle() end
