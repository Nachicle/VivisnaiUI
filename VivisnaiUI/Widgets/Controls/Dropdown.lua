-- VivisnaiUI Widget: Dropdown
-- Click-to-expand selector with option list, click-away closing
-- Returns a self-contained frame (label + button + menu) sized at (width x 22)

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local Fonts = VivisnaiUI.Fonts

function Widgets:CreateDropdown(parent, label, options, currentVal, onChanged, width)
    width = width or 500

    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(width, 22)

    local nameText = container:CreateFontString(nil, "OVERLAY")
    nameText:SetFont(Fonts:Regular(), 11)
    nameText:SetPoint("LEFT", container, "LEFT", 0, 0)
    nameText:SetText(label)
    nameText:SetTextColor(unpack(Colors.textLight))

    local backdrop = {
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 6,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    }

    -- Main button
    local btn = CreateFrame("Button", nil, container, "BackdropTemplate")
    btn:SetSize(160, 22)
    btn:SetPoint("LEFT", container, "LEFT", 160, 0)
    btn:SetBackdrop(backdrop)
    btn:SetBackdropColor(unpack(Colors.controlBgDark))
    btn:SetBackdropBorderColor(unpack(Colors.controlBorder))

    local valText = btn:CreateFontString(nil, "OVERLAY")
    valText:SetFont(Fonts:Regular(), 10, "OUTLINE")
    valText:SetPoint("LEFT", btn, "LEFT", 8, 0)
    valText:SetTextColor(unpack(Colors.textAccent))

    local arrow = btn:CreateFontString(nil, "OVERLAY")
    arrow:SetFont(Fonts:Regular(), 10, "OUTLINE")
    arrow:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    arrow:SetText("v")
    arrow:SetTextColor(unpack(Colors.accentDim))

    -- Dropdown menu frame. Parented to UIParent (NOT btn) so it isn't clipped by
    -- an ancestor scroll frame: child clipping is by frame hierarchy, not strata,
    -- so a menu nested inside the scroll content gets cut off below the viewport.
    -- It's still positioned relative to btn via SetPoint (cross-parent anchoring).
    local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    menu:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    menu:SetBackdropColor(unpack(Colors.menuBg))
    menu:SetBackdropBorderColor(unpack(Colors.accentBorder))
    menu:SetFrameStrata("TOOLTIP")
    menu:SetToplevel(true)
    menu:SetClampedToScreen(true)
    menu:Hide()
    btn._menu = menu

    btn.currentIndex = 1
    local initialized = false

    local function BuildMenuItems()
        if menu._items then
            for _, item in ipairs(menu._items) do
                item:Hide()
                item:SetParent(nil)
            end
        end
        menu._items = {}

        local itemH = 20
        local menuW = btn:GetWidth()
        menu:SetSize(menuW, #options * itemH + 4)
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)

        for i, opt in ipairs(options) do
            local item = CreateFrame("Button", nil, menu, "BackdropTemplate")
            item:SetSize(menuW - 4, itemH)
            item:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -(2 + (i - 1) * itemH))
            item:SetBackdrop(backdrop)
            item:SetBackdropBorderColor(0, 0, 0, 0)

            if i == btn.currentIndex then
                item:SetBackdropColor(unpack(Colors.accentBgSelected))
            else
                item:SetBackdropColor(0, 0, 0, 0)
            end

            local itemText = item:CreateFontString(nil, "OVERLAY")
            itemText:SetFont(Fonts:Regular(), 10, "OUTLINE")
            itemText:SetPoint("LEFT", item, "LEFT", 8, 0)
            itemText:SetText(opt)

            if i == btn.currentIndex then
                itemText:SetTextColor(unpack(Colors.textAccent))
            else
                itemText:SetTextColor(unpack(Colors.textMedium))
            end

            item:SetScript("OnEnter", function(self)
                if i ~= btn.currentIndex then
                    self:SetBackdropColor(unpack(Colors.accentBgHover))
                    itemText:SetTextColor(unpack(Colors.textWhite))
                end
            end)
            item:SetScript("OnLeave", function(self)
                if i == btn.currentIndex then
                    self:SetBackdropColor(unpack(Colors.accentBgSelected))
                    itemText:SetTextColor(unpack(Colors.textAccent))
                else
                    self:SetBackdropColor(0, 0, 0, 0)
                    itemText:SetTextColor(unpack(Colors.textMedium))
                end
            end)
            item:SetScript("OnClick", function()
                btn.currentIndex = i
                valText:SetText(opt)
                menu:Hide()
                arrow:SetText("v")
                btn:SetBackdropBorderColor(unpack(Colors.controlBorder))
                if initialized and onChanged then
                    onChanged(opt)
                end
            end)

            menu._items[i] = item
        end
    end

    -- Set initial value
    for i, opt in ipairs(options) do
        if opt == currentVal then
            btn.currentIndex = i
            break
        end
    end
    valText:SetText(options[btn.currentIndex])

    -- Toggle menu on click
    btn:SetScript("OnClick", function()
        if menu:IsShown() then
            menu:Hide()
            arrow:SetText("v")
            btn:SetBackdropBorderColor(unpack(Colors.controlBorder))
        else
            BuildMenuItems()
            menu:Show()
            arrow:SetText("^")
            btn:SetBackdropBorderColor(unpack(Colors.accentBorder))
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if not menu:IsShown() then
            self:SetBackdropBorderColor(unpack(Colors.accentHover))
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if not menu:IsShown() then
            self:SetBackdropBorderColor(unpack(Colors.controlBorder))
        end
    end)

    -- Close menu when clicking elsewhere
    menu:SetScript("OnShow", function()
        menu._closer = CreateFrame("Button", nil, UIParent)
        menu._closer:SetAllPoints(UIParent)
        menu._closer:SetFrameStrata("DIALOG")
        menu._closer:SetScript("OnClick", function()
            menu:Hide()
            arrow:SetText("v")
            btn:SetBackdropBorderColor(unpack(Colors.controlBorder))
            if menu._closer then
                menu._closer:Hide()
                menu._closer:SetParent(nil)
                menu._closer = nil
            end
        end)
        menu._closer:Show()
        menu:SetFrameStrata("TOOLTIP")
    end)
    menu:SetScript("OnHide", function()
        if menu._closer then
            menu._closer:Hide()
            menu._closer:SetParent(nil)
            menu._closer = nil
        end
    end)

    function container:SetCurrentValue(val)
        for i, opt in ipairs(options) do
            if opt == val then
                btn.currentIndex = i
                valText:SetText(opt)
                return
            end
        end
        btn.currentIndex = 1
        valText:SetText(options[1])
    end

    function container:SetOptions(newOptions)
        options = newOptions
        if btn.currentIndex > #options then
            btn.currentIndex = 1
        end
        valText:SetText(options[btn.currentIndex])
    end

    initialized = true
    Widgets._AutoRegister(container, parent)
    return container
end
