-- VivisnaiUI_ActionBars: Stance bar
-- A compact bar of the player's shapeshift forms / stances, driven by the generic
-- shapeshift API so it works for every class that has them: druid forms, rogue
-- stealth, warrior stances, evoker visage, priest shadowform, etc.
--
-- Buttons are SecureActionButtonTemplate (type=spell) casting each form, so they
-- work in combat. The form *list* only changes out of combat (spec/talents), so
-- (re)building buttons and setting their attributes is always done out of combat;
-- the active-form highlight is a plain visual update and runs in combat too.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local SUBADDON_NAME = "VivisnaiUI_ActionBars"

local Config  = VivisnaiUI.Config
local Anchors = VivisnaiUI.Anchors
local Colors  = VivisnaiUI.Colors
local Border  = VivisnaiUI.Border
local AB      = VivisnaiUI.ActionBars -- reuse its grid maths (footprint + positions)

VivisnaiUI.StanceBar = {}
local SB = VivisnaiUI.StanceBar

-- ============================================================
-- Config
-- ============================================================
SB.DEFAULTS = {
    enabled        = true,
    buttonSize     = 30,   -- width
    buttonHeight   = 30,
    spacing        = 4,
    opacity        = 100,         -- bar opacity in PERCENT (see ApplyOpacity)
    -- Grid layout, same model as the action bars (reuses their grid maths).
    columns        = 12,          -- buttons per line before wrapping
    orientation    = "HORIZONTAL",
    growth         = "RIGHT",
    alignment      = "LEFT",
    borderSize     = 1,           -- fixed aesthetic default (not user-editable)
    anchorTo       = "screen",
    anchor         = "BOTTOM",
    relativePoint  = "BOTTOM",
    x              = 0,
    y              = 40,
}

function SB:RegisterDefaults()
    Config:RegisterDefaults({ stanceBar = SB.DEFAULTS })
end

local function cfg() return VivisnaiUI:GetProfile().stanceBar end

-- The secure "spell" attribute casts by spell NAME (a numeric spellID isn't cast
-- by the secure handler), so resolve the form's name from its id.
local function FormSpellName(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local n = C_Spell.GetSpellName(spellID)
        if n then return n end
    end
    if GetSpellInfo then
        return (GetSpellInfo(spellID))
    end
    return nil
end

-- ============================================================
-- Buttons
-- ============================================================
SB.buttons = {}

function SB:CreateButton(i)
    local b = CreateFrame("Button", "VivisnaiUIStanceButton" .. i, self.bar, "SecureActionButtonTemplate")
    b.id = i
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "spell")  -- the form spell (by name) is set per-build

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.05, 0.9)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon = icon

    -- Wash shown while this is the active form. White base so the accent vertex tint
    -- in UpdateActive gives a clearly-visible accent overlay (a black wash was the
    -- old invisible "nothing looks selected" bug -- same as the pet bar's).
    local active = b:CreateTexture(nil, "OVERLAY")
    active:SetAllPoints()
    active:SetColorTexture(1, 1, 1, 0.30)
    active:Hide()
    b.activeWash = active

    Border:Add(b)

    local hl = b:CreateTexture()
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetHighlightTexture(hl)

    -- Tooltip (the bare SecureActionButtonTemplate has none).
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetShapeshift(self.id)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return b
end

-- ============================================================
-- Build / layout / visuals
-- ============================================================
-- (Re)build the button list from the current forms. Creating secure buttons and
-- setting their spell attributes is forbidden in combat, so defer if needed --
-- the form list only changes out of combat anyway.
function SB:Build()
    if not self.bar then return end
    if InCombatLockdown() then
        self._pendingBuild = true
        return
    end
    self._pendingBuild = nil

    local n = (GetNumShapeshiftForms and GetNumShapeshiftForms()) or 0
    self.numForms = n
    for i = 1, n do
        local b = self.buttons[i] or self:CreateButton(i)
        self.buttons[i] = b
        local icon, _, _, spellID = GetShapeshiftFormInfo(i)
        b.icon:SetTexture(icon)
        b:SetAttribute("spell", FormSpellName(spellID) or spellID)
    end

    self.bar:SetShown(cfg().enabled and n > 0)
    self:Layout()
end

-- Center-crop the icon to the button's aspect so a rectangular button shows the
-- icon zoomed/cropped (not stretched). Base extent 0.86 trims the icon's built-in
-- border; the shorter axis is cropped further. Mirrors the action/pet bars' crop.
local ICON_BASE_EXTENT = 0.86
local function CropIcon(icon, w, h)
    if not icon then return end
    local eu, ev = ICON_BASE_EXTENT, ICON_BASE_EXTENT
    if w >= h then
        ev = ICON_BASE_EXTENT * h / w
    else
        eu = ICON_BASE_EXTENT * w / h
    end
    icon:SetTexCoord(0.5 - eu / 2, 0.5 + eu / 2, 0.5 - ev / 2, 0.5 + ev / 2)
end

function SB:Layout()
    if not self.bar then return end
    if InCombatLockdown() then
        self._pendingLayout = true
        return
    end
    self._pendingLayout = nil

    local c = cfg()
    local n = self.numForms or 0
    local w  = c.buttonSize or SB.DEFAULTS.buttonSize
    local h  = c.buttonHeight or c.buttonSize or SB.DEFAULTS.buttonSize
    local sp = c.spacing or SB.DEFAULTS.spacing

    -- Reuse the action bars' grid maths (orientation / growth / columns / alignment).
    local gridCfg = {
        buttons       = n,
        columns       = c.columns or SB.DEFAULTS.columns,
        buttonSize    = w,
        buttonHeight  = h,
        buttonSpacing = sp,
        orientation   = c.orientation or SB.DEFAULTS.orientation,
        growth        = c.growth or SB.DEFAULTS.growth,
        alignment     = c.alignment or SB.DEFAULTS.alignment,
    }
    local bpr, _, width, height = AB:GetBarFootprint(gridCfg)

    for i = 1, n do
        local b = self.buttons[i]
        b:SetSize(w, h)
        CropIcon(b.icon, w, h)
        local x, y = AB:GetGridPosition(i, n, bpr, gridCfg)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.bar, "TOPLEFT", x, y)
        Border:SetSize(b, SB.DEFAULTS.borderSize)   -- fixed border (not user-editable)
        b:Show()
    end
    for i = n + 1, #self.buttons do
        self.buttons[i]:Hide()
    end

    self.bar:SetSize((n > 0) and width or 1, (n > 0) and height or 1)
    Anchors:ApplyPoint(self.bar, c, "StanceBar:bar")
    self:ApplyOpacity()

    self:UpdateActive()
end

-- Opacity (percent) applied to the BAR frame, whose alpha multiplies the
-- buttons' own. Pure alpha, so unlike Layout it is combat-safe and never defers.
-- Range/clamping is shared with the action bars via AB:OpacityToAlpha.
function SB:ApplyOpacity()
    if not self.bar then return end
    self.bar:SetAlpha(AB:OpacityToAlpha(cfg().opacity))
end

-- Active-form highlight (visual only -> safe in combat).
function SB:UpdateActive()
    local n = self.numForms or 0
    local activeIndex = (GetShapeshiftForm and GetShapeshiftForm()) or 0
    -- Border stays black; the ACCENT wash is what marks the active form (a black wash
    -- was invisible -> nothing looked selected). Mirrors the pet bar's active marker.
    local r, g, b = Colors.BLACK[1], Colors.BLACK[2], Colors.BLACK[3]
    local ac = Colors.accent or { 0, 1, 0.6 }
    for i = 1, n do
        local btn = self.buttons[i]
        if btn then
            -- Re-fetch the form icon: Blizzard returns a DIFFERENT (active-state)
            -- icon for the current form, and the icon was only set in Build -- which
            -- doesn't run on UPDATE_SHAPESHIFT_FORM -- so it went stale until /reload.
            -- SetTexture resets the tex coords, so re-apply the aspect crop.
            local icon = GetShapeshiftFormInfo(i)
            if icon and btn.icon then
                btn.icon:SetTexture(icon)
                local w, h = btn:GetWidth(), btn:GetHeight()
                if w > 0 and h > 0 then CropIcon(btn.icon, w, h) end
            end
            if i == activeIndex then
                Border:SetColor(btn, r, g, b, 1)
                btn.activeWash:SetVertexColor(ac[1], ac[2], ac[3])
                btn.activeWash:Show()
                btn.icon:SetVertexColor(1, 1, 1)
            else
                Border:SetColor(btn, r, g, b, 0.35)
                btn.activeWash:Hide()
                btn.icon:SetVertexColor(0.65, 0.65, 0.65)
            end
        end
    end
end

-- Diagnostics (/vuistance -> /vuilog). Run it right after shifting form while the
-- highlight is "stuck" to see what Blizzard reports vs what's visually shown.
function SB:Diagnose()
    VivisnaiUI:Info("|cff00ff00=== Stance diagnose ===|r")
    VivisnaiUI:Info(string.format("numForms=%s  GetShapeshiftForm=%s  combat=%s",
        tostring(self.numForms),
        tostring(GetShapeshiftForm and GetShapeshiftForm()),
        tostring(InCombatLockdown())))
    local n = self.numForms or 0
    for i = 1, n do
        local _, isActive, isCastable, spellID = GetShapeshiftFormInfo(i)
        local btn = self.buttons[i]
        VivisnaiUI:Info(string.format("form%d: isActive=%s  spell=%s  washShown=%s",
            i, tostring(isActive), tostring(spellID),
            tostring(btn and btn.activeWash and btn.activeWash:IsShown())))
    end
    if VivisnaiUI.Console then VivisnaiUI.Console:Toggle() end
end

-- Re-anchor when the shared anchor pool changes (e.g. our target bar rebuilt).
function SB:OnAnchorsChanged()
    if not self.bar or InCombatLockdown() then return end
    if (cfg().anchorTo or "screen") ~= "screen" then
        Anchors:ApplyPoint(self.bar, cfg(), "StanceBar:bar")
    end
end

-- Settings/profile entry point.
function SB:Refresh()
    if not self.bar then return end
    self:Build()
end

function SB:CreateBar()
    if self.bar then return end
    local bar = CreateFrame("Frame", "VivisnaiUIStanceBar", UIParent)
    bar:SetFrameStrata("MEDIUM")
    bar:SetSize(1, 1)
    self.bar = bar
    Anchors:Register("StanceBar:bar", bar, {
        label    = VivisnaiUI.L["stance_bar"],
        category = VivisnaiUI.L["stance_bar"],
        fixedSize = true, -- button grid: match-size provider, not consumer
    })
end

-- ============================================================
-- Bootstrap
-- ============================================================
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName == SUBADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        SB:RegisterDefaults()
        VivisnaiUI:RegisterReloadCallback(function() SB:Refresh() end)
        VivisnaiUI:RegisterAnchorsCallback(function() SB:OnAnchorsChanged() end)

        SLASH_VUISTANCE1 = "/vuistance"
        SlashCmdList["VUISTANCE"] = function() SB:Diagnose() end

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
        self:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:SetScript("OnEvent", function(_, e)
            if e == "PLAYER_ENTERING_WORLD" then
                if not SB.bar then SB:CreateBar() end
                SB:Build()
            elseif e == "UPDATE_SHAPESHIFT_FORMS" then
                SB:Build()
            elseif e == "UPDATE_SHAPESHIFT_FORM" then
                SB:UpdateActive()
                -- On this event GetShapeshiftForm() can still report the OLD form for
                -- a frame (notably druid form->form changes), leaving the previous
                -- button highlighted; re-check next frame once it has settled.
                C_Timer.After(0, function() SB:UpdateActive() end)
            elseif e == "PLAYER_REGEN_ENABLED" then
                if SB._pendingBuild then SB:Build() end
                if SB._pendingLayout then SB:Layout() end
            end
        end)
    end
end)
