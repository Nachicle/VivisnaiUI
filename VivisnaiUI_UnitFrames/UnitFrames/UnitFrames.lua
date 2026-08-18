-- VivisnaiUI_UnitFrames
-- Minimal, aesthetic unit frames for player, target and pet. Each frame is a
-- compact health bar (name on the left, value/percent on the right) with a thin
-- power bar beneath, bordered to match the rest of VivisnaiUI.
--
-- The frames are SecureUnitButtons: left-click targets, right-click opens the
-- unit menu, and RegisterUnitWatch shows/hides them with the unit (so target and
-- pet appear only when present) -- all of which keeps working in combat. The only
-- combat-restricted operation is *moving* a secure frame, so layout/position
-- changes are deferred out of combat.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local SUBADDON_NAME = "VivisnaiUI_UnitFrames"

local Config  = VivisnaiUI.Config
local Colors  = VivisnaiUI.Colors
local Anchors = VivisnaiUI.Anchors
local Media   = VivisnaiUI.Media
local Border  = VivisnaiUI.Border
local Fonts   = VivisnaiUI.Fonts

VivisnaiUI.UnitFrames = {}
local UF = VivisnaiUI.UnitFrames

-- Units managed, in stacking/registration order.
local UNITS = { "player", "target", "targettarget", "focus", "pet" }

-- Nicer anchor/label keys (UNITS tokens aren't all 1:1 with a locale string).
local UNIT_LABEL_KEY = {
    player       = "Player",
    target       = "Target",
    targettarget = "Target of Target",
    focus        = "Focus",
    pet          = "Pet",
}

local FLAT = "Interface/Buttons/WHITE8X8"

-- ============================================================
-- Config
-- ============================================================
-- Style fields every unit carries independently (each unit frame is fully
-- self-contained, mirroring how each Action Bar has its own layout/size -- no
-- shared "global style" section).
local UNIT_STYLE_DEFAULTS = {
    width             = 200,
    -- Height of the WHOLE frame, spacing included. The health and power bars share
    -- it in proportion to their weights (see ResolveHeights), so the frame occupies
    -- exactly this much whether or not the power bar is showing -- which is what
    -- lets it equalise cleanly with a matchSize anchor.
    height            = 34,
    -- Relative shares, NOT percentages: they are normalised over the bars actually
    -- visible, so hiding the power bar just gives the health bar everything.
    healthWeight      = 26,
    powerWeight       = 6,
    spacing           = 2,
    classColorHealth  = true,         -- color health by unit class/reaction
    healthTextFormat  = "VALUE",      -- VALUE | PERCENT | BOTH
    showRoleIcon      = true,         -- tank/healer/dps icon (player frame only, in a group)
    roleIconSize      = 16,
    showLeaderIcon    = true,         -- leader crown (player frame only, when leading)
    leaderIconSize    = 14,
    showRaidMarker    = true,         -- raid target marker (skull/cross/...)
    -- No size setting: it's derived from the health bar's height (80%, square).
    -- LEFT | RIGHT: which side of the NAME the marker sits on. Deliberately NOT
    -- the old `raidMarkerSide`: that key meant "which edge inside the bar", and a
    -- profile saved under the old meaning would be read as the opposite side here.
    -- Defaults only fill in MISSING keys (Config.DeepMerge), so a rename is what
    -- actually retires the stale value -- changing the default alone does nothing
    -- to a profile that already has one.
    raidMarkerNameSide = "LEFT",
    -- Rest and combat share one "state icon" slot on the player frame: one size,
    -- one offset, and only ever one of them visible at a time.
    showRestIcon      = true,         -- "zZz" while resting (player frame only)
    showCombatIcon    = true,         -- combat mark, same slot (player frame only)
    restIconSize      = 14,
    restOffsetX       = 12,           -- icon CENTRE, from the health bar's LEFT
    restOffsetY       = 0,            -- edge; the Z's fly up from this point
    -- Name and health text each carry their OWN font size/offset -- they're
    -- separate elements, not one shared "text style". Either can be hidden
    -- outright (a bare bar), independently and per unit.
    showName          = true,
    showHealthText    = true,
    nameFontSize      = 12,
    nameOffsetX       = 0,            -- nudge the unit name horizontally
    nameOffsetY       = 0,            -- nudge the unit name vertically
    healthFontSize    = 12,
    healthOffsetX     = 0,            -- nudge the health value horizontally
    healthOffsetY     = 0,            -- nudge the health value vertically
}

-- Shallow-copy the shared style defaults into a per-unit table, then layer the
-- unit-specific fields (power/mirror/scale/anchor) on top.
local function UnitDefaults(fields)
    local t = {}
    for k, v in pairs(UNIT_STYLE_DEFAULTS) do t[k] = v end
    for k, v in pairs(fields) do t[k] = v end
    return t
end

UF.DEFAULTS = {
    hideBlizzard = true,   -- hide the default player/target/pet frames
    -- `mirror` flips a frame: name on the RIGHT, health value on the LEFT, so the
    -- target reads as a mirror image of the player.
    --
    -- The default layout is built AROUND the resource-bar stack: player and target
    -- are wide frames flanking it left and right (anchored to "ResourceBars:frame",
    -- so they follow it wherever it goes), with focus and target-of-target hanging
    -- off the target and the pet strip tucked under the player. A missing anchor
    -- target degrades to UIParent (Anchors:ApplyPoint), so a disabled ResourceBars
    -- subaddon leaves these positioned oddly rather than broken.
    units = {
        player = UnitDefaults({
            showPower = false, mirror = false, raidMarkerNameSide = "RIGHT",
            width = 256, height = 33, healthWeight = 33, powerWeight = 3, spacing = 0,
            nameFontSize = 22, healthFontSize = 22,
            -- Bigger "zZz"/combat mark, nudged clear of the wider name.
            restIconSize = 23, restOffsetX = 17,
            anchorTo = "ResourceBars:frame", anchor = "TOPRIGHT", relativePoint = "TOPLEFT",
            x = -20, y = -0.5,
        }),
        target = UnitDefaults({
            showPower = true, mirror = true,
            width = 256, height = 39, healthWeight = 33,
            nameFontSize = 22, healthFontSize = 22,
            anchorTo = "ResourceBars:frame", anchor = "TOPLEFT", relativePoint = "TOPRIGHT",
            x = 20, y = 0,
        }),
        -- Target of target: small frame riding off the target's right edge. Has no
        -- reliable value events, so it's polled (see RegisterEvents). Bar only --
        -- the health number is off, there's no room for it at this width.
        targettarget = UnitDefaults({
            showPower = true, mirror = true, showHealthText = false,
            width = 140, height = 32, healthWeight = 24,
            anchorTo = "UnitFrames:target", anchor = "LEFT", relativePoint = "RIGHT",
            x = 8, y = 0,
        }),
        -- Focus: stacked directly ABOVE the target (the "other" thing you watch),
        -- sized down so it reads as secondary to it.
        focus = UnitDefaults({
            showPower = true, mirror = true,
            width = 170, height = 29, healthWeight = 22, powerWeight = 5,
            nameFontSize = 10, healthFontSize = 10,
            anchorTo = "UnitFrames:target", anchor = "BOTTOMRIGHT", relativePoint = "TOPRIGHT",
            x = 0, y = 23.5,
        }),
        -- Pet: a thin health strip under the player frame, width-matched to it
        -- (matchSize), so it reads as part of the player block rather than its own
        -- frame. No power bar, no health number, name pulled up over the strip.
        pet = UnitDefaults({
            showPower = false, mirror = true, showHealthText = false,
            width = 170, height = 10, healthWeight = 10, powerWeight = 5,
            nameFontSize = 12, healthFontSize = 10, nameOffsetY = -13,
            anchorTo = "UnitFrames:player", anchor = "TOP", relativePoint = "BOTTOM",
            matchSize = true, x = 0.5, y = -6,
        }),
    },
}

function UF:RegisterDefaults()
    Config:RegisterDefaults({ unitFrames = UF.DEFAULTS })
end

local function cfg() return VivisnaiUI:GetProfile().unitFrames end

-- ============================================================
-- Heights
-- ============================================================
-- A frame owns ONE height; the bars inside divide it. Returns the frame total and
-- the two bar heights, all whole numbers adding up exactly (total = health +
-- spacing + power, or total = health with the power bar hidden).
--
-- `matched` is the height a matchSize anchor imposes, when there is one. It has to
-- be resolved BEFORE this, not applied after: SetHeight'ing the frame once the bars
-- are already sized only stretches the box and leaves them floating inside it.
local MIN_BAR = 1

local function Weight(v, fallback)
    if type(v) ~= "number" or v <= 0 then return fallback end
    return v
end

function UF:ResolveHeights(uc, matched)
    local total     = matched or uc.height or 34
    local showPower = uc.showPower ~= false
    if not showPower then
        return math.max(total, MIN_BAR), math.max(total, MIN_BAR), 0
    end

    local spacing = uc.spacing or 0
    local avail   = total - spacing
    if avail < MIN_BAR * 2 then avail = MIN_BAR * 2 end

    local hw, pw = Weight(uc.healthWeight, 26), Weight(uc.powerWeight, 6)
    local healthH = math.floor(avail * hw / (hw + pw) + 0.5)
    -- Clamp both ways, then take the power bar from the remainder, so rounding can
    -- never make the pair miss the total.
    if healthH < MIN_BAR then healthH = MIN_BAR end
    if healthH > avail - MIN_BAR then healthH = avail - MIN_BAR end
    return avail + spacing, healthH, avail - healthH
end

-- Each bar used to carry its own pixel height; a frame now has one total that the
-- bars share by weight. Convert an old profile in place the first time we see it:
-- weights being relative, reusing the old pixel heights reproduces the previous
-- proportions exactly, and what the bars used to add up to becomes the frame
-- height. A no-op once no unit has a `healthHeight` left, which is the case for
-- anything written by this version.
function UF:MigrateLegacyHeights()
    local c = cfg()
    if not c or not c.units then return end
    for _, uc in pairs(c.units) do
        if type(uc.healthHeight) == "number" then
            local powerH = (type(uc.powerHeight) == "number") and uc.powerHeight or 6
            uc.healthWeight = uc.healthHeight
            uc.powerWeight  = powerH
            uc.height = uc.healthHeight
                + ((uc.showPower ~= false) and ((uc.spacing or 0) + powerH) or 0)
            uc.healthHeight, uc.powerHeight = nil, nil
        end
    end
end

-- ============================================================
-- Colours
-- ============================================================
local POWER_COLORS = {
    [Enum.PowerType.Mana]       = { 0.25, 0.42, 0.90 },
    [Enum.PowerType.Rage]       = { 0.78, 0.20, 0.22 },
    [Enum.PowerType.Focus]      = { 0.85, 0.52, 0.25 },
    [Enum.PowerType.Energy]     = { 0.90, 0.85, 0.30 },
    [Enum.PowerType.RunicPower] = { 0.30, 0.55, 0.85 },
    [Enum.PowerType.LunarPower] = { 0.30, 0.52, 0.92 },
    [Enum.PowerType.Maelstrom]  = { 0.10, 0.50, 0.95 },
    [Enum.PowerType.Insanity]   = { 0.45, 0.10, 0.80 },
    [Enum.PowerType.Fury]       = { 0.60, 0.22, 0.80 },
    [Enum.PowerType.Pain]       = { 0.85, 0.42, 0.10 },
}

-- Midnight secret-value detector (global; absent on pre-12.0 clients).
local issecretvalue = issecretvalue

-- Return `v` only when it is plainly observable, else nil.
--
-- 12.1 made a whole batch of Unit APIs (UnitClass, UnitRace, UnitSex,
-- UnitGroupRolesAssigned, UnitIsGroupLeader, UnitInRaid, UnitIsPVP, ...) return
-- SECRETS whenever the unit's identity is secret, so that addons can't correlate
-- secret units with each other. A secret raises on any comparison, truthiness test
-- or use as a table key -- which is exactly what code that consumes those tokens
-- does. Funnelling them through here turns "unreadable" into a plain nil the
-- callers already know how to handle (no icon / fallback colour).
--
-- type() only reflects the slot and never observes the value, so it is the one safe
-- way to tell a plain nil apart from an unreadable one.
local function Observable(v)
    if type(v) == "nil" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- Health/name colour for a unit: class colour for players, reaction colour for
-- NPCs (hostile red / neutral yellow / friendly green).
--
-- Both lookups degrade instead of erroring (see Observable): a secret class token
-- falls through to the reaction colour, and a secret reaction to neutral grey. For
-- an instanced/arena enemy that means the bar loses its class tint -- unavoidable,
-- as 12.1 ships no secret-aware sink that maps a class token to a colour.
local function UnitColor(unit)
    if UnitIsPlayer(unit) then
        local class = Observable(select(2, UnitClass(unit)))
        local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if cc then return cc.r, cc.g, cc.b end
    end
    local reaction = Observable(UnitReaction(unit, "player"))
    if reaction then
        if reaction >= 5 then return 0.25, 0.75, 0.30
        elseif reaction == 4 then return 0.90, 0.80, 0.20
        else return 0.80, 0.25, 0.25 end
    end
    return 0.5, 0.5, 0.5
end

-- Split a string into its first character and the rest, honouring UTF-8 so an
-- accented/multi-byte leading letter isn't cut mid-codepoint.
local function FirstChar(s)
    if not s or s == "" then return "", "" end
    local b = s:byte(1)
    local len = 1
    if b >= 240 then len = 4
    elseif b >= 224 then len = 3
    elseif b >= 192 then len = 2 end
    return s:sub(1, len), s:sub(len + 1)
end

-- Name with the first letter tinted (r,g,b are 0-1) and the rest left white. The
-- mostly-white text stays legible over the (often class-coloured) health fill.
local function ColoredName(name, r, g, b)
    if not name then return "" end
    local hex = string.format("%02x%02x%02x",
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    -- In Midnight, UnitName returns a *secret* string while execution is tainted
    -- by us (combat / after a click-target). A secret can't be split: `:sub`/
    -- `:byte` error and field-width format modifiers (`%.1s`) are blocked on
    -- secrets since 12.0.5, so first-letter-only tinting is impossible. We can
    -- only hand the whole secret to a secret-aware sink. So: tint just the first
    -- letter when the name is observable, else colour the WHOLE name via the
    -- secret-aware WrapTextInColorCode. See the secret-values notes.
    if not (issecretvalue and issecretvalue(name)) then
        local ok, first, rest = pcall(FirstChar, name)
        if ok and first and first ~= "" then
            return "|cff" .. hex .. first .. "|r" .. rest
        end
    end
    if WrapTextInColorCode then
        return WrapTextInColorCode(name, "ff" .. hex) -- "ff"=opaque alpha
    end
    return string.format("|cff" .. hex .. "%s|r", name)
end

-- Fitting a name to the bar happens in two stages: shrink the font a little,
-- then TRUNCATE with a trailing "..." the way Blizzard's frames do. The shrink
-- is deliberately shallow -- a name is a label, not a paragraph, and a 22px name
-- collapsing to 8px to fit reads as broken rather than as small.
--
-- The ellipsis itself is drawn by the engine: a FontString with word wrap off
-- (set at creation) and a hard width truncates its text and appends "...". So
-- "truncate" here just means "stop dropping the size and cap the width".
local NAME_MIN_SIZE = 8
-- How far a name may shrink before it is truncated instead, as a fraction of its
-- CONFIGURED size. Relative rather than absolute so every frame keeps its own
-- proportions: the player's 22px name bottoms out at 17, the focus frame's 10px
-- name at 8, and neither ends up looking like it belongs to the other frame.
local NAME_SHRINK_FLOOR_FRAC = 0.8
-- Fraction of the frame width the name may occupy (the rest is health text).
local NAME_WIDTH_FRAC = 0.72

-- MeasureWidth below measures with the SAME font the name is finally drawn in,
-- which is what makes the shrink-to-fit correct.
local function FontForName(name)
    return Fonts:Bold()
end

-- Smallest size this name may shrink to before it is truncated instead: a
-- fraction of the configured size, never below the absolute floor.
local function FloorNameSize(baseSize)
    return math.max(NAME_MIN_SIZE, math.floor(baseSize * NAME_SHRINK_FLOOR_FRAC))
end

-- A single hidden FontString used ONLY to measure observable names. Measurement
-- APIs get permanently tainted once a FontString has displayed secret text, so
-- we never put a secret name in here -- it stays "clean" for the life of the
-- session and reliably measures ally names even after the visible name has shown
-- a secret enemy. GetUnboundedStringWidth gives the natural width ignoring any
-- width cap (falls back to GetStringWidth on clients without it).
local _measureFS
local function MeasureWidth(name, size)
    if not _measureFS then
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:Hide()
        _measureFS = holder:CreateFontString(nil, "OVERLAY")
    end
    _measureFS:SetFont(FontForName(name), size, "OUTLINE")
    _measureFS:SetText(name) -- only ever an observable name -> never contaminated
    if _measureFS.GetUnboundedStringWidth then return _measureFS:GetUnboundedStringWidth() end
    return _measureFS:GetStringWidth()
end

-- Fit a name into `maxWidth`: shrink the font down to FloorNameSize, and if the
-- name STILL doesn't fit at that size, cap the box so the engine truncates it
-- with a trailing "..." (Blizzard's behaviour). Measured on the clean
-- MeasureWidth FontString, never on the visible one.
--
-- Midnight limit (confirmed in-game): a *secret* name (combat / instanced
-- enemies) can't be measured or sized dynamically. GetStringWidth returns a
-- secret number, and SetFont REJECTS a secret height (12.0.7
-- RequiresValidFontHeight validation), so even the CurveObject:Evaluate
-- pass-through dead-ends. So a secret name skips straight to the floor size (a
-- plain number SetFont accepts) and relies entirely on the width cap: truncation
-- is the one fit-to-width tool that still works on a value we can't look at.
--
-- This owns the FontString's WIDTH, because the width and the size are one
-- decision. The cap is applied ONLY when the name overflows at its floor size --
-- a name that fits keeps SetWidth(0) (auto-sizing), so the box hugs the text and
-- the raid marker anchors flush against the name instead of against a
-- fixed-width box with a gap in it. A truncated name fills the box by
-- definition, so it stays flush either way.
local function FitNameFont(fs, baseSize, maxWidth, name)
    local font      = FontForName(name)
    local floorSize = FloorNameSize(baseSize)
    local cap       = (maxWidth and maxWidth > 0) and maxWidth or nil

    if issecretvalue and issecretvalue(name) then
        fs:SetFont(font, floorSize, "OUTLINE")
        fs:SetWidth(cap or 0)
        return
    end

    fs:SetWidth(0)
    fs:SetFont(font, baseSize, "OUTLINE")
    if not cap or not name then return end

    local w = MeasureWidth(name, baseSize)
    if not w or w <= cap then return end

    -- Proportional first guess, clamped to the floor (and never UP: a wide-script
    -- floor can exceed a small configured size, which must not enlarge the name).
    local scaled = math.max(floorSize, math.floor(baseSize * cap / w))
    if scaled > baseSize then scaled = baseSize end
    if scaled < baseSize then fs:SetFont(font, scaled, "OUTLINE") end

    -- Second measurement, at the size actually applied: the guess above is an
    -- estimate, so this is what decides whether the ellipsis is needed.
    local fitted = MeasureWidth(name, scaled)
    if fitted and fitted > cap then fs:SetWidth(cap) end
end

-- ============================================================
-- Secret-value helpers (WoW 12.0 Midnight) -- see [[midnight-secret-unit-values]]
-- ============================================================
local function ShortNum(v)
    if v >= 1e6 then return string.format("%.1fM", v / 1e6)
    elseif v >= 1e4 then return string.format("%.1fk", v / 1e3) end
    return tostring(v)
end

-- A secret can't be observed but can be passed to trusted C-side setters. Show a
-- nicely abbreviated number when the value is plain, else hand the raw secret to
-- SetText (abbreviation lost, number still renders).
local function SafeSetText(fontString, value)
    local ok, str = pcall(ShortNum, value)
    if ok then fontString:SetText(str); return end
    -- Secret value: ShortNum's comparisons errored. AbbreviateNumbers is a
    -- secret-aware sink, so it still abbreviates (Blizzard's k/M thresholds);
    -- only if that fails do we hand the raw secret to SetText (full number).
    if AbbreviateNumbers and pcall(function() fontString:SetText(AbbreviateNumbers(value)) end) then return end
    pcall(fontString.SetText, fontString, value)
end

-- Linear curve mapping 0->0, 1->100 so Blizzard scales the (secret) 0-1 ratio to
-- 0-100 server-side; string.format (secret-aware) then renders it.
local PCT_CURVE
local function GetPctCurve()
    if PCT_CURVE ~= nil then return PCT_CURVE or nil end
    if C_CurveUtil and C_CurveUtil.CreateCurve then
        local ok, curve = pcall(function()
            local cv = C_CurveUtil.CreateCurve()
            if cv.SetType and Enum and Enum.LuaCurveType then cv:SetType(Enum.LuaCurveType.Linear) end
            cv:AddPoint(0.0, 0); cv:AddPoint(1.0, 100)
            return cv
        end)
        PCT_CURVE = ok and curve or false
        return PCT_CURVE or nil
    end
    PCT_CURVE = false
    return nil
end

-- Returns (havePct, pctValue) without ever observing the secret percentage.
local function GetPercent(fn, ...)
    if not fn then return false end
    local ok, v = pcall(fn, ...)
    if ok then return true, v end
    return false
end

local function SetBarText(fontString, cur, havePct, pct, fmt)
    if fmt == "PERCENT" then
        if havePct and pcall(function() fontString:SetText(string.format("%.0f%%", pct)) end) then return end
        SafeSetText(fontString, cur)
    elseif fmt == "BOTH" then
        if havePct then
            if pcall(function() fontString:SetText(string.format("%s  %.0f%%", cur, pct)) end) then return end
            if pcall(function() fontString:SetText(string.format("%.0f%%", pct)) end) then return end
        end
        SafeSetText(fontString, cur)
    else
        SafeSetText(fontString, cur)
    end
end

-- Set a bar's fill from (possibly secret) value/max. Both are passed straight to
-- the C-side setters; max is never observed (no `max > 0` comparison, which would
-- error on a secret). Falls back to a 0-1 range if the setter rejects the max.
local function SetBarFill(bar, value, maxValue)
    if maxValue ~= nil then
        if not pcall(bar.SetMinMaxValues, bar, 0, maxValue) then
            bar:SetMinMaxValues(0, 1)
        end
    end
    pcall(bar.SetValue, bar, value)
end

-- ============================================================
-- Raid target markers (skull, cross, star, ...)
-- ============================================================
-- Icon size (square) as a multiple of the NAME's font size, since the marker sits
-- beside the name and should read as part of that line -- keyed to the bar height
-- instead, two units with identical text ended up with visibly different icons
-- whenever their health bars differed in height. This is the single knob for
-- bigger/smaller.
local RAID_MARKER_FONT_SCALE = 1
-- All 8 icons live in one 4x4 atlas; index 1-8 maps to a quarter-by-quarter cell.
-- Custom sheet replacing Blizzard's "Interface\TargetingFrame\UI-RaidTargetingIcons".
-- It has to keep that file's 4x4 layout and cell order: SetRaidTargetIconTexture
-- picks the cell from a SECRET index, so a mis-ordered sheet would show the wrong
-- marker with no way to detect it from Lua. Must stay an UNCOMPRESSED 32-bit TGA --
-- WoW's loader rejects RLE-compressed ones and the icon silently draws blank.
local RAID_MARKER_TEXTURE = "Interface\\AddOns\\VivisnaiUI_UnitFrames\\Assets\\RaidMarkers"

-- CONFIRMED in-game (12.0, via /vuimark): GetRaidTargetIndex returns a SECRET
-- value -- and not only in combat. So the index can never be observed: no
-- truthiness test (`if index then`), no arithmetic, no tostring. Any of those
-- errors, which is exactly what silently hid this icon before.
--
-- The flow therefore has to be secret-in, secret-out: hand the raw value straight
-- to SetRaidTargetIconTexture, a trusted sink that internally calls
-- texture:SetSpriteSheetCell(cell, rows, cols) -- a C-side method that accepts a
-- SECRET cell index. That call is the only reason this icon can be drawn at all.
--
-- Crucially, SetSpriteSheetCell only picks the CELL: it does not assign the
-- texture file. The sprite sheet has to be set first or the cell indexes into
-- nothing and the icon draws blank (confirmed via /vuimark: applyOk=true but
-- tex=nil). Setting it every update is cheap and keeps the two in lockstep.
local function ApplyMarkerTexture(texture, index)
    texture:SetTexture(RAID_MARKER_TEXTURE)
    SetRaidTargetIconTexture(texture, index)
end

-- Reported once per session to /vuilog rather than swallowed: a silent hide is
-- indistinguishable from "this unit has no marker", which is what made the
-- original failure impossible to diagnose.
local _markerErrLogged = false
local function UpdateRaidMarker(f, uc)
    local icon = f.raidMarker
    if not icon then return end
    if uc.showRaidMarker == false then
        icon:Hide()
        return
    end
    -- An UNMARKED unit returns a plain nil, which Blizzard's sink rejects
    -- ("bad argument #1 to 'SetSpriteSheetCell'"). type() reflects the slot
    -- without observing the value, so it separates that ordinary case from a real
    -- failure -- and keeps the log meaningful instead of crying wolf on every
    -- unmarked unit.
    local index = GetRaidTargetIndex(f.unit)
    if type(index) == "nil" then
        icon:Hide()
        return
    end

    local ok, err = pcall(ApplyMarkerTexture, icon, index)
    if ok then
        icon:Show()
    else
        icon:Hide()
        if not _markerErrLogged then
            _markerErrLogged = true
            VivisnaiUI:Info("|cffff0000UnitFrames raid marker:|r " .. tostring(err))
        end
    end
end

-- ============================================================
-- Resting icon
-- ============================================================
-- Rest and combat are two textures sharing ONE slot on the player frame: same
-- anchor, same size, never both at once. Placement is a plain offset from the
-- health bar's left edge (restOffsetX/Y) rather than a position derived from the
-- name, so it depends only on config and lives in StyleFrame.
local REST_ICON_TEXTURE   = "Interface\\AddOns\\VivisnaiUI_UnitFrames\\Assets\\Zzz"
local COMBAT_ICON_TEXTURE = "Interface\\AddOns\\VivisnaiUI_UnitFrames\\Assets\\A"

-- Both are PLAYER-only states, so no other frame has either built for it and
-- bails out immediately. IsResting and UnitAffectingCombat are plain player data
-- (never secret), so they can be tested directly.
--
-- Combat WINS: while fighting you are not resting, so the rest icon goes even if
-- the combat icon itself is switched off -- that toggle governs the icon, not the
-- precedence between the two states.
local function UpdateStateIcons(f, uc)
    if not f.stateSlot then return end

    local inCombat = UnitAffectingCombat("player")
    local combat = inCombat and uc.showCombatIcon ~= false
    local rest   = not inCombat and uc.showRestIcon ~= false and IsResting()

    f.combatIcon:SetShown(combat and true or false)
    f.restIcon:SetShown(rest and true or false)
end

-- ============================================================
-- Bar factory
-- ============================================================
-- The border is the shared core primitive (VivisnaiUI.Border): four OVERLAY edge
-- textures above the fill, with the thickness expressed in real screen pixels so
-- all four sides rasterise identically at any UI scale.
local function CreateBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(FLAT)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(FLAT)
    -- Full-bleed, NOT inset by 1: the border is one screen PIXEL thick, which is
    -- less than one frame unit at any scale (0.71 units at 1080p, 0.53 at 1440p),
    -- so a 1-unit inset left a transparent sliver between the background and the
    -- border. The border draws on OVERLAY, above this BACKGROUND texture, so
    -- letting the bg run under it hides nothing and can never gap.
    bg:SetAllPoints(bar)
    bg:SetVertexColor(0.12, 0.12, 0.12, 0.85)
    bar.bg = bg
    Border:Add(bar)
    return bar
end

-- ============================================================
-- Frame construction
-- ============================================================
UF.frames = {}

function UF:CreateUnitFrame(unit)
    local L = VivisnaiUI.L
    local f = CreateFrame("Button", "VivisnaiUI_UF_" .. unit, UIParent, "SecureUnitButtonTemplate")
    f.unit = unit
    f:SetFrameStrata("MEDIUM")

    -- Secure click behaviour: left targets, right opens the unit menu.
    f:SetAttribute("unit", unit)
    f:SetAttribute("type1", "target")
    f:SetAttribute("type2", "togglemenu")
    f:RegisterForClicks("AnyUp")

    -- Tooltip on hover. Scripts (unlike attributes) are unprotected, so this is
    -- safe to set in combat; SetUnit reads the live unit token off the frame.
    -- Route ownership through the Tooltip module so its anchor-mode setting
    -- (DEFAULT/CURSOR/ANCHOR) is honoured; fall back to ANCHOR_RIGHT if that
    -- subaddon isn't loaded.
    f:SetScript("OnEnter", function(self)
        if not UnitExists(self.unit) then return end
        local TT = VivisnaiUI.Tooltip
        if TT and TT.SetOwnerForUnit then
            TT:SetOwnerForUnit(self, GameTooltip, "ANCHOR_RIGHT")
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        end
        GameTooltip:SetUnit(self.unit)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.health = CreateBar(f)
    f.power  = CreateBar(f)

    -- Name + health text are anchored/justified in StyleFrame (it depends on the
    -- per-unit mirror flag and the global name offset).
    f.name = f.health:CreateFontString(nil, "OVERLAY")
    f.name:SetWordWrap(false)
    f.name:SetFont(Fonts:Bold(), 12, "OUTLINE")

    f.healthText = f.health:CreateFontString(nil, "OVERLAY")
    f.healthText:SetFont(Fonts:Bold(), 12, "OUTLINE")

    -- Role icon sits just outside the frame (player only, when grouped); sized
    -- and anchored in StyleFrame, populated in UpdateUnit.
    f.roleIcon = f:CreateTexture(nil, "OVERLAY")
    f.roleIcon:Hide()

    -- Leader crown (player only -- no other frame here shows a group member).
    -- Sits beside the name on the side the role icon uses, i.e. opposite the raid
    -- marker, so the two never fight for the same spot. Parented to the health bar
    -- with a high sublevel for the same reason as the raid marker: a texture on `f`
    -- would be drawn beneath the bar's fill.
    if unit == "player" then
        f.leaderIcon = f.health:CreateTexture(nil, "OVERLAY", nil, 7)
        f.leaderIcon:Hide()
    end

    -- Resting "zZz" animation (player only -- no other unit has a resting state,
    -- so nothing is built for them). Parented to the health bar, not the frame:
    -- the Z's fly INSIDE the bar next to the name, and anything on `f` would be
    -- drawn underneath the bar's own fill.
    if unit == "player" then
        -- One box holds both states; each icon fills it exactly, so a single size
        -- and a single offset govern both. Sized/placed in StyleFrame.
        f.stateSlot = CreateFrame("Frame", nil, f.health)
        f.stateSlot:SetSize(14, 14)

        f.combatIcon = f.stateSlot:CreateTexture(nil, "OVERLAY")
        f.combatIcon:SetAllPoints(f.stateSlot)
        f.combatIcon:SetTexture(COMBAT_ICON_TEXTURE)
        f.combatIcon:Hide()

        f.restIcon = f.stateSlot:CreateTexture(nil, "OVERLAY")
        f.restIcon:SetAllPoints(f.stateSlot)
        f.restIcon:SetTexture(REST_ICON_TEXTURE)
        f.restIcon:Hide()
    end

    -- Raid target marker (skull/cross/star/...). Sits INSIDE the health bar, on
    -- its configured side. Parented to the bar for the same reason as the rest
    -- Z's: a texture on `f` is drawn underneath the bar's own fill. The high
    -- OVERLAY sublevel keeps it above the name and the health value, which share
    -- the layer -- the marker has to stay readable even if the text runs under it.
    -- Sized/anchored in StyleFrame. The texture itself is applied per-update by
    -- ApplyMarkerTexture (it owns both the path and the cell coords), so nothing
    -- is set here.
    f.raidMarker = f.health:CreateTexture(nil, "OVERLAY", nil, 7)
    f.raidMarker:Hide()

    self.frames[unit] = f

    -- Publish to the shared anchor pool so frames can anchor to each other.
    Anchors:Register("UnitFrames:" .. unit, f, {
        label    = L[UNIT_LABEL_KEY[unit]] or unit,
        category = L["unit_frames"],
    })
    return f
end

-- Position the name and (player-only) role icon. The role icon sits to the LEFT
-- of the name (right of it when the frame is mirrored), and the name is indented
-- to make room -- only when it actually shows (player, in a group, with a role),
-- so solo there's no empty gap. Recomputed on style and on every value update
-- (group/role state changes drive UpdateUnit("player")). Also sets nameMaxWidth
-- so FitNameFont's shrink/truncate budget accounts for the reserved icon slot.
function UF:LayoutName(f, uc)
    local mirror = uc.mirror == true
    local ox, oy = uc.nameOffsetX or 0, uc.nameOffsetY or 0
    local showName = uc.showName ~= false
    -- Everything that caps itself to the bar measures against the height StyleFrame
    -- actually applied (it can come from a matchSize anchor, not just the config).
    -- UpdateUnit calls us too, so fall back for the first pass before any style.
    local barH = f._healthHeight or uc.height or 26

    -- Group Frames' test mode (if that subaddon is present) lets us preview the
    -- icon while solo, using the active-spec role -- mirrors its fake roster.
    local testActive = VivisnaiUI.GroupFrames and VivisnaiUI.GroupFrames.testMode == true
    local roleTex
    if f.unit == "player" and uc.showRoleIcon ~= false and (IsInGroup() or testActive) then
        -- 12.1: UnitGroupRolesAssigned can hand back a secret. "player" is never a
        -- secret identity so this should stay plain, but the value is compared
        -- against "NONE" and then used as a table key -- both of which raise on a
        -- secret -- so it goes through Observable like every other token here.
        local role = Observable(UnitGroupRolesAssigned("player"))
        if testActive or not role or role == "NONE" then
            -- Test mode, or a plain party with no assigned role: use the spec role.
            local spec = GetSpecialization and GetSpecialization()
            role = spec and GetSpecializationRole and GetSpecializationRole(spec)
        end
        roleTex = role and Media and Media:GetRoleIcon(role)
    end
    -- Leader crown: same gate as the role icon (player, grouped), plus actually
    -- holding lead. Test mode previews it the same way the role icon is previewed.
    local showLeader = f.leaderIcon ~= nil and uc.showLeaderIcon ~= false
        and Media ~= nil and Media.ApplyLeaderIcon ~= nil
        -- UnitIsGroupLeader joined the secret-when-identity-is-secret list in 12.1;
        -- `and`-ing a secret into this chain would raise on the truthiness test.
        and (testActive or (IsInGroup() and Observable(UnitIsGroupLeader("player")) == true))
    local leaderSize = math.max(8, math.min(uc.leaderIconSize or 14, barH - 2))

    local iconSize = math.max(8, math.min(uc.roleIconSize or 16, barH - 2))
    local reserve  = (roleTex and (iconSize + 3) or 0) + (showLeader and (leaderSize + 3) or 0)
    local nameW    = uc.width * NAME_WIDTH_FRAC - reserve

    f.name:ClearAllPoints()
    -- Width is FitNameFont's call (it hugs the text while the name fits and caps
    -- the box once it has to be truncated); nameW is the budget it fits against.
    f.roleIcon:ClearAllPoints()
    f.roleIcon:SetSize(iconSize, iconSize)
    -- The name sits ABOVE the bar: its BOTTOM edge on the bar's TOP edge, so at
    -- offset 0 it rests directly on top of it and nameOffsetY nudges from there.
    -- Two things fall out of anchoring it this way rather than centring it in the
    -- bar: a taller bar no longer drags the name down into the fill (the top edge
    -- is a fixed reference), and the name's own text height stops entering into it
    -- -- the box grows upwards, away from the bar, instead of across the anchor.
    if mirror then
        f.name:SetPoint("BOTTOMRIGHT", f.health, "TOPRIGHT", -4 + ox, oy)
        f.name:SetJustifyH("RIGHT")
    else
        f.name:SetPoint("BOTTOMLEFT", f.health, "TOPLEFT", 4 + reserve + ox, oy)
        f.name:SetJustifyH("LEFT")
    end

    -- The icon normally hangs off the name's left edge. With the name hidden that
    -- would strand it wherever the (invisible) name happens to sit -- anchoring to
    -- a hidden FontString still resolves, so it wouldn't look broken, just adrift.
    -- Pin it to the bar edge instead, on the side the name would have occupied.
    if showName then
        f.roleIcon:SetPoint("RIGHT", f.name, "LEFT", -2, 0)
    elseif mirror then
        f.roleIcon:SetPoint("RIGHT", f.health, "RIGHT", -4, 0)
    else
        f.roleIcon:SetPoint("LEFT", f.health, "LEFT", 4, 0)
    end

    -- Crown hangs off whatever is currently the outermost thing on that side --
    -- the role icon when it's showing, the name otherwise -- so the row reads
    -- crown, role, name and never overlaps whichever of the two is absent.
    if f.leaderIcon then
        f.leaderIcon:ClearAllPoints()
        f.leaderIcon:SetSize(leaderSize, leaderSize)
        local anchorTo = roleTex and f.roleIcon or (showName and f.name or nil)
        if anchorTo then
            f.leaderIcon:SetPoint("RIGHT", anchorTo, "LEFT", -2, 0)
        elseif mirror then
            f.leaderIcon:SetPoint("RIGHT", f.health, "RIGHT", -4, 0)
        else
            f.leaderIcon:SetPoint("LEFT", f.health, "LEFT", 4, 0)
        end
        if showLeader then
            Media:ApplyLeaderIcon(f.leaderIcon)
            f.leaderIcon:Show()
        else
            f.leaderIcon:Hide()
        end
    end

    -- Raid marker: inside the bar, riding beside the name on its configured side
    -- (RIGHT of the name for the player, LEFT of it for the units that read as
    -- mirror images). It lives here rather than in StyleFrame because it now hangs
    -- off the name, so it has to be re-placed whenever the name is -- the box hugs
    -- the text, so the anchor follows a short name in and a long name out by itself.
    --
    -- Size is derived, not configured -- see RAID_MARKER_FONT_SCALE. Uses the
    -- CONFIGURED font size, not whatever FitNameFont ended up applying: the fitted
    -- size changes with the name being displayed, which would make the icon resize
    -- every time the target did. Still capped to the bar (same guard as the role
    -- icon) so a large font can't push the icon outside the frame it lives in.
    local ms = math.max(8, math.min(
        math.floor(uc.nameFontSize * RAID_MARKER_FONT_SCALE + 0.5),
        barH - 2))
    f.raidMarker:ClearAllPoints()
    f.raidMarker:SetSize(ms, ms)
    -- Same reasoning as the role icon above: with the name hidden there is nothing
    -- to sit beside, so fall back to the bar edge on the side it would have used.
    if not showName then
        if uc.raidMarkerNameSide == "RIGHT" then
            f.raidMarker:SetPoint("RIGHT", f.health, "RIGHT", -2, 0)
        else
            f.raidMarker:SetPoint("LEFT", f.health, "LEFT", 2, 0)
        end
    elseif uc.raidMarkerNameSide == "RIGHT" then
        f.raidMarker:SetPoint("LEFT", f.name, "RIGHT", 3, 0)
    else
        f.raidMarker:SetPoint("RIGHT", f.name, "LEFT", -3, 0)
    end

    f.nameBaseSize = uc.nameFontSize
    f.nameMaxWidth = nameW

    if roleTex then
        f.roleIcon:SetTexture(roleTex)
        f.roleIcon:SetTexCoord(0, 1, 0, 1)
        f.roleIcon:Show()
    else
        f.roleIcon:Hide()
    end
end

-- Size the bars and apply font/border style to one frame. The frame owns one
-- height and the bars divide it; with the power bar hidden the health bar takes all
-- of it. Every value comes from this unit's OWN config (uc) -- units don't share
-- style.
--
-- The height is matched to the anchor target when this frame sits beside one with
-- matchSize on (e.g. the player frame flanking the resource-bar stack). Resolved
-- here, up front, because the bars are sized FROM it: ApplyPoint also applies the
-- matched size, but that lands after the fact and would only resize the box,
-- leaving the bars at their own height inside a taller frame.
function UF:StyleFrame(f, uc)
    local showPower = uc.showPower ~= false
    local matched   = Anchors:ResolveMatchedHeight(f, uc, "UnitFrames:" .. f.unit)
    local total, healthH, powerH = self:ResolveHeights(uc, matched)
    f:SetSize(uc.width, total)

    f.health:ClearAllPoints()
    f.health:SetPoint("TOPLEFT")
    f.health:SetPoint("TOPRIGHT")
    f.health:SetHeight(healthH)
    -- The icons that cap themselves to the bar (role, leader, raid marker) need the
    -- RESOLVED height, which no longer exists in the config.
    f._healthHeight = healthH

    f.power:SetShown(showPower)
    if showPower then
        f.power:ClearAllPoints()
        f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, -uc.spacing)
        f.power:SetPoint("TOPRIGHT", f.health, "BOTTOMRIGHT", 0, -uc.spacing)
        f.power:SetHeight(powerH)
    end

    f.name:SetFont(Fonts:Bold(), uc.nameFontSize, "OUTLINE")
    f.healthText:SetFont(Fonts:Bold(), uc.healthFontSize, "OUTLINE")

    -- Either text can be switched off for a bare bar. Hiding the FontString (rather
    -- than blanking it) is what UpdateUnit checks to skip the work entirely.
    f.name:SetShown(uc.showName ~= false)
    f.healthText:SetShown(uc.showHealthText ~= false)

    -- Rest Zs: only their size is static. They're anchored next to the name in
    -- UpdateRestIcon, which needs the rendered text width.
    -- The state slot is the ONLY thing positioned here: both icons fill it, so
    -- sizing and placing the box places both. Anchored by its centre, so the
    -- offset means the same thing whatever the size.
    if f.stateSlot then
        local size = math.max(8, uc.restIconSize or 14)
        f.stateSlot:SetSize(size, size)
        f.stateSlot:ClearAllPoints()
        f.stateSlot:SetPoint("CENTER", f.health, "LEFT",
            uc.restOffsetX or 0, uc.restOffsetY or 0)
    end

    -- Health value on the side opposite the name (mirrored when uc.mirror is set),
    -- nudged by its own offset (independent of the name's).
    local mirror = uc.mirror == true
    local hox, hoy = uc.healthOffsetX or 0, uc.healthOffsetY or 0
    f.healthText:ClearAllPoints()
    if mirror then
        f.healthText:SetPoint("LEFT", f.health, "LEFT", 4 + hox, hoy)
        f.healthText:SetJustifyH("LEFT")
    else
        f.healthText:SetPoint("RIGHT", f.health, "RIGHT", -4 + hox, hoy)
        f.healthText:SetJustifyH("RIGHT")
    end

    -- Border is a fixed 1-pixel black outline (not user-configurable). Re-applied
    -- on every style pass so it re-snaps to a whole pixel if the UI scale changed.
    Border:SetSize(f.health, 1); Border:SetColor(f.health, 0, 0, 0, 1)
    Border:SetSize(f.power, 1);  Border:SetColor(f.power, 0, 0, 0, 1)

    self:LayoutName(f, uc)
end

-- ============================================================
-- Hide the default Blizzard unit frames
-- ============================================================
-- Reparent to an always-hidden frame (taint-safe, like the action bars): even if
-- a frame calls Show() on itself, a hidden parent keeps it invisible. The frames
-- are protected, so this only runs out of combat (deferred otherwise). Disabling
-- the option later only takes effect after a /reload (we don't restore live).
function UF:HideBlizzardFrames()
    if not cfg().hideBlizzard then return end
    if InCombatLockdown() then
        self._pendingHide = true
        return
    end
    self._pendingHide = nil
    if not self.UIHider then
        self.UIHider = CreateFrame("Frame")
        self.UIHider:Hide()
    end
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "PetFrame", "FocusFrame" }) do
        local frame = _G[name]
        if frame then
            pcall(function()
                frame:UnregisterAllEvents()
                if frame.HideBase then frame:HideBase() elseif frame.Hide then frame:Hide() end
                frame:SetParent(self.UIHider)
            end)
        end
    end
end

-- ============================================================
-- Layout & visibility (combat-deferred: secure frames can't move in combat)
-- ============================================================
function UF:Layout()
    if InCombatLockdown() then
        self._pendingLayout = true
        return
    end
    self._pendingLayout = nil
    self:MigrateLegacyHeights()
    local c = cfg()
    for _, unit in ipairs(UNITS) do
        local f, uc = self.frames[unit], c.units[unit]
        if f and uc then
            self:StyleFrame(f, uc)
            Anchors:ApplyPoint(f, uc, "UnitFrames:" .. unit)
            if not f._watched then RegisterUnitWatch(f); f._watched = true end
        end
    end
end

-- The pool changed: a frame we anchor to appeared, was recreated, or RESIZED. A
-- full re-style rather than a bare re-anchor, because a matchSize frame sizes its
-- BARS from the target's height (see StyleFrame) -- re-applying the point alone
-- would resize the box and leave the bars behind. Layout defers itself in combat,
-- so a mid-fight resize still lands on the way out.
function UF:OnAnchorsChanged()
    if not self.frames then return end
    self:Layout()
end

-- ============================================================
-- Value updates (safe in combat; not protected)
-- ============================================================
function UF:UpdateUnit(unit)
    local f = self.frames[unit]
    if not f then return end
    if not UnitExists(unit) then return end -- visibility handled by unit watch
    local uc = cfg().units[unit]
    if not uc then return end

    -- Health
    SetBarFill(f.health, UnitHealth(unit), UnitHealthMax(unit))
    local r, g, b = UnitColor(unit)
    if uc.classColorHealth then
        f.health:SetStatusBarColor(r, g, b)
        f.health.bg:SetVertexColor(r * 0.20, g * 0.20, b * 0.20, 0.90)
    else
        f.health:SetStatusBarColor(0.20, 0.70, 0.25)
        f.health.bg:SetVertexColor(0.04, 0.14, 0.05, 0.90)
    end
    -- Position name + role icon (player-only role icon, in a group), then draw.
    -- LayoutName runs even with the name hidden: it also places the role icon.
    self:LayoutName(f, uc)
    -- Skip the text work entirely when hidden -- not just cosmetic: FitNameFont
    -- measures the name every update, and the health text pcalls its way through
    -- the secret-value ladder. Neither is worth doing for something invisible.
    if uc.showName ~= false then
        -- First letter in the unit colour (class/reaction), the rest white.
        local uname = UnitName(unit)
        f.name:SetTextColor(1, 1, 1)
        f.name:SetText(ColoredName(uname, r, g, b))
        FitNameFont(f.name, f.nameBaseSize or uc.nameFontSize, f.nameMaxWidth or (uc.width * 0.6), uname)
    end
    if uc.showHealthText ~= false then
        local havePct, pct = GetPercent(UnitHealthPercent, unit, true, GetPctCurve())
        SetBarText(f.healthText, UnitHealth(unit), havePct, pct, uc.healthTextFormat)
    end
    UpdateRaidMarker(f, uc)
    UpdateStateIcons(f, uc)

    -- Power (skip when this unit's power bar is hidden)
    if uc.showPower == false then return end
    local ptype = UnitPowerType(unit)
    SetBarFill(f.power, UnitPower(unit, ptype), UnitPowerMax(unit, ptype))
    local pc = POWER_COLORS[ptype] or { 0.60, 0.60, 0.60 }
    f.power:SetStatusBarColor(pc[1], pc[2], pc[3])
    f.power.bg:SetVertexColor(pc[1] * 0.20, pc[2] * 0.20, pc[3] * 0.20, 0.90)
end

function UF:UpdateAll()
    for _, unit in ipairs(UNITS) do
        self:UpdateUnit(unit)
    end
end

-- Re-style, re-layout and refresh (settings live-apply + profile switch entry).
function UF:Refresh()
    if not self.frames or not self.frames.player then return end
    self:Layout()
    self:UpdateAll()
end

-- ============================================================
-- Events
-- ============================================================
local function IsOurUnit(unit)
    return unit == "player" or unit == "target" or unit == "pet"
        or unit == "targettarget" or unit == "focus"
end

-- target-of-target gets no UNIT_HEALTH/UNIT_POWER events, so poll it on a low
-- frequency while it exists. Kept light: it bails out immediately when there's
-- no target's-target. Started on build; only created once.
local TOT_POLL_INTERVAL = 0.5
function UF:StartTargetOfTargetPoll()
    if self._totTicker then return end
    self._totTicker = C_Timer.NewTicker(TOT_POLL_INTERVAL, function()
        if UnitExists("targettarget") then UF:UpdateUnit("targettarget") end
    end)
end

-- Diagnostics (/vuimark -> output goes to /vuilog). Dumps everything the marker
-- depends on, so a "it just doesn't appear" can be pinned on the exact link that
-- broke: the API, the returned index, the texture object, or its placement.
-- Run it with a marker actually placed on your target.
-- Render a possibly-SECRET value as a plain, log-safe string.
--
-- The test MUST be a comparison. Concatenation is not a test: `"" .. secret`
-- succeeds and yields a secret STRING, which then detonates inside the console's
-- table.concat -- that is exactly how the previous two versions of this diagnose
-- crashed. tostring() propagates secrecy the same way. Comparisons raise.
local function SafeDesc(v)
    -- type() only reflects the slot, it never observes the value, so it is the
    -- one safe way to separate a plain nil from an unobservable value.
    if type(v) == "nil" then return "nil" end
    local ok, s = pcall(function()
        local _ = v < v          -- raises on a secret
        return tostring(v)
    end)
    return ok and s or "<secret>"
end

function UF:DiagnoseRaidMarker()
    VivisnaiUI:Info("|cff00ff00=== Raid marker diagnose ===|r")
    VivisnaiUI:Info(string.format("GetRaidTargetIndex=%s  SetRaidTargetIconTexture=%s",
        type(GetRaidTargetIndex), type(SetRaidTargetIconTexture)))

    for _, unit in ipairs(UNITS) do
        local f = self.frames and self.frames[unit]
        local uc = cfg().units[unit]
        if not f or not uc then
            VivisnaiUI:Info(unit .. ": NO FRAME/CONFIG")
        else
            local gotIndex, index = pcall(GetRaidTargetIndex, unit)
            local icon = f.raidMarker
            -- Does the trusted sink accept the (secret) index? This is the whole
            -- question -- if this says false, the marker cannot be drawn at all.
            local applied = false
            if gotIndex and icon then
                applied = pcall(ApplyMarkerTexture, icon, index)
            end
            VivisnaiUI:Info(string.format(
                "%s: exists=%s showCfg=%s | callOk=%s index=%s applyOk=%s | shown=%s size=%.0fx%.0f tex=%s",
                unit, tostring(UnitExists(unit)), tostring(uc.showRaidMarker ~= false),
                tostring(gotIndex), SafeDesc(index), tostring(applied),
                tostring(icon and icon:IsShown()),
                icon and icon:GetWidth() or 0, icon and icon:GetHeight() or 0,
                SafeDesc(icon and icon:GetTexture())))
        end
    end

    if VivisnaiUI.Console then VivisnaiUI.Console:Toggle() end
end

function UF:RegisterEvents()
    local ev = CreateFrame("Frame")
    -- "focus" is a real unit token, so unlike targettarget it gets proper value
    -- events -- no polling needed, just add it to each registration.
    ev:RegisterUnitEvent("UNIT_HEALTH", "player", "target", "pet", "focus")
    ev:RegisterUnitEvent("UNIT_MAXHEALTH", "player", "target", "pet", "focus")
    ev:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player", "target", "pet", "focus")
    ev:RegisterUnitEvent("UNIT_MAXPOWER", "player", "target", "pet", "focus")
    ev:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player", "target", "pet", "focus")
    ev:RegisterUnitEvent("UNIT_NAME_UPDATE", "player", "target", "pet", "focus")
    -- Fires when our target's target changes (arg1 == "target").
    ev:RegisterUnitEvent("UNIT_TARGET", "target")
    ev:RegisterEvent("PLAYER_TARGET_CHANGED")
    ev:RegisterEvent("PLAYER_FOCUS_CHANGED")
    -- Markers are re-assigned for everyone at once, and the event carries no unit,
    -- so every frame is refreshed.
    ev:RegisterEvent("RAID_TARGET_UPDATE")
    -- Entering/leaving a rest area (inn, city).
    ev:RegisterEvent("PLAYER_UPDATE_RESTING")
    -- Entering combat. Leaving it is PLAYER_REGEN_ENABLED, already registered
    -- below for the deferred hide/layout work; its handler refreshes the player
    -- frame too so the combat icon clears.
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("UNIT_PET")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:RegisterEvent("GROUP_ROSTER_UPDATE")
    ev:RegisterEvent("PLAYER_ROLES_ASSIGNED")
    ev:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    -- Leadership moves without the roster changing, so the crown needs its own event.
    ev:RegisterEvent("PARTY_LEADER_CHANGED")
    ev:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_TARGET_CHANGED" then
            UF:UpdateUnit("target")
            UF:UpdateUnit("targettarget")
        elseif event == "PLAYER_FOCUS_CHANGED" then
            UF:UpdateUnit("focus")
        elseif event == "RAID_TARGET_UPDATE" then
            UF:UpdateAll()
        elseif event == "PLAYER_UPDATE_RESTING" or event == "PLAYER_REGEN_DISABLED" then
            UF:UpdateUnit("player")
        elseif event == "UNIT_TARGET" then
            UF:UpdateUnit("targettarget")
        elseif event == "UNIT_PET" then
            UF:UpdateUnit("pet")
        elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED"
            or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PARTY_LEADER_CHANGED" then
            UF:UpdateUnit("player")
        elseif event == "PLAYER_REGEN_ENABLED" then
            if UF._pendingHide then UF:HideBlizzardFrames() end
            if UF._pendingLayout then UF:Layout() end
            -- Left combat: clears the combat icon and lets the Z's resume if the
            -- fight happened to be in a rest area.
            UF:UpdateUnit("player")
        elseif IsOurUnit(arg1) then
            UF:UpdateUnit(arg1)
        end
    end)
    self._events = ev
    self:StartTargetOfTargetPoll()
end

-- ============================================================
-- Bootstrap
-- ============================================================
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName == SUBADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        VivisnaiUI:RegisterModule("UnitFrames")
        UF:RegisterDefaults()
        -- Before anything reads the config (Layout migrates too, but the settings
        -- panel can be opened on a profile no Layout has touched yet).
        UF:MigrateLegacyHeights()

        -- Build frames once the world is in. Creating SecureUnitButtons and
        -- setting their attributes is forbidden in combat, so if we entered the
        -- world mid-combat (e.g. /reload in a fight) we defer the build until
        -- PLAYER_REGEN_ENABLED.
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:SetScript("OnEvent", function(s, e)
            if e == "PLAYER_ENTERING_WORLD" or e == "PLAYER_REGEN_ENABLED" then
                if not UF._built then
                    if InCombatLockdown() then return end
                    UF._built = true
                    for _, unit in ipairs(UNITS) do UF:CreateUnitFrame(unit) end
                    UF:RegisterEvents()
                    UF:HideBlizzardFrames()
                    UF:Layout()
                    SLASH_VUIMARK1 = "/vuimark"
                    SlashCmdList["VUIMARK"] = function() UF:DiagnoseRaidMarker() end
                end
                UF:UpdateAll()
            end
        end)

        VivisnaiUI:RegisterReloadCallback(function() UF:Refresh() end)
        VivisnaiUI:RegisterAnchorsCallback(function() UF:OnAnchorsChanged() end)
    end
end)
