-- VivisnaiUI Widget: Window
-- Reusable window frame with title bar, close button, drag, and ESC-to-close.
-- Returns the window frame and a content frame anchored below the title bar.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local Fonts = VivisnaiUI.Fonts

-- Widgets:CreateWindow(name, title, width, height)
--   name   : global frame name (for UISpecialFrames / GetFrame)
--   title  : text shown in the title bar
--   width  : window width (default 600)
--   height : window height (default 400)
-- Returns: window, content
function Widgets:CreateWindow(name, title, width, height)
    width = width or 600
    height = height or 400

    local window = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    window:SetSize(width, height)
    window:SetPoint("CENTER", UIParent, "CENTER")
    window:SetMovable(true)
    window:EnableMouse(true)
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(f) f:StartMoving() end)
    window:SetScript("OnDragStop", function(f) f:StopMovingOrSizing() end)

    window:SetBackdrop({
        bgFile = "Interface/BUTTONS/WHITE8X8",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    window:SetBackdropColor(unpack(Colors.windowBg))
    window:SetBackdropBorderColor(unpack(Colors.windowBorder))

    -- Title bar
    local titleBg = window:CreateTexture(nil, "ARTWORK")
    titleBg:SetPoint("TOPLEFT", window, "TOPLEFT", 4, -4)
    titleBg:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4, -4)
    titleBg:SetHeight(25)
    titleBg:SetColorTexture(unpack(Colors.accentBgTitle))
    window.titleBg = titleBg

    local titleText = window:CreateFontString(nil, "OVERLAY")
    titleText:SetFont(Fonts:Bold(), 13, "OUTLINE")
    titleText:SetPoint("LEFT", titleBg, "LEFT", 10, 0)
    titleText:SetText(title or "")
    titleText:SetTextColor(unpack(Colors.textWhite))
    window.titleText = titleText

    -- Title button area (right side of the title bar).
    -- Buttons are added with window:AddTitleButton and stack right-to-left.
    local TITLE_BTN_SIZE = 20
    local TITLE_BTN_GAP  = 4
    local TITLE_BTN_EDGE = 6
    window.titleButtons = {}

    -- window:AddTitleButton(opts)
    --   opts.text        : glyph/label shown on the button (e.g. "x")
    --   opts.onClick     : click handler (receives the button frame)
    --   opts.size        : square size in px (default 20); used for height
    --   opts.width       : explicit width in px (default = size, i.e. square)
    --   opts.fontSize    : label font size (default 14)
    --   opts.color       : normal text color (default textWhite)
    --   opts.hoverColor  : hover text color (default textAccent / theme color)
    --   opts.bgColor     : normal background color (default accentBgBtn)
    --   opts.bgHover     : hover background color (default accentBgHover)
    --   opts.borderColor : border color (default accentBorder)
    -- Returns: the button frame
    function window:AddTitleButton(opts)
        opts = opts or {}
        local size = opts.size or TITLE_BTN_SIZE

        local btn = CreateFrame("Button", nil, window, "BackdropTemplate")
        btn:SetSize(opts.width or size, size)

        -- Anchor to the left of the previous button, or to the title bar edge.
        local prev = window.titleButtons[#window.titleButtons]
        if prev then
            btn:SetPoint("RIGHT", prev, "LEFT", -TITLE_BTN_GAP, 0)
        else
            btn:SetPoint("RIGHT", titleBg, "RIGHT", -TITLE_BTN_EDGE, 0)
        end

        local normalColor = opts.color or Colors.textWhite
        local hoverColor  = opts.hoverColor or Colors.textAccent
        local bgColor     = opts.bgColor or Colors.accentBgBtn
        local bgHover     = opts.bgHover or Colors.accentBgHover
        local borderColor = opts.borderColor or Colors.accentBorder

        btn:SetBackdrop({
            bgFile = "Interface/BUTTONS/WHITE8X8",
            edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
            edgeSize = 6,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        btn:SetBackdropColor(unpack(bgColor))
        btn:SetBackdropBorderColor(unpack(borderColor))

        local txt = btn:CreateFontString(nil, "OVERLAY")
        txt:SetFont(Fonts:Bold(), opts.fontSize or 14, "OUTLINE")
        txt:SetJustifyH("CENTER")
        txt:SetJustifyV("MIDDLE")
        txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
        txt:SetText(opts.text or "")
        txt:SetTextColor(unpack(normalColor))
        btn.text = txt

        btn:SetScript("OnClick", function(self, ...)
            if opts.onClick then opts.onClick(self, ...) end
        end)
        btn:SetScript("OnEnter", function(self)
            self:SetBackdropColor(unpack(bgHover))
            txt:SetTextColor(unpack(hoverColor))
        end)
        btn:SetScript("OnLeave", function(self)
            self:SetBackdropColor(unpack(bgColor))
            txt:SetTextColor(unpack(normalColor))
        end)

        table.insert(window.titleButtons, btn)
        return btn
    end

    -- Default close button: square button with an "x" that hides the window.
    window.closeBtn = window:AddTitleButton({
        text = "x",
        onClick = function() window:Hide() end,
    })

    -- Content area (VLayout below title bar, with padding)
    local contentPadding = 10
    local content = self:CreateVLayout(window)
    content:ClearAllPoints()
    content:SetPoint("TOPLEFT", window, "TOPLEFT", 4 + contentPadding, -32 - contentPadding)
    content:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4 - contentPadding, -32 - contentPadding)
    content:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 4 + contentPadding, 4 + contentPadding)
    content:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -4 - contentPadding, 4 + contentPadding)
    window.content = content

    -- ESC to close
    if name then
        table.insert(UISpecialFrames, name)
    end

    return window, content
end
