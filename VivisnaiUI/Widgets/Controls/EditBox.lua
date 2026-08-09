-- VivisnaiUI Widget: EditBox
-- Single-line text input with placeholder. Returns the EditBox frame (so the
-- caller can use :GetText()/:SetText()/:ClearFocus()). onEnterPressed(text) fires
-- when Enter is pressed.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local Fonts = VivisnaiUI.Fonts

function Widgets:CreateEditBox(parent, width, placeholder, onEnterPressed)
    width = width or 160

    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(width, 22)
    eb:SetAutoFocus(false)
    eb:SetFont(Fonts:Regular(), 11, "")
    eb:SetTextColor(unpack(Colors.White))
    eb:SetTextInsets(8, 8, 0, 0)
    eb:SetMaxLetters(40)
    eb:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 6,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    eb:SetBackdropColor(unpack(Colors.background))
    eb:SetBackdropBorderColor(unpack(Colors.border))

    -- Placeholder text shown when empty and unfocused
    local ph
    if placeholder then
        ph = eb:CreateFontString(nil, "OVERLAY")
        ph:SetFont(Fonts:Regular(), 11, "")
        ph:SetPoint("LEFT", eb, "LEFT", 8, 0)
        ph:SetTextColor(unpack(Colors.White))
        ph:SetText(placeholder)
    end
    local function UpdatePlaceholder()
        if ph then
            ph:SetShown(eb:GetText() == "" and not eb:HasFocus())
        end
    end
    UpdatePlaceholder()

    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self)
        if onEnterPressed then onEnterPressed(self:GetText()) end
    end)
    eb:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(unpack(Colors.accentBorder))
        UpdatePlaceholder()
    end)
    eb:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(unpack(Colors.border))
        UpdatePlaceholder()
    end)
    eb:SetScript("OnTextChanged", UpdatePlaceholder)

    Widgets._AutoRegister(eb, parent)
    return eb
end
