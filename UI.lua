do -- Widgets
--[[
    No Target Alert - Widgets
    Flat, opaque, dark panels with a thin gold accent: small buttons, a gold fill
    on whatever is selected. Every control is built inside pcall: one failing control shows a red
    line instead of leaving the whole page empty.
]]

local _, WF = ...
local UI = {}
WF.UI = UI

local C = {
    bg     = { 0.020, 0.021, 0.026, 1 },
    card   = { 0.040, 0.042, 0.050, 1 },
    cardEdge = { 0.15, 0.15, 0.18, 1 },
    edge   = { 0.42, 0.35, 0.18, 1 },
    edgeHi = { 1.00, 0.82, 0.00, 1 },
    gold   = { 1.00, 0.82, 0.00 },
    text   = { 0.93, 0.92, 0.88 },
    dim    = { 0.60, 0.60, 0.58 },
    ctl    = { 0.085, 0.087, 0.102, 1 },
    ctlEdge = { 0.24, 0.24, 0.28, 1 },
    sel    = { 0.90, 0.72, 0.16, 1 },
}
UI.colors = C
UI.LABEL_W = 180
UI.HALF_LW  = 118       -- label column of a half-width (paired) row
UI.contentW = 640       -- width available to a page; set by the window from its size
UI.WIDE_AT  = 720       -- pages lay settings out in two columns from this width
UI.pages    = {}
function UI.IsWide() return (UI.contentW or 0) >= UI.WIDE_AT end
local LABEL_W = UI.LABEL_W

local WHITE       = "Interface\\Buttons\\WHITE8X8"

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
-- Flat opaque panel (windows, popups).
function UI.NewFrame(parent, _, _, name)
    local f = CreateFrame("Frame", name, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(C.bg[1], C.bg[2], C.bg[3], C.bg[4])
    f:SetBackdropBorderColor(C.edge[1], C.edge[2], C.edge[3], 1)
    return f
end

-- Plain translucent box (highlights over other UI, tool overlays).
function UI.FlatFrame(parent, bg, edge, name)
    local f = CreateFrame("Frame", name, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    bg = bg or { 0, 0, 0, 0 }
    edge = edge or C.edge
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
    return f
end
-- Section card: flat, slightly lighter than the window.
local function NewCard(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(C.card[1], C.card[2], C.card[3], C.card[4])
    f:SetBackdropBorderColor(C.cardEdge[1], C.cardEdge[2], C.cardEdge[3], 1)
    return f
end

function UI.HeadingFont(fs, size)
    local ok = fs:SetFont("Fonts\\MORPHEUS.TTF", size, "")
    if not ok then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end

function UI.Divider(parent, y, inset)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", inset or 0, y)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(inset or 0), y)
    line:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.8)
    pcall(function()
        line:SetColorTexture(1, 1, 1, 1)
        line:SetGradient("HORIZONTAL",
            CreateColor(C.edgeHi[1], C.edgeHi[2], C.edgeHi[3], 0.9),
            CreateColor(C.edge[1], C.edge[2], C.edge[3], 0.05))
    end)
    return line
end

function UI.Tip(frame, title, text)
    if not text or text == "" then return end
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title or "", C.gold[1], C.gold[2], C.gold[3])
        GameTooltip:AddLine(text, 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Native controls
---------------------------------------------------------------------------
local FLAT = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 } }

-- Flat button. SetSelected(true) fills it gold with dark text so the chosen
-- option is unmistakable.
function UI.Button(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 100, h or 22)
    b:SetBackdrop(FLAT)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    local function Paint(self)
        local f = self:GetFontString()
        local off = self.disabledLook
        local bg, ed, tc = C.ctl, C.ctlEdge, C.text
        if self.selected then bg, ed, tc = C.sel, C.sel, { 0.07, 0.06, 0.03 }
        elseif self.hot and not off then bg, ed, tc = { 0.20, 0.19, 0.14, 1 }, C.edge, { 1, 0.9, 0.55 } end
        if off then tc = { 0.45, 0.45, 0.45 } end
        self:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        self:SetBackdropBorderColor(ed[1], ed[2], ed[3], 1)
        if f then f:SetTextColor(tc[1], tc[2], tc[3]) end
    end
    b:HookScript("OnEnter", function(self) self.hot = true; Paint(self) end)
    b:HookScript("OnLeave", function(self) self.hot = false; Paint(self) end)
    local rawEnable = b.SetEnabled
    b.SetEnabled = function(self, on)
        if rawEnable then rawEnable(self, on) end
        self.disabledLook = not on
        Paint(self)
    end
    b.SetSelected = function(self, on) self.selected = on and true or false; Paint(self) end
    b.Fit = function(self, pad, minW)
        local sw = tonumber(self:GetFontString():GetStringWidth()) or 0
        if sw > 0 then self:SetWidth(math.max(minW or 56, math.floor(sw + (pad or 24)))) end
        return self:GetWidth()
    end
    b:SetText(text or "")
    Paint(b)
    return b
end

-- Flat check box; the check is a gold square.
function UI.Check(parent, size)
    local cb = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    cb:SetSize(size or 16, size or 16)
    cb:SetBackdrop(FLAT)
    cb:SetBackdropColor(C.ctl[1], C.ctl[2], C.ctl[3], 1)
    cb:SetBackdropBorderColor(0.42, 0.42, 0.48, 1)
    local t = cb:CreateTexture(nil, "OVERLAY")
    t:SetPoint("TOPLEFT", 3, -3)
    t:SetPoint("BOTTOMRIGHT", -3, 3)
    t:SetColorTexture(C.sel[1], C.sel[2], C.sel[3], 1)
    cb:SetCheckedTexture(t)
    cb:HookScript("OnEnter", function(self) self:SetBackdropBorderColor(C.edgeHi[1], C.edgeHi[2], C.edgeHi[3], 1) end)
    cb:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(0.42, 0.42, 0.48, 1) end)
    local rawEnable = cb.SetEnabled
    cb.SetEnabled = function(self, on)
        if rawEnable then rawEnable(self, on) end
        self:SetAlpha(on and 1 or 0.4)
    end
    return cb
end

-- Small flat close button.
function UI.CloseButton(parent, onClick)
    local b = UI.Button(parent, "x", 22, 22)
    b:SetScript("OnClick", onClick or function() parent:Hide() end)
    return b
end

-- Sizes a button to its text (clamped), so short values do not sit in a wide box.
function UI.FitWidth(btn, minW, maxW, pad)
    local fs = btn:GetFontString()
    local sw = fs and tonumber(fs:GetStringWidth()) or 0
    if sw > 0 then btn:SetWidth(math.max(minW or 80, math.min(maxW or 300, math.floor(sw + (pad or 28))))) end
end

local function MakeEdit(parent, w, h)
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(w or 120, h or 22)
    eb:SetBackdrop(FLAT)
    eb:SetBackdropColor(0.04, 0.04, 0.05, 1)
    eb:SetBackdropBorderColor(C.ctlEdge[1], C.ctlEdge[2], C.ctlEdge[3], 1)
    eb:SetAutoFocus(false)
    eb:SetFontObject("ChatFontNormal")
    eb:SetTextInsets(6, 6, 0, 0)
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    eb:HookScript("OnEditFocusGained", function(s) s:SetBackdropBorderColor(C.edgeHi[1], C.edgeHi[2], C.edgeHi[3], 1) end)
    eb:HookScript("OnEditFocusLost", function(s) s:SetBackdropBorderColor(C.ctlEdge[1], C.ctlEdge[2], C.ctlEdge[3], 1) end)
    return eb
end
UI.EditBox = MakeEdit

---------------------------------------------------------------------------
-- Searchable list popup (sounds, fonts, frames)
---------------------------------------------------------------------------
local list
local ROW_H = 24
local MAX_ROWS = 300     -- rows drawn at once; search narrows the rest

local function ListRebuild()
    local q = list.search:GetText() or ""
    local ql = q:lower()
    local shown, pendingHeader = {}, nil

    if list.opts.allowCustom and q ~= "" then
        local c = list.opts.allowCustom(q)
        if c then
            if c[1] then for _, it in ipairs(c) do shown[#shown + 1] = it end   -- a list of items
            else shown[#shown + 1] = c end
        end
    end
    for _, it in ipairs(list.opts.items) do
        if it.header then
            pendingHeader = it
        elseif ql == "" or it.text:lower():find(ql, 1, true) then
            if pendingHeader then shown[#shown + 1] = pendingHeader; pendingHeader = nil end
            shown[#shown + 1] = it
        end
    end

    local total, matched = 0, 0
    for _, it in ipairs(list.opts.items) do if not it.header then total = total + 1 end end
    for _, it in ipairs(shown) do if not it.header then matched = matched + 1 end end
    local capped = #shown > MAX_ROWS
    if capped then
        for i = #shown, MAX_ROWS + 1, -1 do shown[i] = nil end
    end
    if list.count then
        local msg = (q ~= "" and (matched .. " of " .. total) or (total .. " available"))
        if capped then msg = msg .. "  |cffffd100(first " .. MAX_ROWS .. " shown, type to narrow)|r" end
        if matched == 0 then msg = "|cffff8040Nothing matches \"" .. q .. "\"|r" end
        list.count:SetText(msg)
    end
    if list.searchLabel then list.searchLabel:SetShown(q == "") end

    for i, it in ipairs(shown) do
        local r = list.rows[i]
        if not r then
            r = CreateFrame("Button", nil, list.content)
            r:SetHeight(ROW_H)
            r:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("TOPRIGHT", list.content, "TOPRIGHT", 0, -(i - 1) * ROW_H)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r.hl = r:CreateTexture(nil, "BACKGROUND")
            r.hl:SetAllPoints()
            r.hl:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.16)
            r.hl:Hide()
            r.sel = r:CreateTexture(nil, "BACKGROUND")
            r.sel:SetAllPoints()
            r.sel:SetColorTexture(C.sel[1], C.sel[2], C.sel[3], 0.18)
            r.sel:Hide()
            r.selBar = r:CreateTexture(nil, "ARTWORK")
            r.selBar:SetPoint("TOPLEFT"); r.selBar:SetPoint("BOTTOMLEFT"); r.selBar:SetWidth(3)
            r.selBar:SetColorTexture(C.sel[1], C.sel[2], C.sel[3], 1)
            r.selBar:Hide()
            r.fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.fs:SetPoint("LEFT", 10, 0)
            r.fs:SetPoint("RIGHT", -24, 0)
            r.fs:SetJustifyH("LEFT")
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(18, 18)
            r.icon:SetPoint("LEFT", 8, 0)
            r.check = r:CreateTexture(nil, "OVERLAY")
            r.check:SetSize(14, 14)
            r.check:SetPoint("RIGHT", -6, 0)
            r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            r:SetScript("OnEnter", function(s) if not s.item.header then s.hl:Show() end end)
            r:SetScript("OnLeave", function(s) s.hl:Hide() end)
            r:SetScript("OnClick", function(s, button)
                local item = s.item
                if item.header then return end
                if button == "RightButton" then
                    if list.opts.onPreview then list.opts.onPreview(item.value, item) end
                    return
                end
                list.opts.onPick(item.value, item)
                if not list.opts.keepOpen then list:Hide() end
            end)
            list.rows[i] = r
        end
        r.item = it
        if it.icon then r.icon:SetTexture(it.icon); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.icon:Show()
        else r.icon:Hide() end
        r.fs:SetText(it.text)
        r.fs:ClearAllPoints()
        if it.header then
            r.fs:SetPoint("LEFT", 4, 0)
            r.fs:SetPoint("RIGHT", -24, 0)
            r.fs:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
            r.check:Hide(); r.sel:Hide(); r.selBar:Hide()
        else
            local cur = it.value ~= nil and it.value == list.opts.current
            r.fs:SetPoint("LEFT", it.icon and 32 or 12, 0)
            r.fs:SetPoint("RIGHT", -24, 0)
            if cur then r.fs:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
            else r.fs:SetTextColor(C.text[1], C.text[2], C.text[3]) end
            r.check:SetShown(cur); r.sel:SetShown(cur); r.selBar:SetShown(cur)
        end
        r:Show()
    end
    for i = #shown + 1, #list.rows do list.rows[i]:Hide() end
    list.content:SetHeight(math.max(#shown * ROW_H + 4, 10))
end

local function BuildList()
    list = UI.NewFrame(UIParent, nil, nil, "OGSGQualityOfLifeList")
    list:SetSize(340, 480)
    list:SetPoint("CENTER")
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:EnableMouse(true)
    list:Hide()
    tinsert(UISpecialFrames, "OGSGQualityOfLifeList")

    -- Clicking anywhere outside the list closes it.
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:EnableMouse(true)
    catcher:RegisterForClicks("AnyDown")
    catcher:SetScript("OnClick", function() list:Hide() end)
    catcher:Hide()
    list:SetScript("OnShow", function() catcher:Show() end)
    list:SetScript("OnHide", function() catcher:Hide() end)

    list.title = list:CreateFontString(nil, "OVERLAY")
    UI.HeadingFont(list.title, 18)
    list.title:SetPoint("TOPLEFT", 22, -18)
    list.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

    local close = UI.CloseButton(list)
    close:SetPoint("TOPRIGHT", -10, -10)

    list.search = MakeEdit(list, 200, 22)
    list.search:SetPoint("TOPLEFT", 22, -52)
    list.search:SetPoint("TOPRIGHT", -22, -52)
    list.search:SetScript("OnTextChanged", function() ListRebuild() end)
    list.searchLabel = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    list.searchLabel:SetPoint("LEFT", list.search, "LEFT", 8, 0)
    list.searchLabel:SetText("type to search by name")

    list.count = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    list.count:SetPoint("BOTTOMLEFT", 24, 34)
    list.count:SetPoint("BOTTOMRIGHT", -24, 34)
    list.count:SetJustifyH("LEFT")
    list.hint = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    list.hint:SetPoint("BOTTOMLEFT", 24, 16)
    list.hint:SetPoint("BOTTOMRIGHT", -24, 16)
    list.hint:SetJustifyH("LEFT")

    local sf = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 20, -82)
    sf:SetPoint("BOTTOMRIGHT", -36, 54)
    list.content = CreateFrame("Frame", nil, sf)
    list.content:SetSize(310, 10)
    sf:SetScrollChild(list.content)
    list.scroll = sf
    sf:SetScript("OnSizeChanged", function(_, w) if w and w > 0 then list.content:SetWidth(w) end end)
    list.rows = {}
end

-- opts: title, items{ {text,value,header} }, current, onPick(value,item), onPreview, hint,
--       allowCustom(query)->item, keepOpen
function UI.OpenList(opts)
    if not list then BuildList() end
    list.opts = opts
    -- Size the popup to its widest entry instead of one fixed, wide width.
    if not rawget(list, "measure") then
        list.measure = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        list.measure:SetPoint("TOPLEFT", 0, 0)
        list.measure:SetAlpha(0)
    end
    local widest = 0
    for i, it in ipairs(opts.items) do
        if i > 800 then break end
        if it.text then
            list.measure:SetText(it.text)
            local w = tonumber(list.measure:GetStringWidth()) or 0
            if w > widest then widest = w end
        end
    end
    list:SetWidth(math.max(300, math.min(520, math.floor(widest + 110))))
    list.title:SetText(opts.title or "")
    list.hint:SetText(opts.hint or "")
    list.search:SetText("")
    ListRebuild()
    list.scroll:SetVerticalScroll(0)
    list:Show()
    list:Raise()
    list.search:SetFocus()
end

---------------------------------------------------------------------------
-- Pages and sections
---------------------------------------------------------------------------
local Page, Section = {}, {}
Page.__index = Page
Section.__index = Section

function UI.NewPage(title, subtitle, build, iconPath, noBanner)
    local page = setmetatable({ controls = {}, sections = {}, y0 = 14, build = build }, Page)
    UI.pages[#UI.pages + 1] = page

    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    panel.name = title
    page.panel = panel

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(640, 600)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, w) if w and w > 0 then content:SetWidth(w) end end)
    page.scroll, page.content = scroll, content

    if not noBanner then
        -- Banner: flat heading with a thin gold rule.
        local t = content:CreateFontString(nil, "OVERLAY")
        UI.HeadingFont(t, 22)
        t:SetPoint("TOPLEFT", 20, -16)
        t:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        t:SetText(title)
        local st = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        st:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -6)
        st:SetPoint("RIGHT", content, "RIGHT", -20, 0)
        st:SetJustifyH("LEFT")
        st:SetText(subtitle or "")
        UI.Divider(content, -62, 20)
        page.y0 = 76
    else
        page.y0 = 10
    end

    panel:SetScript("OnShow", function()
        page:EnsureBuilt()
        if page.onShow then pcall(page.onShow) end
        page:Refresh()
    end)
    return page
end

-- Builds the page once. Also used by the settings search, which needs every page built.
function Page:EnsureBuilt()
    if self.built then return end
    self.built = true
    local ok, err = pcall(function() if self.build then self:build() end end)
    if not ok then self:ShowError(err) end
    pcall(self.Done, self)
end

-- A preview that stays at the top of the page while the settings below it scroll.
function Page:Pin(h, fn)
    local card = NewCard(self.panel)
    card:SetPoint("TOPLEFT", self.panel, "TOPLEFT", 14, -6)
    card:SetPoint("TOPRIGHT", self.panel, "TOPRIGHT", -14, -6)
    card:SetHeight(h)
    self.scroll:SetPoint("TOPLEFT", self.panel, "TOPLEFT", 0, -(h + 14))
    self.pin = card
    self.controls[#self.controls + 1] = card
    fn(card)     -- drawn on the card itself, never under it
    return card
end

function Page:ShowError(err)
    local fs = self.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", 24, -(self.y0 + 4))
    fs:SetPoint("RIGHT", self.content, "RIGHT", -24, 0)
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(1, 0.35, 0.35)
    fs:SetText("This page hit an error while building:\n" .. tostring(err))
    WF.Report("page build", err)
end

function Page:Refresh()
    for _, c in ipairs(self.controls) do
        if c.Refresh then
            local ok, err = pcall(c.Refresh, c)
            if not ok then WF.Report("page refresh " .. tostring(rawget(c, "tipTitle") or ""), err) end
        end
    end
end

function Page:Section(title, desc)
    if self.current then self.current:Finish() end
    local sec = setmetatable({ page = self, items = {}, pend = {} }, Section)
    local card = NewCard(self.content)
    card:SetHeight(60)
    sec.card = card

    local h = card:CreateFontString(nil, "OVERLAY")
    UI.HeadingFont(h, 15)
    h:SetPoint("TOPLEFT", 16, -11)
    h:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    h:SetText(title)
    UI.Divider(card, -32, 12)
    if desc then
        local d = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        d:SetPoint("TOPRIGHT", -16, -14)
        d:SetPoint("LEFT", h, "RIGHT", 16, 0)
        d:SetJustifyH("RIGHT")
        d:SetText(desc)
    end
    self.current = sec
    self.sections[#self.sections + 1] = { title = title, card = card, sec = sec }
    return sec
end

local function Place(row, card, y, mode)
    row:ClearAllPoints()
    if mode == "L" then
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -y)
        row:SetPoint("TOPRIGHT", card, "TOP", -2, -y)
    elseif mode == "R" then
        row:SetPoint("TOPLEFT", card, "TOP", 2, -y)
        row:SetPoint("TOPRIGHT", card, "TOPRIGHT", -4, -y)
    else
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -y)
        row:SetPoint("TOPRIGHT", card, "TOPRIGHT", -4, -y)
    end
end

-- Positions the rows of one card. Paired rows sit side by side when the page is wide,
-- and stack when it is not.
function Section:Layout(wide)
    local y = 36
    for _, it in ipairs(self.items) do
        local a, b = it.a, it.b
        if b and wide then
            Place(a, self.card, y, "L"); Place(b, self.card, y, "R")
            y = y + math.max(a.h, b.h)
        elseif b then
            Place(a, self.card, y, "F"); y = y + a.h
            Place(b, self.card, y, "F"); y = y + b.h
        else
            Place(a, self.card, y, "F"); y = y + a.h
        end
    end
    self.card:SetHeight(y + 12)
end

-- Stacks every card of the page and sizes the scroll child. Runs when the page is built
-- and whenever the window changes size.
function Page:Relayout()
    if not self.built then return end
    local wide = UI.IsWide()
    local y = self.y0
    for _, e in ipairs(self.sections) do
        e.sec:Layout(wide)
        e.card:ClearAllPoints()
        e.card:SetPoint("TOPLEFT", self.content, "TOPLEFT", 14, -y)
        e.card:SetPoint("TOPRIGHT", self.content, "TOPRIGHT", -14, -y)
        y = y + e.card:GetHeight() + 10
    end
    self.content:SetHeight(y + 10)
end

-- Rows made inside fn are laid out two to a line (side by side when the page is wide).
function Section:Cols(fn)
    self.pairing, self.pend = true, {}
    local ok, err = pcall(fn)
    if #self.pend == 1 then self.items[#self.items + 1] = { a = self.pend[1] } end
    self.pairing, self.pend = false, {}
    if not ok then error(err, 0) end
end

function Section:Finish()
    if self.finished then return end
    self.finished = true
    if self.pairing then self.pairing = false end
end

function Page:Done()
    if self.current then self.current:Finish(); self.current = nil end
    self:Relayout()
end

function Section:NewRow(h, label, tip)
    local row = CreateFrame("Frame", nil, self.card)
    row:SetHeight(h)
    row.h = h
    row.half = self.pairing and true or false
    row.lw = row.half and UI.HALF_LW or LABEL_W
    row:SetPoint("TOPLEFT", self.card, "TOPLEFT", 4, -36)
    row:SetPoint("TOPRIGHT", self.card, "TOPRIGHT", -4, -36)
    if self.pairing then
        self.pend[#self.pend + 1] = row
        if #self.pend == 2 then
            self.items[#self.items + 1] = { a = self.pend[1], b = self.pend[2] }
            self.pend = {}
        end
    else
        self.items[#self.items + 1] = { a = row }
    end

    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 0.9, 0.5, 0.05)
    row.hl:Hide()
    row.tipTitle, row.tipText = label, tip
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(s)
        s.hl:Show()
        if s.tipText and s.tipText ~= "" then
            GameTooltip:SetOwner(s, "ANCHOR_BOTTOMLEFT", 30, 0)
            GameTooltip:SetText(s.tipTitle or "", C.gold[1], C.gold[2], C.gold[3])
            GameTooltip:AddLine(s.tipText, 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)

    if label then
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.label:SetPoint("LEFT", row, "LEFT", 16, 0)
        row.label:SetWidth(row.lw - (row.half and 18 or 28))
        row.label:SetWordWrap(false)
        row.label:SetJustifyH("LEFT")
        row.label:SetText(label)
    end
    self.page.controls[#self.page.controls + 1] = row
    return row
end

-- Free-form row: fn(row) builds anything.
function Section:Custom(h, fn, label, tip)
    local row = self:NewRow(h, label, tip)
    if fn then fn(row) end
    return row
end

-- Toggle ---------------------------------------------------------------
function Section:Checkbox(label, tip, get, set)
    local row = self:NewRow(28, nil, tip)
    row.tipTitle = label
    local cb = UI.Check(row, 16)
    cb:SetPoint("LEFT", row, "LEFT", 16, 0)
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 8, 0)
    fs:SetPoint("RIGHT", row, "RIGHT", -16, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); row:Refresh() end)
    row:SetScript("OnMouseDown", function() set(not get()); row:Refresh() end)
    row.Refresh = function() cb:SetChecked(get() and true or false) end
    return row
end

-- Slider with exact value box -------------------------------------------
function Section:Slider(label, tip, minV, maxV, step, get, set, fmt)
    local row = self:NewRow(30, label, tip)
    fmt = fmt or (step < 1 and "%.2f" or "%d")

    local box = MakeEdit(row, 56, 22)
    box:SetPoint("RIGHT", row, "RIGHT", -16, 0)
    box:SetJustifyH("CENTER")

    local s = CreateFrame("Slider", nil, row)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(16)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
    track:SetColorTexture(0.20, 0.20, 0.24, 1)
    s:SetThumbTexture(WHITE)
    local thumb = s:GetThumbTexture()
    if thumb then thumb:SetSize(10, 16); thumb:SetColorTexture(C.sel[1], C.sel[2], C.sel[3], 1) end
    s:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    s:SetPoint("RIGHT", box, "LEFT", -14, 0)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)

    local function Snap(v)
        v = math.floor(v / step + 0.5) * step
        return math.min(maxV, math.max(minV, v))
    end
    local function Show(v)
        if not box:HasFocus() then box:SetText(string.format(fmt, v)) end
    end

    s:SetScript("OnValueChanged", function(self, value)
        value = Snap(value)
        Show(value)
        if self.refreshing then return end
        if math.abs(value - get()) > 1e-6 then set(value) end
    end)

    box:SetScript("OnEnterPressed", function(self)
        local v = tonumber(self:GetText())
        self:ClearFocus()
        if v then
            v = Snap(v)
            s.refreshing = true; s:SetValue(v); s.refreshing = false
            if math.abs(v - get()) > 1e-6 then set(v) end
        end
        Show(get())
    end)
    box:SetScript("OnEditFocusLost", function() Show(get()) end)

    row.Refresh = function()
        s.refreshing = true
        s:SetValue(get())
        s.refreshing = false
        Show(get())
    end
    return row
end

-- Numeric stepper (fine placement) ------------------------------------------
function Section:Stepper(label, tip, minV, maxV, step, get, set)
    local row = self:NewRow(30, label, tip)
    local minus = UI.Button(row, "-", 24, 22)
    minus:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    local box = MakeEdit(row, 70, 22)
    box:SetPoint("LEFT", minus, "RIGHT", 10, 0)
    box:SetJustifyH("CENTER")
    local plus = UI.Button(row, "+", 24, 22)
    plus:SetPoint("LEFT", box, "RIGHT", 6, 0)
    local hint = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", plus, "RIGHT", 12, 0)
    hint:SetText(row.half and "" or "Shift = x10")

    local function Apply(v)
        v = math.min(maxV, math.max(minV, v))
        set(v)
        row:Refresh()
    end
    local function Bump(dir)
        local mult = IsShiftKeyDown() and 10 or 1
        Apply(get() + dir * step * mult)
    end
    minus:SetScript("OnClick", function() Bump(-1) end)
    plus:SetScript("OnClick", function() Bump(1) end)
    box:SetScript("OnEnterPressed", function(self)
        local v = tonumber(self:GetText())
        self:ClearFocus()
        if v then Apply(v) else row:Refresh() end
    end)
    box:SetScript("OnEditFocusLost", function() row:Refresh() end)
    box:SetScript("OnMouseWheel", function(_, delta) Bump(delta > 0 and 1 or -1) end)
    box:EnableMouseWheel(true)

    row.Refresh = function()
        if not box:HasFocus() then
            local v = get()
            box:SetText(v == math.floor(v) and string.format("%d", v) or string.format("%.1f", v))
            box:SetCursorPosition(0)
        end
    end
    return row
end

-- Segmented choice ---------------------------------------------------------
function Section:Segmented(label, tip, options, get, set)
    local row = self:NewRow(30, label, tip)
    local btns, x = {}, row.lw
    for _, o in ipairs(options) do
        local b = UI.Button(row, o.text, o.width or 90, 22)
        b:Fit(26, 52)
        b:SetPoint("LEFT", row, "LEFT", x, 0)
        x = x + b:GetWidth() + 2
        b:SetScript("OnClick", function() set(o.value); row:Refresh() end)
        btns[#btns + 1] = { btn = b, value = o.value }
    end
    row.Refresh = function()
        local cur = get()
        for _, e in ipairs(btns) do e.btn:SetSelected(e.value == cur) end
    end
    return row
end

-- Free text -----------------------------------------------------------------
function Section:Input(label, tip, get, set, maxLetters)
    local row = self:NewRow(30, label, tip)
    local eb = MakeEdit(row, 250, 22)
    eb:SetPoint("LEFT", row, "LEFT", row.lw + 4, 0)
    if row.half then eb:SetPoint("RIGHT", row, "RIGHT", -12, 0) end
    eb:SetMaxLetters(maxLetters or 80)
    eb:SetScript("OnTextChanged", function(self, user)
        if user then set(self:GetText()) end
    end)
    row.Refresh = function()
        if not eb:HasFocus() then eb:SetText(get() or ""); eb:SetCursorPosition(0) end
    end
    return row
end

-- Colour swatch ---------------------------------------------------------------
function Section:Color(label, tip, get, set)
    local row = self:NewRow(30, label, tip)
    local sw = CreateFrame("Button", nil, row)
    sw:SetSize(44, 22)
    sw:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    local border = sw:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 1)
    sw.fill = sw:CreateTexture(nil, "ARTWORK")
    sw.fill:SetAllPoints()
    sw.fill:SetColorTexture(1, 1, 1, 1)
    local hl = sw:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", -2, 2)
    hl:SetPoint("BOTTOMRIGHT", 2, -2)
    hl:SetColorTexture(1, 1, 1, 0.25)
    sw:SetScript("OnClick", function()
        local c = get()
        local prev = { r = c.r, g = c.g, b = c.b, a = c.a or 1 }
        ColorPickerFrame:SetupColorPickerAndShow({
            r = c.r, g = c.g, b = c.b, opacity = c.a or 1, hasOpacity = true,
            swatchFunc = function()
                local r, g, b = ColorPickerFrame:GetColorRGB()
                set(r, g, b, ColorPickerFrame:GetColorAlpha()); row:Refresh()
            end,
            opacityFunc = function()
                local r, g, b = ColorPickerFrame:GetColorRGB()
                set(r, g, b, ColorPickerFrame:GetColorAlpha()); row:Refresh()
            end,
            cancelFunc = function() set(prev.r, prev.g, prev.b, prev.a); row:Refresh() end,
        })
    end)
    row.Refresh = function()
        local c = get()
        sw.fill:SetColorTexture(c.r, c.g, c.b, 1)
    end
    return row
end

-- Several colour swatches on one row, each with its own caption.
-- items: { { label, get, set }, ... }; get() -> {r,g,b,a}; set(r,g,b,a)
function Section:Colors(label, tip, items)
    local row = self:NewRow(30, label, tip)
    local x = row.lw
    local swatches = {}
    for _, it in ipairs(items) do
        local sw = CreateFrame("Button", nil, row)
        sw:SetSize(34, 20)
        sw:SetPoint("LEFT", row, "LEFT", x, 0)
        local border = sw:CreateTexture(nil, "BACKGROUND")
        border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
        border:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 1)
        sw.fill = sw:CreateTexture(nil, "ARTWORK")
        sw.fill:SetAllPoints()
        sw.fill:SetColorTexture(1, 1, 1, 1)
        local hl = sw:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", -2, 2); hl:SetPoint("BOTTOMRIGHT", 2, -2)
        hl:SetColorTexture(1, 1, 1, 0.25)
        local cap = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cap:SetPoint("LEFT", sw, "RIGHT", 6, 0)
        cap:SetText(it.label)
        x = x + 34 + 6 + math.ceil(tonumber(cap:GetStringWidth()) or 60) + 18
        sw:SetScript("OnClick", function()
            local c = it.get()
            local prev = { r = c.r, g = c.g, b = c.b, a = c.a or 1 }
            local function Apply()
                local r, g, b = ColorPickerFrame:GetColorRGB()
                it.set(r, g, b, ColorPickerFrame:GetColorAlpha()); row:Refresh()
            end
            ColorPickerFrame:SetupColorPickerAndShow({
                r = c.r, g = c.g, b = c.b, opacity = c.a or 1, hasOpacity = true,
                swatchFunc = Apply, opacityFunc = Apply,
                cancelFunc = function() it.set(prev.r, prev.g, prev.b, prev.a); row:Refresh() end,
            })
        end)
        swatches[#swatches + 1] = { sw = sw, get = it.get }
    end
    row.Refresh = function()
        for _, e in ipairs(swatches) do
            local c = e.get()
            e.sw.fill:SetColorTexture(c.r, c.g, c.b, 1)
        end
    end
    return row
end

-- Button that opens the searchable list (fonts / sounds) -------------------------
-- opts.channel() / opts.custom() optionally supply the sound channel / custom file.
function Section:Picker(label, tip, kind, get, set, opts)
    opts = opts or {}
    local row = self:NewRow(30, label, tip)
    local btn = UI.Button(row, "", 230, 22)
    btn:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    local cb
    if opts.onGet and row.label then
        -- Play on/off lives on the same row as the sound it controls.
        cb = UI.Check(row, 16)
        cb:SetPoint("LEFT", row, "LEFT", 16, 0)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", cb, "RIGHT", 8, 0)
        row.label:SetWidth(row.lw - 48)
        cb:SetScript("OnClick", function(self) opts.onSet(self:GetChecked() and true or false); row:Refresh() end)
    end
    local fs = btn:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", 12, 0)
        fs:SetPoint("RIGHT", -12, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
    end
    local function Play(key)
        WF.Media.Play(key, opts.channel and opts.channel(), opts.custom and opts.custom())
    end
    btn:SetScript("OnClick", function()
        local items
        if kind == "sound" then
            items = WF.Media.SoundItems(opts.custom and opts.custom())
        elseif kind == "statusbar" then
            items = {}
            for _, n in ipairs(WF.Media.StatusbarList()) do items[#items + 1] = { text = n, value = n } end
        else
            items = {}
            for _, n in ipairs(WF.Media.FontList()) do items[#items + 1] = { text = n, value = n } end
        end
        UI.OpenList({
            title = kind == "sound" and "Select sound" or (kind == "statusbar" and "Select bar texture" or "Select font"),
            items = items, current = kind == "sound" and WF.Media.Normalize(get()) or get(),
            hint = kind == "sound" and "Left-click selects, right-click previews. Type a game sound name or ID to find Blizzard sounds." or nil,
            allowCustom = kind == "sound" and function(q) return WF.Media.SoundSearch(q) end or nil,
            onPick = function(v) set(v); row:Refresh(); if opts.onPicked then opts.onPicked(v) end end,
            onPreview = kind == "sound" and Play or nil,
        })
    end)
    if kind == "sound" then
        local test = UI.Button(row, "Test", 52, 22)
        row.test = test
        test:SetPoint("LEFT", btn, "RIGHT", 6, 0)
        test:SetScript("OnClick", function() Play(get()) end)
    end
    row.Refresh = function()
        btn:SetText(kind == "sound" and WF.Media.SoundName(get()) or (get() or ""))
        UI.FitWidth(btn, 90, row.half and 150 or 280, 30)
        if cb then
            local on = opts.onGet() and true or false
            cb:SetChecked(on)
            btn:SetAlpha(on and 1 or 0.45)
            if row.test then row.test:SetAlpha(on and 1 or 0.45) end
        end
    end
    return row
end

-- Sound block: "Play ..." toggle, the sound, and Test on one row.
-- onGet/onSet may be nil when the sound has no separate on/off switch.
function Section:Sound(label, tip, onGet, onSet, get, set, opts)
    opts = opts or {}
    if onGet then opts.onGet, opts.onSet = onGet, onSet end
    local row = self:Picker(label, tip, "sound", get, set, opts)
    return row
end

-- Row of buttons -------------------------------------------------------------------
function Section:Buttons(defs)
    local row = self:NewRow(34)
    local x = 16
    for _, d in ipairs(defs) do
        local b = UI.Button(row, d.text, d.width or 120, 24)
        b:Fit(28, 80)
        if d.primary then b:SetSelected(true) end
        b:SetPoint("LEFT", row, "LEFT", x, 0)
        b:SetScript("OnClick", d.fn)
        UI.Tip(b, d.text, d.tip)
        x = x + b:GetWidth() + 6
    end
    return row
end

-- Wrapped info text (text may be a function for live values) ------------------------
function Section:Info(text, lines)
    local row = self:NewRow(12 + (lines or 1) * 14)
    row:EnableMouse(false)
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -4)
    fs:SetPoint("TOPRIGHT", row, "TOPRIGHT", -16, -4)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    row.fs = fs
    row.Refresh = function()
        fs:SetText(type(text) == "function" and text() or text)
    end
    return row
end

-- Two 3x3 anchor-point grids ---------------------------------------------------------
local GRID = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }

function Section:PointGrids(label, tip, cap1, get1, set1, cap2, get2, set2)
    local row = self:NewRow(92, label, tip)
    local function Grid(x, caption, get, set)
        local cap = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cap:SetPoint("TOPLEFT", row, "TOPLEFT", x, -8)
        cap:SetText(caption)
        local cells = {}
        for i, p in ipairs(GRID) do
            local col, r = (i - 1) % 3, math.floor((i - 1) / 3)
            local b = UI.Button(row, "", 22, 18)
            b:SetPoint("TOPLEFT", row, "TOPLEFT", x + col * 24, -26 - r * 20)
            b:SetScript("OnClick", function() set(p); row:Refresh() end)
            cells[#cells + 1] = { btn = b, point = p }
        end
        return function()
            local cur = get()
            for _, c in ipairs(cells) do
                local on = (c.point == cur)
                c.btn:SetSelected(on)
            end
        end
    end
    local r1 = Grid(row.lw, cap1, get1, set1)
    local r2 = Grid(row.lw + 120, cap2, get2, set2)
    row.Refresh = function() r1(); r2() end
    return row
end

---------------------------------------------------------------------------
-- Make every control constructor failure-proof: a broken control becomes a
-- red line, the rest of the page still builds.
---------------------------------------------------------------------------
for _, name in ipairs({ "Checkbox", "Slider", "Stepper", "Segmented", "Input", "Color",
                        "Picker", "Sound", "Colors", "Buttons", "Info", "PointGrids", "Custom" }) do
    local raw = Section[name]
    Section[name] = function(self, ...)
        local ok, res = pcall(raw, self, ...)
        if ok then return res end
        WF.Report("widget " .. name, res)
        local row = self:NewRow(24)
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 16, 0)
        fs:SetTextColor(1, 0.35, 0.35)
        fs:SetText("[" .. name .. " failed: " .. tostring(res) .. "]")
        row.Refresh = function() end
        return row
    end
end
end

do -- Window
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
end

do -- Minimap
--[[
    OGSG Quality of Life - Minimap button
    A small round button on the minimap: left-click opens the window, drag moves it
    around the minimap edge. Self-contained (no library). The position follows the
    cursor only while it is being dragged; at rest the button runs no code.
]]

local _, WF = ...
local UI = WF.UI
local C = UI.colors

local ICON = "Interface\\AddOns\\OGSGQualityOfLife\\Media\\logo"
local btn

local function Settings()
    local s = WF.acct and WF.acct.ui and WF.acct.ui.minimap
    return s or { angle = 200, hide = false }
end

local function Place()
    if not btn then return end
    local s = Settings()
    local rad = math.rad(s.angle or 200)
    local w = (Minimap:GetWidth() or 140) / 2 + 5
    local x, y = math.cos(rad) * w, math.sin(rad) * w
    -- square minimaps: stay on the edge
    local shape = _G.GetMinimapShape and _G.GetMinimapShape() or "ROUND"
    if shape == "SQUARE" then
        local half = (Minimap:GetWidth() or 140) / 2 + 5
        local m = math.max(math.abs(x), math.abs(y))
        if m > 0 then x, y = x / m * half, y / m * half end
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function DragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not (mx and cx and scale and scale > 0) then return end
    local atan2 = math.atan2 or math.atan
    Settings().angle = math.deg(atan2(cy / scale - my, cx / scale - mx))
    Place()
end

function UI.UpdateMinimap()
    if not btn then return end
    btn:SetShown(not Settings().hide)
    Place()
end

function UI.BuildMinimap()
    if btn or not Minimap then return end
    btn = CreateFrame("Button", "OGSGQualityOfLifeMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

-- ======================================================================================
--  CREDIT: LibDBIcon-1.0
--
--  The button size, the background / icon / border textures and their offsets follow the standard minimap
--  button layout used by LibDBIcon-1.0. No library code is included.
--  https://www.curseforge.com/wow/addons/libdbicon-1-0
-- ======================================================================================
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 5, -5)
    icon:SetTexture(ICON)
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:SetScript("OnClick", function() UI.Toggle() end)
    btn:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        GameTooltip:Hide()
        self:SetScript("OnUpdate", DragUpdate)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("OGSG Quality of Life", C.gold[1], C.gold[2], C.gold[3])
        GameTooltip:AddLine("Click to open", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Drag to move", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    UI.UpdateMinimap()
end
end
