local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.Colors = {}
local Colors = VivisnaiUI.Colors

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

Colors.black        = HexToColor("#000000")
Colors.White = HexToColor("#FFFFFF")
Colors.gray       = HexToColor("#808080")
Colors.accent = HexToColor("#fb002a")

Colors.background = HexToColor("#E6141414")
Colors.border     = HexToColor("#99404040")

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
    Colors.windowBorder   = { r, g, b, 1 }
    Colors.sliderFill     = { r, g, b, 0.15 }
    Colors.textAccent     = { r, g, b }
end

function Colors:HexToColor(colorString)
    return HexToColor(colorString)
end

function Colors:SetClassTheme(classToken)
    Colors.accent = CLASS_ACCENTS[classToken] or HexToColor("#fb002a")
    ApplyAccent()
end

ApplyAccent()