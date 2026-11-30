do -- Module
-------------------------------------------------------------------------------
--  EllesmereUI_CDMResourceDim.lua
--  Works with EllesmereUI Cooldown Manager (and the Blizzard Cooldown
--  Manager). Hides (or fades) a tracked ability's icon while the player lacks
--  the resource (mana, rage, energy, ...) needed to cast it. Which abilities are
--  affected is chosen in the options panel, by spell and/or by action bar slot.
--
--  Combat restrictions (Midnight 12.x):
--    * Per icon, in combat, it reads only C_Spell.IsSpellUsable (usable by
--      tainted code). It never reads cooldowns or resource amounts. When the
--      Gateway rule is on it also reads the player's own Demonic Gateway debuff
--      and C_Item.IsUsableItem for the shard, both through guarded calls.
--    * Spell/slot selection is resolved OUT of combat only (action bar contents
--      are cached); in combat the cached result is used.
--    * Secret values are never compared, branched on or used in arithmetic. A
--      secret answer is handed straight to Region:SetAlphaFromBoolean, or the
--      previous state is kept.
--    * No secure/protected frames are touched, and forbidden frames are skipped.
--      The only hooks are post-hooks (hooksecurefunc) on the alpha methods of
--      the icon frames being hidden; post-hooks cannot taint their caller. Only
--      frame alpha is changed, which is allowed in combat.
-------------------------------------------------------------------------------
local _, WF = ...
local ns = WF.ModNS("cdmres")
local issecretvalue = WF.issecret
local mod   -- the registered module (owner of events and timers)

-------------------------------------------------------------------------------
--  Saved variables
-------------------------------------------------------------------------------
local SCOPE_SELECTED, SCOPE_ALL = "selected", "all"

local DEFAULTS = {
    enabled         = true,
    scope           = SCOPE_SELECTED, -- "selected" = only chosen abilities, "all" = every CDM icon
    includeUnusable = false,          -- also hide when unusable for any other reason
    fadeAlpha       = 0,              -- opacity of an affected icon: 0 = fully hidden, 1 = unchanged
    showTimer       = false,          -- keep the duration timer visible while the icon is hidden
    timerAlpha      = 0.6,            -- opacity of that timer (only used when showTimer is on)
    auraInvert      = false,          -- debuff rule: false = hide while the debuff is up, true = hide while it is missing
}

-- Gateway Control Shard rule: one switch. On = hide the shard while it is
-- unusable. Off = never hide it.
local GW_DEFAULTS = {
    enabled = false,
}

local db

local function Clamp01(v)
    if type(v) ~= "number" then return 0 end
    return math.max(0, math.min(1, v))
end

local function FillDefaults(tbl, defaults)
    for k, v in pairs(defaults) do
        if tbl[k] == nil then tbl[k] = v end
    end
end

local function InitDB(root)
    db = root

    FillDefaults(db, DEFAULTS)
    db.fadeAlpha  = Clamp01(db.fadeAlpha)
    db.timerAlpha = Clamp01(db.timerAlpha)
    db.spells = db.spells or {}   -- [baseSpellID] = true
    db.slots  = db.slots  or {}   -- [actionSlot]  = true
    db.states = db.states or {}   -- [stateKey] = true: hide selected abilities in that state
    db.auraDur = db.auraDur or {}     -- [baseSpellID] = debuff duration learned out of combat
    db.auraSpells = db.auraSpells or {} -- [baseSpellID] = true | debuffSpellID (hide on my debuff on the target)
    db.gateway = db.gateway or {}
    FillDefaults(db.gateway, GW_DEFAULTS)
end

-------------------------------------------------------------------------------
--  Locating icons
-------------------------------------------------------------------------------
local BLIZZ_VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer" }

-- ======================================================================================
--  CREDIT: EllesmereUI
--
--  The next lines locate EllesmereUI's Cooldown Manager icons and read its per-icon data.
--  The names used here (EllesmereUI._ModuleNS, the module's cdmBarIcons list and its _internals._ecmeFC table)
--  are defined by EllesmereUI. This module only reads them; it works because of EllesmereUI's design and work.
--  
--  EllesmereUI: https://ellesmereui.com/  |  Discord: https://discord.com/invite/FtCsUSC
--  Source: https://github.com/EllesmereGaming/EllesmereUI
-- ======================================================================================
local function EUINS()
    local reg = EllesmereUI and EllesmereUI._ModuleNS
    return reg and reg["EllesmereUICooldownManager"] or nil
end

-- A frame we may safely call SetAlpha on: real frame object, not forbidden.
local function IsUsableFrame(f)
    if type(f) ~= "table" or type(f.GetObjectType) ~= "function" then return false end
    if f.IsForbidden and f:IsForbidden() then return false end
    return true
end

-- Calls fn(icon, groupKey) for every Cooldown Manager icon we can find.
-- EllesmereUI's bars come first; the Blizzard viewers are scanned only when
-- EllesmereUI's Cooldown Manager is not loaded. The child list buffer is reused
-- so a pass allocates nothing.
local childBuf = {}
local function FillBuf(buf, ...)
    local n = select("#", ...)
    for i = 1, n do buf[i] = (select(i, ...)) end
    for i = n + 1, #buf do buf[i] = nil end
    return n
end

local function ForEachIcon(fn)
    local ns = EUINS()
    local bars = ns and ns.cdmBarIcons
    if type(bars) == "table" then
        for key, list in pairs(bars) do
            if type(list) == "table" then
                for _, icon in pairs(list) do
                    if IsUsableFrame(icon) then fn(icon, tostring(key)) end
                end
            end
        end
        return
    end
    for i = 1, #BLIZZ_VIEWERS do
        local viewer = _G[BLIZZ_VIEWERS[i]]
        if viewer and viewer.GetChildren then
            local n = FillBuf(childBuf, viewer:GetChildren())
            for j = 1, n do
                local child = childBuf[j]
                if IsUsableFrame(child) and (child.cooldownInfo or child.GetSpellID) then
                    fn(child, BLIZZ_VIEWERS[i])
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Spell identity
-------------------------------------------------------------------------------
local function CleanID(v)
    if type(v) ~= "number" or issecretvalue(v) or v <= 0 then return nil end
    return v
end

local function SpellIDOf(icon)
    local sid

    -- EllesmereUI keeps per-icon data in a weak table inside its module ns.
    local ns = EUINS()
    local I = ns and rawget(ns, "_internals")
    local fcTbl = I and rawget(I, "_ecmeFC")
    local fc = fcTbl and fcTbl[icon]
    if fc then sid = CleanID(fc.spellID) end

    -- Blizzard Cooldown Manager item frames carry cooldownInfo.
    if not sid then
        local info = icon.cooldownInfo
        if type(info) == "table" then
            sid = CleanID(info.overrideSpellID) or CleanID(info.spellID)
        end
    end

    if not sid and type(icon.GetSpellID) == "function" then
        local ok, v = pcall(icon.GetSpellID, icon)
        if ok then sid = CleanID(v) end
    end

    if not sid then return nil end

    -- Ask about the spell as it currently exists (transforms / overrides).
    local findOverride = C_SpellBook and C_SpellBook.FindSpellOverrideByID
    if findOverride then
        local live = CleanID(findOverride(sid))
        if live then return live end
    end
    return sid
end

-- Every spell ID an icon can be known by. The Cooldown Manager swaps what an
-- icon reports while its aura is up (the cast, the debuff, a linked or override
-- spell), so a rule must recognise all of them or the icon would be let go the
-- moment the debuff appears.
local idsBuf, idsSeen = {}, {}
local function IdAdd(v)
    v = CleanID(v)
    if v and not idsSeen[v] then idsSeen[v] = true; idsBuf[#idsBuf + 1] = v end
end

-- Returns a shared buffer: use it before calling IconIDs again.
local function IconIDs(icon, primary)
    wipe(idsBuf); wipe(idsSeen)
    IdAdd(primary)

    local ns = EUINS()
    local I = ns and rawget(ns, "_internals")
    local fcTbl = I and rawget(I, "_ecmeFC")
    local fc = fcTbl and fcTbl[icon]
    if fc then IdAdd(fc.spellID) end

    local info = icon.cooldownInfo
    if type(info) == "table" then
        IdAdd(info.spellID); IdAdd(info.overrideSpellID); IdAdd(info.overrideTooltipSpellID)
        if type(info.linkedSpellIDs) == "table" then
            for i = 1, #info.linkedSpellIDs do IdAdd(info.linkedSpellIDs[i]) end
        end
    end
    if type(icon.GetSpellID) == "function" then
        local ok, v = pcall(icon.GetSpellID, icon)
        if ok then IdAdd(v) end
    end
    return idsBuf
end

-- The un-transformed spell, so a selection survives talent/form overrides.
-- Cached because it is asked for every icon on every pass; cleared whenever the
-- spellbook can have changed.
local baseCache = {}

local function ClearBaseCache()
    for k in pairs(baseCache) do baseCache[k] = nil end
end

local function BaseOf(sid)
    local cached = baseCache[sid]
    if cached then return cached end

    local base
    local getBase = C_Spell and C_Spell.GetBaseSpell
    if getBase then base = CleanID(getBase(sid)) end
    if not base then
        local findBase = C_SpellBook and C_SpellBook.FindBaseSpellByID
        if findBase then base = CleanID(findBase(sid)) end
    end
    base = base or sid
    baseCache[sid] = base
    return base
end

-------------------------------------------------------------------------------
--  Selection: by spell and by action bar slot
-------------------------------------------------------------------------------
-- Action bars and their first action slot (12 buttons each). Action Bar 1 is
-- page 1 only (stance/override pages use other slots).
local BARS = {
    { name = "Action Bar 1", first = 1   },
    { name = "Action Bar 2", first = 61  },
    { name = "Action Bar 3", first = 49  },
    { name = "Action Bar 4", first = 25  },
    { name = "Action Bar 5", first = 37  },
    { name = "Action Bar 6", first = 145 },
    { name = "Action Bar 7", first = 157 },
    { name = "Action Bar 8", first = 169 },
}

local slotSet   = {}     -- [spellID] = true for every spell on a selected slot
local slotDirty = true

local function SpellFromSlot(slot)
    if type(GetActionInfo) ~= "function" then return nil end
    local kind, id = GetActionInfo(slot)
    if issecretvalue(kind) or issecretvalue(id) then return nil end
    if kind == "spell" then
        return CleanID(id)
    elseif kind == "macro" and GetMacroSpell and type(id) == "number" then
        return CleanID(GetMacroSpell(id))
    end
    return nil
end

local function RebuildSlotSet()
    for k in pairs(slotSet) do slotSet[k] = nil end
    for slot in pairs(db.slots) do
        local sid = SpellFromSlot(slot)
        if sid then
            slotSet[sid] = true
            slotSet[BaseOf(sid)] = true
        end
    end
    slotDirty = false
end

-- Why an ability is selected: "spell", "slot", or nil.
local function SelectedBy(sid)
    if not sid then return nil end
    local base = BaseOf(sid)
    if db.spells[base] or db.spells[sid] then return "spell" end
    if slotSet[base] or slotSet[sid] then return "slot" end
    return nil
end

-- What the options panel should show for a spell: "all", "spell", "slot" or nil.
local function MarkOf(sid)
    if db.scope == SCOPE_ALL then return "all" end
    return SelectedBy(sid)
end

-------------------------------------------------------------------------------
--  Hiding. The whole icon frame is faded, which is the same alpha EllesmereUI
--  drives. While an icon is held, a post-hook on the frame's own alpha methods
--  puts our value back at once if anything else changes it (this is what
--  prevents flicker), and remembers the alpha the owner wanted so it can be
--  restored. The held alpha is db.fadeAlpha (0 = fully hidden), never above the
--  owner's own alpha.
-------------------------------------------------------------------------------
local desired = setmetatable({}, { __mode = "k" })  -- frame -> { short, owner }: icons being held
local state   = setmetatable({}, { __mode = "k" })  -- frame -> { key, hooked }
local busy    = false                               -- true while we write, so our hooks ignore it

local function StateOf(icon)
    local st = state[icon]
    if not st then st = {}; state[icon] = st end
    return st
end

local function OwnerAlpha(icon)
    if icon.GetAlpha then
        local ok, a = pcall(icon.GetAlpha, icon)
        if ok and type(a) == "number" and not issecretvalue(a) then return a end
    end
    return 1
end

-- Duration timer: a child can never be brighter than its parent, so when the
-- timer should be more visible than the rest of the icon, the icon frame is
-- held at the timer's alpha and every other direct part of the icon (its
-- textures, and its child frames except the Cooldown frame that owns the
-- countdown text) is scaled down to the fade alpha instead.
local function IsCooldown(obj)
    local ok, t = pcall(obj.GetObjectType, obj)
    return ok and t == "Cooldown"
end

-- true if a Cooldown widget (which draws a countdown number) is at or below f
local function HoldsCooldown(f, depth)
    if IsCooldown(f) then return true end
    if depth <= 0 or not f.GetChildren then return false end
    for _, c in ipairs({ f:GetChildren() }) do
        if IsUsableFrame(c) and HoldsCooldown(c, depth - 1) then return true end
    end
    return false
end

-- Every region and child frame of the icon except Cooldown widgets. A child
-- frame that contains a Cooldown (e.g. EllesmereUI's overlay cooldown host) is
-- not faded itself; its other contents are, so the timer inside stays visible.
local function CollectParts(frame, parts, depth)
    parts = parts or {}
    depth = depth or 3
    local function add(obj)
        if obj.SetAlpha and obj.GetAlpha then
            parts[#parts + 1] = { obj = obj, alpha = OwnerAlpha(obj) }
        end
    end
    if frame.GetRegions then
        for _, r in ipairs({ frame:GetRegions() }) do add(r) end
    end
    if frame.GetChildren then
        for _, c in ipairs({ frame:GetChildren() }) do
            if IsUsableFrame(c) and not IsCooldown(c) then
                if depth > 0 and HoldsCooldown(c, depth) then
                    CollectParts(c, parts, depth - 1)
                else
                    add(c)
                end
            end
        end
    end
    return parts
end

local function RestoreParts(want)
    local parts = want.parts
    if not parts then return end
    want.parts, want.mode = nil, nil
    for _, p in ipairs(parts) do p.obj:SetAlpha(p.alpha) end
end

-- Every direct region and child frame of the icon. Used to hold an icon fully
-- hidden at the part level too: a child's alpha multiplies into what is drawn,
-- so even if the engine raises the icon frame's own alpha, its zeroed parts
-- still draw nothing.
local function CollectDirect(icon)
    local parts = {}
    local function add(obj)
        if obj.SetAlpha and obj.GetAlpha then
            parts[#parts + 1] = { obj = obj, alpha = OwnerAlpha(obj) }
        end
    end
    if icon.GetRegions then
        for _, r in ipairs({ icon:GetRegions() }) do add(r) end
    end
    if icon.GetChildren then
        for _, c in ipairs({ icon:GetChildren() }) do
            if IsUsableFrame(c) then add(c) end
        end
    end
    return parts
end

-- The Cooldown widgets (swipe + countdown number) anywhere under the icon.
local function CollectCooldowns(frame, parts, depth)
    parts = parts or {}
    depth = depth or 3
    if frame.GetChildren then
        for _, c in ipairs({ frame:GetChildren() }) do
            if IsUsableFrame(c) then
                if IsCooldown(c) then
                    parts[#parts + 1] = { obj = c, alpha = OwnerAlpha(c) }
                elseif depth > 0 then
                    CollectCooldowns(c, parts, depth - 1)
                end
            end
        end
    end
    return parts
end

-- How a held icon is drawn, from the settings:
--   alpha : opacity of the icon frame
--   mode  : "split"   timer shown brighter than the icon (parts fade, timer stays)
--           "deep"    fully hidden: icon frame and every part at 0
--           "notimer" faded icon whose timer is hidden (the timer is only kept
--                     while "Show timer while hidden" is on)
--           nil       faded icon, timer follows it
local function HoldPlan(owner)
    local fade = db.fadeAlpha
    local timer = db.showTimer and db.timerAlpha or 0
    local split = db.showTimer and timer > fade
    local alpha = math.min(split and timer or fade, owner)
    local mode
    if split then mode = "split"
    elseif alpha <= 0 then mode = "deep"
    elseif not db.showTimer then mode = "notimer" end
    return alpha, mode, fade
end

local function ForceHidden(icon, want)
    local alpha, mode, fade = HoldPlan(want.owner)
    local secret = issecretvalue(want.short)

    if want.parts and want.mode ~= mode then RestoreParts(want) end

    busy = true
    if secret then
        if icon.SetAlphaFromBoolean then
            icon:SetAlphaFromBoolean(want.short, alpha, want.owner)
        end
    else
        icon:SetAlpha(alpha)
    end
    if mode then
        if not want.parts then
            if mode == "split" then want.parts = CollectParts(icon)
            elseif mode == "notimer" then want.parts = CollectCooldowns(icon)
            else want.parts = CollectDirect(icon) end
            want.mode = mode
        end
        local scale = 0
        if mode == "split" and alpha > 0 then scale = math.min(1, fade / alpha) end
        for _, p in ipairs(want.parts) do
            local hidden = p.alpha * scale
            if secret and p.obj.SetAlphaFromBoolean then
                p.obj:SetAlphaFromBoolean(want.short, hidden, p.alpha)
            else
                p.obj:SetAlpha(hidden)
            end
        end
        want.scale = scale
    else
        RestoreParts(want)
        want.scale = nil
    end
    busy = false
end

-- Re-applies the current fade alpha to every held icon, immediately. Used by
-- the sliders so changes are visible while it is being dragged.
local function ReapplyFade()
    for icon, want in pairs(desired) do ForceHidden(icon, want) end
end

-- The game's engine can raise an icon's alpha through paths no Lua hook sees
-- (SetAlphaFromBoolean driven by cooldown/aura state, alpha animations). So every
-- frame, each held icon's real alpha is compared with what it should be and
-- put back if it differs; a secret reading is simply re-written. What the
-- engine raised it to is taken as the owner's wish, for restoring later.
local function EnforceHeld()
    for icon, want in pairs(desired) do
        if issecretvalue(want.short) then
            ForceHidden(icon, want)
        else
            local ok, a = pcall(icon.GetAlpha, icon)
            if ok and type(a) == "number" and not issecretvalue(a) then
                local expected = HoldPlan(want.owner)
                local bad = math.abs(a - expected) > 0.002
                if bad then
                    want.owner = a
                else
                    local parts, scale = want.parts, want.scale
                    if parts and scale then
                        for i = 1, #parts do
                            local p = parts[i]
                            local ok2, pa = pcall(p.obj.GetAlpha, p.obj)
                            if not ok2 or type(pa) ~= "number" or issecretvalue(pa)
                               or math.abs(pa - p.alpha * scale) > 0.002 then
                                bad = true
                                break
                            end
                        end
                    end
                end
                if bad then ForceHidden(icon, want) end
            else
                ForceHidden(icon, want)
            end
        end
    end
end

local function Reassert(icon, newAlpha)
    if busy then return end
    local want = desired[icon]
    if not want then return end
    if type(newAlpha) == "number" and not issecretvalue(newAlpha) then
        want.owner = newAlpha
    end
    ForceHidden(icon, want)
end

local function EnsureHooked(icon, st)
    if st.hooked then return end
    st.hooked = true
    pcall(hooksecurefunc, icon, "SetAlpha", Reassert)
    if icon.SetAlphaFromBoolean then
        pcall(hooksecurefunc, icon, "SetAlphaFromBoolean", function(f) Reassert(f, nil) end)
    end
end

local function ReleaseIcon(icon)
    local st = state[icon]
    if st then st.key = nil end
    local want = desired[icon]
    if not want then return end
    desired[icon] = nil
    busy = true
    RestoreParts(want)
    icon:SetAlpha(want.owner)
    busy = false
end

-- short: true / false, or a secret boolean.
local function ApplyIcon(icon, short)
    local secret = issecretvalue(short)
    local st = StateOf(icon)

    -- Unchanged since the last pass: no writes at all. A secret answer can't be
    -- compared, so it is always forwarded.
    if not secret then
        local key = short and 1 or 0
        if st.key == key then return end
        st.key = key
    else
        st.key = nil
    end

    if short or secret then
        EnsureHooked(icon, st)
        local want = desired[icon]
        if not want then
            want = { owner = OwnerAlpha(icon) }
            desired[icon] = want
        end
        want.short = short
        ForceHidden(icon, want)
    else
        ReleaseIcon(icon)
        st.key = 0
    end
end

-------------------------------------------------------------------------------
--  Evaluation
-------------------------------------------------------------------------------
local previewing = false   -- panel "preview" button: pretend selected icons are short

-------------------------------------------------------------------------------
--  Gateway Control Shard
--  Targets: EllesmereUI's Cooldown Manager item icon for the shard, and
--  EllesmereUI's "GATEWAY READY" alert frame (EUI_GatewayShardFrame).
--  Combat: both reads are guarded. A secret answer never gets compared; the
--  debuff falls back to its last known state (and expiry time), and an
--  unreadable usability leaves the icon as it is.
-------------------------------------------------------------------------------
local GATEWAY_ITEM_ID   = 188152

local gwHide = false                    -- result for the current pass: true / false / nil (unknown)

local function CleanNumber(v)
    if type(v) ~= "number" or issecretvalue(v) then return nil end
    return v
end

local function ReadShardUsable()
    local f = C_Item and C_Item.IsUsableItem
    if not f then return nil end
    local ok, usable = pcall(f, GATEWAY_ITEM_ID)
    if not ok or issecretvalue(usable) then return nil end
    return usable and true or false
end

-- Decided once per pass: true = hide, false = show, nil = unknown (leave alone).
local function GatewayShouldHide()
    if not db.gateway.enabled then return false end
    local usable = ReadShardUsable()
    if usable == nil then return nil end
    return not usable
end

local function IsGatewayIcon(icon)
    local id = CleanID(icon._presetItemID) or CleanID(icon._displayItemID)
    return id == GATEWAY_ITEM_ID
end

-- ======================================================================================
--  CREDIT: EllesmereUI
--
--  EUI_GatewayShardFrame is EllesmereUI's "GATEWAY READY" alert frame and EllesmereUI._unlockActive is its
--  Unlock Mode flag. This function relies on both and only changes the frame's opacity.
--  
--  EllesmereUI: https://ellesmereui.com/  |  Discord: https://discord.com/invite/FtCsUSC
--  Source: https://github.com/EllesmereGaming/EllesmereUI
-- ======================================================================================
local function EvaluateGatewayFrame()
    local f = _G.EUI_GatewayShardFrame
    if not f then return end
    if EllesmereUI and EllesmereUI._unlockActive then
        -- Unlock Mode forces the alert visible so it can be moved; let it be.
        ReleaseIcon(f)
    elseif gwHide ~= nil then
        ApplyIcon(f, gwHide)
    end
end

-------------------------------------------------------------------------------
--  "My debuff on the target" rule (Moonfire, Sunfire, Corruption, Agony, ...)
--  Hides a selected icon while the player's own debuff is on the CURRENT target
--  (or, reversed, while it is missing). Retargeting re-evaluates at once: a
--  target without the debuff shows the icon, a target with it hides it, and the
--  icon returns the moment the debuff falls off.
--
--  Sources, in order of trust:
--    1. Lookup on the target by the cast's spell ID, a mapped debuff ID, and the
--       spell's NAME (a DoT usually shares its name with the cast), restricted to
--       the player's own auras. Authoritative out of combat. In combat Blizzard
--       may refuse single-aura lookups; a refusal is not an answer.
--    2. A memory of aura instance IDs -> spell, filled in by (a) successful
--       lookups and (b) matching your own successful cast to the debuff that
--       appears on the target right after it. Instance IDs, "is mine" and
--       "is harmful" are never secret, so no secret value is read or compared.
--       The target's current player-owned instance IDs are intersected with it.
--    3. The Cooldown Manager icon's own tracked aura instance (Blizzard frames).
--  If nothing can say it is present, it counts as absent, so a stale answer
--  from the previous target can never stick.
-------------------------------------------------------------------------------
-- Casts whose debuff has a different spell ID (the name lookup covers the rest).
local DEBUFF_FOR = {
    [172]  = 146739,  -- Corruption
    [348]  = 157736,  -- Immolate
    [8921] = 164812,  -- Moonfire
    [93402] = 164815, -- Sunfire
}

-- Which selected spell (if any) this icon stands for, by any ID it reports,
-- including the debuff's own ID.
local function AuraRuleFor(icon, sid)
    local ids = IconIDs(icon, sid)
    for i = 1, #ids do
        local id = ids[i]
        local base = BaseOf(id)
        if db.auraSpells[base] then return base end
        if db.auraSpells[id] then return id end
        for b, extra in pairs(db.auraSpells) do
            if extra == id or DEBUFF_FOR[b] == id then return b end
        end
    end
    return nil
end

local AURA_FILTER = "HARMFUL|PLAYER"
local CLAIM_WINDOW = 1.0

local auraCache = {}      -- per pass: [base] = true / false
local auraIDs             -- per pass: list of the target's player-owned aura instance IDs
local tracked, trackedN = {}, 0   -- [auraInstanceID] = base spell
local pendingCast = {}    -- [base] = time of your last successful cast
-- Estimates for combat, when the game hides the target's auras from addons: a
-- successful cast of a selected spell puts its debuff on the current target for
-- its (learned) duration, ending early when a removal event for it arrives.
-- Keyed by the target's GUID, or by a per-target serial when the GUID is secret.
local dotEnd = {}            -- [targetKey] = { [base] = GetTime() the debuff ends }
local targetSerial = 0
local DEFAULT_DURATION = 18
local combatLookupsWork = false   -- a lookup has returned a real aura in combat
local recentAuras = {}    -- new player-owned debuffs on the target not yet matched to a cast: { id, t }

local function TargetKey()
    local g = UnitGUID and UnitGUID("target")
    if g ~= nil and not issecretvalue(g) then return g end
    return "serial" .. targetSerial
end

local function SetDotEnd(base, exp)
    local key = TargetKey()
    local t = dotEnd[key]
    if not t then
        if not exp then return end
        t = {}
        dotEnd[key] = t
    end
    t[base] = exp
end

local function DotActive(base)
    local t = dotEnd[TargetKey()]
    local e = t and t[base]
    return e ~= nil and e > GetTime()
end

local function PruneDots()
    local now = GetTime()
    local count = 0
    for key, t in pairs(dotEnd) do
        local live = false
        for b, e in pairs(t) do
            if e > now then live = true else t[b] = nil end
        end
        if live then count = count + 1 else dotEnd[key] = nil end
    end
    if count > 60 then dotEnd = {} end
end

local function Remember(instanceID, base)
    if not instanceID then return end
    if not tracked[instanceID] then
        trackedN = trackedN + 1
        if trackedN > 400 then tracked, trackedN = {}, 1 end
    end
    tracked[instanceID] = base
end

local function Forget(instanceID)
    if tracked[instanceID] then
        tracked[instanceID] = nil
        trackedN = trackedN - 1
    end
end

-- An aura table from a lookup: present, unless it is somebody else's.
local function AuraPresent(aura)
    if issecretvalue(aura) or type(aura) ~= "table" then return nil end
    local mine = aura.isFromPlayerOrPlayerPet
    if not issecretvalue(mine) and mine == false then return false end
    return true
end

-- Calls a C_UnitAuras lookup. true = present, false = absent, nil = refused.
local function Lookup(fnName, ...)
    local f = C_UnitAuras and C_UnitAuras[fnName]
    if not f then return nil end
    local ok, aura = pcall(f, "target", ...)
    if not ok or issecretvalue(aura) then return nil end
    if aura == nil then return false end
    local present = AuraPresent(aura)
    if present then
        local iid = type(aura) == "table" and CleanNumber(aura.auraInstanceID)
        return true, iid or nil, aura
    end
    return present
end

local function TargetAuraIDs()
    if auraIDs then return auraIDs end
    local ids = {}
    local C = C_UnitAuras
    local f = C and C.GetUnitAuraInstanceIDs
    if f then
        local ok, v = pcall(f, "target", AURA_FILTER)
        if ok and type(v) == "table" and not issecretvalue(v) then ids = v end
    elseif C and C.GetUnitAuras then
        local ok, v = pcall(C.GetUnitAuras, "target", AURA_FILTER)
        if ok and type(v) == "table" and not issecretvalue(v) then
            for i = 1, #v do
                local iid = type(v[i]) == "table" and CleanNumber(v[i].auraInstanceID)
                if iid then ids[#ids + 1] = iid end
            end
        end
    end
    auraIDs = ids
    return ids
end

-- Is one of the aura instances remembered for this spell on the target right
-- now? Checked directly per instance (an instance ID that belongs to another
-- unit simply isn't found on this one), then against the target's id list.
local function RememberedOnTarget(base)
    local C = C_UnitAuras
    local get = C and C.GetAuraDataByAuraInstanceID
    if get then
        for iid, b in pairs(tracked) do
            if b == base then
                local ok, data = pcall(get, "target", iid)
                if ok and data ~= nil then return true end
            end
        end
    end
    local ids = TargetAuraIDs()
    for i = 1, #ids do
        if tracked[ids[i]] == base then return true end
    end
    return false
end

-- The Cooldown Manager icon's own record of the debuff it is tracking.
local function FrameDebuff(icon)
    local id = CleanNumber(icon.auraInstanceID)
    local unit = icon.auraDataUnit
    if not id or issecretvalue(unit) or unit ~= "target" then return false end
    local f = C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID
    if not f then return true end
    local ok, data = pcall(f, "target", id)
    if not ok or issecretvalue(data) then return true end
    return data ~= nil
end

local lastReason = {}  -- [base] = how the last reading was reached (for /ogsg cdmres debuff trace)
local lastCastAt = {}  -- [base] = time of your last cast of it
local CAST_GRACE = 1.5   -- seconds after a cast during which an out-of-combat "absent" is not final
local lastSeen = {}   -- [base] = time the debuff was last confirmed on the current target
local FLAP_GRACE = 0.75

local ReadTargetDebuffNow

-- In combat a single negative reading is not trusted right after a positive one,
-- so a refused or empty lookup cannot make the icon flash back for an instant.
-- Retargeting and a removal event clear this immediately.
local function ReadTargetDebuff(base, icon)
    local v = ReadTargetDebuffNow(base, icon)
    local now = GetTime()
    if v then
        lastSeen[base] = now
        return true
    end
    local t = lastSeen[base]
    if t and InCombatLockdown() and now - t < FLAP_GRACE then return true end
    lastSeen[base] = nil
    return false
end

local lookupIDs = {}
local refusedFlag = false

-- Records one lookup result. found: true / false / nil (refused).
local function NoteLookup(base, found, iid, aura)
    if found == nil then refusedFlag = true end
    if found then
        if iid then Remember(iid, base) end
        if InCombatLockdown() then combatLookupsWork = true end
        if type(aura) == "table" then   -- readable (out of combat): learn
            local d = CleanNumber(aura.duration)
            if d and d > 0 then db.auraDur[base] = d end
            local e = CleanNumber(aura.expirationTime)
            if e and e > 0 then SetDotEnd(base, e) end
        end
    end
    return found
end

function ReadTargetDebuffNow(base, icon)
    if not (UnitExists and UnitExists("target")) then lastReason[base] = "no target"; return false end

    local ids, extra = lookupIDs, db.auraSpells[base]
    wipe(ids)
    ids[1] = base
    if DEBUFF_FOR[base] then ids[#ids + 1] = DEBUFF_FOR[base] end
    if type(extra) == "number" then ids[#ids + 1] = extra end

    refusedFlag = false
    for i = 1, #ids do
        local found, iid, aura = Lookup("GetUnitAuraBySpellID", ids[i])
        if NoteLookup(base, found, iid, aura) then lastReason[base] = "lookup id"; return true end
    end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(base)
    if type(name) == "string" and not issecretvalue(name) then
        local found, iid, aura = Lookup("GetAuraDataBySpellName", name, AURA_FILTER)
        if NoteLookup(base, found, iid, aura) then lastReason[base] = "lookup name"; return true end
    end

    -- Out of combat a "not found" is final. In combat it only counts when
    -- nothing else can say the debuff is up.
    local justCast = lastCastAt[base] and GetTime() - lastCastAt[base] < CAST_GRACE
    if not refusedFlag and not justCast and (not InCombatLockdown() or combatLookupsWork) then
        SetDotEnd(base, nil)
        lastReason[base] = "lookup absent (final)"
        return false
    end
    if DotActive(base) then lastReason[base] = "estimate"; return true end
    if RememberedOnTarget(base) then lastReason[base] = "remembered"; return true end
    if FrameDebuff(icon) then lastReason[base] = "icon aura"; return true end
    lastReason[base] = "nothing says it is up"
    return false
end

local function TargetDebuff(base, icon)
    local hit = auraCache[base]
    if hit ~= nil then return hit end
    local v = ReadTargetDebuff(base, icon)
    auraCache[base] = v and true or false
    return v
end

-- /ogsg cdmres debuff status: what each source says, for every selected spell.
local function DebuffReport(say)
    local guid = UnitGUID and UnitGUID("target")
    say("target key: " .. (issecretvalue(guid) and "secret GUID (using serial)" or "GUID ok") ..
        ", lookups work in combat: " .. (combatLookupsWork and "yes" or "not seen"))
    say("target: " .. ((UnitExists and UnitExists("target")) and "yes" or "none") ..
        ", combat: " .. (InCombatLockdown() and "yes" or "no") ..
        ", player auras on target: " .. #TargetAuraIDs() .. ", remembered: " .. trackedN)
    local any = false
    for base, extra in pairs(db.auraSpells) do
        any = true
        local function show(v) if v == nil then return "refused" end return v and "present" or "absent" end
        local parts = { "id " .. base .. ": " .. show((Lookup("GetUnitAuraBySpellID", base))) }
        if DEBUFF_FOR[base] then
            parts[#parts + 1] = "debuff " .. DEBUFF_FOR[base] .. ": " .. show((Lookup("GetUnitAuraBySpellID", DEBUFF_FOR[base])))
        end
        if type(extra) == "number" then
            parts[#parts + 1] = "debuff " .. extra .. ": " .. show((Lookup("GetUnitAuraBySpellID", extra)))
        end
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(base)
        if type(name) == "string" then
            parts[#parts + 1] = "name '" .. name .. "': " .. show((Lookup("GetAuraDataBySpellName", name, AURA_FILTER)))
        end
        parts[#parts + 1] = "remembered: " .. (RememberedOnTarget(base) and "yes" or "no")
        local t = dotEnd[TargetKey()]
        local left = t and t[base] and (t[base] - GetTime()) or 0
        parts[#parts + 1] = "estimate: " .. (left > 0 and string.format("%.0fs left", left) or "none") ..
            " (duration " .. tostring(db.auraDur[base] or DEFAULT_DURATION) .. "s)"
        local hint = "no icon"
        ForEachIcon(function(icon)
            if AuraRuleFor(icon, SpellIDOf(icon)) == base then
                hint = FrameDebuff(icon) and "yes" or "no"
                local names = {}
                for _, id in ipairs(IconIDs(icon, SpellIDOf(icon))) do names[#names + 1] = tostring(id) end
                hint = hint .. " (icon reports IDs " .. table.concat(names, ",") .. ")"
            end
        end)
        parts[#parts + 1] = "icon's tracked aura: " .. hint
        say("spell " .. base .. " -> " .. table.concat(parts, " | "))
    end
    if not any then say("no spell selected for the debuff rule") end
end

-- Your own successful cast of a selected spell: the player-owned debuff that
-- shows up on the target next belongs to it.
local function OnPlayerCast(spellID)
    if not db or not next(db.auraSpells) then return end
    local id = CleanID(spellID)
    if not id then return end
    local base = BaseOf(id)
    if not db.auraSpells[base] then return end
    local now = GetTime()

    lastCastAt[base] = now
    -- Estimate: this debuff is now on the current target. A refresh keeps up to
    -- 30% of the time left (pandemic).
    if UnitExists and UnitExists("target") then
        local dur = db.auraDur[base] or DEFAULT_DURATION
        local t = dotEnd[TargetKey()]
        local left = t and t[base] and math.max(0, t[base] - now) or 0
        SetDotEnd(base, now + dur + math.min(left, dur * 0.3))
        PruneDots()
    end
    -- The debuff may have been reported just before the cast event.
    for i = 1, #recentAuras do
        local r = recentAuras[i]
        if now - r.t <= CLAIM_WINDOW / 2 then
            table.remove(recentAuras, i)
            Remember(r.id, base)
            return
        end
    end
    pendingCast[base] = now
end

local function Claim(instanceID)
    local now, best, bestT = GetTime(), nil, nil
    for base, t in pairs(pendingCast) do
        if now - t > CLAIM_WINDOW then
            pendingCast[base] = nil
        elseif not bestT or t < bestT then
            best, bestT = base, t
        end
    end
    if best then
        pendingCast[best] = nil
        Remember(instanceID, best)
    else
        recentAuras[#recentAuras + 1] = { id = instanceID, t = now }
        if #recentAuras > 8 then table.remove(recentAuras, 1) end
    end
end

-- UNIT_AURA on the target. Only never-secret fields are read.
local function OnTargetAuraUpdate(info)
    if type(info) ~= "table" or issecretvalue(info) then return end
    -- Any of these can be a secret value in combat: test the value before using it.
    local full = info.isFullUpdate
    if issecretvalue(full) or full then return end
    local added = info.addedAuras
    if type(added) == "table" and not issecretvalue(added) then
        for i = 1, #added do
            local a = added[i]
            if type(a) == "table" and not issecretvalue(a) then
                local iid = CleanNumber(a.auraInstanceID)
                local harmful, mine = a.isHarmful, a.isFromPlayerOrPlayerPet
                if iid and not issecretvalue(harmful) and not issecretvalue(mine)
                   and harmful == true and mine == true then
                    Claim(iid)
                end
            end
        end
    end
    local removed = info.removedAuraInstanceIDs
    if type(removed) == "table" and not issecretvalue(removed) then
        for i = 1, #removed do
            local iid = CleanNumber(removed[i])
            if iid then
                local base = tracked[iid]
                if base then
                    lastSeen[base] = nil
                    SetDotEnd(base, nil)
                end
                Forget(iid)
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Player-state rules: hide the selected abilities while mounted, in a vehicle,
--  and so on. Plain state queries, none of which are secret.
-------------------------------------------------------------------------------
local function Call(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    return ok and not issecretvalue(v) and v and true or false
end

local STATES = {
    { key = "mounted",  label = "Mounted",
      test = function() return Call(IsMounted) end },
    { key = "vehicle",  label = "In a vehicle / possessing",
      test = function()
          return Call(UnitInVehicle, "player") or Call(HasVehicleActionBar)
              or Call(HasOverrideActionBar) or Call(IsPossessBarVisible)
      end },
    { key = "dead",     label = "Dead or a ghost",
      test = function() return Call(UnitIsDeadOrGhost, "player") end },
    { key = "flying",   label = "Flying",
      test = function() return Call(IsFlying) end },
    { key = "swimming", label = "Swimming",
      test = function() return Call(IsSwimming) end },
    { key = "taxi",     label = "On a flight path",
      test = function() return Call(UnitOnTaxi, "player") end },
    { key = "idle",     label = "Out of combat",
      test = function() return not InCombatLockdown() end },
}

local stateHide = false   -- result for the current pass

local function StateShouldHide()
    local st = db.states
    for i = 1, #STATES do
        local e = STATES[i]
        if st[e.key] and e.test() then return true end
    end
    return false
end

local auraTrace = false
local auraTraceLast = {}

local function EvaluateIcon(icon)
    if IsGatewayIcon(icon) then
        if gwHide ~= nil then ApplyIcon(icon, gwHide) end
        return
    end

    local sid = SpellIDOf(icon)

    -- Debuff rule first: if it says hide, the icon is hidden regardless of
    -- resources; if it says show, the resource rule below still applies.
    local rule = next(db.auraSpells) and AuraRuleFor(icon, sid)
    if rule then
        local hide
        if previewing then
            hide = true
        else
            hide = (TargetDebuff(rule, icon) == not db.auraInvert)
        end
        if hide then ApplyIcon(icon, true) end
        if auraTrace then
            local alpha = OwnerAlpha(icon)
            local held = desired[icon] and "held" or "released"
            local sig = tostring(hide) .. held .. alpha
            if auraTraceLast[rule] ~= sig then
                auraTraceLast[rule] = sig
                print(string.format("|cff0cd29fCDM Resource Dim trace:|r %s spell %d: %s (%s) | %s, icon alpha %.2f%s",
                    date("%H:%M:%S"), rule, hide and "HIDE" or "show", lastReason[rule] or "?", held, alpha,
                    InCombatLockdown() and ", combat" or ""))
            end
        end
        if hide then return end
    end

    local affected = sid and (db.scope == SCOPE_ALL or SelectedBy(sid))
    if not affected then
        ReleaseIcon(icon)
        return
    end

    if previewing then
        ApplyIcon(icon, true)
        return
    end

    if stateHide then
        ApplyIcon(icon, true)
        return
    end

    local usable, noPower = C_Spell.IsSpellUsable(sid)

    local short
    if issecretvalue(noPower) then
        short = noPower                      -- forward untouched
    else
        short = (noPower == true)
        if not short and db.includeUnusable and not issecretvalue(usable) then
            short = (usable == false)
        end
    end
    ApplyIcon(icon, short)
end

local function EvaluateAll()
    if not db.enabled then return end
    gwHide = GatewayShouldHide()
    for k in pairs(auraCache) do auraCache[k] = nil end
    auraIDs = nil
    stateHide = StateShouldHide()
    ForEachIcon(EvaluateIcon)
    EvaluateGatewayFrame()
end

-- Gives every held icon (including the Gateway alert and any icon that has
-- since left its bar) back to its owner.
local function ClearAll()
    local held = {}
    for icon in pairs(desired) do held[#held + 1] = icon end
    for i = 1, #held do ReleaseIcon(held[i]) end
end

-------------------------------------------------------------------------------
--  Scheduling: event driven, throttled, with a slow heartbeat so rebuilt or
--  re-assigned icons pick the state up. One shared timer job; the per-frame
--  enforcer only exists while an icon is actually being held.
-------------------------------------------------------------------------------
local MIN_INTERVAL = 0.08
local HEARTBEAT    = 0.75

local dirty, sinceBeat = true, 0
local uiDirty = false
local enforcing = false

local function MarkDirty() dirty = true end

local function UpdateEnforcer()
    local want = next(desired) ~= nil
    if want == enforcing then return end
    enforcing = want
    if want then WF.Tick.Add("cdmres-enf", 0, EnforceHeld) else WF.Tick.Remove("cdmres-enf") end
end

local function Pass(elapsed)
    if not db then return end
    if slotDirty and not InCombatLockdown() then
        RebuildSlotSet()
        dirty = true
    end
    if uiDirty then
        uiDirty = false
        if WF.UI and WF.UI.RefreshWindow then WF.UI.RefreshWindow() end
    end
    if not db.enabled then return end
    sinceBeat = sinceBeat + elapsed
    if sinceBeat >= HEARTBEAT then
        sinceBeat = 0
        dirty = true
    end
    if dirty then
        dirty = false
        EvaluateAll()
        UpdateEnforcer()
    end
end

local BAR_EVENTS = {
    ACTIONBAR_SLOT_CHANGED = true, ACTIONBAR_PAGE_CHANGED = true,
    UPDATE_BONUS_ACTIONBAR = true, PLAYER_SPECIALIZATION_CHANGED = true,
    SPELLS_CHANGED = true, PLAYER_REGEN_ENABLED = true,
}

-- The spellbook can have changed: forget cached base spells.
local RESET_EVENTS = {
    SPELLS_CHANGED = true, PLAYER_SPECIALIZATION_CHANGED = true, TRAIT_CONFIG_UPDATED = true,
}

-- Always needed (the resource rule).
local CORE_EVENTS = {
    "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "TRAIT_CONFIG_UPDATED", "SPELLS_CHANGED",
    "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_USABLE",   -- usability / "not enough power" changes
    "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_POSSESS_BAR",
    "PLAYER_IS_GLIDING_CHANGED",
}

local function OnEvent(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        combatLookupsWork = false    -- proven again in each fight
    end
    if RESET_EVENTS[event] then ClearBaseCache() end
    if BAR_EVENTS[event] then
        slotDirty = true
        uiDirty = true
    end
    MarkDirty()
end

local function OnPower(_, event, unit) MarkDirty() end

local function OnVehicle(_, event, unit) MarkDirty() end

-- Rule-specific events are only registered while the rule is in use, so a
-- player with neither rule on pays nothing for UNIT_AURA.
local function OnTargetChanged()
    targetSerial = targetSerial + 1
    for k in pairs(lastSeen) do lastSeen[k] = nil end
    for i = #recentAuras, 1, -1 do recentAuras[i] = nil end
    MarkDirty()
end

local function OnTargetAura(_, event, unit, info)
    if next(db.auraSpells) then OnTargetAuraUpdate(info) end
    MarkDirty()
end


local function OnCast(_, event, unit, castGUID, spellID)
    OnPlayerCast(spellID)
end

local function OnBags() MarkDirty() end

local function SyncRuleEvents()
    if not mod then return end
    local E = WF.Events
    E.Off("UNIT_AURA", mod); E.Off("PLAYER_TARGET_CHANGED", mod)
    E.Off("UNIT_SPELLCAST_SUCCEEDED", mod); E.Off("BAG_UPDATE_DELAYED", mod)
    if not (mod.active and db and db.enabled) then return end
    if next(db.auraSpells) then
        E.On("UNIT_AURA", mod, OnTargetAura, "target")
        E.On("PLAYER_TARGET_CHANGED", mod, OnTargetChanged)
        E.On("UNIT_SPELLCAST_SUCCEEDED", mod, OnCast, "player")
    end
    if db.gateway.enabled then
        E.On("BAG_UPDATE_DELAYED", mod, OnBags)          -- shard usability
    end
end

-------------------------------------------------------------------------------
--  Changing the selection (shared by the panel and the slash commands)
-------------------------------------------------------------------------------
local function Changed()
    MarkDirty()
    uiDirty = true
    SyncRuleEvents()
end

local function ToggleSpell(sid)
    local base = BaseOf(sid)
    if db.spells[base] or db.spells[sid] then
        db.spells[base], db.spells[sid] = nil, nil
    else
        db.spells[base] = true
    end
    Changed()
end

local function ToggleAura(sid, debuffID)
    local base = BaseOf(sid)
    if db.auraSpells[base] then
        db.auraSpells[base] = nil
    else
        db.auraSpells[base] = CleanID(debuffID) or true
    end
    Changed()
end

local function SetAuraInvert(v)
    db.auraInvert = v and true or false
    Changed()
end

local function ToggleSlot(slot)
    db.slots[slot] = (not db.slots[slot]) or nil
    slotDirty = true
    Changed()
end

local function SetBar(bar, on)
    for i = 0, 11 do db.slots[bar.first + i] = on or nil end
    slotDirty = true
    Changed()
end

local function SetScope(scope)
    db.scope = scope
    Changed()
end

local function SetPreview(v)
    previewing = v and true or false
    Changed()
end

-- Takes effect on screen immediately (no waiting for the next pass), so it can
-- be driven straight from a slider.
local function SetFade(v)
    v = math.floor(Clamp01(v) * 100 + 0.5) / 100
    if v == db.fadeAlpha then return end
    db.fadeAlpha = v
    ReapplyFade()
end

local function SetTimerFade(v)
    v = math.floor(Clamp01(v) * 100 + 0.5) / 100
    if v == db.timerAlpha then return end
    db.timerAlpha = v
    ReapplyFade()
end

local function SetShowTimer(on)
    on = on and true or false
    if on == db.showTimer then return end
    db.showTimer = on
    ReapplyFade()
end
-------------------------------------------------------------------------------
--  Settings pages
-------------------------------------------------------------------------------
local UI = WF.UI

local COL_SPELL = { 0.90, 0.15, 0.15 }   -- hidden by resource, chosen by spell
local COL_SLOT  = { 1.00, 0.55, 0.00 }   -- hidden because of an action bar slot
local COL_AURA  = { 0.64, 0.30, 0.85 }   -- hidden by my debuff on the target
local COL_NONE  = { 0.30, 0.24, 0.12 }   -- bronze frame, not selected

local function Say(msg) print("|cff0cd29fCDM Resource Dim:|r " .. tostring(msg)) end
ns.Print = Say

local function FadeLabel(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end
local function HideTooltip() GameTooltip:Hide() end

local function SpellName(sid) return WF.SpellName(sid) end

local function MakeCell(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.border:SetColorTexture(COL_NONE[1], COL_NONE[2], COL_NONE[3], 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.22)
    return b
end

local function StyleCell(b, mark)
    local c = COL_NONE
    if mark == "spell" or mark == "all" then c = COL_SPELL
    elseif mark == "slot" then c = COL_SLOT
    elseif mark == "aura" then c = COL_AURA end
    b.border:SetColorTexture(c[1], c[2], c[3], 1)
    b.icon:SetDesaturated(not mark)
    b.icon:SetAlpha(mark and 1 or 0.7)
end

-- Distinct abilities the Cooldown Manager currently shows, by bar then position.
local function CollectCDM()
    local list, seen = {}, {}
    ForEachIcon(function(icon, key)
        local sid = SpellIDOf(icon)
        if not sid then return end
        local base = BaseOf(sid)
        if seen[base] then return end
        seen[base] = true
        local left = 0
        if icon.GetLeft then
            local ok, v = pcall(icon.GetLeft, icon)
            if ok and type(v) == "number" and not issecretvalue(v) then left = v end
        end
        list[#list + 1] = { sid = sid, base = base, key = key, left = left, tex = WF.SpellIcon(sid) }
    end)
    table.sort(list, function(a, b)
        if a.key ~= b.key then return a.key < b.key end
        if a.left ~= b.left then return a.left < b.left end
        return a.sid < b.sid
    end)
    return list
end

local function CDMTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(SpellName(e.sid), 1, 1, 1)
    local mark = MarkOf(e.sid)
    if mark == "all" then
        GameTooltip:AddLine("Hidden: every Cooldown Manager ability is selected.", 1, 0.3, 0.3, true)
    elseif mark == "spell" then
        GameTooltip:AddLine("Hidden when you lack the resource. Click to stop.", 1, 0.3, 0.3, true)
    elseif mark == "slot" then
        GameTooltip:AddLine("Hidden because it sits on a selected action bar slot. Click to also pin it by spell.", 1, 0.6, 0, true)
    else
        GameTooltip:AddLine("Click to hide this icon when you lack the resource.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

local function AuraTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(SpellName(e.sid), 1, 1, 1)
    if db.auraSpells[e.base] then
        GameTooltip:AddLine("Hidden while your debuff is " .. (db.auraInvert and "missing from" or "on")
            .. " the target. Click to stop.", 0.8, 0.5, 1, true)
    else
        GameTooltip:AddLine("Click to hide this icon based on your debuff on the target.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

local function SlotTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local shown = false
    if not InCombatLockdown() and self.hasAction then
        shown = pcall(GameTooltip.SetAction, GameTooltip, self.slot)
    end
    if not shown then
        GameTooltip:AddLine("Action slot " .. tostring(self.slot), 1, 1, 1)
        GameTooltip:AddLine("Empty", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(db.slots[self.slot] and "Selected. Click to remove." or "Click to select this slot.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

local GRID_COLS, GRID_ROWS, CELL, PITCH = 13, 4, 36, 42

-- A Custom row holding a pooled icon grid (cells are created once, reused after).
local function AddGrid(sec, markOf, onClick, onEnter, emptyText)
    return sec:Custom(GRID_ROWS * PITCH + 16, function(row)
        local cells = {}
        local empty = row:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        empty:SetPoint("TOPLEFT", 16, -14)
        empty:SetText(emptyText)
        for i = 1, GRID_COLS * GRID_ROWS do
            local c = MakeCell(row, CELL)
            local col, r = (i - 1) % GRID_COLS, math.floor((i - 1) / GRID_COLS)
            c:SetPoint("TOPLEFT", row, "TOPLEFT", 18 + col * PITCH, -10 - r * PITCH)
            c:SetScript("OnClick", onClick)
            c:SetScript("OnEnter", onEnter)
            c:SetScript("OnLeave", HideTooltip)
            c:Hide()
            cells[i] = c
        end
        row.Refresh = function()
            if not db then return end
            local list = CollectCDM()
            for i = 1, #cells do
                local c, e = cells[i], list[i]
                if e then
                    c.entry = e
                    c.icon:SetTexture(e.tex)
                    StyleCell(c, markOf(e))
                    c:Show()
                else
                    c.entry = nil
                    c:Hide()
                end
            end
            empty:SetShown(#list == 0)
        end
    end)
end

local function BuildGeneral(page)
    local sec = page:Section("How hidden icons look", "what a hidden icon looks like")
    sec:Cols(function()
        sec:Slider("Hidden opacity", "Icon opacity while hidden. 0% = fully hidden. A faded icon is never brighter than EllesmereUI's own alpha for it.",
            0, 100, 1, function() return math.floor(db.fadeAlpha * 100 + 0.5) end,
            function(v) SetFade(v / 100) end, "%d%%")
        sec:Slider("Timer opacity", "Used while the timer is shown. Dragging it also turns the timer on.",
            0, 100, 1, function() return math.floor(db.timerAlpha * 100 + 0.5) end,
            function(v) SetTimerFade(v / 100); if not db.showTimer then SetShowTimer(true) end end, "%d%%")
        sec:Checkbox("Show the timer while hidden", "Off by default: the timer hides with the icon.",
            function() return db.showTimer end,
            function(v)
                SetShowTimer(v)
                if v and not previewing then previewing = true; MarkDirty() end
            end)
        sec:Checkbox("Preview on my Cooldown Manager", "Shows your selected icons as hidden right now. Ends when you close this window.",
            function() return previewing end, function(v) SetPreview(v) end)
    end)

    sec = page:Section("Which abilities", "the abilities this module may hide")
    sec:Segmented("Scope", "Hide only the abilities you pick, or every Cooldown Manager ability.",
        { { text = "Only the ones I select", value = SCOPE_SELECTED, width = 170 },
          { text = "Every ability", value = SCOPE_ALL, width = 120 } },
        function() return db.scope end, function(v) SetScope(v) end)
    sec:Info("Pick abilities on the Resource rule page (by icon or by action bar slot). Use the scope button at the top to share settings across characters or keep them per character.", 2)

    sec = page:Section("Also hide the selected abilities when", "any ticked state hides them")
    sec:Cols(function()
        sec:Checkbox("Unusable (wrong form, no proc...)", nil,
            function() return db.includeUnusable end, function(v) db.includeUnusable = v; Changed() end)
        for _, e in ipairs(STATES) do
            sec:Checkbox(e.label, nil,
                function() return db.states[e.key] and true or false end,
                function(v) db.states[e.key] = v or nil; Changed() end)
        end
    end)
end

local function BuildResource(page)
    local sec = page:Section("Hide when out of resource", "click an icon to select it")
    sec:Info("|cffe62626Red|r = chosen by spell.  |cffff8c00Orange|r = sits on a selected action bar slot below.  Hidden whenever you cannot afford the ability.", 2)
    AddGrid(sec, function(e) return MarkOf(e.sid) end,
        function(self) if self.entry then ToggleSpell(self.entry.sid) end end,
        CDMTooltip, "No Cooldown Manager icons found yet. Reopen this once your bars have loaded.")

    sec = page:Section("Hide by action bar slot", "follows the ability if you move it")
    sec:Info("Whatever ability sits on a selected slot is hidden in the Cooldown Manager.", 1)
    sec:Custom(#BARS * 32 + 14, function(row)
        local rows = {}
        for b, bar in ipairs(BARS) do
            local ry = -8 - (b - 1) * 32
            local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetPoint("TOPLEFT", row, "TOPLEFT", 16, ry - 6)
            label:SetText(bar.name)
            local cells = {}
            for i = 1, 12 do
                local cell = MakeCell(row, 24)
                cell:SetPoint("TOPLEFT", row, "TOPLEFT", 110 + (i - 1) * 28, ry)
                cell.slot = bar.first + i - 1
                cell:SetScript("OnClick", function(self) ToggleSlot(self.slot) end)
                cell:SetScript("OnEnter", SlotTooltip)
                cell:SetScript("OnLeave", HideTooltip)
                cells[i] = cell
            end
            local all = UI.Button(row, "All", 34, 20)
            all:SetPoint("TOPLEFT", row, "TOPLEFT", 110 + 12 * 28 + 8, ry - 2)
            all:SetScript("OnClick", function() SetBar(bar, true) end)
            local none = UI.Button(row, "None", 42, 20)
            none:SetPoint("LEFT", all, "RIGHT", 2, 0)
            none:SetScript("OnClick", function() SetBar(bar, false) end)
            rows[b] = cells
        end
        row.Refresh = function()
            if not db then return end
            local inCombat = InCombatLockdown()
            for b, bar in ipairs(BARS) do
                for i = 1, 12 do
                    local slot, cell = bar.first + i - 1, rows[b][i]
                    if not inCombat then   -- action bar contents are read out of combat only
                        local tex = GetActionTexture and GetActionTexture(slot)
                        if issecretvalue(tex) then tex = nil end
                        cell.hasAction = tex ~= nil
                        if tex then cell.icon:SetTexture(tex); cell.icon:Show() else cell.icon:Hide() end
                    end
                    StyleCell(cell, db.slots[slot] and "slot" or nil)
                end
            end
        end
    end)
    page.onShow = function() slotDirty = true end
end

local function BuildDebuff(page)
    local sec = page:Section("Hide while my debuff is on the target", "curses, Agony, Corruption, Moonfire...")
    sec:Info("The icon hides while your debuff is on the target and returns when it falls off. In combat the game hides target auras, so it follows your own casts (see /ogsg cdmres debuff status).", 3)
    sec:Checkbox("Reverse: hide while the debuff is missing instead", nil,
        function() return db.auraInvert end, function(v) SetAuraInvert(v) end)
    AddGrid(sec, function(e) return db.auraSpells[e.base] and "aura" or nil end,
        function(self) if self.entry then ToggleAura(self.entry.sid) end end,
        AuraTooltip, "No Cooldown Manager icons found yet.")
    sec:Buttons({ { text = "Print debuff status", width = 170, tip = "Shows what each debuff source reports (for troubleshooting).",
        fn = function() DebuffReport(Say) end } })
end

local function BuildGateway(page)
    local sec = page:Section("Gateway Control Shard", "Warlock")
    sec:Info("Hides the Gateway Control Shard while it cannot be used. Switched off, the shard is never hidden. Applies to its Cooldown Manager icon (add item 188152 as a custom item) and to EllesmereUI's GATEWAY READY alert.", 3)
    sec:Checkbox("Hide the shard when it is unusable", nil,
        function() return db.gateway.enabled end, function(v) db.gateway.enabled = v; Changed() end)
end

-------------------------------------------------------------------------------
--  Slash commands: /ogsg cdmres <command>; anything unknown opens the page
-------------------------------------------------------------------------------
local HELP = "commands: on | off | toggle | scope all|selected | spell <id> | slot <n> | unusable | " ..
             "fade <0-100> | state <name> | timer show|hide|<0-100> | debuff <id>|invert|status|trace | " ..
             "gateway on|off | preview"

local function Slash(m, msg)
    if not db then return false end
    local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(%S*)")

    if cmd == "on" or cmd == "off" or cmd == "toggle" then
        WF.Modules.SetEnabled(m, cmd == "toggle" and not db.enabled or cmd == "on")
        Say(db.enabled and "enabled" or "disabled")
    elseif cmd == "scope" then
        if arg == "all" or arg == "selected" then SetScope(arg); Say("scope: " .. arg)
        else Say("usage: /ogsg cdmres scope all|selected") end
    elseif cmd == "spell" then
        local id = CleanID(tonumber(arg))
        if id then
            ToggleSpell(id)
            Say(SpellName(id) .. ": " .. (SelectedBy(id) == "spell" and "selected" or "not selected"))
        else Say("usage: /ogsg cdmres spell <spellID>") end
    elseif cmd == "slot" then
        local n = CleanID(tonumber(arg))
        if n then
            ToggleSlot(n)
            Say("slot " .. n .. ": " .. (db.slots[n] and "selected" or "not selected"))
        else Say("usage: /ogsg cdmres slot <actionSlot>") end
    elseif cmd == "unusable" then
        db.includeUnusable = not db.includeUnusable
        Changed()
        Say("also when unusable: " .. (db.includeUnusable and "on" or "off"))
    elseif cmd == "state" then
        local hit
        for _, e in ipairs(STATES) do if e.key == arg then hit = e end end
        if hit then
            db.states[arg] = (not db.states[arg]) or nil
            Changed()
            Say(hit.label .. ": " .. (db.states[arg] and "hide" or "no change"))
        else
            local keys = {}
            for _, e in ipairs(STATES) do keys[#keys + 1] = e.key end
            Say("usage: /ogsg cdmres state " .. table.concat(keys, "|"))
        end
    elseif cmd == "fade" then
        local n = tonumber(arg)
        if n and n >= 0 and n <= 100 then
            SetFade(n / 100); uiDirty = true
            Say("opacity when hidden: " .. FadeLabel(db.fadeAlpha))
        else Say("usage: /ogsg cdmres fade <0-100>  (now " .. FadeLabel(db.fadeAlpha) .. ")") end
    elseif cmd == "debug" then
        local icon = next(desired)
        if not icon then Say("no icon is being held right now (try /ogsg cdmres preview)") return true end
        local function dump(f, indent, depth)
            local ok, t = pcall(f.GetObjectType, f)
            Say(indent .. tostring(ok and t or "?") .. " alpha=" .. tostring(f.GetAlpha and OwnerAlpha(f) or "?"))
            if depth <= 0 then return end
            if f.GetRegions then for _, r in ipairs({ f:GetRegions() }) do dump(r, indent .. "  ", 0) end end
            if f.GetChildren then
                for _, c in ipairs({ f:GetChildren() }) do
                    if IsUsableFrame(c) then dump(c, indent .. "  ", depth - 1) end
                end
            end
        end
        dump(icon, "", 3)
    elseif cmd == "debuff" then
        local a1, a2 = (msg or ""):lower():match("^%S+%s+(%S+)%s*(%S*)")
        if a1 == "trace" then
            auraTrace = not auraTrace
            for k in pairs(auraTraceLast) do auraTraceLast[k] = nil end
            Say("debuff trace: " .. (auraTrace and "on (prints every change of the rule's decision)" or "off"))
        elseif a1 == "status" then
            DebuffReport(Say)
        elseif a1 == "invert" then
            SetAuraInvert(not db.auraInvert)
            Say("debuff rule: hide while the debuff is " .. (db.auraInvert and "missing" or "on the target"))
        else
            local id = CleanID(tonumber(a1))
            if id then
                ToggleAura(id, tonumber(a2))
                Say(SpellName(id) .. ": debuff rule " .. (db.auraSpells[BaseOf(id)] and "on" or "off"))
            else Say("usage: /ogsg cdmres debuff <spellID> [debuffSpellID] | invert | status | trace") end
        end
    elseif cmd == "timer" then
        local n = tonumber(arg)
        if arg == "show" or arg == "hide" then
            SetShowTimer(arg == "show"); uiDirty = true
            Say("timer while hidden: " .. (db.showTimer and "shown" or "hidden"))
        elseif n and n >= 0 and n <= 100 then
            SetTimerFade(n / 100); SetShowTimer(n > 0); uiDirty = true
            Say("timer while hidden: " .. (db.showTimer and (FadeLabel(db.timerAlpha) .. " opacity") or "hidden"))
        else
            Say("usage: /ogsg cdmres timer show|hide|<0-100>  (now " ..
                (db.showTimer and FadeLabel(db.timerAlpha) or "hidden") .. ")")
        end
    elseif cmd == "gateway" then
        local g = db.gateway
        if arg == "on" or arg == "off" then g.enabled = (arg == "on")
        elseif arg ~= "" then Say("usage: /ogsg cdmres gateway on|off") return true end
        Changed()
        Say("gateway shard: " .. (g.enabled and "hidden while unusable" or "never hidden"))
    elseif cmd == "preview" then
        SetPreview(not previewing)
        Say("preview: " .. (previewing and "on" or "off"))
    elseif cmd == "help" or cmd == "?" then
        Say(HELP)
    else
        return false   -- open the page
    end
    return true
end

-------------------------------------------------------------------------------
--  Registration
-------------------------------------------------------------------------------
local function CooldownManagerPresent()
    if EUINS() then return true end
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUICooldownManager") then return true end
    return _G.EssentialCooldownViewer ~= nil or _G.UtilityCooldownViewer ~= nil
end

mod = WF.Modules.Register({
    key = "cdmres", name = "CDM Resource Dim", group = "ellesmere", scope = "account",
    icon = "Interface\\Icons\\INV_Misc_Gem_Variety_01",
    desc = "Hide or fade Cooldown Manager icons while you lack the resource, or while your debuff is on the target.",
    enabledField = "enabled",
    requires = function()
        if not CooldownManagerPresent() then return false, "needs the Cooldown Manager" end
        return true
    end,
    pages = {
        { key = "general",  name = "General",       desc = "Scope, extra states and how hidden icons look", build = BuildGeneral },
        { key = "resource", name = "Resource rule", desc = "Pick abilities by icon or action bar slot",    build = BuildResource },
        { key = "debuff",   name = "Debuff rule",   desc = "Hide while your debuff is on the target",        build = BuildDebuff },
        { key = "gateway",  name = "Gateway shard", desc = "Warlock Gateway Control Shard",                  build = BuildGateway },
    },
    OnLoad = function(m) InitDB(m.db) end,
    OnEnable = function(m)
        dirty, slotDirty = true, true
        local E = WF.Events
        for _, e in ipairs(CORE_EVENTS) do E.On(e, m, OnEvent) end
        E.On("UNIT_POWER_UPDATE", m, OnPower, "player")
        E.On("UNIT_DISPLAYPOWER", m, OnPower, "player")
        E.On("UNIT_ENTERED_VEHICLE", m, OnVehicle, "player")
        E.On("UNIT_EXITED_VEHICLE", m, OnVehicle, "player")
        E.On("PLAYER_SPECIALIZATION_CHANGED", m, OnEvent, "player")
        WF.Tick.Add("cdmres", MIN_INTERVAL, Pass)
        SyncRuleEvents()
    end,
    OnDisable = function(m)
        previewing = false
        ClearAll()
        enforcing = false
        WF.Tick.Remove("cdmres-enf")
        SyncRuleEvents()   -- no-op while inactive
    end,
    OnWindowHidden = function(m)
        if previewing then previewing = false; MarkDirty() end
    end,
    OnSlash = Slash,
})
end
