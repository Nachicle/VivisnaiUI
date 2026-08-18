-- VivisnaiUI_ResourceBars: Class power (discrete pips)
-- Data-driven secondary resource shown as a row of pips: combo points, holy power,
-- soul shards, chi, arcane charges, essence. Per-spec availability is decided by
-- UnitPowerMax > 0 (a Druid only has combo points in cat form, Arcane is the only
-- Mage spec with charges, ...). Death Knight runes and Brewmaster stagger are their
-- own bars. To add another pip resource, just extend CLASS_POWER / CLASSPOWER_COLOR.

local VivisnaiUI = _G["VivisnaiUI"]
local RB = VivisnaiUI.ResourceBars
local Colors = VivisnaiUI.Colors

local CLASS_POWER = {
    ROGUE   = Enum.PowerType.ComboPoints,
    DRUID   = Enum.PowerType.ComboPoints,
    PALADIN = Enum.PowerType.HolyPower,
    WARLOCK = Enum.PowerType.SoulShards,
    MONK    = Enum.PowerType.Chi,
    MAGE    = Enum.PowerType.ArcaneCharges,
    EVOKER  = Enum.PowerType.Essence,
}

local CLASSPOWER_COLOR = {
    [Enum.PowerType.ComboPoints]   = Colors:HexToColor("#E64040"),
    [Enum.PowerType.HolyPower]     = Colors:HexToColor("#F2E68C"),
    [Enum.PowerType.SoulShards]    = Colors:HexToColor("#9E52D1"),
    [Enum.PowerType.Chi]           = Colors:HexToColor("#4DE6B3"),
    [Enum.PowerType.ArcaneCharges] = Colors:HexToColor("#8C66EB"),
    [Enum.PowerType.Essence]       = Colors:HexToColor("#40BFE6"),
}
local FALLBACK_COLOR = Colors:HexToColor("#FFFFFF")

-- GetShapeshiftFormID() value for cat form. Hardcoded on purpose: the old FrameXML
-- global CAT_FORM no longer exists, and comparing against a nil global silently
-- inverts the check (out of form GetShapeshiftFormID() is also nil).
local CAT_FORM_ID = 1

-- Druids only spend combo points in cat form, but the bar stays available (and so
-- keeps its slot in the stack) in every form -- it just fades to alpha 0. Hiding it
-- for real would change the stack height, and the restack is deferred out of combat,
-- so shifting mid-fight would leave the bars overlapping whatever is below them.
local function ClassPowerAlpha(class)
    if class ~= "DRUID" then return 1 end
    return (GetShapeshiftFormID() == CAT_FORM_ID) and 1 or 0
end

RB:RegisterBar({
    id    = "classPower",
    order = 30,
    label = "class_power",

    locale = {
        enUS = {
            ["class_power"]          = "Class power",
            ["classpower_text_hint"] = "Discrete resources show as pips (no number).",
        },
        esES = {
            ["class_power"]          = "Recurso de clase",
            ["classpower_text_hint"] = "Los recursos discretos se muestran como pips (sin número).",
        },
    },

    -- `weight` is this bar's share of the stack height, relative to the other bars.
    defaults = { show = true, weight = 8, pipSpacing = RB.DEFAULT_PIP_SPACING },

    settings = { hasText = false, hasPips = true, hint = "classpower_text_hint" },

    -- Available when the class has a pip resource the current spec actually uses.
    -- Monk's Chi is hidden for Brewmaster (spec 1), which uses stagger instead.
    -- Druid form is handled by ClassPowerAlpha, not here.
    IsAvailable = function(self, ctx)
        local pt = CLASS_POWER[ctx.class]
        if not pt then return false end
        if ctx.class == "MONK" and ctx.specIndex == 1 then return false end
        local maxp = UnitPowerMax("player", pt) or 0
        if maxp <= 0 then return false end
        self.powerType = pt
        self.color     = CLASSPOWER_COLOR[pt] or FALLBACK_COLOR
        self.maxPips   = maxp
        self.class     = ctx.class
        return true
    end,

    Build = function(self, core, parent)
        self.frame = CreateFrame("Frame", nil, parent)
        self.pips  = {}
    end,

    -- Ensure enough pips exist; show the first maxPips, hide the rest.
    Prepare = function(self, core)
        local n = self.maxPips or 0
        for i = 1, n do
            if not self.pips[i] then
                self.pips[i] = core:CreatePip(self.frame)
            end
        end
        for i = 1, #self.pips do
            self.pips[i]:SetShown(i <= n)
        end
    end,

    LayoutInner = function(self, core, width, height)
        core:LayoutPipRow(self, self.pips, self.maxPips or 0, width, height)
    end,

    -- UPDATE_SHAPESHIFT_FORM drives the druid fade. It's dispatched straight to this
    -- bar's Update rather than being a structural event, so no relayout is involved
    -- and it works in combat, which is exactly when druids change form.
    events = { "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UPDATE_SHAPESHIFT_FORM" },

    Update = function(self, core)
        local pt  = self.powerType
        local col = self.color or FALLBACK_COLOR
        self.frame:SetAlpha(ClassPowerAlpha(self.class))
        for i = 1, (self.maxPips or 0) do
            local pip = self.pips[i]
            if pip then
                -- UnitPower may be a Midnight "secret value" in combat; comparing it
                -- can error, so guard. On failure the pip keeps its last fill.
                local ok, filled = pcall(function() return i <= UnitPower("player", pt) end)
                if ok then pip:SetValue(filled and 1 or 0) end
                pip:SetStatusBarColor(col[1], col[2], col[3])
            end
        end
    end,
})
