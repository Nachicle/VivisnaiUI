-- VivisnaiUI Widget: Paragraph
-- Returns a frame containing a word-wrapped font string

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Fonts = VivisnaiUI.Fonts

function Widgets:CreateParagraph(parent, text, maxWidth, size, r, g, b)
    local container = CreateFrame("Frame", nil, parent)

    local fs = container:CreateFontString(nil, "OVERLAY")
    fs:SetFont(Fonts:Regular(), size or 12)
    fs:SetWidth(maxWidth or 300)
    fs:SetWordWrap(true)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)

    container:SetSize(maxWidth or 300, fs:GetStringHeight())
    container.text = fs

    function container:SetText(t)
        fs:SetText(t)
        self:SetHeight(fs:GetStringHeight())
    end

    function container:SetFont(...)
        fs:SetFont(...)
        self:SetHeight(fs:GetStringHeight())
    end

    Widgets._AutoRegister(container, parent)
    return container
end
