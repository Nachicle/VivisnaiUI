-- VivisnaiUI_ActionBars: Vehicle Exit
-- A "leave vehicle" button. The main ActionBars module hides Blizzard's bars by
-- reparenting MainActionBar/MainMenuBar into a hidden frame, and Blizzard's own
-- MainMenuBarVehicleLeaveButton is a child of those -- so it disappears with them,
-- leaving no way to dismount a carriage/vehicle. Rather than fight to un-hide
-- Blizzard's (fragile) button, we make our own secure button.
--
-- The click calls VehicleExit() from an OnClick handler -- legal from insecure
-- code because it runs on a hardware event (the real click); there is no
-- "/leavevehicle" macro command, so a secure macro button would do nothing (this
-- mirrors how ElvUI/Bartender drive their exit button). A state driver shows the
-- button ONLY while [canexitvehicle] is true, so it sits invisible the rest of
-- the time. Anchoring/state-driver setup is deferred out of combat.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local SUBADDON_NAME = "VivisnaiUI_ActionBars"

local Config  = VivisnaiUI.Config
local Anchors = VivisnaiUI.Anchors
local Colors  = VivisnaiUI.Colors
local Border  = VivisnaiUI.Border

VivisnaiUI.VehicleExit = {}
local VE = VivisnaiUI.VehicleExit

-- Blizzard's round vehicle-exit art (ships on every client).
local EXIT_UP   = "Interface/Vehicles/UI-Vehicles-Button-Exit-Up"
local EXIT_DOWN = "Interface/Vehicles/UI-Vehicles-Button-Exit-Down"

-- ============================================================
-- Config
-- ============================================================
VE.DEFAULTS = {
    enabled       = true,
    size          = 40,
    scale         = 1.0,
    anchorTo      = "screen",
    anchor        = "CENTER",
    relativePoint = "CENTER",
    x             = 580,
    y             = -370,
}

function VE:RegisterDefaults()
    Config:RegisterDefaults({ vehicleExit = VE.DEFAULTS })
end

local function cfg() return VivisnaiUI:GetProfile().vehicleExit end

-- ============================================================
-- Build (secure button + holder)
-- ============================================================
function VE:Create()
    if self.button or InCombatLockdown() then return end

    local h = CreateFrame("Frame", "VivisnaiUIVehicleExit", UIParent)
    h:SetFrameStrata("MEDIUM")
    h:SetSize(40, 40)
    self.holder = h
    Anchors:Register("VehicleExit:holder", h, {
        label    = VivisnaiUI.L["vehicle_exit"],
        category = VivisnaiUI.L["vehicle_exit"],
        fixedSize = true, -- holder sized to its button: not a match-size consumer
    })

    -- A plain button: VehicleExit() is callable from an insecure OnClick because
    -- it's triggered by a hardware event (the real click). There is no
    -- "/leavevehicle" macro command, so the secure macro route does nothing --
    -- this is how ElvUI/Bartender drive their exit button. The button's SHOWN
    -- state is still driven securely (state driver below), so it only appears
    -- while you can actually exit.
    local b = CreateFrame("Button", "VivisnaiUIVehicleExitButton", h)
    b:SetAllPoints(h)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function()
        if CanExitVehicle and not CanExitVehicle() then return end
        VehicleExit()
    end)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexture(EXIT_UP)
    b.icon = icon
    b:SetPushedTexture(EXIT_DOWN)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(icon)
    hl:SetColorTexture(1, 1, 1, 0.18)

    Border:Add(b)
    Border:SetColor(b, unpack(Colors.accent or { 0, 1, 0.6 }))
    self.button = b
end

-- ============================================================
-- Layout / visibility (combat-deferred: secure frame ops)
-- ============================================================
-- Secure visibility: shown only while a vehicle can be exited. Driving it through
-- the restricted environment keeps the show/hide (and the click) working in combat.
local VISIBILITY_RULE = "[canexitvehicle] show; hide"

function VE:Apply()
    if not self.button then self:Create() end
    if not self.button then return end
    if InCombatLockdown() then
        self._pending = true
        return
    end
    self._pending = nil
    local c = cfg()
    local size = c.size or 40
    self.holder:SetSize(size, size)
    self.holder:SetScale(c.scale or 1)
    Anchors:ApplyPoint(self.holder, c, "VehicleExit:holder")

    if self.testMode then return end -- test mode owns visibility (see SetTest)

    if c.enabled then
        RegisterStateDriver(self.button, "visibility", VISIBILITY_RULE)
        self._driven = true
    else
        if self._driven then
            UnregisterStateDriver(self.button, "visibility")
            self._driven = false
        end
        self.button:Hide()
    end
end

-- Preview the button while out of a vehicle (settings panel), so it can be
-- positioned. Drops the state driver while on, restores it on Apply when off.
function VE:SetTest(on)
    self.testMode = on
    if not self.button then self:Create() end
    if not self.button or InCombatLockdown() then return end
    if on then
        if self._driven then
            UnregisterStateDriver(self.button, "visibility")
            self._driven = false
        end
        self.button:Show()
    else
        self.button:Hide()
    end
    self:Apply()
end

function VE:OnAnchorsChanged()
    if not self.holder or InCombatLockdown() then return end
    if (cfg().anchorTo or "screen") ~= "screen" then
        Anchors:ApplyPoint(self.holder, cfg(), "VehicleExit:holder")
    end
end

-- ============================================================
-- Bootstrap
-- ============================================================
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName == SUBADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        VE:RegisterDefaults()
        VivisnaiUI:RegisterReloadCallback(function() VE:Apply() end)
        VivisnaiUI:RegisterAnchorsCallback(function() VE:OnAnchorsChanged() end)

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:SetScript("OnEvent", function(_, e)
            if e == "PLAYER_ENTERING_WORLD" then
                VE:Apply()
            elseif e == "PLAYER_REGEN_ENABLED" then
                if VE._pending then VE:Apply() end
            end
        end)
    end
end)
