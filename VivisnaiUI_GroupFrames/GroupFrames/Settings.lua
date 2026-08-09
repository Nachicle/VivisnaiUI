-- VivisnaiUI_GroupFrames: configuration panel
-- Registers a "Group Frames" tab inside the base VivisnaiUI settings window.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

local contentFrame -- scroll content frame
local root         -- VLayout that holds the controls
local Render       -- forward declaration

local function cfg() return VivisnaiUI:GetProfile().groupFrames end

local function Apply()
    local gf = VivisnaiUI.GroupFrames
    if gf and gf.header then gf:Refresh() end
end

local function SyncContentHeight()
    if contentFrame and root then
        contentFrame:SetHeight(math.max(root:GetHeight(), 1))
    end
end

-- Small color swatch that opens Blizzard's ColorPickerFrame (same as UnitFrames).
local function CreateColorSwatch(parent, r, g, b, onChanged)
    local swatch = CreateFrame("Button", nil, parent, "BackdropTemplate")
    swatch:SetSize(20, 20)
    swatch:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    swatch._r, swatch._g, swatch._b = r, g, b
    local function ApplyVisual()
        swatch:SetBackdropColor(swatch._r, swatch._g, swatch._b, 1)
        swatch:SetBackdropBorderColor(0, 0, 0, 1)
    end
    function swatch:SetColor(nr, ng, nb)
        self._r, self._g, self._b = nr, ng, nb
        ApplyVisual()
    end
    ApplyVisual()
    swatch:SetScript("OnClick", function()
        local origR, origG, origB = swatch._r, swatch._g, swatch._b
        local function update()
            local nr, ng, nb = ColorPickerFrame:GetColorRGB()
            swatch:SetColor(nr, ng, nb)
            if onChanged then onChanged(nr, ng, nb) end
        end
        ColorPickerFrame:SetupColorPickerAndShow({
            r = origR, g = origG, b = origB,
            hasOpacity = false,
            swatchFunc = update,
            cancelFunc = function()
                swatch:SetColor(origR, origG, origB)
                if onChanged then onChanged(origR, origG, origB) end
            end,
        })
    end)
    swatch:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(Colors.accentBorder)) end)
    swatch:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0, 0, 0, 1) end)
    Widgets._AutoRegister(swatch, parent)
    return swatch
end

-- Localized "text format" dropdown (Value / Percent / Both / None).
local function TextFormatDropdown(L, current, onPick)
    local labels = { VALUE = L["Value"], PERCENT = L["Percent"], BOTH = L["Both"], NONE = L["None"] }
    local list, labelToToken = {}, {}
    for _, t in ipairs({ "VALUE", "PERCENT", "BOTH", "NONE" }) do
        list[#list + 1] = labels[t]
        labelToToken[labels[t]] = t
    end
    Widgets:CreateDropdown(root, L["Text format"], list, labels[current] or labels.PERCENT, function(label)
        onPick(labelToToken[label] or "PERCENT")
    end)
end

Render = function(mountRoot, panel)
    root = mountRoot or root
    if panel then contentFrame = panel.content end
    if not root then return end
    local L = VivisnaiUI.L
    local c = cfg()
    root:ClearElements()

    -- Style
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Group Frames"], 12, Colors.textAccent)

    local gf = VivisnaiUI.GroupFrames
    local tmRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(tmRow, L["Test mode"])
    Widgets:CreateToggleSwitch(tmRow, gf and gf.testMode == true, function(on)
        if gf then gf.testMode = on; gf:RefreshTest() end
        -- Also preview the player's role icon on the unit frame, if that module is on.
        if VivisnaiUI.UnitFrames then VivisnaiUI.UnitFrames:UpdateUnit("player") end
    end)
    Widgets:CreateLabel(root, L["test_mode_hint"])

    Widgets:CreateLabel(root, L["Width"])
    Widgets:CreateSlider(root, 40, 200, c.width, function(v) c.width = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Health height"])
    Widgets:CreateSlider(root, 10, 60, c.healthHeight, function(v) c.healthHeight = v; Apply() end, 320)

    local pwRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(pwRow, L["Show power bar"])
    Widgets:CreateToggleSwitch(pwRow, c.showPower == true, function(on) c.showPower = on; Apply() end)

    Widgets:CreateLabel(root, L["Power height"])
    Widgets:CreateSlider(root, 2, 20, c.powerHeight, function(v) c.powerHeight = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Spacing"])
    Widgets:CreateSlider(root, 0, 12, c.spacing, function(v) c.spacing = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Font size"])
    Widgets:CreateSlider(root, 6, 22, c.fontSize, function(v) c.fontSize = v; Apply() end, 320)

    local chRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(chRow, L["Color health by class"])
    Widgets:CreateToggleSwitch(chRow, c.classColorHealth, function(on) c.classColorHealth = on; Apply() end)

    TextFormatDropdown(L, c.healthTextFormat, function(t) c.healthTextFormat = t; Apply() end)

    local riRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(riRow, L["Show role icon"])
    Widgets:CreateToggleSwitch(riRow, c.showRoleIcon ~= false, function(on) c.showRoleIcon = on; Apply() end)

    Widgets:CreateLabel(root, L["Role icon size"])
    Widgets:CreateSlider(root, 6, 24, c.roleIconSize, function(v) c.roleIconSize = v; Apply() end, 320)

    local liRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(liRow, L["Show leader icon"])
    Widgets:CreateToggleSwitch(liRow, c.showLeaderIcon ~= false, function(on) c.showLeaderIcon = on; Apply() end)

    Widgets:CreateLabel(root, L["Leader icon size"])
    Widgets:CreateSlider(root, 6, 24, c.leaderIconSize, function(v) c.leaderIconSize = v; Apply() end, 320)

    local forRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(forRow, L["Fade out of range"])
    Widgets:CreateToggleSwitch(forRow, c.fadeOutOfRange ~= false, function(on) c.fadeOutOfRange = on; Apply() end)
    Widgets:CreateLabel(root, L["fade_out_of_range_hint"])

    -- Stored 0-1 but presented as a percent (the slider only steps in integers).
    Widgets:CreateLabel(root, L["Out of range opacity"])
    Widgets:CreateSlider(root, 10, 100, math.floor((c.rangeAlpha or 0.45) * 100 + 0.5),
        function(v) c.rangeAlpha = v / 100; Apply() end, 320)

    -- Layout
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Orientation"], 12, Colors.textAccent)

    local orientLabels = { VERTICAL = L["Vertical"], HORIZONTAL = L["Horizontal"] }
    local oList, oToToken = {}, {}
    for _, t in ipairs({ "VERTICAL", "HORIZONTAL" }) do
        oList[#oList + 1] = orientLabels[t]
        oToToken[orientLabels[t]] = t
    end
    Widgets:CreateDropdown(root, L["Orientation"], oList, orientLabels[c.orientation or "VERTICAL"], function(label)
        c.orientation = oToToken[label] or "VERTICAL"; Apply()
    end)

    Widgets:CreateLabel(root, L["Units per column"])
    Widgets:CreateSlider(root, 1, 40, c.unitsPerColumn, function(v) c.unitsPerColumn = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Max columns"])
    Widgets:CreateSlider(root, 1, 8, c.maxColumns, function(v) c.maxColumns = v; Apply() end, 320)

    local spRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(spRow, L["Show player"])
    Widgets:CreateToggleSwitch(spRow, c.showPlayer ~= false, function(on) c.showPlayer = on; Apply() end)

    local soRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(soRow, L["Show when solo"])
    Widgets:CreateToggleSwitch(soRow, c.showSolo == true, function(on) c.showSolo = on; Apply() end)

    local srRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(srRow, L["Sort by role"])
    Widgets:CreateToggleSwitch(srRow, c.sortByRole ~= false, function(on) c.sortByRole = on; Apply() end)
    Widgets:CreateLabel(root, L["sort_by_role_hint"])

    local hbRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(hbRow, L["Hide Blizzard frames"])
    Widgets:CreateToggleSwitch(hbRow, c.hideBlizzard ~= false, function(on)
        c.hideBlizzard = on
        -- Enabling hides them now; disabling only restores after a /reload.
        if on then
            local gf = VivisnaiUI.GroupFrames
            if gf then gf:HideBlizzardFrames() end
        end
    end)
    Widgets:CreateLabel(root, L["hide_blizzard_group_hint"])

    -- Border
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Border"], 12, Colors.textAccent)

    Widgets:CreateLabel(root, L["Border thickness"])
    Widgets:CreateSlider(root, 0, 6, c.borderSize, function(v) c.borderSize = v; Apply() end, 320)

    local borderModeLabels = {
        BLACK = L["Black"], CLASS = L["Class color"], SPEC = L["Spec color"], CUSTOM = L["Custom"],
    }
    local labelList, labelToMode = {}, {}
    for _, m in ipairs({ "BLACK", "CLASS", "SPEC", "CUSTOM" }) do
        labelList[#labelList + 1] = borderModeLabels[m]
        labelToMode[borderModeLabels[m]] = m
    end
    local curMode = c.borderColorMode or "CLASS"
    Widgets:CreateDropdown(root, L["Border color"], labelList, borderModeLabels[curMode], function(label)
        c.borderColorMode = labelToMode[label] or "CLASS"
        Apply()
        Render()
    end)

    if curMode == "CUSTOM" then
        local cc = c.borderColorCustom or { 1, 1, 1 }
        local row = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(row, L["Custom color"])
        CreateColorSwatch(row, cc[1], cc[2], cc[3], function(nr, ng, nb)
            c.borderColorCustom = { nr, ng, nb }
            Apply()
        end)
    elseif curMode == "SPEC" then
        Widgets:CreateLabel(root, L["spec_color_hint"])
    end

    -- Position
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Position X"])
    Widgets:CreateSlider(root, -800, 800, c.x, function(v) c.x = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Position Y"])
    Widgets:CreateSlider(root, -800, 800, c.y, function(v) c.y = v; Apply() end, 320)

    SyncContentHeight()
    C_Timer.After(0, SyncContentHeight)
end

Settings:RegisterModulePanel({
    id     = "groupframes",
    name   = VivisnaiUI.L["Group Frames"],
    render = Render,
})
