local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets

function Widgets:CreateSpacer(parent, width, height)
    width = width or 1
    height = height or 1

    local spacer = CreateFrame("Frame", nil, parent)
    spacer:SetSize(width, height)

    Widgets._AutoRegister(spacer, parent)
    return spacer
end

function Widgets:CreateHSpacer(parent, width)
    return self:CreateSpacer(parent, width or 10, 1)
end

function Widgets:CreateVSpacer(parent, height)
    return self:CreateSpacer(parent, 1, height or 10)
end
