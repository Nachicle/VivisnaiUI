-- VivisnaiUI_GroupFrames
-- Party & raid frames matching the VivisnaiUI unit-frame aesthetic: each member
-- is a compact bordered health bar (name + value/percent) with an optional thin
-- power bar beneath.
--
-- The frames are spawned by a SecureGroupHeaderTemplate, so showing/hiding/
-- sorting members all keeps working in combat -- Blizzard's secure header owns
-- the membership and layout. We only *decorate* each child button (build our
-- textures/fontstrings) and push value updates, which are insecure but allowed.
-- Anything protected (sizing/anchoring the secure children, rebuilding the
-- header) is deferred out of combat.
--
-- Midnight note: party/raid members are NOT secret (secrecy targets enemies), so
-- their names/health read normally even in instances -- but we still route every
-- value through the secret-safe helpers for robustness. See
-- [[midnight-secret-unit-values]].

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local SUBADDON_NAME = "VivisnaiUI_GroupFrames"

local Config  = VivisnaiUI.Config
local Colors  = VivisnaiUI.Colors
local Anchors = VivisnaiUI.Anchors
local Fonts   = VivisnaiUI.Fonts

VivisnaiUI.GroupFrames = {}
local GF = VivisnaiUI.GroupFrames

local FLAT = "Interface/Buttons/WHITE8X8"

-- Role icons come from the shared core media (VivisnaiUI\Assets\Roles\), so they
-- can be reused by other modules. Blizzard's own role texture/texcoords changed
-- in 12.0 and didn't render, hence custom assets.
local Media = VivisnaiUI.Media

-- ============================================================
-- Config
-- ============================================================
GF.DEFAULTS = {
    width             = 84,
    healthHeight      = 34,
    powerHeight       = 4,
    spacing           = 3,          -- gap between members and between groups
    fontSize          = 11,
    showPower         = false,      -- thin power bar under health (per-member)
    classColorHealth  = true,
    healthTextFormat  = "VALUE",    -- VALUE | PERCENT | BOTH | NONE
    showRoleIcon      = true,       -- tank/healer/dps icon to the left of the name
    roleIconSize      = 12,
    showLeaderIcon    = true,       -- crown on the group leader, right of the name
    leaderIconSize    = 12,
    orientation       = "VERTICAL", -- VERTICAL: members down, groups right
    unitsPerColumn    = 5,
    maxColumns        = 8,
    showPlayer        = true,
    showSolo          = false,
    sortByRole        = true,       -- order members tanks > healers > dps
    hideBlizzard      = true,       -- hide the default party/raid frames

    fadeOutOfRange    = true,       -- dim members that are out of range
    rangeAlpha        = 0.45,       -- opacity applied to out-of-range members (0-1)

    borderSize        = 1,
    borderColorMode   = "CLASS",    -- BLACK | CLASS | SPEC | CUSTOM
    borderColorCustom = { 1, 1, 1 },
    -- Header position (the header is the anchor-registry frame). x is a long way
    -- right because the stack sits against the RIGHT edge of the screen -- it is
    -- measured from the screen's TOPLEFT, so it scales with resolution/UI scale.
    anchorTo      = "screen",
    anchor        = "TOPLEFT",
    relativePoint = "TOPLEFT",
    x = 1613,
    y = -610,
}

function GF:RegisterDefaults()
    Config:RegisterDefaults({ groupFrames = GF.DEFAULTS })
end

local function cfg() return VivisnaiUI:GetProfile().groupFrames end

-- The header's Edit Mode rectangle comes from GF:EditFootprint (see below), not
-- from its live size, so a config or roster change has to ask for a re-pin --
-- nothing resized, so the OnSizeChanged hook that normally does it never fires.
-- No-op unless Edit Mode is open.
local function RepinEditHandle()
    local EM = VivisnaiUI.EditMode
    if EM and EM.RepinFrame and GF.header then EM:RepinFrame(GF.header) end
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

-- Grey used for a disconnected member (bar fill, name, health value). Dark enough
-- to read as "not here" against the class colours it replaces, light enough that
-- the name stays legible over it.
local OFFLINE_R, OFFLINE_G, OFFLINE_B = 0.45, 0.45, 0.45

local issecretvalue = issecretvalue

-- Return `v` only when it is plainly observable, else nil -- mirrors UnitFrames.
--
-- 12.1 made UnitClass, UnitGroupRolesAssigned, UnitIsGroupLeader, UnitInRaid, ...
-- return SECRETS whenever the unit's identity is secret, and a secret raises on any
-- comparison, truthiness test or use as a table key. Group members aren't a secret
-- identity today (secrecy targets enemies), so in practice this changes nothing in
-- a party or raid -- it just stops a future/edge-case secret from taking the whole
-- member update down with it. type() reflects the slot without observing the value.
local function Observable(v)
    if type(v) == "nil" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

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

-- ============================================================
-- Name helpers (first-letter tint + shrink-then-truncate) -- mirrors UnitFrames.
-- ============================================================
local function FirstChar(s)
    if not s or s == "" then return "", "" end
    local b = s:byte(1)
    local len = 1
    if b >= 240 then len = 4
    elseif b >= 224 then len = 3
    elseif b >= 192 then len = 2 end
    return s:sub(1, len), s:sub(len + 1)
end

local function ColoredName(name, r, g, b)
    if not name then return "" end
    local hex = string.format("%02x%02x%02x",
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    if not (issecretvalue and issecretvalue(name)) then
        local ok, first, rest = pcall(FirstChar, name)
        if ok and first and first ~= "" then
            return "|cff" .. hex .. first .. "|r" .. rest
        end
    end
    if WrapTextInColorCode then return WrapTextInColorCode(name, "ff" .. hex) end
    return string.format("|cff" .. hex .. "%s|r", name)
end

local NAME_MIN_SIZE = 8
-- How far a name may shrink before it is truncated with "..." instead, as a
-- fraction of the configured size. Mirrors UnitFrames -- see the longer note
-- there; here the width is fixed by the name's two anchors, so capping it is not
-- this function's job: the engine truncates on its own once the text overflows.
local NAME_SHRINK_FLOOR_FRAC = 0.8

-- Shared with UnitFrames via the core so a member's name resolves to the same
-- font in both.
local function FontForName(name)
    return Fonts:Regular()
end

local function FloorNameSize(baseSize)
    return math.max(NAME_MIN_SIZE, math.floor(baseSize * NAME_SHRINK_FLOOR_FRAC))
end

-- Clean measuring FontString that never receives secret text (so its width
-- getters never get tainted) -- see [[midnight-secret-unit-values]].
local _measureFS
local function MeasureWidth(name, size)
    if not _measureFS then
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:Hide()
        _measureFS = holder:CreateFontString(nil, "OVERLAY")
    end
    _measureFS:SetFont(FontForName(name), size, "OUTLINE")
    _measureFS:SetText(name)
    if _measureFS.GetUnboundedStringWidth then return _measureFS:GetUnboundedStringWidth() end
    return _measureFS:GetStringWidth()
end

-- Shrink a long name down to FloorNameSize and no further; past that the name
-- FontString (word wrap off, width fixed by its TOPLEFT/TOPRIGHT anchors) is left
-- to truncate it with a trailing "..." itself, exactly as Blizzard's frames do.
--
-- A SECRET name can't be measured, so it goes straight to the floor size -- the
-- truncation then does all of the fitting, which is the only tool that works on a
-- value we can't look at.
local function FitNameFont(fs, baseSize, maxWidth, name)
    local font = FontForName(name)
    local floorSize = FloorNameSize(baseSize)
    if issecretvalue and issecretvalue(name) then
        fs:SetFont(font, floorSize, "OUTLINE")
        return
    end
    fs:SetFont(font, baseSize, "OUTLINE")
    if not maxWidth or maxWidth <= 0 or not name then return end
    local w = MeasureWidth(name, baseSize)
    if w and w > maxWidth then
        local scaled = math.max(floorSize, math.floor(baseSize * maxWidth / w))
        if scaled < baseSize then
            fs:SetFont(font, scaled, "OUTLINE")
        end
    end
end

-- ============================================================
-- Secret-safe value helpers -- mirrors UnitFrames.
-- ============================================================
local function ShortNum(v)
    if v >= 1e6 then return string.format("%.1fM", v / 1e6)
    elseif v >= 1e4 then return string.format("%.1fk", v / 1e3) end
    return tostring(v)
end

local function SafeSetText(fontString, value)
    local ok, str = pcall(ShortNum, value)
    if ok then fontString:SetText(str); return end
    -- Secret value: ShortNum's comparisons errored. AbbreviateNumbers is a
    -- secret-aware sink, so it still abbreviates (Blizzard's k/M thresholds);
    -- only if that fails do we hand the raw secret to SetText (full number).
    if AbbreviateNumbers and pcall(function() fontString:SetText(AbbreviateNumbers(value)) end) then return end
    pcall(fontString.SetText, fontString, value)
end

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

local function GetPercent(fn, ...)
    if not fn then return false end
    local ok, v = pcall(fn, ...)
    if ok then return true, v end
    return false
end

local function SetBarText(fontString, cur, havePct, pct, fmt)
    if fmt == "NONE" then fontString:SetText(""); return end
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

local function SetBarFill(bar, value, maxValue)
    if maxValue ~= nil then
        if not pcall(bar.SetMinMaxValues, bar, 0, maxValue) then
            bar:SetMinMaxValues(0, 1)
        end
    end
    pcall(bar.SetValue, bar, value)
end

-- ============================================================
-- Border + bar factory -- mirrors UnitFrames.
-- ============================================================
local BORDER_SIDES = { "TOP", "BOTTOM", "LEFT", "RIGHT" }

local function AddBorder(frame)
    local t = {}
    for _, side in ipairs(BORDER_SIDES) do
        t[side] = frame:CreateTexture(nil, "OVERLAY")
        t[side]:SetTexture(FLAT)
    end
    t.TOP:SetPoint("TOPLEFT");        t.TOP:SetPoint("TOPRIGHT");       t.TOP:SetHeight(1)
    t.BOTTOM:SetPoint("BOTTOMLEFT");  t.BOTTOM:SetPoint("BOTTOMRIGHT");  t.BOTTOM:SetHeight(1)
    t.LEFT:SetPoint("TOPLEFT");       t.LEFT:SetPoint("BOTTOMLEFT");     t.LEFT:SetWidth(1)
    t.RIGHT:SetPoint("TOPRIGHT");     t.RIGHT:SetPoint("BOTTOMRIGHT");   t.RIGHT:SetWidth(1)
    frame.border = t
end

local function SetBorderColor(frame, r, g, b, a)
    if not frame.border then return end
    for _, side in ipairs(BORDER_SIDES) do
        frame.border[side]:SetVertexColor(r, g, b, a or 1)
    end
end

local function SetBorderSize(frame, size)
    if not frame.border then return end
    frame.border.TOP:SetHeight(size); frame.border.BOTTOM:SetHeight(size)
    frame.border.LEFT:SetWidth(size);  frame.border.RIGHT:SetWidth(size)
    local shown = size > 0
    for _, side in ipairs(BORDER_SIDES) do frame.border[side]:SetShown(shown) end
end

local function CreateBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(FLAT)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(FLAT)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetVertexColor(0.12, 0.12, 0.12, 0.85)
    bar.bg = bg
    AddBorder(bar)
    return bar
end

local function SpecColorOr(fallback)
    local specID = VivisnaiUI.Profiles and VivisnaiUI.Profiles:CurrentSpecID()
    local col = specID and Colors.GetSpecColor and Colors:GetSpecColor(specID)
    return col or fallback
end

local function ResolveBorderRGB()
    local c = cfg()
    local mode = c.borderColorMode or "CLASS"
    if mode == "BLACK" then
        return 0, 0, 0
    elseif mode == "CUSTOM" then
        local cu = c.borderColorCustom
        if cu then return cu[1], cu[2], cu[3] end
    elseif mode == "SPEC" then
        local col = SpecColorOr(nil)
        if col then return col[1], col[2], col[3] end
    end
    local a = Colors.accent or { 0, 1, 0.6 }
    return a[1], a[2], a[3]
end

-- ============================================================
-- Per-member button: decoration, styling, value updates
-- ============================================================
GF.buttons = {}

-- Raid subgroup headers (one per raid group), populated in CreateHeader. Empty
-- until then; PositionSubHeaders/BuildAndStyle guard on it.
GF.subHeaders = {}

-- The bars/fontstrings/border layer, shared by real (secure) members and the
-- test frames so both look identical.
local function BuildVisuals(frame)
    frame.health = CreateBar(frame)
    frame.power  = CreateBar(frame)

    frame.roleIcon = frame.health:CreateTexture(nil, "OVERLAY")
    frame.roleIcon:Hide()

    -- Leader crown, opposite corner from the role icon. Same layer as the name but
    -- a higher sublevel, so a long name that reaches the crown runs under it rather
    -- than over it (the name's right edge is pulled in for it anyway).
    frame.leaderIcon = frame.health:CreateTexture(nil, "OVERLAY", nil, 7)
    frame.leaderIcon:Hide()

    frame.name = frame.health:CreateFontString(nil, "OVERLAY")
    frame.name:SetWordWrap(false)
    frame.name:SetFont(Fonts:Regular(), 11, "OUTLINE")

    frame.healthText = frame.health:CreateFontString(nil, "OVERLAY")
    frame.healthText:SetFont(Fonts:Regular(), 11, "OUTLINE")
end

-- Build our visual layer onto a secure header child (once, out of combat).
local function Decorate(button)
    if button.vuiDecorated then return end
    button.vuiDecorated = true
    button:RegisterForClicks("AnyUp")

    -- Tooltip on hover. The unit token lives on the secure header child as the
    -- "unit" attribute (not a plain field), so read it there. Scripts are
    -- unprotected, so hooking them is safe in combat. Ownership routes through
    -- the Tooltip module to honour its anchor-mode setting, falling back to
    -- ANCHOR_RIGHT when that subaddon isn't loaded.
    button:SetScript("OnEnter", function(self)
        local unit = self:GetAttribute("unit")
        if not unit or not UnitExists(unit) then return end
        local TT = VivisnaiUI.Tooltip
        if TT and TT.SetOwnerForUnit then
            TT:SetOwnerForUnit(self, GameTooltip, "ANCHOR_RIGHT")
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        end
        GameTooltip:SetUnit(unit)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    BuildVisuals(button)

    -- Update immediately whenever the header reassigns this child's unit.
    button:HookScript("OnAttributeChanged", function(self, name)
        if name == "unit" then GF:UpdateButton(self) end
    end)

    GF.buttons[#GF.buttons + 1] = button
end

-- Anchor the name's right edge, giving up room for the leader crown only while
-- that member actually holds it -- otherwise every name would be shortened for a
-- slot just one member in the group ever uses. Also feeds the shrink-to-fit
-- budget, so a long name re-fits the moment leadership moves.
local function ApplyNameExtent(frame, c, leaderShown)
    local inset = 3 + (leaderShown and ((frame.leaderSize or 0) + 2) or 0)
    frame.name:SetPoint("TOPRIGHT", frame.health, "TOPRIGHT", -inset, -2)
    frame.nameMaxWidth = c.width - inset - (frame.nameIndent or 3)
end

-- Grey out the rest of the member's decoration when they're disconnected: the
-- icons desaturate (a greyed crown still reads as a crown) and the health value
-- dims to match the name. Reset on every update, so reconnecting restores it.
local function SetOnlineTint(frame, online)
    frame.roleIcon:SetDesaturated(not online)
    frame.leaderIcon:SetDesaturated(not online)
    frame.roleIcon:SetAlpha(online and 1 or 0.6)
    frame.leaderIcon:SetAlpha(online and 1 or 0.6)
    if online then
        frame.healthText:SetTextColor(1, 1, 1)
    else
        frame.healthText:SetTextColor(OFFLINE_R + 0.15, OFFLINE_G + 0.15, OFFLINE_B + 0.15)
    end
end

-- Show/hide the crown and re-flow the name for it.
local function SetLeaderIcon(frame, isLeader, c)
    local show = c.showLeaderIcon ~= false and isLeader == true
        and Media ~= nil and Media.ApplyLeaderIcon ~= nil
    if show then
        Media:ApplyLeaderIcon(frame.leaderIcon)
        frame.leaderIcon:Show()
    else
        frame.leaderIcon:Hide()
    end
    ApplyNameExtent(frame, c, show)
end

-- Size/font/border styling (no protected calls except SetHeight on the secure
-- child, so callers must be out of combat).
local function StyleButton(button, c)
    local showPower = c.showPower == true
    local total = c.healthHeight + (showPower and (c.spacing + c.powerHeight) or 0)
    button:SetHeight(total)

    button.health:ClearAllPoints()
    button.health:SetPoint("TOPLEFT")
    button.health:SetPoint("TOPRIGHT")
    button.health:SetHeight(c.healthHeight)

    button.power:SetShown(showPower)
    if showPower then
        button.power:ClearAllPoints()
        button.power:SetPoint("TOPLEFT", button.health, "BOTTOMLEFT", 0, -c.spacing)
        button.power:SetPoint("TOPRIGHT", button.health, "BOTTOMRIGHT", 0, -c.spacing)
        button.power:SetHeight(c.powerHeight)
    end

    -- Role icon at the top-left; the name starts just after it (its actual
    -- per-role visibility is set in the value update, but its slot is reserved
    -- here when the option is on, so the name indent stays stable).
    local showRole = c.showRoleIcon ~= false
    local iconSize = math.max(6, math.min(c.roleIconSize or 12, c.healthHeight - 2))
    button.roleIcon:ClearAllPoints()
    button.roleIcon:SetSize(iconSize, iconSize)
    button.roleIcon:SetPoint("TOPLEFT", button.health, "TOPLEFT", 3, -2)
    if not showRole then button.roleIcon:Hide() end

    -- Leader crown at the top-right, mirroring the role icon's corner. Unlike the
    -- role slot it is NOT reserved here: only one member is the leader, so the
    -- name gives up the space just for them (ApplyNameExtent, per update).
    local leaderSize = math.max(6, math.min(c.leaderIconSize or 12, c.healthHeight - 2))
    button.leaderSize = leaderSize
    button.leaderIcon:ClearAllPoints()
    button.leaderIcon:SetSize(leaderSize, leaderSize)
    button.leaderIcon:SetPoint("TOPRIGHT", button.health, "TOPRIGHT", -3, -2)
    if c.showLeaderIcon == false then button.leaderIcon:Hide() end

    local nameIndent = showRole and (3 + iconSize + 2) or 3
    button.nameIndent = nameIndent
    button.name:SetFont(Fonts:Regular(), c.fontSize, "OUTLINE")
    button.name:ClearAllPoints()
    button.name:SetPoint("TOPLEFT", button.health, "TOPLEFT", nameIndent, -2)
    button.name:SetJustifyH("LEFT")
    button.nameBaseSize = c.fontSize
    ApplyNameExtent(button, c, button.leaderIcon:IsShown())

    button.healthText:SetFont(Fonts:Regular(), c.fontSize, "OUTLINE")
    button.healthText:ClearAllPoints()
    button.healthText:SetPoint("BOTTOMRIGHT", button.health, "BOTTOMRIGHT", -3, 2)
    button.healthText:SetJustifyH("RIGHT")

    local size = c.borderSize or 1
    local r, g, b = ResolveBorderRGB()
    SetBorderSize(button.health, size); SetBorderColor(button.health, r, g, b, 1)
    SetBorderSize(button.power, size);  SetBorderColor(button.power, r, g, b, 1)
end

-- Show the correct tank/healer/dps icon (or hide it when the option is off or
-- the unit has no assigned role). role is "TANK"/"HEALER"/"DAMAGER"/"NONE".
local function SetRoleIcon(frame, role, c)
    local tex = Media and Media:GetRoleIcon(role)
    if c.showRoleIcon == false or not tex then
        frame.roleIcon:Hide()
        return
    end
    frame.roleIcon:SetTexture(tex)
    frame.roleIcon:SetTexCoord(0, 1, 0, 1)
    frame.roleIcon:Show()
end

-- Dim the whole button when the member is out of range, so distant players read
-- at a glance. Alpha is unprotected, so this is safe even in combat (unlike the
-- protected size/anchor calls). UnitInRange only returns a meaningful result for
-- group members; its second return flags whether the check applied (false out of
-- a group, or for the player), in which case we keep full opacity.
local function ApplyRangeAlpha(button, unit, c)
    if c.fadeOutOfRange == false then
        button:SetAlpha(1)
        return
    end
    -- The player is always in range of themselves and UnitInRange doesn't check
    -- self, so short-circuit to full alpha.
    if UnitIsUnit(unit, "player") then
        button:SetAlpha(1)
        return
    end
    -- Under Midnight, UnitInRange returns a *secret* boolean for group members --
    -- any VivisnaiUI execution taints the read, so this is secret even here in the
    -- untainted OnUpdate poll, and we can't branch on it. SetAlphaFromBoolean is
    -- the secret-aware sink built for exactly this: it maps the boolean to an
    -- alpha internally (in range -> 1, out of range -> rangeAlpha) without us ever
    -- observing the value. It's AllowedWhenTainted, so it's safe in combat too.
    -- See [[vivisnaiui-conventions]].
    local inRange = UnitInRange(unit)
    if button.SetAlphaFromBoolean then
        button:SetAlphaFromBoolean(inRange, 1, c.rangeAlpha or 0.45)
    else
        -- Pre-Midnight clients: range isn't secret, so a plain branch works.
        button:SetAlpha(inRange and 1 or (c.rangeAlpha or 0.45))
    end
end

function GF:UpdateButton(button)
    if not button.vuiDecorated then return end
    local unit = button:GetAttribute("unit")
    if not unit or not UnitExists(unit) then return end
    local c = cfg()

    -- Range dimming is owned solely by the throttled OnUpdate poll (UpdateRange),
    -- not re-done here on every attribute change -- range has no event and only
    -- needs the ~0.2s poll cadence. See [[vivisnaiui-conventions]].
    SetBarFill(button.health, UnitHealth(unit), UnitHealthMax(unit))
    -- Offline members drop out of the class colouring entirely: bar, name and
    -- icons all go grey, so a disconnect reads at a glance and never gets mistaken
    -- for a living member at full health.
    local online = UnitIsConnected(unit) ~= false
    local r, g, b = UnitColor(unit)
    if not online then r, g, b = OFFLINE_R, OFFLINE_G, OFFLINE_B end
    if c.classColorHealth or not online then
        button.health:SetStatusBarColor(r, g, b)
        button.health.bg:SetVertexColor(r * 0.20, g * 0.20, b * 0.20, 0.90)
    else
        button.health:SetStatusBarColor(0.20, 0.70, 0.25)
        button.health.bg:SetVertexColor(0.04, 0.14, 0.05, 0.90)
    end

    -- Both tokens became secret-when-the-unit-identity-is-secret in 12.1; SetRoleIcon
    -- would use one as a table key and SetLeaderIcon compares the other to `true`.
    SetRoleIcon(button, Observable(UnitGroupRolesAssigned(unit)), c)
    SetLeaderIcon(button, Observable(UnitIsGroupLeader(unit)), c)
    SetOnlineTint(button, online)

    local uname = UnitName(unit)
    -- SetTextColor governs the part of the name ColoredName leaves untinted, so
    -- offline members end up grey end to end (first letter included).
    if online then button.name:SetTextColor(1, 1, 1)
    else button.name:SetTextColor(OFFLINE_R, OFFLINE_G, OFFLINE_B) end
    button.name:SetText(ColoredName(uname, r, g, b))
    FitNameFont(button.name, button.nameBaseSize or c.fontSize, button.nameMaxWidth, uname)

    local havePct, pct = GetPercent(UnitHealthPercent, unit, true, GetPctCurve())
    SetBarText(button.healthText, UnitHealth(unit), havePct, pct, c.healthTextFormat)

    if c.showPower ~= true then return end
    local ptype = UnitPowerType(unit)
    SetBarFill(button.power, UnitPower(unit, ptype), UnitPowerMax(unit, ptype))
    local pc = POWER_COLORS[ptype] or { 0.60, 0.60, 0.60 }
    button.power:SetStatusBarColor(pc[1], pc[2], pc[3])
    button.power.bg:SetVertexColor(pc[1] * 0.20, pc[2] * 0.20, pc[3] * 0.20, 0.90)
end

-- ============================================================
-- Test mode (fake members, so the frames can be configured out of a group)
-- ============================================================
-- Plain (non-secure) replicas with the same visuals, populated with fixed fake
-- data and laid out the same way the secure header would. Being non-secure, they
-- can be created/sized/moved freely (even in combat).
local TEST_UNITS = {
    { name = "Vivisnai",  class = "DEATHKNIGHT", role = "TANK",    hp = 0.88, ptype = Enum.PowerType.RunicPower, pp = 0.45 },
    { name = "Holyclick", class = "PALADIN",     role = "HEALER",  hp = 1.00, ptype = Enum.PowerType.Mana,       pp = 0.72 },
    { name = "Jaina",     class = "MAGE",        role = "DAMAGER", hp = 0.63, ptype = Enum.PowerType.Mana,       pp = 0.90 },
    -- One fake is deliberately disconnected so the grey-out can be judged (and the
    -- crown compared against it) without waiting for a real member to drop.
    { name = "Netzsa",    class = "ROGUE",       role = "DAMAGER", hp = 0.41, ptype = Enum.PowerType.Energy,     pp = 0.80, offline = true },
}

GF.testButtons = {}
-- Runtime-only (deliberately NOT saved): test mode is a transient configuring
-- aid, so it always starts OFF on login and never persists across /reload.
GF.testMode = false

-- Role sort priority (tanks first, then healers, then dps).
local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }

local function ClassRGB(class)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if cc then return cc.r, cc.g, cc.b end
    return 0.6, 0.6, 0.6
end

local function UpdateTestButton(frame, data, c)
    frame.health:SetMinMaxValues(0, 1)
    frame.health:SetValue(data.hp)
    local online = not data.offline
    local r, g, b = ClassRGB(data.class)
    if not online then r, g, b = OFFLINE_R, OFFLINE_G, OFFLINE_B end
    if c.classColorHealth or not online then
        frame.health:SetStatusBarColor(r, g, b)
        frame.health.bg:SetVertexColor(r * 0.20, g * 0.20, b * 0.20, 0.90)
    else
        frame.health:SetStatusBarColor(0.20, 0.70, 0.25)
        frame.health.bg:SetVertexColor(0.04, 0.14, 0.05, 0.90)
    end

    SetRoleIcon(frame, data.role, c)
    SetLeaderIcon(frame, data.leader == true, c)
    SetOnlineTint(frame, online)

    if online then frame.name:SetTextColor(1, 1, 1)
    else frame.name:SetTextColor(OFFLINE_R, OFFLINE_G, OFFLINE_B) end
    frame.name:SetText(ColoredName(data.name, r, g, b))
    FitNameFont(frame.name, frame.nameBaseSize or c.fontSize, frame.nameMaxWidth, data.name)

    -- Fake current HP (out of an arbitrary 250k pool) + exact percent.
    SetBarText(frame.healthText, math.floor(data.hp * 250000), true, data.hp * 100, c.healthTextFormat)

    frame.power:SetShown(c.showPower == true)
    if c.showPower == true then
        frame.power:SetMinMaxValues(0, 1)
        frame.power:SetValue(data.pp)
        local pc = POWER_COLORS[data.ptype] or { 0.60, 0.60, 0.60 }
        frame.power:SetStatusBarColor(pc[1], pc[2], pc[3])
        frame.power.bg:SetVertexColor(pc[1] * 0.20, pc[2] * 0.20, pc[3] * 0.20, 0.90)
    end
end

-- Player's role from the active talent spec (defaults to DPS).
local function PlayerSpecRole()
    local spec = GetSpecialization and GetSpecialization()
    local role = spec and GetSpecializationRole and GetSpecializationRole(spec)
    return role or "DAMAGER"
end

-- The fake roster shown in test mode: the player first (real name/class + their
-- active-spec role), then the four fixed fakes -- with the duplicate of the
-- player's role demoted to DPS so the comp stays realistic (one tank, one
-- healer). Vivisnai is the stand-in tank, Holyclick the stand-in healer.
local function BuildTestRoster(c)
    local roster = {}
    -- Always compute the player's role so the duplicate demotion works even when
    -- the player frame itself isn't shown.
    local playerRole = PlayerSpecRole()
    if c.showPlayer ~= false then
        local _, classToken = UnitClass("player")
        roster[#roster + 1] = {
            name  = UnitName("player") or "Player",
            class = classToken or "WARRIOR",
            role  = playerRole,
            hp    = 1.00,
            ptype = UnitPowerType("player"),
            pp    = 0.65,
        }
    end
    for _, u in ipairs(TEST_UNITS) do
        local role = u.role
        if playerRole == "TANK" and u.name == "Vivisnai" then
            role = "DAMAGER"
        elseif playerRole == "HEALER" and u.name == "Holyclick" then
            role = "DAMAGER"
        end
        roster[#roster + 1] = {
            name = u.name, class = u.class, role = role,
            hp = u.hp, ptype = u.ptype, pp = u.pp, offline = u.offline,
        }
    end

    -- The player leads the fake group (they're the one configuring it); with the
    -- player frame hidden the crown moves to whoever ends up first, so the icon is
    -- always previewable.
    roster[1].leader = true

    -- Mirror the header's role sort (tanks > healers > dps), stable within a role.
    if c.sortByRole ~= false then
        for i, e in ipairs(roster) do e._i = i end
        table.sort(roster, function(a, b)
            local ra, rb = ROLE_ORDER[a.role] or 4, ROLE_ORDER[b.role] or 4
            if ra ~= rb then return ra < rb end
            return a._i < b._i
        end)
    end
    return roster
end

-- Show/hide & lay out the test frames according to the current config. Mirrors
-- the secure header's column wrapping (unitsPerColumn + orientation).
function GF:RefreshTest()
    local c = cfg()
    -- Entering/leaving test mode swaps the fake roster for the real one, which is
    -- what the Edit Mode footprint measures.
    RepinEditHandle()
    if not self.testMode or not self.header then
        for _, f in ipairs(self.testButtons) do f:Hide() end
        return
    end
    local total = c.healthHeight + (c.showPower == true and (c.spacing + c.powerHeight) or 0)
    local upc = math.max(1, c.unitsPerColumn or 5)
    local roster = BuildTestRoster(c)

    for i, data in ipairs(roster) do
        local f = self.testButtons[i]
        if not f then
            f = CreateFrame("Frame", nil, UIParent)
            f:SetFrameStrata("MEDIUM")
            BuildVisuals(f)
            self.testButtons[i] = f
        end
        f:SetWidth(c.width)
        StyleButton(f, c)

        local idx = i - 1
        local u   = idx % upc          -- position within the column/row
        local col = math.floor(idx / upc)
        local x, y
        if (c.orientation or "VERTICAL") == "HORIZONTAL" then
            x = u * (c.width + c.spacing)
            y = -col * (total + c.spacing)
        else
            x = col * (c.width + c.spacing)
            y = -u * (total + c.spacing)
        end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", self.header, "TOPLEFT", x, y)
        UpdateTestButton(f, data, c)
        f:Show()
    end
    -- Hide any frames left over from a previous longer roster.
    for i = #roster + 1, #self.testButtons do self.testButtons[i]:Hide() end
end

-- ============================================================
-- Hide the default Blizzard party/raid frames
-- ============================================================
-- Reparent to an always-hidden frame (taint-safe, like UnitFrames): even if a
-- frame re-Shows itself, a hidden parent keeps it invisible. Protected frames, so
-- this only runs out of combat (deferred otherwise). Disabling the option later
-- only takes effect after a /reload (we don't restore live).
function GF:HideBlizzardFrames()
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
    for _, name in ipairs({
        "CompactRaidFrameManager", "CompactRaidFrameContainer", "PartyFrame",
    }) do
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
-- Secure header
-- ============================================================
-- initialConfigFunction runs in the restricted environment for each child the
-- header spawns: it must size the button and set the secure click attributes.
-- Width/height are baked in (so a size change rebuilds via re-applied layout).
local function InitialConfigFunction(width, total)
    return ([[
        self:SetWidth(%d)
        self:SetHeight(%d)
        self:SetAttribute("type1", "target")
        self:SetAttribute("type2", "togglemenu")
    ]]):format(width, total)
end

local NUM_RAID_GROUPS   = 8   -- raid subgroups (1..8)
local MEMBERS_PER_GROUP = 5   -- a raid subgroup is always at most 5

-- Within-column member flow: which way members stack inside a single column.
-- Shared by the party header and every raid sub-header; only the column-wrapping
-- attributes (maxColumns/columnAnchorPoint) differ between them.
local function ApplyMemberFlow(header, c)
    if (c.orientation or "VERTICAL") == "HORIZONTAL" then
        header:SetAttribute("point", "LEFT")   -- members grow right
        header:SetAttribute("xOffset", c.spacing)
        header:SetAttribute("yOffset", 0)
    else
        header:SetAttribute("point", "TOP")    -- members grow down
        header:SetAttribute("xOffset", 0)
        header:SetAttribute("yOffset", -c.spacing)
    end
end

-- Role grouping shared by the party header and the raid sub-headers: tanks >
-- healers > dps > none (NONE last so roleless open-world members still show).
-- Clearing groupBy falls back to the default roster order.
local function ApplyRoleGrouping(header, c)
    if c.sortByRole ~= false then
        header:SetAttribute("groupBy", "ASSIGNEDROLE")
        header:SetAttribute("groupingOrder", "TANK,HEALER,DAMAGER,NONE")
    else
        header:SetAttribute("groupBy", nil)
        header:SetAttribute("groupingOrder", nil)
    end
end

-- Apply the (non-creation) layout attributes for the MAIN header. It now shows
-- only party/solo -- raids are handled by the per-subgroup headers below, so this
-- one sets showRaid=false and never sees a raid roster (a party is a single
-- group, where a flat role sort is unambiguous). Safe to call repeatedly; in
-- combat the secure attribute writes are skipped by callers.
local function ApplyHeaderAttributes(header, c)
    local showPower = c.showPower == true
    local total = c.healthHeight + (showPower and (c.spacing + c.powerHeight) or 0)

    header:SetAttribute("template", "SecureUnitButtonTemplate")
    header:SetAttribute("initialConfigFunction", InitialConfigFunction(c.width, total))

    header:SetAttribute("showPlayer", c.showPlayer ~= false)
    header:SetAttribute("showSolo", c.showSolo == true)
    header:SetAttribute("showParty", true)
    header:SetAttribute("showRaid", false)  -- raid goes to the per-subgroup headers

    header:SetAttribute("unitsPerColumn", c.unitsPerColumn or 5)
    header:SetAttribute("maxColumns", c.maxColumns or 8)
    header:SetAttribute("columnSpacing", c.spacing)
    header:SetAttribute("sortMethod", "INDEX")

    ApplyRoleGrouping(header, c)
    ApplyMemberFlow(header, c)
    -- Columns wrap along the cross axis: members down -> groups grow right;
    -- members right -> groups stack downward.
    header:SetAttribute("columnAnchorPoint",
        (c.orientation or "VERTICAL") == "HORIZONTAL" and "TOP" or "LEFT")
end

-- One header per raid subgroup: shows only its group (groupFilter) and role-sorts
-- WITHIN it. This is the only way to get role order inside a subgroup -- a single
-- header can sort by role only across the whole raid, which flattens the groups
-- (all tanks/healers into column 1). Each is a single fixed column (maxColumns=1),
-- so a partial or empty subgroup just leaves an invisible gap and never reflows
-- the others. PositionSubHeaders pins each to its column.
local function ApplySubHeaderAttributes(header, c, groupNum)
    local showPower = c.showPower == true
    local total = c.healthHeight + (showPower and (c.spacing + c.powerHeight) or 0)

    header:SetAttribute("template", "SecureUnitButtonTemplate")
    header:SetAttribute("initialConfigFunction", InitialConfigFunction(c.width, total))

    header:SetAttribute("showPlayer", c.showPlayer ~= false)
    header:SetAttribute("showSolo", false)
    header:SetAttribute("showParty", false)
    header:SetAttribute("showRaid", true)
    header:SetAttribute("groupFilter", tostring(groupNum))  -- this subgroup only

    -- Fixed to a full subgroup in one column, regardless of the party unitsPerColumn
    -- setting, so all 5 stack in the group's column instead of wrapping/clipping.
    header:SetAttribute("unitsPerColumn", MEMBERS_PER_GROUP)
    header:SetAttribute("maxColumns", 1)
    header:SetAttribute("columnSpacing", c.spacing)
    header:SetAttribute("sortMethod", "INDEX")

    ApplyRoleGrouping(header, c)
    ApplyMemberFlow(header, c)
    header:SetAttribute("columnAnchorPoint",
        (c.orientation or "VERTICAL") == "HORIZONTAL" and "TOP" or "LEFT")
end

-- Pin each raid subgroup header into its fixed column (vertical orientation) or
-- row (horizontal), relative to the main header's TOPLEFT -- the corner both the
-- anchor system and the header layout grow from. Moving/anchoring secure frames
-- is protected, so callers run this out of combat only.
local function PositionSubHeaders(c)
    if not (GF.subHeaders and GF.header) then return end
    local member = c.healthHeight + (c.showPower == true and (c.spacing + c.powerHeight) or 0)
    local horizontal = (c.orientation or "VERTICAL") == "HORIZONTAL"
    for i, sub in ipairs(GF.subHeaders) do
        sub:ClearAllPoints()
        if horizontal then
            sub:SetPoint("TOPLEFT", GF.header, "TOPLEFT", 0, -((i - 1) * (member + c.spacing)))
        else
            sub:SetPoint("TOPLEFT", GF.header, "TOPLEFT", (i - 1) * (c.width + c.spacing), 0)
        end
    end
end

-- ============================================================
-- Edit Mode footprint
-- ============================================================
-- A SecureGroupHeader is sized by its children, so out of a group it collapses to
-- nothing and its Edit Mode handle would be an untouchable sliver. Report instead
-- the box the group WOULD fill under the current settings, so the frames can be
-- placed solo and the handle always matches what you'll see in a party.
--
-- Grows from the TOPLEFT (the corner Edit Mode pins a footprint to), which is how
-- the header lays out in both orientations: members run along one axis, groups
-- wrap along the other.
local PREVIEW_MEMBERS = 5   -- a full party, when there's no real roster to measure

-- How many members the header would be showing right now: the live roster (minus
-- the player when they're hidden), the fake roster in test mode, or a party-sized
-- preview when solo. Clamped to what the wrap settings can actually display.
local function FootprintMemberCount(c)
    local upc = math.max(1, c.unitsPerColumn or 5)
    local n
    if GF.testMode then
        n = (c.showPlayer ~= false and 1 or 0) + #TEST_UNITS
    else
        n = GetNumGroupMembers() or 0
        if n > 0 and c.showPlayer == false then n = n - 1 end
        if n == 0 then n = PREVIEW_MEMBERS end
    end
    return math.max(1, math.min(n, upc * math.max(1, c.maxColumns or 8)))
end

function GF:EditFootprint()
    local c = cfg()
    local upc    = math.max(1, c.unitsPerColumn or 5)
    local member = c.healthHeight + (c.showPower == true and (c.spacing + c.powerHeight) or 0)
    local n      = FootprintMemberCount(c)
    local groups = math.ceil(n / upc)          -- filled columns (rows, if horizontal)
    local perRun = math.min(n, upc)            -- members along the primary axis

    local runW = perRun * (c.width + c.spacing) - c.spacing
    local runH = perRun * (member + c.spacing) - c.spacing
    local grpW = groups * (c.width + c.spacing) - c.spacing
    local grpH = groups * (member + c.spacing) - c.spacing

    if (c.orientation or "VERTICAL") == "HORIZONTAL" then
        return runW, grpH   -- members run right, groups stack down
    end
    return grpW, runH       -- members run down, groups stack right
end

function GF:CreateHeader()
    if self.header then return self.header end
    local L = VivisnaiUI.L
    local header = CreateFrame("Frame", "VivisnaiUI_GroupHeader", UIParent, "SecureGroupHeaderTemplate")
    header:SetFrameStrata("MEDIUM")
    ApplyHeaderAttributes(header, cfg())
    header:Show()
    self.header = header

    -- One secure header per raid subgroup. They show raid (the main header does
    -- party/solo), each filtered to a single group and role-sorted within it, and
    -- are pinned to fixed columns so partial groups leave invisible gaps. Anchored
    -- to the main header so they move with it; showParty/showRaid keep each set
    -- active only in its context, so no manual show/hide is needed.
    for i = 1, NUM_RAID_GROUPS do
        local sub = CreateFrame("Frame", "VivisnaiUI_GroupSubHeader" .. i, header,
            "SecureGroupHeaderTemplate")
        sub:SetFrameStrata("MEDIUM")
        ApplySubHeaderAttributes(sub, cfg(), i)
        sub:Show()
        self.subHeaders[i] = sub
    end
    PositionSubHeaders(cfg())

    -- Edit Mode reads this instead of the (often empty) live size.
    header._vuiEditFootprint = function() return GF:EditFootprint() end

    Anchors:Register("GroupFrames:header", header, {
        label    = L["Group Frames"],
        category = L["Group Frames"],
    })
    return header
end

-- Walk the header's children, decorating any new ones and (re)styling all.
-- Out-of-combat only (creates regions / sizes secure children).
function GF:BuildAndStyle()
    if not self.header or InCombatLockdown() then
        self._pendingBuild = true
        return
    end
    self._pendingBuild = nil
    local c = cfg()
    -- Style (set child sizes) BEFORE re-applying header attributes, so the header
    -- re-layout that the attribute writes trigger reads the new heights. Walk the
    -- main header and every raid sub-header; Decorate is idempotent and adds each
    -- new secure child to GF.buttons, so the shared update path covers them all.
    local function decorate(h)
        for _, child in ipairs({ h:GetChildren() }) do
            if child.IsObjectType and child:IsObjectType("Button") then
                Decorate(child)
                StyleButton(child, c)
            end
        end
    end
    decorate(self.header)
    for _, sub in ipairs(self.subHeaders) do decorate(sub) end

    ApplyHeaderAttributes(self.header, c)
    for i, sub in ipairs(self.subHeaders) do ApplySubHeaderAttributes(sub, c, i) end
    PositionSubHeaders(c)

    self:UpdateAll()
    self:RefreshTest()
end

function GF:UpdateAll()
    for _, b in ipairs(self.buttons) do
        self:UpdateButton(b)
    end
end

-- Refresh only the out-of-range dimming. Range has no event, so this is driven on
-- a throttle (see RegisterEvents); it stays cheap by touching only alpha rather
-- than re-running a full UpdateButton per member.
function GF:UpdateRange()
    if self.testMode then return end
    local c = cfg()
    for _, b in ipairs(self.buttons) do
        if b.vuiDecorated then
            local unit = b:GetAttribute("unit")
            if unit and UnitExists(unit) then
                ApplyRangeAlpha(b, unit, c)
            end
        end
    end
end

-- Decorate/restyle on the next frame: the secure header also handles
-- GROUP_ROSTER_UPDATE, and the order between it and us is undefined -- deferring
-- guarantees the header has spawned its children before we walk them.
function GF:ScheduleBuild()
    C_Timer.After(0, function() GF:BuildAndStyle() end)
end

-- Re-anchor the header (combat-deferred: moving it is a protected op).
function GF:Layout()
    if not self.header then return end
    if InCombatLockdown() then
        self._pendingLayout = true
        return
    end
    self._pendingLayout = nil
    Anchors:ApplyPoint(self.header, cfg(), "GroupFrames:header")
end

-- Settings/profile entry: re-apply everything live.
function GF:Refresh()
    if not self.header then return end
    self:BuildAndStyle()
    self:Layout()
    self:RefreshTest() -- also runs when BuildAndStyle deferred (combat)
end

function GF:OnAnchorsChanged()
    if not self.header or InCombatLockdown() then return end
    if (cfg().anchorTo or "screen") ~= "screen" then
        Anchors:ApplyPoint(self.header, cfg(), "GroupFrames:header")
    end
end

-- ============================================================
-- Events
-- ============================================================
function GF:RegisterEvents()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("GROUP_ROSTER_UPDATE")
    ev:RegisterEvent("PLAYER_ROLES_ASSIGNED")
    ev:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- Leadership can move without the roster changing, so it needs its own event.
    ev:RegisterEvent("PARTY_LEADER_CHANGED")
    -- Plain RegisterEvent (not RegisterUnitEvent): arg1 is the unit that dropped
    -- or came back, which the per-unit branch below already matches on.
    ev:RegisterEvent("UNIT_CONNECTION")
    ev:RegisterUnitEvent("UNIT_HEALTH")
    ev:RegisterUnitEvent("UNIT_MAXHEALTH")
    ev:RegisterUnitEvent("UNIT_POWER_FREQUENT")
    ev:RegisterUnitEvent("UNIT_MAXPOWER")
    ev:RegisterUnitEvent("UNIT_DISPLAYPOWER")
    ev:RegisterUnitEvent("UNIT_NAME_UPDATE")
    ev:SetScript("OnEvent", function(_, event, arg1)
        if event == "GROUP_ROSTER_UPDATE" then
            GF:ScheduleBuild()
        elseif event == "PLAYER_ROLES_ASSIGNED" or event == "PARTY_LEADER_CHANGED" then
            GF:UpdateAll()
        elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
            -- GetSpecialization() can still be stale on this event; defer a frame.
            C_Timer.After(0, function() GF:RefreshTest() end)
        elseif event == "PLAYER_REGEN_ENABLED" then
            if GF._pendingHide then GF:HideBlizzardFrames() end
            if GF._pendingBuild then GF:BuildAndStyle() end
            if GF._pendingLayout then GF:Layout() end
        else
            -- A unit value changed: update only the matching member button(s).
            for _, b in ipairs(GF.buttons) do
                if b.vuiDecorated and b:GetAttribute("unit") == arg1 then
                    GF:UpdateButton(b)
                end
            end
        end
    end)

    -- Range has no event to hook, so poll it on a light throttle (every
    -- RANGE_THROTTLE seconds) and only touch alpha. Cheap enough to run on the
    -- shared event frame's OnUpdate.
    local RANGE_THROTTLE = 0.2
    local rangeElapsed = 0
    ev:SetScript("OnUpdate", function(_, dt)
        rangeElapsed = rangeElapsed + dt
        if rangeElapsed < RANGE_THROTTLE then return end
        rangeElapsed = 0
        GF:UpdateRange()
    end)

    self._events = ev
end

-- ============================================================
-- Bootstrap
-- ============================================================
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName == SUBADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        VivisnaiUI:RegisterModule("GroupFrames")
        GF:RegisterDefaults()

        -- Creating a SecureGroupHeader and setting its attributes is forbidden in
        -- combat, so defer the build until we're safely out of combat.
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:SetScript("OnEvent", function(s, e)
            if e == "PLAYER_ENTERING_WORLD" or e == "PLAYER_REGEN_ENABLED" then
                if not GF._built then
                    if InCombatLockdown() then return end
                    GF._built = true
                    GF:CreateHeader()
                    GF:RegisterEvents()
                    GF:HideBlizzardFrames()
                    GF:Layout()
                end
                GF:ScheduleBuild()
            end
        end)

        VivisnaiUI:RegisterReloadCallback(function() GF:Refresh() end)
        VivisnaiUI:RegisterAnchorsCallback(function() GF:OnAnchorsChanged() end)
    end
end)
