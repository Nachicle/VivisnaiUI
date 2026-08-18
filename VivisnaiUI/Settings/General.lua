-- VivisnaiUI Settings: General tab

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

function Settings:CreateGeneralPanel(parent)
    local L = VivisnaiUI.L
    local panel = self:CreatePanel(parent, "general")

    local root = Widgets:CreateVLayout(panel, 8)

    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["theme"], 12, Colors.textAccent)

    local classColorRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(classColorRow, L["use_class_color"])
    Widgets:CreateToggleSwitch(classColorRow, VivisnaiUI:GetProfile().theme.useClassColor, function(on)
        VivisnaiUI:GetProfile().theme.useClassColor = on
        local _, classToken = UnitClass("player")
        VivisnaiUI.Colors:SetClassTheme(on and classToken or nil)
    end)

    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["editmode_title"], 12, Colors.textAccent)
    Widgets:CreateButton(root, L["editmode_open"], function()
        -- Close the settings window so the overlay isn't hidden behind it.
        if VivisnaiUI.Settings.window then VivisnaiUI.Settings.window:Hide() end
        VivisnaiUI.EditMode:Enable()
    end, 160, 24)
end
