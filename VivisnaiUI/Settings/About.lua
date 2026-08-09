local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

-- Built into a VLayout root so the same content works both as the settings tab
-- and as the floating window opened from Edit Mode's "About" button.
local function Render(root, panel)
    local L = VivisnaiUI.L
    root:ClearElements()

    local a = Colors.accent
    local accentHex = string.format("|cff%02x%02x%02x", a[1] * 255, a[2] * 255, a[3] * 255)

    -- Title: "Vivisnai" (accent) + "UI" (white), version next to it.
    Widgets:CreateLabel(root, accentHex .. "Vivisnai|r|cffffffffUI|r", 30)
    Widgets:CreateLabel(root, VivisnaiUI.VERSION or "?", 12, { 0.55, 0.55, 0.55 })
    Widgets:CreateVSpacer(root, 8)

    Widgets:CreateLabel(root, L["about_why_vivisnaiui"], 14, Colors.textAccent)
    Widgets:CreateSectionLine(root)
    Widgets:CreateParagraph(root, L["about_because"], 400, 13)

    Widgets:CreateVSpacer(root, 6)

    Widgets:CreateLabel(root, L["about_contribute"], 14, Colors.textAccent)
    Widgets:CreateSectionLine(root)
    local contributeText = L["about_contribute_desc_before"]
        .. accentHex .. "Vivisnai-DunModr" .. "|r" .. L["about_contribute_desc_after"]
    Widgets:CreateParagraph(root, contributeText, 400, 13)

    if panel then panel:Sync() end
end

function Settings:CreateAboutPanel(parent)
    local panel = self:CreatePanel(parent, "about")
    self:MountPanel(panel, Render)
end

-- Reusable floating panel for Edit Mode's "About" button (no duplicate tab).
-- nameKey is resolved lazily since the locale isn't built yet at load time.
Settings.modulePanels["about"] = { nameKey = "about_tab_name", render = Render }
