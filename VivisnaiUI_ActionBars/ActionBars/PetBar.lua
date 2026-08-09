-- VivisnaiUI_ActionBars: Pet bar
-- A compact bar of the player's pet action slots (hunter pet, warlock demon,
-- DK ghoul, mage elemental, ...). Each slot can be an ability, a command
-- (Attack/Follow/Move To) or a stance (Assist/Defensive/Passive).
--
-- Buttons are built on Blizzard's PetActionButtonTemplate (the ElvUI/Dominos
-- approach), restyled to our flat look. The template carries Blizzard's own secure
-- click logic, so LEFT click casts the slot and RIGHT click toggles the slot's
-- auto-cast -- both run as untainted Blizzard code, so they work in combat. We
-- must NOT call TogglePetAutocast ourselves: it is a protected function in 12.0
-- and doing so triggers an "action blocked" error. A bare SecureActionButton with
-- type="pet" does NOT toggle auto-cast in 12.0 -- only the template's handler does.
-- PET_BAR_UPDATE fires on the toggle and our visual refresh picks up the state.
--
-- Auto-cast indication: only `autoCastEnabled` (auto-cast currently ON) shows, via
-- our pulsing accent shine. We deliberately do NOT show a static "autocastable"
-- overlay (the UI-AutoCastableOverlay corner art looked bad).
--
-- The slot *list* only changes out of combat (pet summon/dismiss/spec), so
-- (re)building buttons + setting their secure attributes is always done out of
-- combat; cooldown / auto-cast / active highlights are plain visual updates and
-- run in combat too.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local SUBADDON_NAME = "VivisnaiUI_ActionBars"

local Config  = VivisnaiUI.Config
local Anchors = VivisnaiUI.Anchors
local Colors  = VivisnaiUI.Colors
local Border  = VivisnaiUI.Border
local Fonts   = VivisnaiUI.Fonts
local AB      = VivisnaiUI.ActionBars -- reuse its keybind-text shortener

VivisnaiUI.PetBar = {}
local PB = VivisnaiUI.PetBar
local NUM_SLOTS = _G.NUM_PET_ACTION_SLOTS or 10

-- ============================================================
-- Config
-- ============================================================
PB.DEFAULTS = {
    enabled        = true,
    buttonSize     = 37,   -- width
    buttonHeight   = 23,
    spacing        = 4,
    opacity        = 100,         -- bar opacity in PERCENT (see ApplyOpacity)
    -- Grid layout, same model as the action bars (slots reuse their grid maths).
    columns        = NUM_SLOTS,   -- buttons per line before wrapping
    orientation    = "HORIZONTAL",
    growth         = "RIGHT",
    alignment      = "LEFT",
    borderSize     = 1,           -- fixed aesthetic default (not user-editable)
    anchorTo       = "screen",
    anchor         = "BOTTOM",
    relativePoint  = "BOTTOM",
    x              = 0,
    y              = 20,
}

function PB:RegisterDefaults()
    Config:RegisterDefaults({ petBar = PB.DEFAULTS })
end

local function cfg() return VivisnaiUI:GetProfile().petBar end

-- ============================================================
-- Auto-cast shine (pulsing gold glow while auto-cast is ON)
-- We drive our own glow rather than Blizzard's AutoCastShine/AutoCastOverlay (that
-- region's API changed in 12.0 and wouldn't reliably show). Built like the action
-- buttons' proc glow: a frame SetAllPoints the button (so it scales exactly) with a
-- gold inner fill + edge bars, created in CreateButton.
-- ============================================================
-- All active glows pulse from ONE shared clock (GetTime) so they're perfectly in
-- sync, instead of each running its own AnimationGroup from its own start time.
PB._shining = {} -- set of active glow frames
local SHINE_PERIOD = 1.7
local shineTicker = CreateFrame("Frame")
shineTicker:Hide()
shineTicker:SetScript("OnUpdate", function()
    -- Subtle 0.15 .. 0.5 sine pulse, same phase for every glow.
    local a = 0.15 + 0.175 * (1 + math.sin(GetTime() * (math.pi * 2 / SHINE_PERIOD)))
    for glow in pairs(PB._shining) do glow:SetAlpha(a) end
end)

local function StartShine(b)
    if not b.shineGlow then return end
    b.shineGlow:Show()
    PB._shining[b.shineGlow] = true
    shineTicker:Show()
end

local function StopShine(b)
    if not b.shineGlow then return end
    PB._shining[b.shineGlow] = nil
    b.shineGlow:SetAlpha(1)
    b.shineGlow:Hide()
    if not next(PB._shining) then shineTicker:Hide() end
end

-- ============================================================
-- Buttons
-- ============================================================
PB.buttons = {}

-- We build on Blizzard's PetActionButtonTemplate (the same approach ElvUI/Dominos
-- use) rather than a bare SecureActionButtonTemplate. The template carries all of
-- Blizzard's own secure click logic, including the RIGHT-click auto-cast toggle --
-- which runs as untainted Blizzard code, so it works in combat without us ever
-- calling the protected TogglePetAutocast. A plain SecureActionButton with
-- type="pet" does NOT toggle auto-cast in 12.0; only the template's handler does.
-- We just restyle the template's regions to our flat look.
local function ResolveRegion(b, key, suffix)
    if b[key] then return b[key] end
    local name = b:GetName()
    return name and _G[name .. suffix] or nil
end

function PB:CreateButton(i)
    local name = "VivisnaiUIPetButton" .. i
    local b = CreateFrame("CheckButton", name, self.bar, "PetActionButtonTemplate")
    b.id = i
    b:SetID(i)
    b.commandName = "BONUSACTIONBUTTON" .. i
    -- The template's own OnUpdate does range-tinting / flash that would fight our
    -- flat styling (and assumes regions we strip). We update visuals from events,
    -- so drop it. This is an insecure script; removing it doesn't affect clicks.
    b:SetScript("OnUpdate", nil)
    -- Also stop the template mixin's OnEvent: on pet events it re-anchors/re-sizes
    -- its own regions (which kept resetting our icon to a fixed size â€” the "icon
    -- doesn't grow, black borders appear" bug). We drive all visuals ourselves from
    -- our boot frame's events; the secure auto-cast click handler is unaffected
    -- (clicks aren't events).
    b:UnregisterAllEvents()
    -- Belt-and-suspenders: pin the secure cast to this slot. (The template uses
    -- GetID() for both the cast and the auto-cast toggle; setting these too just
    -- guarantees the right slot and doesn't disturb the template's click scripts.)
    b:SetAttribute("type", "pet")
    b:SetAttribute("action", i)

    -- Strip Blizzard's chrome so only our flat style shows.
    local normal = ResolveRegion(b, "NormalTexture", "NormalTexture2")
        or (b.GetNormalTexture and b:GetNormalTexture())
    if normal then normal:SetTexture(nil); normal:Hide() end
    local hotkey = ResolveRegion(b, "HotKey", "HotKey"); if hotkey then hotkey:Hide() end
    local nameFS = ResolveRegion(b, "Name", "Name");     if nameFS then nameFS:Hide() end
    local flash  = ResolveRegion(b, "Flash", "Flash");   if flash  then flash:SetTexture(nil) end
    -- Hide the rest of the template's decorative art we don't use (the stray "new
    -- action" flash, slot art, spell-highlight glow, the template's own border and
    -- autocast frame) so none of it shows over our flat style.
    for _, key in ipairs({ "NewActionTexture", "SlotArt", "SlotBackground", "Border",
                           "SpellHighlightTexture", "CooldownFlash", "AutoCastOverlay" }) do
        local region = b[key]
        if region then
            if region.SetTexture then region:SetTexture(nil) end
            if region.Hide then region:Hide() end
        end
    end
    if b.SpellHighlightAnim and b.SpellHighlightAnim.Stop then b.SpellHighlightAnim:Stop() end

    -- Background behind the icon.
    local bg = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.05, 0.9)

    -- Our OWN icon texture (anchored to fill) rather than the template's, which the
    -- mixin re-anchors. Hide the template's icon so it doesn't show underneath.
    local tmplIcon = ResolveRegion(b, "icon", "Icon")
    if tmplIcon then tmplIcon:SetTexture(nil); tmplIcon:Hide() end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon = icon -- TexCoord (aspect-correct crop) is set in Layout, per button size

    -- Reuse the template's cooldown swipe.
    local cd = ResolveRegion(b, "cooldown", "Cooldown")
    if cd then
        cd:ClearAllPoints()
        cd:SetPoint("TOPLEFT", 2, -2)
        cd:SetPoint("BOTTOMRIGHT", -2, 2)
        cd:SetDrawEdge(true)
        cd:SetDrawSwipe(true)
        cd:SetSwipeColor(0, 0, 0, 0.55)
    end
    b.cooldownFrame = cd

    -- Wash shown while this slot is the active form/command (Assist/Defensive/...).
    local active = b:CreateTexture(nil, "ARTWORK", nil, 2)
    active:SetAllPoints()
    active:SetColorTexture(1, 1, 1, 0.30)
    active:Hide()
    b.activeWash = active

    Border:Add(b)

    -- No static "autocastable" overlay: the UI-AutoCastableOverlay art (four yellow
    -- corner flourishes) looked bad. The only auto-cast indicator is the pulsing
    -- shine below, shown when auto-cast is actually ON. Hide the template's own
    -- autocastable region if it exists so it doesn't show either.
    local tmplAuto = ResolveRegion(b, "AutoCastable", "AutoCastable")
    if tmplAuto then
        if tmplAuto.SetTexture then tmplAuto:SetTexture(nil) end
        tmplAuto:Hide()
    end

    -- Hide the template's own shine region (its API changed in 12.0 and won't show
    -- reliably) -- we render our own pulsing accent glow instead.
    if b.AutoCastShine then b.AutoCastShine:Hide() end

    -- Auto-cast glow: a frame matching the button (SetAllPoints, so it scales
    -- exactly) with a soft gold inner fill + gold edge bars (ADD blend). Built like
    -- the action buttons' proc glow rather than a border texture (whose transparent
    -- margin made the glow render smaller than the button).
    local gold = Colors.goldEdge or { 1, 0.82, 0, 1 }
    local glowFrame = CreateFrame("Frame", nil, b)
    glowFrame:SetAllPoints(b)
    glowFrame:SetFrameLevel(b:GetFrameLevel() + 3)

    local innerGlow = glowFrame:CreateTexture(nil, "ARTWORK")
    innerGlow:SetAllPoints()
    innerGlow:SetColorTexture(unpack(gold))
    innerGlow:SetAlpha(0.2)
    innerGlow:SetBlendMode("ADD")

    local edge = 1.5
    -- Top/bottom span the full width and own the corners.
    local gTop = glowFrame:CreateTexture(nil, "OVERLAY")
    gTop:SetPoint("TOPLEFT"); gTop:SetPoint("TOPRIGHT"); gTop:SetHeight(edge)
    gTop:SetColorTexture(unpack(gold)); gTop:SetBlendMode("ADD")
    local gBot = glowFrame:CreateTexture(nil, "OVERLAY")
    gBot:SetPoint("BOTTOMLEFT"); gBot:SetPoint("BOTTOMRIGHT"); gBot:SetHeight(edge)
    gBot:SetColorTexture(unpack(gold)); gBot:SetBlendMode("ADD")
    -- Left/right are inset by `edge` top & bottom so they don't overlap the
    -- horizontal bars at the corners (ADD blend would double the brightness there).
    local gLeft = glowFrame:CreateTexture(nil, "OVERLAY")
    gLeft:SetPoint("TOPLEFT", glowFrame, "TOPLEFT", 0, -edge)
    gLeft:SetPoint("BOTTOMLEFT", glowFrame, "BOTTOMLEFT", 0, edge)
    gLeft:SetWidth(edge)
    gLeft:SetColorTexture(unpack(gold)); gLeft:SetBlendMode("ADD")
    local gRight = glowFrame:CreateTexture(nil, "OVERLAY")
    gRight:SetPoint("TOPRIGHT", glowFrame, "TOPRIGHT", 0, -edge)
    gRight:SetPoint("BOTTOMRIGHT", glowFrame, "BOTTOMRIGHT", 0, edge)
    gRight:SetWidth(edge)
    gRight:SetColorTexture(unpack(gold)); gRight:SetBlendMode("ADD")

    -- Pulse is driven by the shared shineTicker (see StartShine), not a per-button
    -- AnimationGroup, so all glows pulse in sync.
    glowFrame:Hide()
    b.shineGlow = glowFrame

    local hl = b:CreateTexture()
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetHighlightTexture(hl)

    -- Match the normal action buttons' press feedback. The template's own pushed/
    -- checked textures showed as a yellow square in the corner, so replace them: a
    -- fully-transparent checked texture (no toggle highlight) + a dark "pushed"
    -- overlay inset to fill, exactly like CreateActionButton.
    local checkedTex = b:CreateTexture(nil, "OVERLAY")
    checkedTex:SetColorTexture(0, 0, 0, 0)
    b:SetCheckedTexture(checkedTex)

    local pushed = b:CreateTexture()
    pushed:SetPoint("TOPLEFT", 2, -2)
    pushed:SetPoint("BOTTOMRIGHT", -2, 2)
    pushed:SetColorTexture(unpack(Colors.actionBtnPressed or { 0, 0, 0, 0.30 }))
    b:SetPushedTexture(pushed)

    -- Keybind text (top-left), styled like the action buttons. Font size + text are
    -- set in Layout/UpdateKeybind (size depends on the live button dimensions).
    local kb = b:CreateFontString(nil, "OVERLAY")
    kb:SetFont(Fonts:Regular(), 9, "OUTLINE") -- default; Layout rescales to button
    kb:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    kb:SetTextColor(unpack(Colors.actionBtnKeybind or { 0.8, 0.8, 0.8, 1 }))
    kb:SetShadowOffset(1, -1)
    kb:SetShadowColor(0, 0, 0, 0.8)
    kb:SetText("")
    b.keybindText = kb

    -- Tooltip (the template's own was lost when we unregistered its events).
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetPetAction(self.id)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return b
end

-- Keybind text for a pet slot â€” the default pet binding is BONUSACTIONBUTTON<i>.
function PB:UpdateKeybind(b)
    if not b or not b.keybindText then return end
    local key = GetBindingKey("BONUSACTIONBUTTON" .. b.id)
    local short = (AB and AB.ShortenKeyText) and AB:ShortenKeyText(key) or (key or "")
    b.keybindText:SetText(short)
end

function PB:UpdateAllKeybinds()
    local n = self.numSlots or 0
    for i = 1, n do
        if self.buttons[i] then self:UpdateKeybind(self.buttons[i]) end
    end
end

-- ============================================================
-- Per-button visual refresh (safe in combat)
-- ============================================================
function PB:UpdateButton(b)
    if not b then return end
    local i = b.id
    local name, texture, isToken, isActive, autoCastAllowed, autoCastEnabled = GetPetActionInfo(i)

    if b.icon then
        if isToken then
            b.icon:SetTexture(_G[texture] or texture)
        else
            b.icon:SetTexture(texture)
        end

        -- Usable -> full colour; unusable -> desaturated/dimmed icon.
        local usable = (GetPetActionSlotUsable and GetPetActionSlotUsable(i)) ~= false
        b.icon:SetDesaturated(not usable)
        b.icon:SetVertexColor(usable and 1 or 0.5, usable and 1 or 0.5, usable and 1 or 0.5)
    end

    -- Active highlight (the current pet stance/command). The border stays black; the
    -- accent-tinted wash is what marks the selected attitude (a black wash was
    -- invisible).
    local ac = Colors.accent or { 0, 1, 0.6 }
    if isActive then
        Border:SetColor(b, Colors.black[1], Colors.black[2], Colors.black[3], 1)
        b.activeWash:SetVertexColor(ac[1], ac[2], ac[3])
        b.activeWash:Show()
    else
        Border:SetColor(b, Colors.black[1], Colors.black[2], Colors.black[3], 0.45)
        b.activeWash:Hide()
    end

    -- Auto-cast: pulsing gold glow only while it's actually ON (no static overlay).
    if autoCastEnabled then
        StartShine(b)
    else
        StopShine(b)
    end

    self:UpdateCooldown(b)
end

-- Cooldown is its own pass (PET_BAR_UPDATE_COOLDOWN). In 12.0 pet cooldown
-- values can be "secret" in combat and SetCooldown rejects them from tainted
-- code, so guard the call so a rejected value never errors the whole refresh.
function PB:UpdateCooldown(b)
    if not b.cooldownFrame then return end
    local start, duration = GetPetActionCooldown(b.id)
    pcall(b.cooldownFrame.SetCooldown, b.cooldownFrame, start or 0, duration or 0)
end

-- ============================================================
-- Build / layout / visuals
-- ============================================================
-- (Re)build the button list from the current pet slots. Creating secure buttons
-- and setting their attributes is forbidden in combat, so defer if needed -- the
-- slot list only changes out of combat anyway.
function PB:Build()
    if not self.bar then return end
    if InCombatLockdown() then
        self._pendingBuild = true
        return
    end
    self._pendingBuild = nil

    local hasBar = (PetHasActionBar and PetHasActionBar()) and UnitExists("pet")

    -- Count slots that actually have something (ability/command/stance).
    local n = 0
    if hasBar then
        for i = 1, NUM_SLOTS do
            local name, texture = GetPetActionInfo(i)
            if name or texture then n = i end  -- keep up to the last filled slot
        end
    end
    self.numSlots = n

    for i = 1, n do
        local b = self.buttons[i] or self:CreateButton(i)
        self.buttons[i] = b
        self:UpdateButton(b)
    end

    self.bar:SetShown((cfg().enabled and hasBar and n > 0) and true or false)
    self:Layout()
end

-- Center-crop the icon to the button's aspect ratio so a rectangular button shows
-- the icon zoomed/cropped (not stretched). Base crop 0.86 trims the icon's built-in
-- border; the shorter axis is cropped further. Mirrors the action bars' icon crop.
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

function PB:Layout()
    if not self.bar then return end
    if InCombatLockdown() then
        self._pendingLayout = true
        return
    end
    self._pendingLayout = nil

    local c = cfg()
    local n = self.numSlots or 0
    local w  = c.buttonSize or PB.DEFAULTS.buttonSize
    local h  = c.buttonHeight or c.buttonSize or PB.DEFAULTS.buttonSize
    local sp = c.spacing or PB.DEFAULTS.spacing
    local kf = math.max(math.floor(13 * (math.min(w, h) / 36) + 0.5), 9) -- keybind font

    -- Reuse the action bars' grid maths so the pet bar gets the same orientation /
    -- growth / columns / alignment behaviour from a single implementation.
    local gridCfg = {
        buttons       = n,
        columns       = c.columns or PB.DEFAULTS.columns,
        buttonSize    = w,
        buttonHeight  = h,
        buttonSpacing = sp,
        orientation   = c.orientation or PB.DEFAULTS.orientation,
        growth        = c.growth or PB.DEFAULTS.growth,
        alignment     = c.alignment or PB.DEFAULTS.alignment,
    }
    local bpr, _, width, height = AB:GetBarFootprint(gridCfg)

    for i = 1, n do
        local b = self.buttons[i]
        b:SetSize(w, h)
        CropIcon(b.icon, w, h)
        if b.keybindText then
            b.keybindText:SetFont(Fonts:Regular(), kf, "OUTLINE")
            self:UpdateKeybind(b)
        end
        local x, y = AB:GetGridPosition(i, n, bpr, gridCfg)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.bar, "TOPLEFT", x, y)
        Border:SetSize(b, PB.DEFAULTS.borderSize)   -- fixed border (not user-editable)
        b:Show()
    end
    for i = n + 1, #self.buttons do
        StopShine(self.buttons[i]) -- drop stale glows from the shared pulse set
        self.buttons[i]:Hide()
    end

    self.bar:SetSize((n > 0) and width or 1, (n > 0) and height or 1)
    Anchors:ApplyPoint(self.bar, c, "PetBar:bar")
    self:ApplyOpacity()
end

-- Opacity (percent) applied to the BAR frame, whose alpha multiplies the
-- buttons' own (usable/unusable/auto-cast states own their button alpha). Pure
-- alpha, so unlike Layout it is combat-safe and never defers. Range/clamping is
-- shared with the action bars via AB:OpacityToAlpha.
function PB:ApplyOpacity()
    if not self.bar then return end
    self.bar:SetAlpha(AB:OpacityToAlpha(cfg().opacity))
end

-- Refresh every visible button's visuals (icons / auto-cast / active). Safe in
-- combat -- it only touches non-protected visual state.
function PB:UpdateAll()
    local n = self.numSlots or 0
    for i = 1, n do
        if self.buttons[i] then self:UpdateButton(self.buttons[i]) end
    end
end

function PB:UpdateCooldowns()
    local n = self.numSlots or 0
    for i = 1, n do
        if self.buttons[i] then self:UpdateCooldown(self.buttons[i]) end
    end
end

-- Re-anchor when the shared anchor pool changes (e.g. an action bar rebuilt).
function PB:OnAnchorsChanged()
    if not self.bar or InCombatLockdown() then return end
    if (cfg().anchorTo or "screen") ~= "screen" then
        Anchors:ApplyPoint(self.bar, cfg(), "PetBar:bar")
    end
end

-- Settings/profile entry point.
function PB:Refresh()
    if not self.bar then return end
    self:Build()
end

function PB:CreateBar()
    if self.bar then return end
    local bar = CreateFrame("Frame", "VivisnaiUIPetBar", UIParent)
    bar:SetFrameStrata("MEDIUM")
    bar:SetSize(1, 1)
    self.bar = bar
    Anchors:Register("PetBar:bar", bar, {
        label    = VivisnaiUI.L["pet_bar"],
        category = VivisnaiUI.L["pet_bar"],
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
        PB:RegisterDefaults()
        VivisnaiUI:RegisterReloadCallback(function() PB:Refresh() end)
        VivisnaiUI:RegisterAnchorsCallback(function() PB:OnAnchorsChanged() end)

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("UNIT_PET")
        self:RegisterEvent("PET_UI_UPDATE")
        self:RegisterEvent("PET_BAR_UPDATE")
        self:RegisterEvent("PET_BAR_UPDATE_COOLDOWN")
        self:RegisterEvent("PET_BAR_UPDATE_USABLE")
        self:RegisterEvent("PLAYER_CONTROL_LOST")
        self:RegisterEvent("PLAYER_CONTROL_GAINED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("UPDATE_BINDINGS")
        self:SetScript("OnEvent", function(_, e, arg1)
            if e == "PLAYER_ENTERING_WORLD" then
                if not PB.bar then PB:CreateBar() end
                PB:Build()
            elseif e == "UNIT_PET" then
                if arg1 == "player" then PB:Build() end
            elseif e == "PET_UI_UPDATE" or e == "PLAYER_CONTROL_LOST" or e == "PLAYER_CONTROL_GAINED" then
                PB:Build()
            elseif e == "PET_BAR_UPDATE" or e == "PET_BAR_UPDATE_USABLE" then
                PB:UpdateAll()
            elseif e == "PET_BAR_UPDATE_COOLDOWN" then
                PB:UpdateCooldowns()
            elseif e == "UPDATE_BINDINGS" then
                PB:UpdateAllKeybinds()
            elseif e == "PLAYER_REGEN_ENABLED" then
                if PB._pendingBuild then PB:Build() end
                if PB._pendingLayout then PB:Layout() end
            end
        end)
    end
end)
