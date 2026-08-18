-- VivisnaiUI_ResourceBars: Ebon Might (Augmentation Evoker)
-- Tracks the Ebon Might self-buff duration. 395296 is the buff/aura on the Evoker
-- (the +20% damage one); 395152 is the ability that applies it. We try the aura
-- first, then the ability ID as a fallback. Verify in-game (buff active) via:
--   /run print(C_UnitAuras.GetPlayerAuraBySpellID(395296))

local VivisnaiUI = _G["VivisnaiUI"]
local RB = VivisnaiUI.ResourceBars
local Colors = VivisnaiUI.Colors

local EBON_MIGHT_IDS   = { 395296, 395152 }
local EBON_MIGHT_COLOR = Colors:HexToColor("#C7A14A") -- bronze (Augmentation)
-- Reference "full" duration: 100% = this many seconds, so a fresh cast only
-- partially fills it and extending Ebon Might fills it toward the cap (instead of
-- snapping to full on every refresh). Tweak to your real max duration.
local MAX_DURATION = 20

RB:RegisterBar({
    id    = "ebonMight",
    order = 40,
    label = "ebon_might",

    locale = {
        enUS = { ["ebon_might"] = "Ebon Might" },
        esES = { ["ebon_might"] = "Poderío de ébano" },
    },

    -- `weight` is this bar's share of the stack height, relative to the other bars.
    defaults = { show = true, weight = 8, showText = true },

    settings = { hasText = true },

    color = EBON_MIGHT_COLOR,

    IsAvailable = function(self, ctx)
        return ctx.class == "EVOKER" and ctx.specIndex == 3
    end,

    Build = function(self, core, parent)
        self.frame = core:CreateBar(parent, true)
    end,

    events   = { "UNIT_AURA" },
    onUpdate = true, -- smooth countdown

    Update = function(self, core)
        local bc  = core:BarConfig(self.id)
        local bar = self.frame
        bar:SetStatusBarColor(EBON_MIGHT_COLOR[1], EBON_MIGHT_COLOR[2], EBON_MIGHT_COLOR[3])
        core:TintBackground(bar, EBON_MIGHT_COLOR[1], EBON_MIGHT_COLOR[2], EBON_MIGHT_COLOR[3])
        bar.text:SetShown(bc.showText)

        -- 12.1 pulled Ebon Might (and the rest of the Augmentation/healer kit) OFF
        -- the "never secret" list, and an AuraData struct is now ALWAYS fully secret
        -- while auras are secret -- combat, encounters, M+, PvP. So `if aura then`
        -- and `if not aura then` are truthiness tests on a secret and RAISE; that is
        -- the crash this guards. Access by spellID itself still works (only the
        -- index/slot/instanceID lookups were made to error outright), and type()
        -- reflects the slot without observing what's in it.
        local aura
        if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            for _, id in ipairs(EBON_MIGHT_IDS) do
                local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
                if ok and type(a) ~= "nil" then aura = a; break end
            end
        end
        if type(aura) == "nil" then
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            bar.text:SetText("")
            return
        end
        -- Out of combat the fields are plain and the countdown runs normally. Once
        -- they are secret the subtraction raises (arithmetic on a secret is not
        -- allowed -- only displaying is), so the bar falls back to a plain "active"
        -- fill with no number. 12.1 adds no way around this for a StatusBar: the
        -- only sanctioned countdown display is AuraButton:SetDurationText inside an
        -- AuraContainer, which cannot drive a bar's fill.
        local ok = pcall(function()
            local remaining = aura.expirationTime - GetTime()
            bar:SetMinMaxValues(0, MAX_DURATION)
            bar:SetValue(remaining)
            bar.text:SetText(string.format("%.0f", remaining))
        end)
        if not ok then
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(1)
            bar.text:SetText("")
        end
    end,
})
