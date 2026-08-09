-- VivisnaiUI Widget: SectionLine
-- Returns a frame containing a horizontal accent line, defaults to 1px tall
-- Width stretches to match parent when placed in a layout

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

function Widgets:CreateSectionLine(parent, height)
    local container = CreateFrame("Frame", nil, parent)
    container:SetHeight(height or 1)

    local line = container:CreateTexture(nil, "ARTWORK")
    line:SetAllPoints(container)
    line:SetColorTexture(unpack(Colors.accentSoft))
    container.line = line

    Widgets._AutoRegister(container, parent)
    return container
end
