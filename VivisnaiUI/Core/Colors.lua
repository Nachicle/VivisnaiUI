local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.Colors = {}
local Colors = VivisnaiUI.Colors

function Colors:HexToColor(colorString)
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

local CLASS_ACCENTS = {
    DEATHKNIGHT = Colors:HexToColor("#C41F3B"),
    DEMONHUNTER = Colors:HexToColor("#A330C9"),
    DRUID       = Colors:HexToColor("#FF7D0A"),
    EVOKER      = Colors:HexToColor("#33937F"),
    HUNTER      = Colors:HexToColor("#ABD473"),
    MAGE        = Colors:HexToColor("#40C7EB"),
    MONK        = Colors:HexToColor("#00FF99"),
    PALADIN     = Colors:HexToColor("#F58CBA"),
    PRIEST      = Colors:HexToColor("#E6E6E6"),
    ROGUE       = Colors:HexToColor("#FFF569"),
    SHAMAN      = Colors:HexToColor("#0070DE"),
    WARLOCK     = Colors:HexToColor("#8787ED"),
    WARRIOR     = Colors:HexToColor("#C79C6E"),
}

-- Static colors (no accent dependency)
Colors.BLACK        = { 0, 0, 0 }   -- fixed border colour for action/pet/stance/resource bars
Colors.windowBg     = Colors:HexToColor("#E6141414")
Colors.titleBg      = Colors:HexToColor("#FF242424")
Colors.tabBarBg     = Colors:HexToColor("#E60D0D0D")

Colors.controlBg         = Colors:HexToColor("#E6262626")
Colors.controlBgDark     = Colors:HexToColor("#F21A1A1F")
Colors.controlBorder     = Colors:HexToColor("#99404040")
Colors.controlBorderDark = Colors:HexToColor("#CC383840")

Colors.sliderThumbOff = Colors:HexToColor("#E6808080")

Colors.menuBg    = Colors:HexToColor("#F714141A")
Colors.tabBorder = Colors:HexToColor("#994D4D4D")

Colors.textWhite  = Colors:HexToColor("#FFFFFF")
Colors.textLight  = Colors:HexToColor("#E6E6E6")
Colors.textMedium = Colors:HexToColor("#CCCCCC")
Colors.textGray   = Colors:HexToColor("#B2B2B2")

Colors.redText = Colors:HexToColor("#FF4D4D")

Colors.btnActive   = { bg = Colors:HexToColor("#E6664D00"), border = Colors:HexToColor("#CCCC9900"), text = Colors:HexToColor("#FFCC00") }
Colors.btnInactive = { bg = Colors:HexToColor("#E6333333"), border = Colors:HexToColor("#CC666666") }

-- Accent-derived colors (recalculated by SetClassTheme)
local function ApplyAccent()
    local r, g, b = Colors.accent[1], Colors.accent[2], Colors.accent[3]

    Colors.accentDim      = { r, g, b, 0.6 }
    Colors.accentSoft     = { r, g, b, 0.4 }
    Colors.accentBorder   = { r, g, b, 0.8 }
    Colors.accentHover    = { r * 0.70, g * 0.70, b * 0.70, 0.70 }
    Colors.accentBgTitle    = { r * 0.55, g * 0.55, b * 0.55, 0.95 }
    Colors.accentBgActive   = { r * 0.35, g * 0.35, b * 0.35, 0.95 }
    Colors.accentBgBtn      = { r * 0.40, g * 0.40, b * 0.40, 0.90 }
    Colors.accentBgSelected = { r * 0.35, g * 0.35, b * 0.35, 0.60 }
    Colors.accentBgHover    = { r * 0.50, g * 0.50, b * 0.50, 0.30 }
    Colors.accentBgGap      = { r * 0.50, g * 0.50, b * 0.50, 0.10 }
    Colors.windowBorder   = { r, g, b, 1 }
    Colors.sliderFill     = { r, g, b, 0.15 }
    Colors.textAccent     = { r, g, b }
end

Colors.accent = Colors:HexToColor("#00FF98")
ApplyAccent()

function Colors:SetClassTheme(classToken)
    Colors.accent = CLASS_ACCENTS[classToken] or Colors:HexToColor("#00FF98")
    ApplyAccent()
end
