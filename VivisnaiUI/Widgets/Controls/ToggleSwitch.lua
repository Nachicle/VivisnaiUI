-- VivisnaiUI Widget: ToggleSwitch
-- iOS-style slide toggle
-- Returns the switch frame. Has :SetState(bool), :GetState(), :SetCurrentValue("On"/"Off")

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

function Widgets:CreateToggleSwitch(parent, state, onChanged)
    local TRACK_W, TRACK_H = 40, 20
    local KNOB_SIZE = 14
    local KNOB_TRAVEL = TRACK_W - KNOB_SIZE - 6

    local track = CreateFrame("Button", nil, parent, "BackdropTemplate")
    track:SetSize(TRACK_W, TRACK_H)
    track:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 6,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })

    -- Knob
    local knob = track:CreateTexture(nil, "OVERLAY")
    knob:SetSize(KNOB_SIZE, KNOB_SIZE)
    knob:SetColorTexture(1, 1, 1, 0.95)

    -- Glow behind knob when ON
    local glow = track:CreateTexture(nil, "ARTWORK", nil, 1)
    glow:SetSize(KNOB_SIZE + 6, KNOB_SIZE + 6)
    glow:SetPoint("CENTER", knob, "CENTER")
    glow:SetColorTexture(unpack(Colors.sliderFill))
    glow:Hide()

    track._state = state
    local initialized = false

    local function ApplyVisual(on)
        if on then
            track:SetBackdropColor(unpack(Colors.accentBgActive))
            track:SetBackdropBorderColor(unpack(Colors.accentBorder))
            knob:ClearAllPoints()
            knob:SetPoint("LEFT", track, "LEFT", 3 + KNOB_TRAVEL, 0)
            knob:SetColorTexture(unpack(Colors.accent))
            glow:Show()
        else
            track:SetBackdropColor(unpack(Colors.controlBg))
            track:SetBackdropBorderColor(unpack(Colors.tabBorder))
            knob:ClearAllPoints()
            knob:SetPoint("LEFT", track, "LEFT", 3, 0)
            knob:SetColorTexture(unpack(Colors.sliderThumbOff))
            glow:Hide()
        end
    end

    function track:SetState(on)
        track._state = on
        ApplyVisual(on)
    end

    function track:GetState()
        return track._state
    end

    function track:SetCurrentValue(val)
        local on = (val == "On" or val == true)
        track._state = on
        ApplyVisual(on)
    end

    ApplyVisual(state)

    track:SetScript("OnClick", function()
        track._state = not track._state
        ApplyVisual(track._state)
        if initialized and onChanged then
            onChanged(track._state)
        end
    end)
    track:SetScript("OnEnter", function(self)
        if not self._state then
            self:SetBackdropBorderColor(unpack(Colors.accentHover))
        end
    end)
    track:SetScript("OnLeave", function(self)
        if not self._state then
            self:SetBackdropBorderColor(unpack(Colors.tabBorder))
        end
    end)

    initialized = true
    Widgets._AutoRegister(track, parent)
    return track
end
