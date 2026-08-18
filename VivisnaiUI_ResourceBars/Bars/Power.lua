-- VivisnaiUI_ResourceBars: Power bar
-- Always available; coloured by the active power type (UnitPowerType), so it
-- follows form/spec changes automatically.

local VivisnaiUI = _G["VivisnaiUI"]
local RB = VivisnaiUI.ResourceBars
local Colors = VivisnaiUI.Colors

-- Keyed by Enum.PowerType (the value UnitPowerType returns).
local POWER_COLORS = {
    [Enum.PowerType.Mana]       = Colors:HexToColor("#406BE6"),
    [Enum.PowerType.Rage]       = Colors:HexToColor("#C73338"),
    [Enum.PowerType.Focus]      = Colors:HexToColor("#D98540"),
    [Enum.PowerType.Energy]     = Colors:HexToColor("#E6D94D"),
    [Enum.PowerType.RunicPower] = Colors:HexToColor("#4D8CD9"),
    [Enum.PowerType.LunarPower] = Colors:HexToColor("#4D85EB"), -- Astral Power (Balance)
    [Enum.PowerType.Maelstrom]  = Colors:HexToColor("#1A80F2"),
    [Enum.PowerType.Insanity]   = Colors:HexToColor("#731ACC"),
    [Enum.PowerType.Fury]       = Colors:HexToColor("#9938CC"), -- Havoc DH
    [Enum.PowerType.Pain]       = Colors:HexToColor("#D96B1A"), -- Vengeance DH
}
local FALLBACK = Colors:HexToColor("#999999")

RB:RegisterBar({
    id    = "power",
    order = 20,
    label = "power",

    locale = {
        enUS = { ["power"] = "Power" },
        esES = { ["power"] = "Poder" },
    },

    defaults = {
        show       = true,
        weight     = 23, -- share of the stack height, relative to the other bars
        showText   = true,
        textFormat = "VALUE",
    },

    settings = { hasText = true, hasTextFormat = true },

    IsAvailable = function() return true end,

    -- Follows the active power type, like the bar itself.
    PreviewColor = function()
        return POWER_COLORS[UnitPowerType("player")] or FALLBACK
    end,

    Build = function(self, core, parent)
        self.frame = core:CreateBar(parent, true)
    end,

    events = { "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE" },

    Update = function(self, core)
        local bc    = core:BarConfig(self.id)
        local bar   = self.frame
        local ptype = UnitPowerType("player")
        local p, pmax = UnitPower("player", ptype), UnitPowerMax("player", ptype)
        core:SetBarFill(bar, p, pmax)

        local col = POWER_COLORS[ptype] or FALLBACK
        bar:SetStatusBarColor(col[1], col[2], col[3])
        core:TintBackground(bar, col[1], col[2], col[3])

        bar.text:SetShown(bc.showText)
        local havePct, pct = core:GetPercent(UnitPowerPercent, "player", ptype, false, core:GetPctCurve())
        core:SetBarText(bar.text, p, havePct, pct, bc.textFormat)
    end,
})
