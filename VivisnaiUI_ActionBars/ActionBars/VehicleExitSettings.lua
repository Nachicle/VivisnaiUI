-- VivisnaiUI_ActionBars: Vehicle Exit configuration panel
-- Registers a "Vehicle Exit" tab inside the base VivisnaiUI settings window.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets  = VivisnaiUI.Widgets
local Colors   = VivisnaiUI.Colors

local contentFrame, root, Render

local function cfg() return VivisnaiUI:GetProfile().vehicleExit end

local function Apply()
    local ve = VivisnaiUI.VehicleExit
    if ve then ve:Apply() end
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

    Widgets:CreateLabel(root, L["vehicleexit_hint"])

    local enRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(enRow, L["enabled"])
    Widgets:CreateToggleSwitch(enRow, c.enabled ~= false, function(on) c.enabled = on; Apply() end)

    local testRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(testRow, L["test_mode"])
    Widgets:CreateToggleSwitch(testRow, VivisnaiUI.VehicleExit and VivisnaiUI.VehicleExit.testMode or false, function(on)
        if VivisnaiUI.VehicleExit then VivisnaiUI.VehicleExit:SetTest(on) end
    end)

    Widgets:CreateLabel(root, L["size"])
    Widgets:CreateSlider(root, 24, 80, c.size or 40, function(v) c.size = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["scale"])
    Widgets:CreateSlider(root, 50, 200, math.floor((c.scale or 1) * 100 + 0.5), function(v)
        c.scale = v / 100; Apply()
    end, 320)

    SyncContentHeight()
    C_Timer.After(0, SyncContentHeight)
end

Settings:RegisterModulePanel({
    id     = "vehicleexit",
    name   = VivisnaiUI.L["vehicle_exit"],
    render = Render,
})
