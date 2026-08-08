local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

local FONTS_BASE_PATH = "Interface\\AddOns\\VivisnaiUI\\Assets\\Fonts\\"
local LOAD_FONTS_RETRY_DELAY = 1

VivisnaiUI.Fonts = {}
local Fonts = VivisnaiUI.Fonts

local FontFiles = {
    Regular  = FONTS_BASE_PATH .. "InterRegular.ttf",
    SemiBold = FONTS_BASE_PATH .. "InterSemiBold.ttf",
}
local fontsLoaded = false

local testFontString
local function GetTestFontString()
    if testFontString then
        return testFontString
    end

    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetPoint("CENTER")
    holder:SetSize(1, 1)
    holder:SetAlpha(0)
    holder:Show()

    testFontString = holder:CreateFontString(nil, "OVERLAY")
    testFontString:SetAllPoints(holder)
    testFontString:SetFont(STANDARD_TEXT_FONT, 12)
    testFontString:SetText(".")

    return testFontString
end

local function VerifyFonts()
    local fontString = GetTestFontString()
    local allFontsLoaded = true

    for _, path in pairs(FontFiles) do
        local loaded = fontString:SetFont(path, 12, "OUTLINE")
        allFontsLoaded = allFontsLoaded and loaded
    end

    return allFontsLoaded
end

local function LoadFonts()
    fontsLoaded = VerifyFonts()

    if not fontsLoaded then
        C_Timer.After(LOAD_FONTS_RETRY_DELAY, LoadFonts)
        return
    end

    VivisnaiUI:FireReload()
end

local function ResolveFontPath(fontKey)
    if fontsLoaded then
        return FontFiles[fontKey]
    end
    return STANDARD_TEXT_FONT
end

function Fonts:Regular()
    return ResolveFontPath("Regular")
end

function Fonts:Bold()
    return ResolveFontPath("SemiBold")
end

local fontLoadEventsFrame = CreateFrame("Frame")
fontLoadEventsFrame:RegisterEvent("ADDON_LOADED")
fontLoadEventsFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
fontLoadEventsFrame:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" then
        if addonName ~= ADDON_NAME then
            return
        end
    else
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    end
    LoadFonts()
end)
