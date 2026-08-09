-- VivisnaiUI Widget: Button
-- A styled clickable button with hover and click states

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local Fonts = VivisnaiUI.Fonts

function Widgets:CreateButton(parent, text, onClick, width, height)
    width = width or 120
    height = height or 24

    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 6,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    local colorBg          = { unpack(Colors.accentBgBtn) }
    local colorBorder      = { unpack(Colors.accentBorder) }
    local colorHoverBg     = { unpack(Colors.accentBgHover) }
    local colorHoverBorder = { unpack(Colors.accentHover) }
    local colorClickBg     = { unpack(Colors.accentBgActive) }

    btn:SetBackdropColor(unpack(colorBg))
    btn:SetBackdropBorderColor(unpack(colorBorder))

    local label = btn:CreateFontString(nil, "OVERLAY")
    label:SetFont(Fonts:Bold(), 12)
    label:SetText(text)
    label:SetTextColor(unpack(Colors.textWhite))
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)

    btn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(unpack(colorHoverBg))
        self:SetBackdropBorderColor(unpack(colorHoverBorder))
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(unpack(colorBg))
        self:SetBackdropBorderColor(unpack(colorBorder))
    end)
    btn:SetScript("OnMouseDown", function(self)
        self:SetBackdropColor(unpack(colorClickBg))
        label:SetPoint("CENTER", btn, "CENTER", 0, -1)
    end)
    btn:SetScript("OnMouseUp", function(self)
        self:SetBackdropColor(unpack(colorBg))
        label:SetPoint("CENTER", btn, "CENTER", 0, 0)
        if onClick then onClick() end
    end)

    function btn:SetText(t)
        label:SetText(t)
    end

    function btn:GetText()
        return label:GetText()
    end

    function btn:SetActive(isActive)
        if isActive then
            colorBg[1], colorBg[2], colorBg[3], colorBg[4]             = unpack(Colors.accentBgActive)
            colorBorder[1], colorBorder[2], colorBorder[3], colorBorder[4] = unpack(Colors.accentBorder)
            label:SetTextColor(unpack(Colors.textAccent))
        else
            colorBg[1], colorBg[2], colorBg[3], colorBg[4]             = unpack(Colors.controlBg)
            colorBorder[1], colorBorder[2], colorBorder[3], colorBorder[4] = unpack(Colors.controlBorder)
            label:SetTextColor(unpack(Colors.textGray))
        end
        self:SetBackdropColor(unpack(colorBg))
        self:SetBackdropBorderColor(unpack(colorBorder))
    end

    function btn:SetColor(bg)
        local a = bg[4] or 1
        colorBg[1],    colorBg[2],    colorBg[3],    colorBg[4]    = bg[1],        bg[2],        bg[3],        a
        colorBorder[1],colorBorder[2],colorBorder[3],colorBorder[4] = bg[1]*1.1,    bg[2]*1.1,    bg[3]*1.1,    0.8
        colorHoverBg[1],colorHoverBg[2],colorHoverBg[3],colorHoverBg[4] = bg[1]*1.4, bg[2]*1.4, bg[3]*1.4, a
        colorHoverBorder[1],colorHoverBorder[2],colorHoverBorder[3],colorHoverBorder[4] = bg[1]*1.6, bg[2]*1.6, bg[3]*1.6, 0.9
        colorClickBg[1],colorClickBg[2],colorClickBg[3],colorClickBg[4] = bg[1]*0.5, bg[2]*0.5, bg[3]*0.5, a
        self:SetBackdropColor(unpack(colorBg))
        self:SetBackdropBorderColor(unpack(colorBorder))
    end

    Widgets._AutoRegister(btn, parent)
    return btn
end
