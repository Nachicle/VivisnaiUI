local ADDON_NAME = "VivisnaiUI"
_G[ADDON_NAME] = _G[ADDON_NAME] or {}
local VivisnaiUI = _G[ADDON_NAME]

local locales = {}
local defaultLocale = "enUS"

-- Merge into the existing locale table (preserving its identity) so subaddons
-- that register translations after InitLocale has built L are still picked up
-- (L closes over the locale table references captured in InitLocale).
function VivisnaiUI:RegisterLocale(locale, translations)
    if locales[locale] then
        for key, value in pairs(translations) do
            locales[locale][key] = value
        end
    else
        locales[locale] = translations
    end
end

-- Build L after all locale files have loaded
function VivisnaiUI:InitLocale()
    local gameLocale = GetLocale()
    local active = locales[gameLocale]
    local fallback = locales[defaultLocale] or {}

    local L = setmetatable({}, {
        __index = function(_, key)
            if active and active[key] then
                return active[key]
            end
            if fallback[key] then
                return fallback[key]
            end
            return key
        end,
    })

    self.L = L
end
