-- VivisnaiUI_ActionBars: dynamic keybind editing ("hover bind") mode.
-- Enter the mode, hover any action button and press a key (or mouse button / wheel)
-- to bind it; right-click clears; ESC or the Done button exits. Because our buttons
-- redirect the native ACTIONBUTTON/MULTIACTIONBARxBUTTON keys via override bindings,
-- we just rebind those commands with SetBinding and re-assert the overrides.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local ActionBars = VivisnaiUI.ActionBars
local C = VivisnaiUI.Colors
local Fonts = VivisnaiUI.Fonts

-- Prepend the current modifier state to a base key, in Blizzard's canonical order
-- (ALT-CTRL-SHIFT-KEY), producing a binding string like "ALT-SHIFT-F".
local function WithModifiers(base)
    local s = ""
    if IsAltKeyDown() then s = s .. "ALT-" end
    if IsControlKeyDown() then s = s .. "CTRL-" end
    if IsShiftKeyDown() then s = s .. "SHIFT-" end
    return s .. base
end

-- Bare modifier presses must not bind (they only qualify a real key).
local PURE_MOD = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
    LALT = true, RALT = true, UNKNOWN = true,
}

-- ============================================================
-- Binding mutations
-- ============================================================
-- Re-apply override bindings + on-screen keybind text after a binding change.
function ActionBars:RefreshKeybindText()
    for _, bar in ipairs(self.bars) do
        if bar.buttons then
            for _, b in ipairs(bar.buttons) do
                local key = self:GetBindingForAction(b.bindActionID or b.actionID)
                if b.keybindText then b.keybindText:SetText(self:ShortenKeyText(key)) end
            end
        end
    end
end

function ActionBars:KB_AfterChange()
    SaveBindings(GetCurrentBindingSet())
    for _, bar in ipairs(self.bars) do self:SetBarBindings(bar) end
    self:RefreshKeybindText()
    self:KB_RefreshOverlays()
end

-- Bind `keyCombo` to the command of `button` (replacing whatever that key did).
function ActionBars:KB_BindKey(button, keyCombo)
    if not button or not keyCombo then return end
    if InCombatLockdown() then
        VivisnaiUI:Print(VivisnaiUI.L["keybind_combat"])
        return
    end
    local cmd = self:GetBindingCommand(button.bindActionID)
    if not cmd then return end
    SetBinding(keyCombo, cmd)
    self:KB_AfterChange()
end

-- Clear every key bound to `button`'s command.
function ActionBars:KB_ClearButton(button)
    if not button then return end
    if InCombatLockdown() then
        VivisnaiUI:Print(VivisnaiUI.L["keybind_combat"])
        return
    end
    local cmd = self:GetBindingCommand(button.bindActionID)
    if not cmd then return end
    local k1, k2 = GetBindingKey(cmd)
    if k1 then SetBinding(k1) end
    if k2 then SetBinding(k2) end
    self:KB_AfterChange()
end

function ActionBars:KB_OnMouseDown(button, mouseBtn)
    if mouseBtn == "LeftButton" then return end            -- left = no-op (just focus)
    if mouseBtn == "RightButton" then self:KB_ClearButton(button); return end
    local base = (mouseBtn == "MiddleButton" and "BUTTON3")
        or (mouseBtn == "Button4" and "BUTTON4")
        or (mouseBtn == "Button5" and "BUTTON5")
    if base then self:KB_BindKey(button, WithModifiers(base)) end
end

-- ============================================================
-- Overlays + banner
-- ============================================================
local function StyleOverlay(o, focused)
    if focused then
        o.bg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.45)
        o:SetBackdropBorderColor(unpack(C.accent))
    else
        o.bg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.18)
        o:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.6)
    end
end

local function CreateOverlay(button)
    local o = CreateFrame("Frame", nil, ActionBars._kbHost, "BackdropTemplate")
    o:SetAllPoints(button)
    o:EnableMouse(true)
    -- Deliberately NOT capturing the mouse wheel: binding it would clobber the
    -- camera-zoom bindings (MOUSEWHEELUP/DOWN), so we let the wheel pass through.
    o:SetBackdrop({ edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 2 })

    local bg = o:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    o.bg = bg

    local txt = o:CreateFontString(nil, "OVERLAY")
    txt:SetFont(Fonts:Regular(), 11, "OUTLINE")
    txt:SetPoint("CENTER")
    txt:SetTextColor(unpack(C.textWhite))
    o.txt = txt
    o.button = button

    o:SetScript("OnEnter", function(self)
        ActionBars._kbFocus = self
        StyleOverlay(self, true)
    end)
    o:SetScript("OnLeave", function(self)
        if ActionBars._kbFocus == self then ActionBars._kbFocus = nil end
        StyleOverlay(self, false)
    end)
    o:SetScript("OnMouseDown", function(self, btn)
        ActionBars:KB_OnMouseDown(self.button, btn)
    end)

    StyleOverlay(o, false)
    return o
end

function ActionBars:KB_RefreshOverlays()
    if not self._kbOverlays then return end
    for _, o in pairs(self._kbOverlays) do
        if o:IsShown() then
            local key = self:GetBindingForAction(o.button.bindActionID or o.button.actionID)
            o.txt:SetText(self:ShortenKeyText(key))
        end
    end
end

-- A simple top-center banner with instructions and a Done button.
function ActionBars:KB_GetBanner()
    if self._kbBanner then return self._kbBanner end
    local L = VivisnaiUI.L
    local Widgets = VivisnaiUI.Widgets

    local b = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    b:SetSize(440, 64)
    b:SetPoint("TOP", UIParent, "TOP", 0, -120)
    b:SetFrameStrata("FULLSCREEN_DIALOG")
    b:SetBackdrop({
        bgFile = "Interface/BUTTONS/WHITE8X8",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    b:SetBackdropColor(unpack(C.windowBg))
    b:SetBackdropBorderColor(unpack(C.accentBorder))

    local title = b:CreateFontString(nil, "OVERLAY")
    title:SetFont(Fonts:Bold(), 13, "OUTLINE")
    title:SetPoint("TOP", b, "TOP", 0, -8)
    title:SetText(L["keybind_mode"])
    title:SetTextColor(unpack(C.textAccent))

    local hint = b:CreateFontString(nil, "OVERLAY")
    hint:SetFont(Fonts:Regular(), 11)
    hint:SetPoint("TOP", title, "BOTTOM", 0, -4)
    hint:SetWidth(420)
    hint:SetText(L["keybind_mode_hint"])
    hint:SetTextColor(unpack(C.textLight))

    local done = Widgets:CreateButton(b, L["done"], function()
        ActionBars:ToggleKeybindMode(false)
    end, 70, 22)
    done:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 6)

    self._kbBanner = b
    return b
end

-- ============================================================
-- Mode lifecycle
-- ============================================================
function ActionBars:KB_EnsureHost()
    if self._kbHost then return end
    local host = CreateFrame("Frame", nil, UIParent)
    host:SetFrameStrata("FULLSCREEN_DIALOG")
    host:SetAllPoints(UIParent)
    host:EnableKeyboard(true)
    host:Hide()
    host:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            ActionBars:ToggleKeybindMode(false)
            return
        end
        if PURE_MOD[key] or not ActionBars._kbFocus then
            self:SetPropagateKeyboardInput(true)
            return
        end
        self:SetPropagateKeyboardInput(false)
        ActionBars:KB_BindKey(ActionBars._kbFocus.button, WithModifiers(key))
    end)
    -- Leaving keybind editing is mandatory before combat (SetBinding is blocked).
    host:RegisterEvent("PLAYER_REGEN_DISABLED")
    host:SetScript("OnEvent", function() ActionBars:ToggleKeybindMode(false) end)
    self._kbHost = host
end

function ActionBars:KB_Enter()
    self:KB_EnsureHost()
    self._kbOverlays = self._kbOverlays or {}

    -- Hide our config UI and leave Edit Mode so the bars are free to hover/click.
    -- Remember whether Edit Mode was up so we can return to it on exit.
    if VivisnaiUI.Settings then
        if VivisnaiUI.Settings.moduleWindow then VivisnaiUI.Settings.moduleWindow:Hide() end
        if VivisnaiUI.Settings.window then VivisnaiUI.Settings.window:Hide() end
    end
    self._kbReturnToEdit = VivisnaiUI.EditMode and VivisnaiUI.EditMode:IsActive() or false
    if self._kbReturnToEdit then VivisnaiUI.EditMode:Disable() end

    self._kbHost:Show()
    self._kbHost:EnableKeyboard(true)
    self._kbHost:SetPropagateKeyboardInput(true)
    self:KB_GetBanner():Show()

    -- Build/refresh an overlay over every shown button.
    self:ForEachButton(function(button)
        local o = self._kbOverlays[button]
        if not o then
            o = CreateOverlay(button)
            self._kbOverlays[button] = o
        end
        o:SetAllPoints(button)
        StyleOverlay(o, false)
        o:Show()
    end)
    self:KB_RefreshOverlays()
end

function ActionBars:KB_Exit()
    self._kbFocus = nil
    if self._kbOverlays then
        for _, o in pairs(self._kbOverlays) do o:Hide() end
    end
    if self._kbBanner then self._kbBanner:Hide() end
    if self._kbHost then
        self._kbHost:EnableKeyboard(false)
        self._kbHost:Hide()
    end

    -- Return to Edit Mode if we left it on entry (skip in combat -- Enable would warn
    -- and refuse; the user is back to normal play either way).
    if self._kbReturnToEdit then
        self._kbReturnToEdit = false
        if VivisnaiUI.EditMode and not InCombatLockdown() then
            VivisnaiUI.EditMode:Enable()
        end
    end
end

-- Toggle (or force with a boolean) the keybind editing mode.
function ActionBars:ToggleKeybindMode(force)
    local want
    if force == nil then want = not self._kbActive else want = force end
    if want == (self._kbActive or false) then return end
    if want and InCombatLockdown() then
        VivisnaiUI:Print(VivisnaiUI.L["keybind_combat"])
        return
    end
    self._kbActive = want
    if want then self:KB_Enter() else self:KB_Exit() end
end
