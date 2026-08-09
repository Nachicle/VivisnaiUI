-- VivisnaiUI Widget: Slider
-- Slider with left/right arrow buttons, fill bar, and editable value box
-- Returns a self-contained frame sized at (width x 20)

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local Fonts = VivisnaiUI.Fonts

function Widgets:CreateSlider(parent, minVal, maxVal, currentVal, onChanged, width)
    width = width or 500

    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(width, 20)

    local backdrop = {
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 6,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    }

    -- Left arrow button (decrement)
    local leftBtn = CreateFrame("Button", nil, container, "BackdropTemplate")
    leftBtn:SetSize(20, 20)
    leftBtn:SetPoint("LEFT", container, "LEFT", 0, 0)
    leftBtn:SetBackdrop(backdrop)
    leftBtn:SetBackdropColor(unpack(Colors.controlBg))
    leftBtn:SetBackdropBorderColor(unpack(Colors.controlBorder))
    local leftTxt = leftBtn:CreateFontString(nil, "OVERLAY")
    leftTxt:SetFont(Fonts:Regular(), 12, "OUTLINE")
    leftTxt:SetPoint("CENTER", 0, 1)
    leftTxt:SetText("<")
    leftTxt:SetTextColor(unpack(Colors.textAccent))
    leftBtn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(unpack(Colors.accentBorder))
    end)
    leftBtn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(unpack(Colors.controlBorder))
    end)

    -- Slider track
    local slider = CreateFrame("Slider", nil, container, "BackdropTemplate")
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(220, 16)
    slider:SetPoint("LEFT", leftBtn, "RIGHT", 4, 0)
    slider:SetBackdrop(backdrop)
    slider:SetBackdropColor(unpack(Colors.windowBg))
    slider:SetBackdropBorderColor(unpack(Colors.controlBorderDark))
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValue(currentVal)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)

    -- Thumb texture
    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(12, 12)
    thumb:SetColorTexture(unpack(Colors.accent))
    slider:SetThumbTexture(thumb)

    -- Fill bar
    local fill = slider:CreateTexture(nil, "ARTWORK", nil, -1)
    fill:SetPoint("LEFT", slider, "LEFT", 2, 0)
    fill:SetHeight(10)
    fill:SetColorTexture(unpack(Colors.sliderFill))

    local function UpdateFill()
        local val = slider:GetValue()
        local fraction = (val - minVal) / math.max(maxVal - minVal, 1)
        local trackWidth = slider:GetWidth() - 4
        fill:SetWidth(math.max(fraction * trackWidth, 1))
    end

    -- Right arrow button (increment)
    local rightBtn = CreateFrame("Button", nil, container, "BackdropTemplate")
    rightBtn:SetSize(20, 20)
    rightBtn:SetPoint("LEFT", slider, "RIGHT", 4, 0)
    rightBtn:SetBackdrop(backdrop)
    rightBtn:SetBackdropColor(unpack(Colors.controlBg))
    rightBtn:SetBackdropBorderColor(unpack(Colors.controlBorder))
    local rightTxt = rightBtn:CreateFontString(nil, "OVERLAY")
    rightTxt:SetFont(Fonts:Regular(), 12, "OUTLINE")
    rightTxt:SetPoint("CENTER", 0, 1)
    rightTxt:SetText(">")
    rightTxt:SetTextColor(unpack(Colors.textAccent))
    rightBtn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(unpack(Colors.accentBorder))
    end)
    rightBtn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(unpack(Colors.controlBorder))
    end)

    -- Editable value box
    local editBox = CreateFrame("EditBox", nil, container, "BackdropTemplate")
    editBox:SetSize(48, 20)
    editBox:SetPoint("LEFT", rightBtn, "RIGHT", 6, 0)
    editBox:SetBackdrop(backdrop)
    editBox:SetBackdropColor(unpack(Colors.controlBgDark))
    editBox:SetBackdropBorderColor(unpack(Colors.controlBorder))
    editBox:SetFont(Fonts:Regular(), 11, "OUTLINE")
    editBox:SetTextColor(unpack(Colors.textAccent))
    editBox:SetJustifyH("CENTER")
    editBox:SetAutoFocus(false)
    editBox:SetNumeric(false)
    editBox:SetMaxLetters(6)
    editBox:SetText(tostring(currentVal))
    editBox:SetTextInsets(4, 4, 0, 0)

    editBox:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(unpack(Colors.accentBorder))
    end)
    editBox:SetScript("OnLeave", function(self)
        if not self:HasFocus() then
            self:SetBackdropBorderColor(unpack(Colors.controlBorder))
        end
    end)
    editBox:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(unpack(Colors.accentBorder))
        self:HighlightText()
    end)
    editBox:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(unpack(Colors.controlBorder))
        local num = tonumber(self:GetText())
        if num then
            num = math.floor(num + 0.5)
            num = math.max(minVal, math.min(maxVal, num))
            slider:SetValue(num)
        end
        self:SetText(tostring(math.floor(slider:GetValue() + 0.5)))
        self:HighlightText(0, 0)
    end)
    editBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(math.floor(slider:GetValue() + 0.5)))
        self:ClearFocus()
    end)

    -- OnValueChanged
    local initialized = false
    local lastRoundedValue = math.floor(currentVal + 0.5)
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        if not editBox:HasFocus() then
            editBox:SetText(tostring(value))
        end
        UpdateFill()
        if initialized and value ~= lastRoundedValue then
            lastRoundedValue = value
            if onChanged then
                onChanged(value)
            end
        end
        lastRoundedValue = value
    end)
    initialized = true

    -- Arrow button logic
    leftBtn:SetScript("OnClick", function()
        local cur = math.floor(slider:GetValue() + 0.5)
        if cur > minVal then
            slider:SetValue(cur - 1)
        end
    end)
    rightBtn:SetScript("OnClick", function()
        local cur = math.floor(slider:GetValue() + 0.5)
        if cur < maxVal then
            slider:SetValue(cur + 1)
        end
    end)

    -- Mouse wheel
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(self, delta)
        local cur = math.floor(self:GetValue() + 0.5)
        self:SetValue(cur + delta)
    end)
    editBox:EnableMouseWheel(true)
    editBox:SetScript("OnMouseWheel", function(_, delta)
        local cur = math.floor(slider:GetValue() + 0.5)
        slider:SetValue(cur + delta)
    end)

    -- Initial fill update (deferred so width is resolved)
    slider:SetScript("OnShow", function(self)
        C_Timer.After(0, UpdateFill)
    end)

    container.slider = slider
    Widgets._AutoRegister(container, parent)
    return container
end
