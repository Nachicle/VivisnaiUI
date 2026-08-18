-- VivisnaiUI_ResourceBars: Absorb shield (any class/spec)
-- Tracks the player's TOTAL damage absorb via UnitGetTotalAbsorbs -- the only
-- absorb value WoW exposes (there is no per-aura or per-school breakdown, and a
-- single aura's amount isn't readable in combat in Midnight). So this is honestly
-- a "total absorb" bar: it lights up for Ignore Pain, Blood Shield, Ice Barrier,
-- Power Word: Shield from a healer, etc. -- whatever absorb you currently have.
--
-- The amount is a Midnight secret in combat: it only ever goes to SetValue /
-- SafeSetText, never observed. The reference max is the cached (out-of-combat,
-- plain) max health times a fraction, so we never do arithmetic on a secret.

local VivisnaiUI = _G["VivisnaiUI"]
local RB = VivisnaiUI.ResourceBars
local Colors = VivisnaiUI.Colors

local ABSORB_COLOR = Colors:HexToColor("#8FB8E0") -- light steel blue (shield)
-- Reference max: many shields cap around 20-30% of max health, so a typical absorb
-- reads as a partial-to-full fill and a big one clamps to full. Tweak to taste.
local MAX_HEALTH_FRACTION = 0.30

RB:RegisterBar({
    id    = "absorb",
    order = 40,
    label = "absorb",

    locale = {
        enUS = { ["absorb"] = "Absorb" },
        esES = { ["absorb"] = "Absorción" },
    },

    -- Off by default: it's a niche bar (only meaningful for classes that carry a
    -- shield most of the time) and it duplicates what the health bar already hints at.
    -- `weight` is this bar's share of the stack height, relative to the other bars.
    defaults = { show = false, weight = 8, showText = true },

    settings = { hasText = true },

    color = ABSORB_COLOR,

    IsAvailable = function(self, ctx)
        return true -- any class can have an absorb shield
    end,

    Build = function(self, core, parent)
        self.frame = core:CreateBar(parent, true)
    end,

    events   = { "UNIT_ABSORB_AMOUNT_CHANGED", "PLAYER_REGEN_ENABLED" },

    Update = function(self, core)
        local bc  = core:BarConfig(self.id)
        local bar = self.frame
        bar:SetStatusBarColor(ABSORB_COLOR[1], ABSORB_COLOR[2], ABSORB_COLOR[3])
        core:TintBackground(bar, ABSORB_COLOR[1], ABSORB_COLOR[2], ABSORB_COLOR[3])
        bar.text:SetShown(bc.showText)

        -- Reference max from the cached (plain, out-of-combat) max health, so we
        -- never do arithmetic on a possibly-secret in-combat value. The absorb
        -- amount itself may be secret -- it only goes to SetValue / SafeSetText.
        bar:SetMinMaxValues(0, core:GetMaxHealthRef() * MAX_HEALTH_FRACTION)
        -- `... or 0` truth-tested the RESULT, not just the function: the moment
        -- UnitGetTotalAbsorbs returns a secret (it is a combat API, and 12.1 widened
        -- when combat data is secret) that test raises and the bar freezes. Guard the
        -- function's existence separately, then fill the empty slot with type().
        local amount
        if UnitGetTotalAbsorbs then amount = UnitGetTotalAbsorbs("player") end
        if type(amount) == "nil" then amount = 0 end
        pcall(bar.SetValue, bar, amount)
        core:SafeSetText(bar.text, amount)
    end,
})
