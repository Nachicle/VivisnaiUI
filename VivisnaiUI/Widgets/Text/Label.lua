-- VivisnaiUI Widget: Label
-- Returns a frame containing a font string, sized to fit the text

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Fonts = VivisnaiUI.Fonts

local LabelMixin = {}

function LabelMixin:SetText(text)
    self.text:SetText(text)
    self:SetSize(self.text:GetStringWidth(), self.text:GetStringHeight())
end

function LabelMixin:GetText()
    return self.text:GetText()
end

function LabelMixin:SetTextColor(r, g, b, a)
    self.text:SetTextColor(r, g, b, a)
end

function LabelMixin:SetFont(...)
    self.text:SetFont(...)
    self:SetSize(self.text:GetStringWidth(), self.text:GetStringHeight())
end

function Widgets:CreateLabel(parent, text, size, color)
    local container = CreateFrame("Frame", nil, parent)

    local fs = container:CreateFontString(nil, "OVERLAY")
    fs:SetFont(Fonts:Regular(), size or 12)
    fs:SetText(text)
    fs:SetTextColor(unpack(color or { 1, 1, 1 }))
    fs:SetPoint("LEFT", container, "LEFT", 0, 0)

    container:SetSize(fs:GetStringWidth(), fs:GetStringHeight())
    container.text = fs

    Mixin(container, LabelMixin)

    Widgets._AutoRegister(container, parent)
    return container
end
