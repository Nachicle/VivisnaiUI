-- VivisnaiUI Widget: ScrollFrame
-- Vertical scroll container with a custom scrollbar matching the slider aesthetic.
-- Returns scrollFrame, content. Attach children to content; set content height as needed.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

function Widgets:CreateScrollFrame(parent)
    local SCROLLBAR_W = 12

    -- Scroll frame (clips children)
    local scrollFrame = CreateFrame("ScrollFrame", nil, parent)
    scrollFrame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -(SCROLLBAR_W + 6), 0)

    -- Scrollable content
    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetHeight(1)
    scrollFrame:SetScrollChild(content)

    -- Scrollbar track
    local track = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    track:SetWidth(SCROLLBAR_W)
    track:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    track:SetBackdrop({
        bgFile = "Interface/BUTTONS/WHITE8X8",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 6,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    track:SetBackdropColor(unpack(Colors.windowBg))
    track:SetBackdropBorderColor(unpack(Colors.controlBorderDark))

    -- Thumb
    local thumb = CreateFrame("Button", nil, track)
    thumb:SetSize(SCROLLBAR_W - 4, 40)
    thumb:SetPoint("TOP", track, "TOP", 0, -2)

    local thumbTex = thumb:CreateTexture(nil, "ARTWORK")
    thumbTex:SetAllPoints()
    thumbTex:SetColorTexture(unpack(Colors.accentDim))

    thumb:SetScript("OnEnter", function()
        thumbTex:SetColorTexture(unpack(Colors.accent))
    end)
    thumb:SetScript("OnLeave", function()
        if not thumb._dragging then
            thumbTex:SetColorTexture(unpack(Colors.accentDim))
        end
    end)

    -- State
    local scrollPos = 0
    local maxScroll = 0

    local function UpdateThumb()
        local trackH = track:GetHeight() - 4
        if trackH <= 0 then return end

        if maxScroll <= 0 then
            thumb:SetHeight(trackH)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", track, "TOP", 0, -2)
            return
        end

        local contentH = content:GetHeight()
        local visibleH = scrollFrame:GetHeight()
        if contentH <= 0 then return end

        local ratio = visibleH / contentH
        local thumbH = math.max(ratio * trackH, 20)
        thumb:SetHeight(thumbH)

        local scrollRange = trackH - thumbH
        local fraction = scrollPos / maxScroll
        local offset = fraction * scrollRange

        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -(2 + offset))
    end

    local function SetScroll(pos)
        pos = math.max(0, math.min(pos, maxScroll))
        scrollPos = pos
        scrollFrame:SetVerticalScroll(pos)
        UpdateThumb()
    end

    -- Overflow smaller than this counts as "fits": when the window auto-sizes to
    -- its content, pixel-grid rounding of the window height (vs the exact, often
    -- fractional content height) can leave a sub-pixel maxScroll that would
    -- otherwise show a near-full, never-hiding scrollbar.
    local SCROLL_EPSILON = 2

    local function RecalcMax()
        local contentH = content:GetHeight()
        local visibleH = scrollFrame:GetHeight()
        maxScroll = contentH - visibleH
        if maxScroll < SCROLL_EPSILON then maxScroll = 0 end
        -- Hide the scrollbar entirely when the content fits (thumb would fill the
        -- whole track); show it again as soon as there's something to scroll.
        track:SetShown(maxScroll > 0)
        if scrollPos > maxScroll then
            SetScroll(maxScroll)
        else
            UpdateThumb()
        end
    end

    -- Recalc when sizes change
    content:SetScript("OnSizeChanged", function()
        RecalcMax()
    end)
    scrollFrame:SetScript("OnSizeChanged", function(self, w)
        content:SetWidth(w)
        RecalcMax()
    end)

    -- Mouse wheel on scrollFrame
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        SetScroll(scrollPos - delta * 20)
    end)

    -- Also capture mouse wheel on parent so children don't swallow it
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta)
        SetScroll(scrollPos - delta * 20)
    end)

    -- Thumb dragging
    thumb:EnableMouse(true)
    thumb:RegisterForDrag("LeftButton")
    thumb._dragging = false

    thumb:SetScript("OnDragStart", function(self)
        self._dragging = true
        self._dragStartY = select(2, GetCursorPosition()) / UIParent:GetEffectiveScale()
        self._dragStartScroll = scrollPos
        thumbTex:SetColorTexture(unpack(Colors.accent))
    end)

    thumb:SetScript("OnDragStop", function(self)
        self._dragging = false
        if not self:IsMouseOver() then
            thumbTex:SetColorTexture(unpack(Colors.accentDim))
        end
    end)

    thumb:SetScript("OnUpdate", function(self)
        if not self._dragging then return end
        local cursorY = select(2, GetCursorPosition()) / UIParent:GetEffectiveScale()
        local delta = self._dragStartY - cursorY
        local trackH = track:GetHeight() - 4
        local thumbH = thumb:GetHeight()
        local scrollRange = trackH - thumbH
        if scrollRange > 0 then
            local scrollDelta = (delta / scrollRange) * maxScroll
            SetScroll(self._dragStartScroll + scrollDelta)
        end
    end)

    -- Click on track to jump
    track:EnableMouse(true)
    track:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local _, cursorY = GetCursorPosition()
        cursorY = cursorY / UIParent:GetEffectiveScale()
        local trackTop = self:GetTop()
        local trackH = self:GetHeight() - 4
        local clickOffset = trackTop - cursorY - 2
        local fraction = clickOffset / trackH
        SetScroll(fraction * maxScroll)
    end)

    -- Expose SetScroll for external use (e.g. propagating mouse wheel from children)
    scrollFrame.SetScrollPos = SetScroll
    scrollFrame.GetScrollPos = function() return scrollPos end

    -- Initial layout
    C_Timer.After(0, RecalcMax)

    return scrollFrame, content
end
