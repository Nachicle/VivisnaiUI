-- VivisnaiUI_ActionBars: Pet bar configuration panel
-- Registers a "Pet Bar" tab inside the base VivisnaiUI settings window.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

local contentFrame
local root
local Render

local function cfg() return VivisnaiUI:GetProfile().petBar end

local function Apply()
    local pb = VivisnaiUI.PetBar
    if pb and pb.bar then pb:Refresh() end
end

-- Dropdown over enum VALUES shown with localized LABELS (mirrors the Action Bars
-- panel: CreateDropdown shows the option strings, so map label<->value).
local function EnumDropdown(parent, label, values, labels, current, onSet)
    local curLabel = labels[1]
    for i, v in ipairs(values) do
        if v == current then curLabel = labels[i] end
    end
    return Widgets:CreateDropdown(parent, label, labels, curLabel, function(chosen)
        for i, lbl in ipairs(labels) do
            if lbl == chosen then onSet(values[i]); return end
        end
    end)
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
    local D = VivisnaiUI.PetBar.DEFAULTS
    root:ClearElements()

    local enRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(enRow, L["enabled"])
    Widgets:CreateToggleSwitch(enRow, c.enabled, function(on) c.enabled = on; Apply() end)

    Widgets:CreateLabel(root, L["pet_autocast_hint"])

    -- ============================ Layout ===========================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["section_layout"], 12, Colors.textAccent)

    -- Orientation: switching resets growth to that orientation's default and
    -- re-renders so the growth dropdown + contextual labels update.
    local orientation = c.orientation or D.orientation
    EnumDropdown(root, L["orientation"],
        { "HORIZONTAL", "VERTICAL" },
        { L["horizontal"], L["vertical"] },
        orientation,
        function(val)
            c.orientation = val
            c.growth = (val == "VERTICAL") and "DOWN" or "RIGHT"
            Apply()
            Render()
        end)

    local vertical = (orientation == "VERTICAL")
    local gValues  = vertical and { "DOWN", "UP" }          or { "RIGHT", "LEFT" }
    local gLabels  = vertical and { L["down"], L["up"] }    or { L["right"], L["left"] }
    local growth = c.growth or D.growth
    local growthValid = false
    for _, v in ipairs(gValues) do if v == growth then growthValid = true end end
    if not growthValid then growth = gValues[1] end
    EnumDropdown(root, L["growth_direction"], gValues, gLabels, growth, function(val)
        c.growth = val; Apply()
    end)

    Widgets:CreateLabel(root, vertical and L["buttons_per_column"] or L["buttons_per_row"])
    Widgets:CreateSlider(root, 1, 10, c.columns or D.columns, function(v) c.columns = v; Apply() end, 320)

    EnumDropdown(root,
        vertical and L["last_column_alignment"] or L["last_row_alignment"],
        { "LEFT", "CENTER", "RIGHT" },
        vertical and { L["top"], L["center"], L["bottom"] } or { L["left"], L["center"], L["right"] },
        c.alignment or D.alignment,
        function(val) c.alignment = val; Apply() end)

    -- ============================= Size ============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["section_size"], 12, Colors.textAccent)

    Widgets:CreateLabel(root, L["button_width"])
    Widgets:CreateSlider(root, 16, 64, c.buttonSize, function(v) c.buttonSize = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["button_height"])
    Widgets:CreateSlider(root, 16, 64, c.buttonHeight or c.buttonSize, function(v) c.buttonHeight = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["spacing"])
    Widgets:CreateSlider(root, 0, 16, c.spacing, function(v) c.spacing = v; Apply() end, 320)

    -- Opacity applies straight to the bar frame (no rebuild) so it stays live in combat.
    local AB = VivisnaiUI.ActionBars
    Widgets:CreateLabel(root, L["opacity"])
    Widgets:CreateSlider(root, AB.OPACITY_MIN, AB.OPACITY_MAX, c.opacity or D.opacity,
        function(v)
            c.opacity = v
            VivisnaiUI.PetBar:ApplyOpacity()
        end, 320)

    SyncContentHeight()
    C_Timer.After(0, SyncContentHeight)
end

Settings:RegisterModulePanel({
    id     = "petbar",
    name   = VivisnaiUI.L["pet_bar"],
    render = Render,
})
