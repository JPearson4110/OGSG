--[[
    No Target Alert - Options
    Three settings pages: General, Targeting, Distance.
]]

local _, WF = ...
local ns = WF.ModNS("nta")
local UI = ns.UI
local P = ns.Placement
local O = {}
ns.Options = O

function O.RefreshAll()
    if WF.UI and WF.UI.RefreshWindow then WF.UI.RefreshWindow() end
end

local function Open(key)
    if WF.UI then WF.UI.Open("nta", key) end
end
O.Open = Open

---------------------------------------------------------------------------
-- Shared: position section
---------------------------------------------------------------------------
local function AnchorItems()
    local items = { { text = "Screen (UIParent)", value = "" } }
    for _, g in ipairs(P.ScanFrames(true)) do
        if #g.names > 0 then
            items[#items + 1] = { header = true, text = g.label .. "  (" .. #g.names .. ")" }
            for _, n in ipairs(g.names) do items[#items + 1] = { text = n, value = n } end
        end
    end
    return items
end

local function MatchItems()
    local items = {
        { text = "Off (use the sizes above)", value = "" },
        { text = "The frame it is anchored to", value = "@anchor" },
    }
    for _, g in ipairs(P.ScanFrames(true)) do
        if #g.names > 0 then
            items[#items + 1] = { header = true, text = g.label .. "  (" .. #g.names .. ")" }
            for _, n in ipairs(g.names) do items[#items + 1] = { text = n, value = n } end
        end
    end
    return items
end

local function MatchRow(sec, key, label, tip, field)
    local row = sec:NewRow(30, label, tip)
    local btn = UI.Button(row, "", 260, 24)
    btn:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    local bfs = btn:GetFontString()
    if bfs then
        bfs:ClearAllPoints(); bfs:SetPoint("LEFT", 10, 0); bfs:SetPoint("RIGHT", -10, 0); bfs:SetJustifyH("LEFT"); bfs:SetWordWrap(false)
    end
    local function d() return P.Get(key).sizeDB() end
    btn:SetScript("OnClick", function()
        UI.OpenList({
            title = label, items = MatchItems(), current = d()[field],
            hint = "Pick a frame to copy its size from, or type an exact frame name.",
            allowCustom = function(q)
                if q ~= "" and P.Resolve(q) and q ~= "UIParent" then return { text = "Use frame: " .. q, value = q } end
            end,
            onPick = function(v)
                d()[field] = v
                P.Apply(P.Get(key)); P.RefreshMatchPoll(); P.Notify()
            end,
        })
    end)
    row.Refresh = function()
        local v = d()[field] or ""
        if v == "" then btn:SetText("Off")
        elseif v == "@anchor" then
            local r = P.Get(key).getPos().rel
            btn:SetText(r ~= "" and ("Anchored frame: " .. r) or "Anchored frame (anchor to a frame first)")
        elseif not P.Resolve(v) then btn:SetText(v .. "  (not loaded)")
        else btn:SetText(v) end
        UI.FitWidth(btn, 100, row.half and 220 or 340, 28)
    end
end

local function AddElementSection(page, key, title, minW, minH, autoNote)
    local function d() return P.Get(key).sizeDB() end
    local function reapply() P.Apply(P.Get(key)); if P.Get(key).onResize then P.Get(key).onResize() end; P.Notify() end
    local function E() return P.Get(key) end
    local function pos() return E().getPos() end
    local sec = page:Section(title, "size, anchor and offsets")

    sec:Cols(function()
        sec:Slider("Width", "Width in UI units." .. (autoNote or ""), minW, 800, 1,
            function() return d().width end, function(v) d().width = v; reapply() end)
        sec:Slider("Height", "Height in UI units." .. (autoNote or ""), minH, 200, 1,
            function() return d().height end, function(v) d().height = v; reapply() end)
        MatchRow(sec, key, "Match width", "Copy the width of another frame (for example an EllesmereUI unit frame or action bar) and follow it when it changes. Overrides the width above.", "matchW")
        MatchRow(sec, key, "Match height", "Copy the height of another frame and follow it. Overrides the height above.", "matchH")
    end)

    local row = sec:NewRow(42, "Anchor to",
        "Attach to the screen, or to any frame from ElvUI, EllesmereUI, Blizzard or another addon. The element then moves with that frame. Use Pick on screen, or type a frame name in the list.")
    local btn = UI.Button(row, "", 220, 26)
    btn:SetPoint("LEFT", row, "LEFT", row.lw, 0)
    local bfs = btn:GetFontString()
    if bfs then
        bfs:ClearAllPoints()
        bfs:SetPoint("LEFT", 12, 0)
        bfs:SetPoint("RIGHT", -12, 0)
        bfs:SetJustifyH("LEFT")
    end
    btn:SetScript("OnClick", function()
        UI.OpenList({
            title = "Anchor to frame",
            items = AnchorItems(),
            current = pos().rel,
            hint = "Type to search, or type an exact frame name to use it.",
            allowCustom = function(q)
                if q ~= "" and P.Resolve(q) and q ~= "UIParent" then
                    return { text = "Use frame: " .. q, value = q }
                end
            end,
            onPick = function(v) P.Reanchor(E(), v, pos().point, pos().relPoint) end,
        })
    end)
    local pick = UI.Button(row, "Pick on screen", 110, 26)
    pick:SetPoint("LEFT", btn, "RIGHT", 8, 0)
    pick:SetScript("OnClick", function()
        P.PickFrame(function(name) P.Reanchor(E(), name, pos().point, pos().relPoint) end)
    end)
    row.Refresh = function()
        local r = pos().rel
        if r == "" then btn:SetText("Screen (UIParent)")
        elseif not P.Resolve(r) then btn:SetText(r .. "  (not loaded)")
        else btn:SetText(r) end
        UI.FitWidth(btn, 140, 320, 30)
    end

    sec:PointGrids("Anchor points",
        "Which point of this element attaches to which point of the anchor frame. Changing a point keeps the element where it is on screen.",
        "This element", function() return pos().point end,
        function(p) P.Reanchor(E(), pos().rel, p, pos().relPoint) end,
        "Anchor frame", function() return pos().relPoint end,
        function(p) P.Reanchor(E(), pos().rel, pos().point, p) end)

    sec:Cols(function()
        sec:Stepper("X offset", "Horizontal offset in UI units. Shift = 10, mouse wheel works too.", -3000, 3000, 1,
            function() return pos().x end, function(v) P.SetOffset(E(), v, pos().y) end)
        sec:Stepper("Y offset", "Vertical offset in UI units. Shift = 10, mouse wheel works too.", -3000, 3000, 1,
            function() return pos().y end, function(v) P.SetOffset(E(), pos().x, v) end)
    end)

    sec:Buttons({
        { text = "Move & preview", width = 150,
          tip = "Closes this window so you can drag just this element, snap it to nearby ElvUI frames, and nudge it with the arrow keys. Hold ALT while dropping to skip snapping.",
          fn = function()
              if ns.db[key].enabled then P.SetPositionMode(true, key) else ns.Print("This feature is turned off.") end
          end },
        { text = "Reset position", width = 130, fn = function() P.Reset(E()) end },
    })
end

---------------------------------------------------------------------------
-- Live previews (inside the Targeting / Distance pages)
---------------------------------------------------------------------------
local previews = {}
function O.Preview()
    for _, fn in ipairs(previews) do pcall(fn) end
end

local function MessagePreview(page)
    page:Pin(88, function(row)
        local bg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        bg:SetPoint("TOPLEFT", 16, -6); bg:SetPoint("BOTTOMRIGHT", -16, 6)
        bg:SetColorTexture(0.02, 0.03, 0.05, 0.9)
        local fs = row:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("CENTER", bg, "CENTER")
        local cap = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cap:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -6, 4)
        cap:SetText("live preview")
        local function Update()
            local db = ns.db.target
            local size = math.min(70, math.max(10, db.fontSize * db.scale))
            fs:SetFont(ns.ResolveFont(db.fontName), size, db.outline)
            fs:SetText(db.text ~= "" and db.text or " ")
            fs:SetTextColor(db.color.r, db.color.g, db.color.b, db.color.a or 1)
        end
        row.Refresh = Update
        previews[#previews + 1] = function() if row:IsVisible() then Update() end end
    end)
end

local function BarPreview(page)
    page:Pin(100, function(row)
        local D = ns.Distance
        local holder = CreateFrame("Frame", nil, row)
        holder:SetPoint("TOP", row, "TOP", 0, -44)
        holder:SetSize(300, 16)
        local edge = holder:CreateTexture(nil, "BACKGROUND", nil, -1)
        edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
        local bgt = holder:CreateTexture(nil, "BACKGROUND")
        bgt:SetAllPoints()
        local info = row:CreateFontString(nil, "OVERLAY")
        local cap = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cap:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -20, 6)
        cap:SetText("sample - the bar always covers 0-40 yd")
        local zones, pticks = {}, {}

        local function Update()
            local db = ns.db.range
            local W = holder:GetWidth()
            local B = D.WarnRange()
            local function Col(tex, c) tex:SetColorTexture(c.r, c.g, c.b, c.a or 1) end
            Col(bgt, D.FIXED.bg); Col(edge, D.FIXED.border); edge:SetShown(db.borderOn and true or false)
            info:SetFont(ns.ResolveFont(db.fontName), math.min(db.textSize, 22), "OUTLINE")
            D.PlaceText(info, holder, db)
            -- a sample target sweeping through the blocks
            local d = (math.sin(GetTime() * 0.8) + 1) / 2 * D.MAX
            local lo = math.floor(d / 5) * 5
            local hi = lo + 5
            local alerting = (db.mode == "within") and hi <= B or (db.mode ~= "within") and lo >= B
            local current = D.CurrentZone(lo, hi, B, alerting)
            D.PaintZones(zones, holder, W, B, current)
            D.PaintTicks(pticks, holder, W, holder:GetHeight(), B)
            info:SetTextColor(D.TextColor(current))
            info:SetText(string.format("%d-%d yd", lo, hi))
        end
        row.Refresh = Update
        row:SetScript("OnUpdate", function(self, e)
            self.acc = (self.acc or 0) + e
            if self.acc > 0.1 then self.acc = 0; Update() end
        end)
        holder:SetWidth(300)
    end)
end

---------------------------------------------------------------------------
-- Main page: lock / unlock / preview, placement, status
---------------------------------------------------------------------------
local function SuiteLine(label)
    for _, g in ipairs(P.ScanFrames()) do
        if g.label == label then
            if #g.names > 0 then
                return "|cff33ff66Detected|r  -  " .. #g.names .. " frames available to anchor and snap to."
            end
            return "|cff9a9a9aNot detected|r"
        end
    end
    return ""
end

local function EllesmereLine()
    local st = P.EllesmereStatus()
    if st == "on" then
        return "|cff33ff66Connected|r  -  move these in EllesmereUI's Unlock Mode (look for \"No Target Alert\")."
    elseif st == "pending" then
        return "|cffffd100Waiting|r  -  EllesmereUI found, registering..."
    elseif st == "off" then
        return "|cff9a9a9aOff|r  -  tick the box above to use EllesmereUI's Unlock Mode."
    elseif st == "noapi" then
        return "|cffff8040Found, but this version has no Unlock Mode API|r  -  use the unlock button above instead."
    end
    return "|cff9a9a9aNot detected|r"
end

local function BuildGeneral(page)
    local sec = page:Section("Features", "turn each part on or off on its own")
    sec:Cols(function()
        sec:Checkbox("Targeting alert",
            "A message and sound when you are in combat with no attackable target. Independent of the range bar.",
            function() return ns.db.target.enabled end,
            function(v) ns.SetFeature("target", v) end)
        sec:Checkbox("Range bar",
            "The distance bar and range warning. Turn it off for classes that do not need range. Independent of the targeting alert.",
            function() return ns.db.range.enabled end,
            function(v) ns.SetFeature("range", v) end)
    end)
    sec:Info("Each feature has its own settings page. A feature that is off shows nothing, plays nothing and is skipped when you place things.", 2)

    sec = page:Section("Lock & preview", "move and see everything on screen")
    sec:Info("Unlock to drag the message and the distance bar where you want them. While unlocked, each feature that is on is visible as a preview, with a simulated moving target on the bar.", 2)
    sec:Buttons({
        { text = "Unlock & move all", primary = true, width = 170,
          tip = "Closes this window and shows the elements that are on so you can drag them. Click Done (or press ESC) to lock again.",
          fn = function()
              local t, r = ns.db.target.enabled, ns.db.range.enabled
              if t and not r then P.SetPositionMode(true, "target")
              elseif r and not t then P.SetPositionMode(true, "range")
              elseif t or r then P.SetPositionMode(true)
              else ns.Print("Turn on the targeting alert or the range bar first.") end
          end },
        { text = "Reset all positions", width = 170,
          fn = function() P.Reset(P.Get("target")); P.Reset(P.Get("range")) end },
    })
    sec:Cols(function()
        for _, e in ipairs({ { "target", "Message" }, { "range", "Distance bar" } }) do
            sec:Custom(32, function(row)
                local l = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                l:SetPoint("LEFT", 16, 0); l:SetText(e[2])
                local b = UI.Button(row, "Move & preview", 124, 24)
                b:SetPoint("LEFT", row, "LEFT", row.lw, 0)
                b:SetScript("OnClick", function()
                    if ns.db[e[1]].enabled then P.SetPositionMode(true, e[1]) else ns.Print(e[2] .. " is turned off.") end
                end)
                local r = UI.Button(row, "Reset", 60, 24)
                r:SetPoint("LEFT", b, "RIGHT", 6, 0)
                r:SetScript("OnClick", function() P.Reset(P.Get(e[1])) end)
            end, e[2], "Move " .. e[2]:lower() .. " on screen, or put it back where it started.")
        end
    end)

    sec = page:Section("Status")
    sec:Checkbox("Also work in the open world",
        "Off: only inside instances (delves, Mythic+, dungeons, scenarios, lairs, raids). On: also while out in the world.",
        function() return ns.db.world end,
        function(v) ns.db.world = v; ns.Evaluate() end)
    sec:Info("The message only appears in combat. The range bar follows any attackable target.", 1)


    sec = page:Section("Snapping and EllesmereUI", "ElvUI frames, Unlock Mode")
    sec:Cols(function()
    sec:Checkbox("Snap to nearby frames",
        "When you drop an element close to an ElvUI (or Blizzard) frame, it attaches to it above, below, beside or centred, and follows it from then on. Pull it away to detach. Hold ALT while dropping to place freely.",
        function() return ns.db.snapEnabled end,
        function(v) ns.db.snapEnabled = v end)
    sec:Slider("Snap distance", "How close (in UI units) an element must be to a frame to snap.", 10, 120, 5,
        function() return ns.db.snapDistance end,
        function(v) ns.db.snapDistance = v end)
    end)
    sec:Checkbox("Show in EllesmereUI's Unlock Mode",
        "Registers the targeting message and the distance bar with EllesmereUI, so you can move, snap and anchor them there like any EllesmereUI element.",
        function() return ns.db.ellesmere end,
        function(v) P.SetEllesmere(v) end)
    sec:Info(function()
        return "ElvUI:  " .. SuiteLine("ElvUI") .. "\nEllesmereUI:  " .. EllesmereLine()
    end, 2)

    sec = page:Section("Help")
    sec:Buttons({
        { text = "Test targeting sound", width = 170, fn = function() ns.Targeting.TestSound() end },
        { text = "Print diagnostics", width = 170, tip = "Prints what the addon sees (combat, zone, target, sound, range marks) to chat. Useful if something does not trigger.",
          fn = function() ns.Targeting.Debug(); ns.Distance.Debug() end },
    })
    sec:Info("Commands:  /ogsg nta (open)   /ogsg nta move   /ogsg nta world   /ogsg nta alert   /ogsg nta range   /ogsg nta sound   /ogsg nta debug   /ogsg nta toggle   /ogsg nta reset", 2)
end

---------------------------------------------------------------------------
-- Targeting
---------------------------------------------------------------------------
local function BuildTargeting(page)
    local function db() return ns.db.target end

    MessagePreview(page)

    -- Look first (right under the preview), then behaviour, then size and position.
    local sec = page:Section("Message", "text, font and colour")
    sec:Cols(function()
        sec:Input("Message text", "The text shown. Default is No Target.",
            function() return db().text end,
            function(v) db().text = v; ns.Targeting.Apply() end, 80)
        sec:Color("Text colour", "Click to choose colour and opacity.",
            function() return db().color end,
            function(r, g, b, a) local c = db().color; c.r, c.g, c.b, c.a = r, g, b, a; ns.Targeting.Apply() end)
        sec:Picker("Font", "The game fonts are always listed, and every font from SharedMedia too.", "font",
            function() return db().fontName end,
            function(v) db().fontName = v; ns.Targeting.Apply() end)
        sec:Segmented("Outline", "Text outline style.", {
            { text = "None", value = "" }, { text = "Outline", value = "OUTLINE" },
            { text = "Thick", value = "THICKOUTLINE" } },
            function() return db().outline end,
            function(v) db().outline = v; ns.Targeting.Apply() end)
        sec:Slider("Font size", "Size of the message text.", 10, 150, 1,
            function() return db().fontSize end,
            function(v) db().fontSize = v; ns.Targeting.Apply() end)
        sec:Slider("Overall scale", "Scales the whole message.", 0.5, 3, 0.05,
            function() return db().scale end,
            function(v) db().scale = v; ns.Targeting.Apply() end)
    end)

    AddElementSection(page, "target", "Size and position", 0, 0, " 0 sizes the frame to the text.")

    sec = page:Section("Alert and sound", "when it appears and what plays")
    sec:Checkbox("Enable the no-target alert",
        "Show the message and play the sound when you are in combat without an attackable target. Independent of the range bar.",
        function() return db().enabled end,
        function(v) ns.SetFeature("target", v) end)
    sec:Sound("Play a sound", "Plays when the alert appears. Click the sound to search by name; type a game sound name or ID to use a Blizzard sound; right-click a sound in the list to preview it.",
        function() return db().soundEnabled end, function(v) db().soundEnabled = v end,
        function() return db().soundName end, function(v) db().soundName = v end)
    sec:Slider("Repeat every (s)", "0 plays once each time the alert appears; above 0 repeats while it stays up.", 0, 15, 1,
        function() return db().repeatSecs end,
        function(v) db().repeatSecs = v end)
end

---------------------------------------------------------------------------
-- Distance
---------------------------------------------------------------------------
local function BuildDistance(page)
    local function db() return ns.db.range end
    local D = ns.Distance

    BarPreview(page)

    -- Everything that changes how the bar looks sits right under the preview.
    local function ColorItem(label, key)
        return { label = label, get = function() return db()[key] end,
                 set = function(r, g, b, a) local c = db()[key]; c.r, c.g, c.b, c.a = r, g, b, a; D.Apply() end }
    end
    local sec = page:Section("Bar", "how the bar looks")
    sec:Colors("Colours", "The three colours of the bar, opacity included. The whole bar turns the out of range colour when the target is out of range.", {
        ColorItem("In range", "colSafe"), ColorItem("Warning", "colWarn"), ColorItem("Out of range", "colAlert") })
    sec:Cols(function()
        sec:Picker("Bar texture", "Solid is a flat colour. Textures from SharedMedia (ElvUI, EllesmereUI and others) are listed too.", "statusbar",
            function() return db().barTexture or "Solid" end,
            function(v) db().barTexture = v; D.Apply() end)
        sec:Slider("Warning block (yd)", "How many yards before the limit the bar turns to the warning colour. 0 = no warning block.", 0, 15, 1,
            function() return db().warnMargin end,
            function(v) db().warnMargin = v; D.Apply() end)
        sec:Checkbox("Border around the bar", nil,
            function() return db().borderOn end,
            function(v) db().borderOn = v; D.Apply() end)
        sec:Buttons({ { text = "Reset colours", width = 120, fn = function()
            for _, k in ipairs({ "colSafe", "colWarn", "colAlert" }) do
                db()[k] = ns.DeepCopy(ns.DEFAULTS.range[k])
            end
            D.Apply(); page:Refresh()
        end } })
    end)

    sec = page:Section("Range text", "always shows the distance to your target, for example 20-25 yd")
    local function Choice(label, tip, list, get, set)
        sec:Custom(30, function(row)
            local b = UI.Button(row, "", 150, 24)
            b:SetPoint("LEFT", row, "LEFT", row.lw, 0)
            local fs = b:GetFontString()
            if fs then fs:ClearAllPoints(); fs:SetPoint("LEFT", 10, 0); fs:SetPoint("RIGHT", -10, 0); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end
            local l = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            l:SetPoint("LEFT", 16, 0); l:SetText(label)
            local function name() for _, c in ipairs(list) do if c[2] == get() then return c[1] end end return "?" end
            b:SetScript("OnClick", function()
                local items = {}
                for _, c in ipairs(list) do items[#items + 1] = { text = c[1], value = c[2] } end
                UI.OpenList({ title = label, items = items, current = get(),
                    onPick = function(v) set(v); row:Refresh() end })
            end)
            row.Refresh = function() b:SetText(name()); UI.FitWidth(b, 90, 170, 28) end
        end, label, tip)
    end
    sec:Cols(function()
        sec:Checkbox("Text uses the block colour", "On: the text turns the in range, warning or out of range colour with the bar. Off: it always uses the colour chosen next to it.",
            function() return db().textMatch ~= false end,
            function(v) db().textMatch = v; D.Apply(); page:Refresh() end)
        sec:Colors("Text colour", "Used when the text does not follow the block colour.", {
            { label = "Text", get = function() return db().textColor end,
              set = function(r, g, b, a) local c = db().textColor; c.r, c.g, c.b, c.a = r, g, b, a; D.Apply() end } })
        Choice("Text position", "Where the yardage text sits relative to the bar.", D.TEXT_POS_CHOICES,
            function() return db().textPos end, function(v) db().textPos = v; D.Apply() end)
        sec:Picker("Text font", "The game fonts are always listed, and every font from SharedMedia too.", "font",
            function() return db().fontName end, function(v) db().fontName = v; D.Apply() end)
        sec:Slider("Text size", "Font size of the range text.", 8, 40, 1,
            function() return db().textSize end, function(v) db().textSize = v; D.Apply() end)
        sec:Slider("Text X", "Fine-tune the range text sideways.", -200, 200, 1,
            function() return db().textX end, function(v) db().textX = v; D.Apply() end)
        sec:Slider("Text Y", "Fine-tune the range text up or down.", -100, 100, 1,
            function() return db().textY end, function(v) db().textY = v; D.Apply() end)
    end)

    AddElementSection(page, "range", "Size and position", 120, 8)

    sec = page:Section("Range", "how far counts as in range, and when to warn")
    sec:Cols(function()
        sec:Checkbox("Use class default",
            "Typical max engagement range for your class and spec: 5 yd melee, 40 yd most casters, 25 yd Evoker and Devourer, 30 yd Holy Paladin.",
            function() return db().useDefault end,
            function(v) db().useDefault = v; ns.Evaluate(); O.Preview() end)
        sec:Slider("Custom (yards)", "Used when the class default is off (5-40). Snaps to the nearest confirmed mark.", 5, 40, 1,
            function() return db().custom end,
            function(v) db().custom = v; ns.Evaluate(); O.Preview() end)
    end)
    sec:Segmented("Warn when target is",
        "Beyond: warn once the target is past the range, meaning you are out of range. Within: warn once the target is inside it.", {
        { text = "Beyond range", value = "beyond" }, { text = "Within range", value = "within" } },
        function() return db().mode end,
        function(v) db().mode = v; ns.Evaluate(); O.Preview() end)

    sec = page:Section("Alert and sound", "what plays when the target crosses the range")
    sec:Cols(function()
        sec:Checkbox("Enable range bar",
            "The bar follows any attackable target. The warning sound only plays in combat inside instances (or anywhere if open world is enabled).",
            function() return db().enabled end,
            function(v) ns.SetFeature("range", v) end)
        sec:Checkbox("Show the bar", "Off hides the bar itself. The range text still shows the distance to your target, and the warning sound still plays.",
            function() return db().showBar end,
            function(v) db().showBar = v; ns.Evaluate() end)
    end)
    sec:Sound("Play warning sound", "Plays when the target crosses the range. Click the sound to search by name; type a game sound name or ID to use a Blizzard sound; right-click a sound in the list to preview it.",
        function() return db().sound end, function(v) db().sound = v end,
        function() return db().soundName end, function(v) db().soundName = v end)
    sec:Slider("Repeat every (s)", "0 plays once each time you cross the range; above 0 repeats while it applies.", 0, 10, 1,
        function() return db().repeatSecs end,
        function(v) db().repeatSecs = v end)
    sec:Checkbox("Exact 5-yard steps (item checks)",
        "Uses well-known range items so the range text can show 20-25, 25-30, 30-35 and 35-40 yd. Turn off to use only the ranges of your own spells.",
        function() return db().steps ~= false end,
        function(v) db().steps = v; D.RequestRescan() end)

    -- Reference information last.
    sec = page:Section("Spell info", "what is measuring your range right now")
    sec:Info(function()
        local def = "Your class default: |cffffd100" .. D.ClassDefaultRange() .. " yd|r.  "
        if #D.marks == 0 then
            return def .. "No range marks found yet for this character and spec. They are read from your spellbook."
        end
        return def .. "Marks available: |cffffd100" .. table.concat(D.marks, ", ")
            .. " yd|r. The warning snaps to the nearest mark."
    end, 2)
    sec:Info(function() return "Status: |cffffd100" .. D.Reason() .. "|r" end, 1)
    sec:Info(function() return D.RangeReport() end, 11)
end

---------------------------------------------------------------------------
-- Pages handed to the window
---------------------------------------------------------------------------
O.pages = {
    { key = "general",   name = "Setup", desc = "Features, lock and preview, snapping",
      build = function(page) BuildGeneral(page) end },
    { key = "targeting", name = "Targeting", desc = "Message, sound, size and position",
      build = function(page) BuildTargeting(page) end },
    { key = "distance",  name = "Distance", desc = "Range bar, warning, size and position",
      build = function(page) BuildDistance(page) end },
}

-- Slash commands: /ogsg nta world|range|sound|debug|toggle|reset|move ; anything else opens the page.
function O.Slash(_, msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "move" or msg == "unlock" or msg == "test" then
        P.SetPositionMode(not ns.state.unlocked)
    elseif msg == "world" then
        ns.db.world = not ns.db.world; ns.Evaluate()
        ns.Print("open world " .. (ns.db.world and "enabled" or "disabled"))
    elseif msg == "alert" then
        ns.SetFeature("target", not ns.db.target.enabled)
        ns.Print("targeting alert " .. (ns.db.target.enabled and "enabled" or "disabled"))
    elseif msg == "range" then
        ns.SetFeature("range", not ns.db.range.enabled)
        ns.Print("range warning " .. (ns.db.range.enabled and "enabled" or "disabled"))
    elseif msg == "debug" then
        ns.Targeting.Debug(); ns.Distance.Debug()
    elseif msg == "sound" then
        ns.Targeting.TestSound()
    elseif msg == "toggle" then
        WF.Modules.SetEnabled(WF.Modules.Get("nta"), not ns.db.enabled)
        ns.Print(ns.db.enabled and "enabled" or "disabled")
    elseif msg == "reset" then
        P.Reset(P.Get("target")); P.Reset(P.Get("range"))
        ns.Print("positions reset")
    else
        return false
    end
    return true
end
