local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

local C = {}
VivisnaiUI.Colors = C

-- Accepts #RRGGBB or #AARRGGBB (WoW format)
local function HexToColor(colorString)
    colorString = colorString:gsub("^#", "")
    if #colorString >= 8 then
        local a = tonumber(colorString:sub(1, 2), 16) / 255
        local r = tonumber(colorString:sub(3, 4), 16) / 255
        local g = tonumber(colorString:sub(5, 6), 16) / 255
        local b = tonumber(colorString:sub(7, 8), 16) / 255
        return { r, g, b, a }
    else
        local r = tonumber(colorString:sub(1, 2), 16) / 255
        local g = tonumber(colorString:sub(3, 4), 16) / 255
        local b = tonumber(colorString:sub(5, 6), 16) / 255
        return { r, g, b }
    end
end
C.HexToColor = HexToColor

local CLASS_ACCENTS = {
    DEATHKNIGHT = HexToColor("#C41F3B"),
    DEMONHUNTER = HexToColor("#A330C9"),
    DRUID       = HexToColor("#FF7D0A"),
    EVOKER      = HexToColor("#33937F"),
    HUNTER      = HexToColor("#ABD473"),
    MAGE        = HexToColor("#40C7EB"),
    MONK        = HexToColor("#00FF99"),
    PALADIN     = HexToColor("#F58CBA"),
    PRIEST      = HexToColor("#E6E6E6"),
    ROGUE       = HexToColor("#FFF569"),
    SHAMAN      = HexToColor("#0070DE"),
    WARLOCK     = HexToColor("#8787ED"),
    WARRIOR     = HexToColor("#C79C6E"),
}

-- Static colors (no accent dependency)
C.BLACK        = { 0, 0, 0 }   -- fixed border colour for action/pet/stance/resource bars
C.windowBg     = HexToColor("#E6141414")
C.titleBg      = HexToColor("#FF242424")
C.tabBarBg     = HexToColor("#E60D0D0D")

C.controlBg         = HexToColor("#E6262626")
C.controlBgDark     = HexToColor("#F21A1A1F")
C.controlBorder     = HexToColor("#99404040")
C.controlBorderDark = HexToColor("#CC383840")

C.sliderThumbOff = HexToColor("#E6808080")

C.menuBg    = HexToColor("#F714141A")
C.tabBorder = HexToColor("#994D4D4D")

C.textWhite  = HexToColor("#FFFFFF")
C.textLight  = HexToColor("#E6E6E6")
C.textMedium = HexToColor("#CCCCCC")
C.textGray   = HexToColor("#B2B2B2")

C.redText = HexToColor("#FF4D4D")

C.logDebug = HexToColor("#00B5FF")
C.logInfo  = HexToColor("#1AD900")
C.logWarn  = HexToColor("#FFD900")
C.logError = HexToColor("#E3001C")

C.btnActive   = { bg = HexToColor("#E6664D00"), border = HexToColor("#CCCC9900"), text = HexToColor("#FFCC00") }
C.btnInactive = { bg = HexToColor("#E6333333"), border = HexToColor("#CC666666") }

-- Accent-derived colors (recalculated by SetClassTheme)
local function ApplyAccent()
    local r, g, b = C.accent[1], C.accent[2], C.accent[3]

    C.accentDim      = { r, g, b, 0.6 }
    C.accentSoft     = { r, g, b, 0.4 }
    C.accentBorder   = { r, g, b, 0.8 }
    C.accentHover    = { r * 0.70, g * 0.70, b * 0.70, 0.70 }
    C.accentBgTitle    = { r * 0.55, g * 0.55, b * 0.55, 0.95 }
    C.accentBgActive   = { r * 0.35, g * 0.35, b * 0.35, 0.95 }
    C.accentBgBtn      = { r * 0.40, g * 0.40, b * 0.40, 0.90 }
    C.accentBgSelected = { r * 0.35, g * 0.35, b * 0.35, 0.60 }
    C.accentBgHover    = { r * 0.50, g * 0.50, b * 0.50, 0.30 }
    C.accentBgGap      = { r * 0.50, g * 0.50, b * 0.50, 0.10 }
    C.windowBorder   = { r, g, b, 1 }
    C.sliderFill     = { r, g, b, 0.15 }
    C.textAccent     = { r, g, b }
end

C.accent = HexToColor("#00FF98")
ApplyAccent()

function C:SetClassTheme(classToken)
    C.accent = CLASS_ACCENTS[classToken] or HexToColor("#00FF98")
    ApplyAccent()
end
