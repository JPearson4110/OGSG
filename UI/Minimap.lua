--[[
    OGSG Quality of Life - Minimap button
    A small round button on the minimap: left-click opens the window, drag moves it
    around the minimap edge. Self-contained (no library). The position follows the
    cursor only while it is being dragged; at rest the button runs no code.
]]

local _, WF = ...
local UI = WF.UI
local C = UI.colors

local ICON = "Interface\\AddOns\\OGSGQualityOfLife\\Media\\Icons\\logo"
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
