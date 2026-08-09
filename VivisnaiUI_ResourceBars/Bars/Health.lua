-- VivisnaiUI_ResourceBars: Health bar
-- Always available. Optionally tinted with the player's class colour.

local VivisnaiUI = _G["VivisnaiUI"]
local RB = VivisnaiUI.ResourceBars
local Colors = VivisnaiUI.Colors

local DEFAULT_COLOR = Colors:HexToColor("#33B340")

RB:RegisterBar({
    id    = "health",
    order = 10,
    label = "health",

    locale = {
        enUS = {
            ["health"]                  = "Health",
            ["health_uses_class_color"] = "Health uses class color",
        },
        esES = {
            ["health"]                  = "Vida",
            ["health_uses_class_color"] = "La vida usa el color de clase",
        },
    },

    defaults = {
        -- Off by default: the player unit frame already carries the health bar, so
        -- the stack would show it twice. Switch on for a bar-only setup.
        show       = false,
        height     = 20,
        showText   = true,
        textFormat = "VALUE", -- VALUE | PERCENT | BOTH
        classColor = true,
    },

    settings = { heightMin = 6, heightMax = 40, hasText = true, hasTextFormat = true },

    IsAvailable = function() return true end,

    Build = function(self, core, parent)
        self.frame = core:CreateBar(parent, true)
    end,

    events = { "UNIT_HEALTH", "UNIT_MAXHEALTH" },

    Update = function(self, core)
        local bc  = core:BarConfig(self.id)
        local bar = self.frame
        local h, hmax = UnitHealth("player"), UnitHealthMax("player")
        core:SetBarFill(bar, h, hmax)

        local r, g, b = DEFAULT_COLOR[1], DEFAULT_COLOR[2], DEFAULT_COLOR[3]
        if bc.classColor then
            local cc = RAID_CLASS_COLORS[core.playerClass]
            if cc then r, g, b = cc.r, cc.g, cc.b end
        end
        bar:SetStatusBarColor(r, g, b)
        core:TintBackground(bar, r, g, b)

        bar.text:SetShown(bc.showText)
        local havePct, pct = core:GetPercent(UnitHealthPercent, "player", true, core:GetPctCurve())
        core:SetBarText(bar.text, h, havePct, pct, bc.textFormat)
    end,

    RenderExtraSettings = function(self, core, ctx)
        local row = ctx.Widgets:CreateHLayout(ctx.root, 10)
        ctx.Widgets:CreateLabel(row, ctx.L["health_uses_class_color"])
        ctx.Widgets:CreateToggleSwitch(row, ctx.c.classColor, function(on)
            ctx.c.classColor = on
            ctx.Apply()
        end)
    end,
})
