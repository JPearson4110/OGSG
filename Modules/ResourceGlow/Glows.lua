--[[
    Resource Glow - procedural glow renderer for wide, thin bars.
    It only touches frames this module created (pooled textures, one OnUpdate
    per visible glow), so EllesmereUI updates cannot break the animations.
]]

local _, WF = ...
local ns = WF.ModNS("rglow")

-- Self-contained glow renderer made for wide, thin bars. It only touches frames
-- that this addon created, so EllesmereUI updates cannot break the animations.

local Glows = {}
ns.Glows = Glows

Glows.STYLES = {
    { key = "pixel",   label = "Pixel",   uses = { thickness = true, speed = true, lines = true, length = true } },
    { key = "solid",   label = "Solid",   uses = { thickness = true } },
    { key = "pulse",   label = "Pulse",   uses = { thickness = true, speed = true } },
    { key = "halo",    label = "Halo",    uses = { thickness = true, speed = true } },
    { key = "sparkle", label = "Sparkle", uses = { speed = true, lines = true, sparkleSize = true } },
}

local SPARKLE_TEXTURE = "Interface\\Cooldown\\star4"
local TWO_PI = math.pi * 2
local floor, min, max, cos, sin = math.floor, math.min, math.max, math.cos, math.sin
local issecret = WF.issecret

local data = setmetatable({}, { __mode = "k" })

local function GetData(holder)
    local d = data[holder]
    if not d then
        local canvas = CreateFrame("Frame", nil, holder)
        canvas:SetAllPoints(holder)
        d = { canvas = canvas, pool = {}, used = 0 }
        data[holder] = d
    end
    return d
end

local function NextTexture(d)
    d.used = d.used + 1
    local t = d.pool[d.used]
    if not t then
        t = d.canvas:CreateTexture(nil, "OVERLAY")
        d.pool[d.used] = t
    end
    t:ClearAllPoints()
    t:Show()
    return t
end

local function HideFrom(d, first)
    for i = first, #d.pool do d.pool[i]:Hide() end
end

local function Solid(t, c, alpha)
    t:SetBlendMode("BLEND")
    t:SetTexCoord(0, 1, 0, 1)
    t:SetColorTexture(c.r, c.g, c.b, alpha)
end

-- One rectangular ring, `size` thick, starting `offset` outside the holder.
local function Ring(d, c, alpha, offset, size)
    local canvas, outer = d.canvas, offset + size
    local top = NextTexture(d)
    Solid(top, c, alpha)
    top:SetPoint("TOPLEFT", canvas, "TOPLEFT", -outer, outer)
    top:SetPoint("BOTTOMRIGHT", canvas, "TOPRIGHT", outer, offset)

    local bottom = NextTexture(d)
    Solid(bottom, c, alpha)
    bottom:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", -outer, -offset)
    bottom:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", outer, -outer)

    local left = NextTexture(d)
    Solid(left, c, alpha)
    left:SetPoint("TOPLEFT", canvas, "TOPLEFT", -outer, offset)
    left:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMLEFT", -offset, -offset)

    local right = NextTexture(d)
    Solid(right, c, alpha)
    right:SetPoint("TOPLEFT", canvas, "TOPRIGHT", offset, offset)
    right:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", outer, -offset)
end

local function CanvasSize(d)
    local w, h = d.canvas:GetSize()
    if issecret(w) or issecret(h) or not w or not h or w <= 0 or h <= 0 then return nil end
    return w, h
end

-- Pixel segments walk a rectangle whose corners are (0,0) top-left and (W,-H)
-- bottom-right. `pos` is the distance travelled clockwise from the top-left.
local function DrawPixels(d, cfg)
    local w, h = CanvasSize(d)
    if not w then HideFrom(d, 1) return end
    local th = cfg.thickness
    local W, H = w + th * 2, h + th * 2
    local perimeter = 2 * (W + H)
    local count = cfg.lines
    local length = min(cfg.length, perimeter / count * 0.85)
    d.used = 0
    for i = 1, count do
        local pos = ((d.phase + (i - 1) / count) % 1) * perimeter
        local remaining = length
        -- A segment can wrap several corners on a thin bar.
        for _ = 1, 6 do
            if remaining <= 0.01 then break end
            pos = pos % perimeter
            local x, y, sw, sh, piece
            if pos < W then
                piece = min(remaining, W - pos)
                x, y, sw, sh = pos, 0, piece, th
            elseif pos < W + H then
                local along = pos - W
                piece = min(remaining, H - along)
                x, y, sw, sh = W - th, -along, th, piece
            elseif pos < 2 * W + H then
                local along = pos - W - H
                piece = min(remaining, W - along)
                x, y, sw, sh = W - along - piece, -(H - th), piece, th
            else
                local along = pos - 2 * W - H
                piece = min(remaining, H - along)
                x, y, sw, sh = 0, -(H - along - piece), th, piece
            end
            if piece <= 0.01 then
                pos = pos + 0.02
            else
                local t = NextTexture(d)
                Solid(t, cfg.color, cfg.color.a)
                t:SetSize(sw, sh)
                t:SetPoint("TOPLEFT", d.canvas, "TOPLEFT", x - th, y + th)
                pos = pos + piece
                remaining = remaining - piece
            end
        end
    end
    HideFrom(d, d.used + 1)
end

local function PointOnPerimeter(pos, W, H)
    if pos < W then return pos, 0 end
    if pos < W + H then return W, -(pos - W) end
    if pos < 2 * W + H then return W - (pos - W - H), -H end
    return 0, -(H - (pos - 2 * W - H))
end

local function DrawSparkles(d, cfg)
    local w, h = CanvasSize(d)
    if not w then HideFrom(d, 1) return end
    local perimeter = 2 * (w + h)
    local count = cfg.lines
    local c = cfg.color
    d.used = 0
    for i = 1, count do
        local frac = (i - 1) / count
        local x, y = PointOnPerimeter(((d.phase + frac) % 1) * perimeter, w, h)
        local twinkle = 0.75 + 0.25 * sin((d.clock * 6) + i * 1.7)
        local size = cfg.sparkleSize * ((i % 2 == 0) and 0.7 or 1) * twinkle
        local t = NextTexture(d)
        t:SetTexture(SPARKLE_TEXTURE)
        t:SetBlendMode("ADD")
        t:SetVertexColor(c.r, c.g, c.b, c.a)
        t:SetSize(size * 1.6, size * 1.6)
        t:SetPoint("CENTER", d.canvas, "TOPLEFT", x, y)
    end
    HideFrom(d, d.used + 1)
end

local function OnUpdate(holder, elapsed)
    local d = data[holder]
    local cfg = d and d.cfg
    if not cfg then return end
    d.clock = d.clock + elapsed
    d.accum = d.accum + elapsed
    if d.accum < 0.016 then return end
    local step = d.accum
    d.accum = 0
    if d.style == "pixel" then
        d.phase = (d.phase + step * cfg.speed * 0.25) % 1
        DrawPixels(d, cfg)
    elseif d.style == "sparkle" then
        d.phase = (d.phase + step * cfg.speed * 0.2) % 1
        DrawSparkles(d, cfg)
    else
        local wave = 0.5 + 0.5 * cos(d.clock * cfg.speed * TWO_PI)
        local floorAlpha = (d.style == "halo") and 0.45 or 0.2
        d.canvas:SetAlpha(floorAlpha + (1 - floorAlpha) * wave)
    end
end

local function Signature(cfg)
    local c = cfg.color
    return table.concat({ cfg.style, c.r, c.g, c.b, c.a, cfg.thickness, cfg.speed,
        cfg.lines, cfg.length, cfg.sparkleSize }, "|")
end

-- Safe to call repeatedly: the animation only restarts when settings change.
function Glows.Apply(holder, cfg)
    local d = GetData(holder)
    local signature = Signature(cfg)
    d.cfg = cfg
    if d.signature == signature then return end
    d.signature = signature
    d.style = cfg.style
    d.phase, d.clock, d.accum, d.used = 0, 0, 0, 0
    d.canvas:SetAlpha(1)
    HideFrom(d, 1)

    local c = cfg.color
    if cfg.style == "solid" or cfg.style == "pulse" then
        Ring(d, c, c.a, 0, cfg.thickness)
    elseif cfg.style == "halo" then
        local layers = max(3, floor(cfg.thickness * 2))
        Ring(d, c, c.a, 0, 1)
        for i = 1, layers do
            local fade = 1 - i / (layers + 1)
            Ring(d, c, c.a * 0.7 * fade * fade, i, 1)
        end
    elseif cfg.style == "pixel" then
        DrawPixels(d, cfg)
    else
        DrawSparkles(d, cfg)
    end

    if cfg.style == "solid" then
        holder:SetScript("OnUpdate", nil)
    else
        holder:SetScript("OnUpdate", OnUpdate)
    end
end

function Glows.Stop(holder)
    local d = data[holder]
    if not d or not d.signature then return end
    holder:SetScript("OnUpdate", nil)
    d.signature, d.cfg = nil, nil
    HideFrom(d, 1)
end
