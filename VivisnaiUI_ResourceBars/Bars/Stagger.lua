-- VivisnaiUI_ResourceBars: Stagger (Brewmaster Monk)
-- A single bar showing staggered damage as a fraction of max health, coloured by
-- threshold (green < 30% < yellow < 60% < red).

local VivisnaiUI = _G["VivisnaiUI"]
local RB = VivisnaiUI.ResourceBars
local Colors = VivisnaiUI.Colors

local COLOR_LOW  = Colors:HexToColor("#4DCC4D")
local COLOR_MID  = Colors:HexToColor("#E6CC33")
local COLOR_HIGH = Colors:HexToColor("#E63333")

RB:RegisterBar({
    id    = "stagger",
    order = 30,
    label = "stagger",

    locale = {
        enUS = { ["stagger"] = "Stagger" },
        esES = { ["stagger"] = "Estabilización" },
    },

    -- `weight` is this bar's share of the stack height, relative to the other bars.
    defaults = { show = true, weight = 8, showText = true },

    settings = { hasText = true },

    color = COLOR_LOW,

    IsAvailable = function(self, ctx)
        return ctx.class == "MONK" and ctx.specIndex == 1
    end,

    Build = function(self, core, parent)
        self.frame = core:CreateBar(parent, true)
    end,

    onUpdate = true,

    Update = function(self, core)
        local bc      = core:BarConfig(self.id)
        local bar     = self.frame
        -- `UnitStagger(...) or 0` truth-tests the return value, which raises once it
        -- is secret; type() reflects the empty slot without observing anything.
        local stagger = UnitStagger("player")
        if type(stagger) == "nil" then stagger = 0 end
        local maxh    = UnitHealthMax("player")
        core:SetBarFill(bar, stagger, maxh)

        -- The threshold tint is the one thing that genuinely needs to *reason* about
        -- the value, so it is the one thing that stops working while the values are
        -- secret: the bar keeps its low-stagger colour. (Displaying is allowed,
        -- comparing is not, and 12.1 adds no secret-aware sink for a colour ramp.)
        local ok, pct = pcall(function() return maxh > 0 and stagger / maxh or 0 end)
        local col = COLOR_LOW
        if ok and pct > 0.60 then
            col = COLOR_HIGH
        elseif ok and pct > 0.30 then
            col = COLOR_MID
        end
        bar:SetStatusBarColor(col[1], col[2], col[3])

        bar.text:SetShown(bc.showText)
        core:SafeSetText(bar.text, stagger)
    end,
})
