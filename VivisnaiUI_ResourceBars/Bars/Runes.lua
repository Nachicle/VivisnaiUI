-- VivisnaiUI_ResourceBars: Runes (Death Knight)
-- Six pips, each filled by its individual recharge progress. The most-recharged
-- runes are shown first so the row fills left-to-right. Coloured by the active
-- spec (blood red / frost cyan / unholy green).

local VivisnaiUI = _G["VivisnaiUI"]
local RB = VivisnaiUI.ResourceBars
local Colors = VivisnaiUI.Colors

-- Keyed by spec ID (globally unique, unlike the per-class spec index).
local SPEC_COLOR = {
    [250] = Colors:HexToColor("#C4283C"), -- Blood: crimson (matches the DK class accent)
    [251] = Colors:HexToColor("#73C8E6"), -- Frost: icy cyan
    [252] = Colors:HexToColor("#6FD44F"), -- Unholy: necrotic green
}
-- Used before the spec is known (fresh login, no specialization selected yet).
local RUNE_COLOR = Colors:HexToColor("#73A6E6")
local NUM_RUNES  = 6

RB:RegisterBar({
    id    = "runes",
    order = 30,
    label = "runes",

    locale = {
        enUS = { ["runes"] = "Runes" },
        esES = { ["runes"] = "Runas" },
    },

    -- `weight` is this bar's share of the stack height, relative to the other bars.
    defaults = { show = true, weight = 9, pipSpacing = 2 },

    settings = { hasText = false, hasPips = true },

    -- Re-run on every structural refresh (PLAYER_SPECIALIZATION_CHANGED included),
    -- so the pip colour follows a spec swap without any extra event of our own.
    IsAvailable = function(self, ctx)
        if ctx.class ~= "DEATHKNIGHT" then return false end
        self.color = SPEC_COLOR[ctx.specID] or RUNE_COLOR
        return true
    end,

    Build = function(self, core, parent)
        self.frame = CreateFrame("Frame", nil, parent)
        self.pips  = {}
        for i = 1, NUM_RUNES do
            self.pips[i] = core:CreatePip(self.frame)
        end
    end,

    LayoutInner = function(self, core, width, height)
        core:LayoutPipRow(self, self.pips, NUM_RUNES, width, height)
    end,

    events   = { "RUNE_POWER_UPDATE" },
    onUpdate = true, -- smooth recharge fill

    Update = function(self, core)
        local fills = {}
        for i = 1, NUM_RUNES do
            local start, dur, ready = GetRuneCooldown(i)
            local fill = 0
            if ready then
                fill = 1
            elseif start and dur and dur > 0 then
                fill = (GetTime() - start) / dur
                if fill > 1 then fill = 1 end
            end
            fills[i] = fill
        end
        table.sort(fills, function(a, b) return a > b end)

        local col = self.color or RUNE_COLOR
        for i = 1, NUM_RUNES do
            local pip = self.pips[i]
            local fill = fills[i] or 0
            pip:SetValue(fill)
            if fill >= 1 then
                pip:SetStatusBarColor(col[1], col[2], col[3])
            else
                pip:SetStatusBarColor(col[1] * 0.5, col[2] * 0.5, col[3] * 0.5)
            end
        end
    end,
})
