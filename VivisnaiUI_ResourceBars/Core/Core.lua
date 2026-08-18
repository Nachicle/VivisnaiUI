-- VivisnaiUI_ResourceBars: core
-- A registry-based player resource bar stack. The core owns the container frame,
-- anchoring, the layout engine, the shared bar widgets, the Midnight "secret value"
-- helpers, event routing and the settings scaffolding. Each bar type lives in its
-- own Bars/*.lua and registers itself via RB:RegisterBar, declaring its config,
-- locale, colours, availability (per class/spec/form) and how it draws its value.
-- The core knows nothing about specific classes -- adding a new bar is one new file.
--
-- Frames here are plain (StatusBar), not protected, so unlike the action bars we
-- never need to defer rebuilds out of combat.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local SUBADDON_NAME = "VivisnaiUI_ResourceBars"

local Config = VivisnaiUI.Config
local Colors = VivisnaiUI.Colors
local Border = VivisnaiUI.Border
local Fonts  = VivisnaiUI.Fonts

VivisnaiUI.ResourceBars = {}
local RB = VivisnaiUI.ResourceBars

RB.bars     = {} -- bar definitions, kept sorted by `order`
RB.barsById = {}

local FLAT = "Interface/Buttons/WHITE8X8"
RB.FLAT = FLAT

-- Gap between the pips of a pip bar (runes, combo points, ...). Configurable per
-- bar via bars[id].pipSpacing; this is the value a bar seeds its defaults with.
local DEFAULT_PIP_SPACING = 3
RB.DEFAULT_PIP_SPACING = DEFAULT_PIP_SPACING

-- Share of the stack height a bar takes when it declares none. Weights are relative
-- (see BarWeight), so the number itself only matters next to the other bars'.
local DEFAULT_WEIGHT = 10
RB.DEFAULT_WEIGHT = DEFAULT_WEIGHT

-- ============================================================
-- Config
-- ============================================================
-- Shared (whole-stack) defaults. Per-bar config lives under `bars[id]` and is
-- contributed by each bar through its own `defaults` table at registration.
-- The stack sits directly on TOP of action bar 1 and matches its width, so it reads
-- as one block with the main bar and follows it if that bar is moved or resized.
-- The unit frames in turn anchor to this stack, so this position is the origin of
-- the whole default HUD layout.
RB.DEFAULTS = {
    x                 = 0,
    y                 = 2,
    anchorTo          = "ActionBars:1", -- "screen" or an anchor-pool id
    anchor            = "BOTTOM",       -- point on this frame
    relativePoint     = "TOP",          -- point on the target frame
    matchSize         = true,           -- equalise width with the anchor target
    width             = 220,
    -- Height of the WHOLE stack, spacing included. The visible bars share it out by
    -- weight (see Layout), so the block always occupies exactly this much room no
    -- matter how many bars the current spec puts in it.
    height            = 24,
    spacing           = 1,
    fontSize          = 14,
    borderSize        = 1,
    bars              = {},          -- [id] = { ... }, merged in by each bar
}

local function cfg()
    return VivisnaiUI:GetProfile().resourceBars
end
RB.cfg = cfg
function RB:Config() return cfg() end

-- Per-bar config sub-table (created lazily so a profile that predates a bar still
-- gets a table to write into; defaults are deep-merged in via RegisterDefaults).
function RB:BarConfig(id)
    local c = cfg()
    c.bars = c.bars or {}
    c.bars[id] = c.bars[id] or {}
    return c.bars[id]
end

-- A bar's share of the stack height. Relative, NOT a percentage: Layout normalises
-- over the bars that are actually visible, so a weight keeps its meaning whatever
-- else is shown or hidden (and whatever spec the profile is used on).
function RB:BarWeight(id)
    local w = self:BarConfig(id).weight
    if type(w) ~= "number" or w <= 0 then return DEFAULT_WEIGHT end
    return w
end

-- The colour that stands for a bar in the settings UI (the distribution slider and
-- its legend). A bar declares it as `color` when it is fixed, or as PreviewColor()
-- when it depends on the live state (power type, class colour, spec, ...).
function RB:BarColor(def)
    if def.PreviewColor then
        local ok, col = pcall(def.PreviewColor, def, self)
        if ok and col then return col end
    end
    return def.color or Colors.gray
end

-- Sort a list of bar definitions into stack order: the user-saved order
-- (BarConfig.order, set by the ▲/▼ buttons) with the definition order as fallback.
function RB:SortByOrder(list)
    table.sort(list, function(a, b)
        return (self:BarConfig(a.id).order or a.order or 100)
             < (self:BarConfig(b.id).order or b.order or 100)
    end)
    return list
end

-- Bars used to carry an absolute pixel `height` each; the stack now has one total
-- height that the visible bars share by weight. Convert an old profile in place the
-- first time we see it: weights being relative, reusing the old pixel heights
-- reproduces the previous proportions exactly, and what the visible bars used to add
-- up to becomes the stack height. Runs per profile (profiles are switched per spec),
-- and is a no-op once no bar has a `height` left -- which is the case for anything
-- written by this version, since `height` is no longer part of any bar's defaults.
function RB:MigrateLegacyHeights()
    local c = cfg()
    if not c.bars then return end

    local found, total, shown = false, 0, 0
    for id, bc in pairs(c.bars) do
        if type(bc.height) == "number" then
            found     = true
            bc.weight = bc.height
            -- Only bars this spec actually puts in the stack contribute to the total,
            -- so a profile carrying config for bars it can't show doesn't inflate it.
            local def = self.barsById[id]
            if bc.show and def and def._active then
                total = total + bc.height
                shown = shown + 1
            end
            bc.height = nil
        end
    end
    if found and total > 0 then
        c.height = total + (c.spacing or 0) * math.max(shown - 1, 0)
    end
end

-- ============================================================
-- Bar registry
-- ============================================================
-- Each bar file calls this at load time. A bar definition is a plain table that
-- may provide: id, order, label (locale key), locale = { enUS=..., esES=... },
-- defaults (its bars[id] sub-table), settings (panel metadata), and the methods
-- IsAvailable(ctx), Build(core, parent), Prepare(core, ctx), Update(core),
-- LayoutInner(core, width, height) and RenderExtraSettings(core, ctx).
function RB:RegisterBar(def)
    assert(def and def.id, "VivisnaiUI_ResourceBars: RegisterBar needs an id")
    if self.barsById[def.id] then return end
    self.barsById[def.id] = def
    self.bars[#self.bars + 1] = def
    table.sort(self.bars, function(a, b) return (a.order or 100) < (b.order or 100) end)

    if def.locale then
        for loc, strings in pairs(def.locale) do
            VivisnaiUI:RegisterLocale(loc, strings)
        end
    end
    if def.defaults then
        Config:RegisterDefaults({ resourceBars = { bars = { [def.id] = def.defaults } } })
    end
end

function RB:RegisterDefaults()
    Config:RegisterDefaults({ resourceBars = RB.DEFAULTS })
end

-- ============================================================
-- Secret-value helpers (Midnight)
-- ============================================================
-- WoW 12.0 (Midnight) hands back "secret values" from unit APIs (UnitHealth,
-- UnitPower, ...). A secret can't be *observed* (formatting/comparing it errors),
-- but it can be *passed* to trusted C-side widget setters. See the notes on each
-- helper and [[midnight-secret-cooldowns]] / [[midnight-secret-unit-values]].
local function ShortNum(v)
    if v >= 1e6 then
        return string.format("%.1fM", v / 1e6)
    elseif v >= 1e4 then
        return string.format("%.1fk", v / 1e3)
    end
    return tostring(v)
end
RB.ShortNum = ShortNum

-- If the value is plain, format it nicely; if it's secret, hand it straight to
-- FontString:SetText, which renders it (abbreviation is lost, but the number shows).
function RB:SafeSetText(fontString, value)
    local ok, str = pcall(ShortNum, value)
    if ok then
        fontString:SetText(str)
    else
        pcall(fontString.SetText, fontString, value)
    end
end

-- Linear 0->0, 1->100 curve so Blizzard scales the (secret) ratio into a 0-100
-- percentage we can hand to string.format without ever observing it ourselves.
local PCT_CURVE
function RB:GetPctCurve()
    if PCT_CURVE ~= nil then return PCT_CURVE or nil end
    if C_CurveUtil and C_CurveUtil.CreateCurve then
        local ok, curve = pcall(function()
            local c = C_CurveUtil.CreateCurve()
            if c.SetType and Enum and Enum.LuaCurveType then
                c:SetType(Enum.LuaCurveType.Linear)
            end
            c:AddPoint(0.0, 0)
            c:AddPoint(1.0, 100)
            return c
        end)
        PCT_CURVE = ok and curve or false
        return PCT_CURVE or nil
    end
    PCT_CURVE = false
    return nil
end

-- Set a bar's range and fill from (possibly secret) value/max. Both go straight to
-- the C-side setters, which accept secrets; neither is ever observed.
--
-- This replaces the `(max and max > 0) and max or 1` idiom the individual bars used
-- to inline: that truth-test-plus-comparison raises the moment the max is secret,
-- which takes the whole Update with it and freezes the bar. Mirrors the helper of
-- the same name in UnitFrames/GroupFrames.
function RB:SetBarFill(bar, value, maxValue)
    if maxValue ~= nil then
        if not pcall(bar.SetMinMaxValues, bar, 0, maxValue) then
            bar:SetMinMaxValues(0, 1)
        end
    end
    pcall(bar.SetValue, bar, value)
end

-- Returns (havePct, pctValue). havePct is a plain boolean so callers never have to
-- *observe* the (secret) percentage -- they only pass it to string.format.
function RB:GetPercent(fn, ...)
    if not fn then return false end
    local ok, v = pcall(fn, ...)
    if ok then return true, v end
    return false
end

-- Format a bar's text per the chosen mode. `pct` is the Blizzard-scaled 0-100
-- percentage (likely secret); `havePct` says whether it's usable. `cur` is the raw
-- current value (secret). Never observe pct/cur -- only hand them to string.format.
function RB:SetBarText(fontString, cur, havePct, pct, fmt)
    if fmt == "PERCENT" then
        if havePct and pcall(function() fontString:SetText(string.format("%.0f%%", pct)) end) then
            return
        end
        self:SafeSetText(fontString, cur) -- no percent available: show the value
    elseif fmt == "BOTH" then
        if havePct then
            if pcall(function() fontString:SetText(string.format("%s  %.0f%%", cur, pct)) end) then return end
            if pcall(function() fontString:SetText(string.format("%.0f%%", pct)) end) then return end
        end
        self:SafeSetText(fontString, cur)
    else -- VALUE
        self:SafeSetText(fontString, cur)
    end
end

-- ============================================================
-- Border + bar widgets
-- Borders are always black (fixed for a clean, consistent look).
function RB:ResolveBorderRGB()
    return Colors.black[1], Colors.black[2], Colors.black[3]
end

-- Every bar/pip widget created through the core is tracked here so the shared
-- border colour/thickness and font size can be applied to all of them at once.
RB._widgets = {}

-- A standard horizontal status bar (optionally with a centered text). Tracked so
-- the core styles its border/font. Set the fill colour/value/text in the bar's
-- own Update.
function RB:CreateBar(parent, withText)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(FLAT)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(FLAT)
    -- Full-bleed under the OVERLAY border: a fixed 1-unit inset doesn't match the
    -- border's pixel-derived thickness and leaves a transparent sliver.
    bg:SetAllPoints(bar)
    bg:SetVertexColor(0.12, 0.12, 0.12, 0.85)
    bar.bg = bg

    Border:Add(bar)

    if withText then
        local text = bar:CreateFontString(nil, "OVERLAY")
        text:SetFont(Fonts:Regular(), 12, "OUTLINE")
        text:SetPoint("CENTER")
        bar.text = text
    end

    self._widgets[#self._widgets + 1] = bar
    return bar
end

-- A single pip (a discrete on/off or fill-by-cooldown cell). Used by class power
-- and runes; positioned by the owning bar's LayoutInner.
function RB:CreatePip(parent)
    local pip = CreateFrame("StatusBar", nil, parent)
    pip:SetStatusBarTexture(FLAT)
    pip:SetMinMaxValues(0, 1)
    local bg = pip:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(FLAT)
    bg:SetAllPoints(pip) -- full-bleed under the border; see CreateBar
    bg:SetVertexColor(0.12, 0.12, 0.12, 0.85)
    pip.bg = bg
    Border:Add(pip)
    self._widgets[#self._widgets + 1] = pip
    return pip
end

-- Evenly spread `count` pips across `width`, using the owning bar's configured
-- pip spacing (bars[id].pipSpacing). Every pip bar lays out identically, so the
-- maths -- and the gap setting behind it -- live here rather than in each bar.
function RB:LayoutPipRow(def, pips, count, width, height)
    if count <= 0 then return end
    local gap = self:BarConfig(def.id).pipSpacing or DEFAULT_PIP_SPACING
    local pw  = (width - (count - 1) * gap) / count
    if pw < 1 then pw = 1 end -- a huge gap on a narrow stack must not invert the pip
    for i = 1, count do
        local pip = pips[i]
        if pip then
            pip:SetSize(pw, height)
            pip:ClearAllPoints()
            pip:SetPoint("TOPLEFT", def.frame, "TOPLEFT", (i - 1) * (pw + gap), 0)
        end
    end
end

-- Tint a bar's background to a dimmed version of its fill colour (shared look).
function RB:TintBackground(bar, r, g, b)
    bar.bg:SetVertexColor(r * 0.20, g * 0.20, b * 0.20, 0.90)
end

-- ============================================================
-- Cached max health (for absorb-style bars)
-- ============================================================
-- Snapshot max health while OUT of combat, where the value is plain (observable).
-- Absorb-style bars use it as a stable reference so they never do arithmetic on a
-- possibly-secret in-combat value.
-- `m > 0` observes the value. Out of combat it is normally plain, but 12.1 widened
-- the situations that produce secrets (encounters, M+, PvP -- not just combat
-- lockdown), so probe it rather than assume: only a value we could actually read
-- gets cached.
function RB:CacheMaxHealth()
    if InCombatLockdown() then return end
    local m = UnitHealthMax("player")
    local ok, positive = pcall(function() return m > 0 end)
    if ok and positive then self.cachedMaxHealth = m end
end

-- ALWAYS a plain number: callers do arithmetic on it (Absorb multiplies it by a
-- fraction), which would raise on a secret. The live fallback is therefore only
-- accepted when it is observable -- previously `live > 0` raised outright whenever
-- nothing had been cached yet and the live value was secret.
function RB:GetMaxHealthRef()
    local m = self.cachedMaxHealth
    if m and m > 0 then return m end
    local ok, live = pcall(function()
        local v = UnitHealthMax("player")
        return (v > 0) and v or nil
    end)
    if ok and live then return live end
    return 1
end

-- ============================================================
-- Context / availability
-- ============================================================
function RB:BuildContext()
    local specIndex = (GetSpecialization and GetSpecialization()) or 0
    return {
        class     = self.playerClass,
        specIndex = specIndex,
        -- Globally unique spec id (e.g. 251 = Frost DK). Prefer it over specIndex
        -- when keying anything per-spec: the index only means something alongside
        -- the class (every class has a spec 1), the id doesn't. nil until the
        -- client reports a specialization.
        specID    = (specIndex > 0 and GetSpecializationInfo)
                    and (GetSpecializationInfo(specIndex)) or nil,
    }
end

-- ============================================================
-- Layout (stacks the visible, available bars top-to-bottom)
-- ============================================================
-- The bars that occupy a slot in the stack, in stack order: available for the
-- current spec, built, and switched on. Exactly the set the total height is shared
-- between, and the set the settings panel offers for redistribution.
function RB:VisibleBars()
    local visible = {}
    for _, def in ipairs(self.bars) do
        if def._active and def._built and def.frame and self:BarConfig(def.id).show then
            visible[#visible + 1] = def
        end
    end
    return self:SortByOrder(visible)
end

function RB:Layout()
    local c = cfg()
    local f = self.frame
    -- Width: matched to the anchor target when matchSize is on (vertical stack),
    -- else the configured width. Read up-front because the inner bars are sized to
    -- it; ApplyPoint (below) applies the same native width to the frame.
    local w = VivisnaiUI.Anchors:ResolveMatchedWidth(f, c, "ResourceBars:frame") or c.width

    local prev, total = nil, 0
    local function place(root, h)
        root:SetSize(w, h)
        root:ClearAllPoints()
        if prev then
            root:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -c.spacing)
            total = total + c.spacing + h
        else
            root:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
            total = total + h
        end
        prev = root
    end

    -- Height distribution. The stack owns one total height; the gaps come off it
    -- first and the visible bars split what is left in proportion to their weights.
    -- Bars are placed in the user-saved order, so swapping them in the settings
    -- panel is reflected visually.
    local visible = self:VisibleBars()
    local n       = #visible
    local weights, weightSum = {}, 0
    for i, def in ipairs(visible) do
        weights[i] = self:BarWeight(def.id)
        weightSum  = weightSum + weights[i]
    end

    local avail = (c.height or RB.DEFAULTS.height) - (c.spacing or 0) * math.max(n - 1, 0)
    if avail < n then avail = n end -- a lot of spacing in a short stack: keep 1px/bar

    -- Walk the cumulative fraction and round each EDGE rather than each height, so
    -- the rounding error can't accumulate and the bars add up to `avail` exactly.
    local acc, edge = 0, 0
    for i, def in ipairs(visible) do
        acc = acc + weights[i] / weightSum
        local h = math.floor(acc * avail + 0.5) - edge
        if h < 1 then h = 1 end
        edge = edge + h
        place(def.frame, h)
        if def.LayoutInner then def:LayoutInner(self, w, h) end
    end

    local h = math.max(total, 1)
    f:SetSize(w, h)
    -- "screen" -> UIParent, or any pool frame (e.g. an action bar). Cycle-guarded.
    VivisnaiUI.Anchors:ApplyPoint(f, c, "ResourceBars:frame")

    -- Shared border thickness/colour + font size on every core-made widget.
    local bs = c.borderSize or 1
    local r, g, b = self:ResolveBorderRGB()
    for _, wgt in ipairs(self._widgets) do
        Border:SetSize(wgt, bs)
        Border:SetColor(wgt, r, g, b, 1)
        if wgt.text then
            wgt.text:SetFont(Fonts:Regular(), c.fontSize, "OUTLINE")
        end
    end

    -- The unit frames flank this stack and equalise their height with it, so our own
    -- resize has to reach them -- nothing else tells them the stack got taller.
    -- Fired last, and only when the size ACTUALLY changed, after recording it: the
    -- pool callback runs this Layout again, and an unconditional notify would
    -- recurse forever. The re-entrant pass measures the same size and stops there.
    if self._notifiedW ~= w or self._notifiedH ~= h then
        self._notifiedW, self._notifiedH = w, h
        VivisnaiUI.Anchors:NotifyResized("ResourceBars:frame")
    end
end

-- ============================================================
-- Refresh / update
-- ============================================================
-- Re-evaluate availability, (lazily) build, re-layout and refresh every bar. Cheap;
-- also the live-apply entry point for the settings panel and profile switches.
function RB:Refresh()
    if not self.frame then return end
    -- Layout() re-anchors our frame, which can be relative to a bar holding real
    -- secure action buttons; SetPoint on that in combat is a protected action, so
    -- defer until PLAYER_REGEN_ENABLED instead of tripping ADDON_ACTION_BLOCKED.
    -- Bars that must react mid-combat do it in Update (see classPower's alpha).
    if InCombatLockdown() then
        self._pendingRefresh = true
        return
    end
    local ctx = self:BuildContext()

    for _, def in ipairs(self.bars) do
        local ok, active = pcall(def.IsAvailable, def, ctx)
        def._active = (ok and active) or false

        if def._active and not def._built then
            def:Build(self, self.frame)
            def._built = true
        end
        if def._active and def.Prepare then
            pcall(def.Prepare, def, self, ctx)
        end
        if def.frame then
            def.frame:SetShown(def._active and self:BarConfig(def.id).show)
        end
    end

    -- After availability, because the migration only counts the bars this spec
    -- actually shows; before Layout, which reads the weights it writes.
    self:MigrateLegacyHeights()

    self:Layout()
    self:UpdateAll()
end

function RB:UpdateAll()
    for _, def in ipairs(self.bars) do
        if def._active and def._built then
            pcall(def.Update, def, self)
        end
    end
end

-- ============================================================
-- Frame construction
-- ============================================================
function RB:CreateFrame()
    if self.frame then return end

    local f = CreateFrame("Frame", "VivisnaiUIResourceBars", UIParent)
    f:SetFrameStrata("MEDIUM")
    self.frame = f

    -- Publish to the shared anchor pool (so future modules can anchor to us).
    VivisnaiUI.Anchors:Register("ResourceBars:frame", f, {
        label    = VivisnaiUI.L["resource_bars"],
        category = VivisnaiUI.L["resource_bars"],
    })

    self:CacheMaxHealth()
    self:RegisterEvents()
    self:Refresh()
end

-- ============================================================
-- Events
-- ============================================================
-- Structural events re-evaluate the whole stack (spec/form/power-type/availability
-- may have changed). Everything else is dispatched to the active bars that asked
-- for it via their `events` list.
local STRUCTURAL = {
    PLAYER_ENTERING_WORLD          = true,
    PLAYER_SPECIALIZATION_CHANGED  = true,
    UNIT_MAXPOWER                  = true,
    UNIT_DISPLAYPOWER              = true,
}

function RB:RegisterEvents()
    local f = self.frame
    self._eventMap  = {} -- event -> { defs }
    self._registered = {}

    -- Structural + max-health bookkeeping (always registered).
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    f:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    f:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    f:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
    for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
        "PLAYER_SPECIALIZATION_CHANGED", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_MAXHEALTH" }) do
        self._registered[ev] = true
    end

    -- Union of the events every bar wants. Registering one no active bar currently
    -- uses is harmless; dispatch is filtered by active+built per event.
    for _, def in ipairs(self.bars) do
        for _, ev in ipairs(def.events or {}) do
            self._eventMap[ev] = self._eventMap[ev] or {}
            self._eventMap[ev][#self._eventMap[ev] + 1] = def
            if not self._registered[ev] then
                if ev:match("^UNIT_") then
                    f:RegisterUnitEvent(ev, "player")
                else
                    f:RegisterEvent(ev)
                end
                self._registered[ev] = true
            end
        end
    end

    f:SetScript("OnEvent", function(_, event) RB:OnEvent(event) end)

    -- Smooth fill for time-based elements (rune recharge, stagger, buff timers).
    f:SetScript("OnUpdate", function(_, elapsed)
        RB._acc = (RB._acc or 0) + elapsed
        if RB._acc < 0.1 then return end
        RB._acc = 0
        for _, def in ipairs(RB.bars) do
            if def._active and def._built and def.onUpdate then
                pcall(def.Update, def, RB)
            end
        end
    end)
end

function RB:OnEvent(event)
    if event == "PLAYER_ENTERING_WORLD" then
        self:CacheMaxHealth()
    elseif event == "UNIT_MAXHEALTH" or event == "PLAYER_REGEN_ENABLED" then
        self:CacheMaxHealth()
    end

    if event == "PLAYER_REGEN_ENABLED" and self._pendingRefresh then
        self._pendingRefresh = nil
        self:Refresh()
        return
    end

    if STRUCTURAL[event] then
        self:Refresh()
        return
    end

    local defs = self._eventMap[event]
    if defs then
        for _, def in ipairs(defs) do
            if def._active and def._built then
                pcall(def.Update, def, self)
            end
        end
    end
end

-- ============================================================
-- Bootstrap
-- ============================================================
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName == SUBADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        VivisnaiUI:RegisterModule("ResourceBars")
        RB:RegisterDefaults()
        RB.playerClass = select(2, UnitClass("player"))
        RB:CreateFrame()
        -- Rebuild/reposition on profile switch (per-spec profiles).
        VivisnaiUI:RegisterReloadCallback(function() RB:Refresh() end)
        -- Re-layout when the pool changes: a target appearing/rebuilding (stale
        -- frame) OR resizing (NotifyResized) -> a full Layout re-reads the matched
        -- width and repositions the inner bars, not just the frame.
        VivisnaiUI:RegisterAnchorsCallback(function()
            if RB.frame then RB:Layout() end
        end)
    end
end)
