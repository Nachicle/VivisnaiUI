-- VivisnaiUI_ActionBars: Extra Buttons configuration panel
-- Registers an "Extra Button" tab inside the base VivisnaiUI settings window.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets  = VivisnaiUI.Widgets
local Colors   = VivisnaiUI.Colors

local contentFrame, root, Render

local function cfg() return VivisnaiUI:GetProfile().extraButtons end

local function Apply()
    local eb = VivisnaiUI.ExtraButtons
    if eb then eb:Apply() end
end

local function SyncContentHeight()
    if contentFrame and root then
        contentFrame:SetHeight(math.max(root:GetHeight(), 1))
    end
end

Render = function(mountRoot, panel)
    root = mountRoot or root
    if panel then contentFrame = panel.content end
    if not root then return end
    local L = VivisnaiUI.L
    local c = cfg()
    root:ClearElements()

    Widgets:CreateLabel(root, L["extrabuttons_hint"])

    local enRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(enRow, L["enabled"])
    Widgets:CreateToggleSwitch(enRow, c.enabled, function(on) c.enabled = on; Apply() end)

    local testRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(testRow, L["test_mode"])
    Widgets:CreateToggleSwitch(testRow, VivisnaiUI.ExtraButtons and VivisnaiUI.ExtraButtons.testMode or false, function(on)
        if VivisnaiUI.ExtraButtons then VivisnaiUI.ExtraButtons:SetTest(on) end
    end)
    Widgets:CreateLabel(root, L["extrabuttons_test_hint"])

    Widgets:CreateLabel(root, L["scale"])
    Widgets:CreateSlider(root, 50, 200, math.floor((c.scale or 1) * 100 + 0.5), function(v)
        c.scale = v / 100; Apply()
    end, 320)

    SyncContentHeight()
    C_Timer.After(0, SyncContentHeight)
end

Settings:RegisterModulePanel({
    id     = "extrabuttons",
    name   = VivisnaiUI.L["extra_button"],
    render = Render,
})
