-- VivisnaiUI_ActionBars: Extra Buttons
-- The "special" buttons Blizzard shows during some quests/encounters (the Extra
-- Action Button) and in certain zones (the Zone Ability). We don't recreate these
-- secure buttons; we move Blizzard's OWN frames into a holder we position, so they
-- live where the rest of your UI is and register in the shared anchor pool.
--
-- IMPORTANT (the Bartender approach): in modern retail both the Extra Action Button
-- and the Zone Ability live inside the single container ExtraAbilityContainer (older
-- builds expose ExtraActionBarFrame directly). We reparent and reposition THAT
-- container -- NOT the inner buttons. Anchoring ExtraActionButton1 directly fails:
-- the container stays owned by Blizzard's Edit Mode managed-frame system, which keeps
-- snapping it back and HIDING it, so the button never shows.
--
-- The key step is unregistering the container from
-- UIParentBottomManagedFrameContainer.showingFrames so Edit Mode stops owning it.
-- Blizzard re-adds it whenever it recomputes anchors, so we also hook
-- ApplySystemAnchor to re-remove it.
--
-- Repositioning these (protected/managed) frames is forbidden in combat, so it's
-- deferred to PLAYER_REGEN_ENABLED. `ignoreFramePositionManager` + a SetPoint hook
-- keep Blizzard's frame manager from snapping them back to the default spot.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local SUBADDON_NAME = "VivisnaiUI_ActionBars"

local Config  = VivisnaiUI.Config
local Anchors = VivisnaiUI.Anchors
local Colors  = VivisnaiUI.Colors
local Fonts   = VivisnaiUI.Fonts

VivisnaiUI.ExtraButtons = {}
local EB = VivisnaiUI.ExtraButtons

-- ============================================================
-- Config
-- ============================================================
EB.DEFAULTS = {
    enabled       = false,   -- take over the extra/zone buttons' position
    scale         = 1.0,
    anchorTo      = "screen",
    anchor        = "CENTER",
    relativePoint = "CENTER",
    x             = 490,
    y             = -440,
}

function EB:RegisterDefaults()
    Config:RegisterDefaults({ extraButtons = EB.DEFAULTS })
end

local function cfg() return VivisnaiUI:GetProfile().extraButtons end

-- The Blizzard container that holds BOTH the Extra Action Button and the Zone
-- Ability. Modern retail nests both inside ExtraAbilityContainer; older builds expose
-- ExtraActionBarFrame directly. We move this one frame (the way Bartender does).
-- Re-evaluated on each call so a lazily-created container gets picked up later.
local function extraContainer()
    return _G.ExtraAbilityContainer or _G.ExtraActionBarFrame
end

-- ============================================================
-- Holder
-- ============================================================
function EB:CreateHolder()
    if self.holder then return end
    local h = CreateFrame("Frame", "VivisnaiUIExtraButtons", UIParent)
    h:SetFrameStrata("MEDIUM")
    h:SetSize(52, 52)
    self.holder = h
    Anchors:Register("ExtraButtons:holder", h, {
        label    = VivisnaiUI.L["extra_button"],
        category = VivisnaiUI.L["extra_button"],
        fixedSize = true, -- holder sized to its special button: not a match-size consumer
    })

    -- Preview placeholder: the real extra/zone buttons only appear during specific
    -- quests/encounters/zones, so this dummy lets you see and position the holder
    -- when nothing is active. Shown only in test mode.
    local p = CreateFrame("Frame", nil, h, "BackdropTemplate")
    p:SetAllPoints()
    p:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1,
    })
    p:SetBackdropColor(0, 0, 0, 0.6)
    p:SetBackdropBorderColor(unpack(Colors.accent or { 0, 1, 0.6 }))
    local icon = p:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexture(134400) -- generic spell icon
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local txt = p:CreateFontString(nil, "OVERLAY")
    txt:SetFont(Fonts:Regular(), 9, "OUTLINE")
    txt:SetPoint("BOTTOM", 0, 2)
    txt:SetText(VivisnaiUI.L["extra_button"])
    p:Hide()
    h.preview = p
end

-- Toggle the preview placeholder (from the settings panel).
function EB:SetTest(on)
    self.testMode = on
    if not self.holder then self:CreateHolder() end
    if self.holder and self.holder.preview then
        self.holder.preview:SetShown(on)
    end
    self:Apply()
end

-- Strip Edit Mode's per-instance overrides so the container behaves like a plain
-- frame. Edit Mode replaces SetPoint/ClearAllPoints/SetScale on the INSTANCE with
-- managed-frame versions that re-anchor it to the bottom container; removing the
-- instance methods restores the native Frame methods. It also kills the OnShow/OnHide
-- scripts that re-register the container with the managed system when the button pops
-- (the reason the button vanished). Done once, BEFORE we hook SetPoint.
function EB:Detach(c)
    if c.__vuiDetached then return end
    c.ClearAllPoints = nil
    c.SetPoint       = nil
    c.SetScale       = nil
    if c == _G.ExtraAbilityContainer then
        c:SetScript("OnShow", nil)
        c:SetScript("OnHide", nil)
    end
    c.__vuiDetached = true
end

-- Is there actually an extra/zone ability active right now? Once we pull the container
-- out of the managed system, Blizzard stops driving its SHOWN state (in retail
-- showingFrames controls visibility, not just position), so we must drive it ourselves
-- off the real content -- otherwise the container stays hidden and the button with it.
local function hasContent()
    if HasExtraActionBar and HasExtraActionBar() then return true end
    if _G.ExtraActionButton1 and _G.ExtraActionButton1:IsShown() then return true end
    if _G.ZoneAbilityFrame and _G.ZoneAbilityFrame:IsShown() then return true end
    return false
end

-- Reparent + anchor the Blizzard container to our holder, and pull it out of Edit
-- Mode's managed-frame system so it stops snapping/hiding the buttons.
function EB:PositionFrame()
    local c = extraContainer()
    if not c or not self.holder or InCombatLockdown() then return end
    self._applying = true
    pcall(function()
        -- Stop Blizzard's bottom managed-frame container from owning this frame.
        if _G.UIParentBottomManagedFrameContainer
           and _G.UIParentBottomManagedFrameContainer.showingFrames then
            _G.UIParentBottomManagedFrameContainer.showingFrames[c] = nil
        end
        c.ignoreFramePositionManager = true
        c:SetToplevel(false)
        c:SetParent(self.holder)
        c:ClearAllPoints()
        c:SetPoint("CENTER", self.holder, "CENTER", 0, 0)
        c:SetScale(cfg().scale or 1)
        -- We now own visibility: show only when there's a real ability (avoids a
        -- stray empty/artwork container the rest of the time). Killing the container's
        -- OnShow also killed its internal Layout, which (a) re-parents the child
        -- ExtraActionBarFrame into the container and (b) fades it in (alpha 0 -> 1).
        -- Without that Layout, ExtraActionBarFrame ends up orphaned (parent=none) at
        -- alpha 0, so the button renders fully transparent. We redo it by hand.
        local showExtra = HasExtraActionBar and HasExtraActionBar()
        c:SetShown(showExtra or hasContent())
        local f = _G.ExtraActionBarFrame
        if f and f ~= c then
            if showExtra then
                f:SetParent(c)
                f:ClearAllPoints()
                f:SetPoint("CENTER", c, "CENTER", 0, 0)
                f:SetAlpha(1)
                f:Show()
            else
                f:Hide()
            end
        end
        -- Hide the decorative frame artwork (the octagonal "style" border). On beta
        -- builds it's an unfinished "PH" placeholder texture; Bartender exposes this as
        -- hideArtwork via ExtraActionBarFrame.button.style.
        local b = _G.ExtraActionButton1
        if b and b.style then b.style:SetShown(false) end
    end)
    self._applying = false
end

function EB:Attach()
    if InCombatLockdown() then
        self._pending = true
        return
    end
    self._pending = nil
    local c = extraContainer()
    if not c then return end
    -- Order matters (matches Bartender): strip Edit Mode's overrides/scripts FIRST,
    -- then hook SetPoint so the hook wraps the restored native method.
    self:Detach(c)
    -- Re-assert our position if Blizzard repositions the container (zone/edit/login),
    -- guarded against recursion and ignored while disabled. ApplySystemAnchor is where
    -- Blizzard re-adds the frame to the managed container, so we re-remove it there.
    if not c.__vuiExtraHooked then
        hooksecurefunc(c, "SetPoint", function()
            if EB._applying or not cfg().enabled then return end
            EB:PositionFrame()
        end)
        if c.ApplySystemAnchor then
            hooksecurefunc(c, "ApplySystemAnchor", function()
                if EB._applying or not cfg().enabled then return end
                EB:PositionFrame()
            end)
        end
        c.__vuiExtraHooked = true
    end
    self:PositionFrame()
end

-- Live-apply (settings / profile / events). Disabling only restores Blizzard's own
-- layout after a /reload (we don't move the frames back live).
function EB:Apply()
    if not self.holder then return end
    if InCombatLockdown() then
        -- self.holder parents Blizzard's protected extra/zone ability container,
        -- so moving it in combat is blocked even though the holder itself isn't secure.
        self._pending = true
        return
    end
    Anchors:ApplyPoint(self.holder, cfg(), "ExtraButtons:holder")
    if cfg().enabled then
        self:Attach()
    end
end

function EB:OnAnchorsChanged()
    if not self.holder or InCombatLockdown() then return end
    if (cfg().anchorTo or "screen") ~= "screen" then
        Anchors:ApplyPoint(self.holder, cfg(), "ExtraButtons:holder")
        if cfg().enabled then self:Attach() end
    end
end

-- ============================================================
-- Diagnostics (/vuieb -> output goes to /vuilog)
-- ============================================================
local function frameState(f)
    if not f then return "NIL" end
    local p = f:GetParent()
    return string.format("%s vis=%s a=%.2f parent=%s %dx%d",
        f:IsShown() and "shown" or "hidden",
        tostring(f:IsVisible()),
        f:GetAlpha(),
        p and (p:GetName() or "anon") or "none",
        math.floor(f:GetWidth() or 0),
        math.floor(f:GetHeight() or 0))
end

function EB:Diagnose()
    local c = extraContainer()
    VivisnaiUI:Info("|cff00ff00=== ExtraButtons diagnose ===|r")
    VivisnaiUI:Info("enabled=" .. tostring(cfg().enabled)
        .. " test=" .. tostring(self.testMode)
        .. " combat=" .. tostring(InCombatLockdown()))
    VivisnaiUI:Info("HasExtraActionBar=" .. tostring(HasExtraActionBar and HasExtraActionBar()))
    VivisnaiUI:Info("container(" .. (c and c:GetName() or "NIL") .. "): " .. frameState(c))
    VivisnaiUI:Info("ExtraActionBarFrame: " .. frameState(_G.ExtraActionBarFrame))
    VivisnaiUI:Info("ExtraActionButton1: " .. frameState(_G.ExtraActionButton1))
    VivisnaiUI:Info("ZoneAbilityFrame: " .. frameState(_G.ZoneAbilityFrame))
    VivisnaiUI:Info("holder: " .. frameState(self.holder))
    if c then
        local pt = { c:GetPoint(1) }
        local rel = pt[2]
        VivisnaiUI:Info("container point: " .. tostring(pt[1])
            .. " -> " .. (rel and (rel:GetName() or "anon") or "nil")
            .. " " .. tostring(pt[3]))
        VivisnaiUI:Info("detached=" .. tostring(c.__vuiDetached)
            .. " hooked=" .. tostring(c.__vuiExtraHooked)
            .. " inManaged=" .. tostring(_G.UIParentBottomManagedFrameContainer
                and _G.UIParentBottomManagedFrameContainer.showingFrames
                and _G.UIParentBottomManagedFrameContainer.showingFrames[c] ~= nil))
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
        EB:RegisterDefaults()
        VivisnaiUI:RegisterReloadCallback(function() EB:Apply() end)
        VivisnaiUI:RegisterAnchorsCallback(function() EB:OnAnchorsChanged() end)

        -- Diagnostics command; output lands in /vuilog.
        SLASH_VUIEB1 = "/vuieb"
        SlashCmdList["VUIEB"] = function()
            EB:Diagnose()
            if VivisnaiUI.Console then VivisnaiUI.Console:Toggle() end
        end

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("UPDATE_EXTRA_ACTIONBAR")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("UNIT_ENTERED_VEHICLE")
        self:RegisterEvent("UNIT_EXITED_VEHICLE")
        self:SetScript("OnEvent", function(_, e)
            if e == "PLAYER_ENTERING_WORLD" then
                if not EB.holder then EB:CreateHolder() end
                EB:Apply()
            elseif e == "PLAYER_REGEN_ENABLED" then
                if EB._pending then EB:Apply() end
            else
                -- extra/zone/vehicle changed: re-assert our position if enabled.
                if cfg().enabled then EB:Apply() end
            end
        end)
    end
end)
