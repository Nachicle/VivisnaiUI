-- VivisnaiUI Action Bars Module
-- Handles action bar customization and display

local SUBADDON_NAME = ...   -- "VivisnaiUI_ActionBars" (passed by the loader)
local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

local ActionBars = {}
VivisnaiUI.ActionBars = ActionBars
local Colors = VivisnaiUI.Colors
local Border = VivisnaiUI.Border
local Fonts  = VivisnaiUI.Fonts

-- Resolve a bar's button height. buttonHeight is optional and defaults to
-- buttonSize so existing (square) bars keep working; only when the height slider
-- is set does it diverge, allowing non-square aspect ratios.
local function ButtonHeight(config)
    return config.buttonHeight or config.buttonSize
end

-- Border alpha for occupied vs empty (faded) slots.
local BORDER_ALPHA     = 0.90
local BORDER_DIM_ALPHA = 0.35

-- Action bar borders are always black (fixed for a clean, consistent look).
function ActionBars:GetBorderRGB()
    return Colors.black[1], Colors.black[2], Colors.black[3]
end

ActionBars.bars = {}
ActionBars.initialized = false

-- ============================================================
-- Module colors
-- ============================================================
-- The action-button palette is specific to this module, so we register it onto
-- the shared Colors table here. Accent-derived entries read the accent that is
-- live when this subaddon loads (the base addon has already applied the class
-- theme by then). Call SetupColors() again after a theme change + rebuild.
function ActionBars:SetupColors()
    local accent = Colors.accent or { 0, 1, 0.6 }
    local r, g, b = accent[1], accent[2], accent[3]

    -- Button surface
    Colors.actionBtnBg        = Colors.actionBtnBg        or { 0.05, 0.05, 0.05, 0.90 }
    Colors.actionBtnTopEdge   = Colors.actionBtnTopEdge   or { 1, 1, 1, 0.06 }
    Colors.actionBtnBotEdge   = Colors.actionBtnBotEdge   or { 0, 0, 0, 0.40 }
    Colors.actionBtnNormal    = Colors.actionBtnNormal    or { 0, 0, 0, 0 }
    Colors.actionBtnHighlight = Colors.actionBtnHighlight or { 1, 1, 1, 0.15 }
    Colors.actionBtnPressed   = Colors.actionBtnPressed   or { 0, 0, 0, 0.30 }

    -- Keybind / count text
    Colors.actionBtnKeybind    = Colors.actionBtnKeybind    or { 0.80, 0.80, 0.80, 1 }
    Colors.actionBtnKeybindDim = Colors.actionBtnKeybindDim or { 0.50, 0.50, 0.50, 0.60 }

    -- Accent-derived
    Colors.actionBtnActiveEdge = { r, g, b, 1 }
    Colors.actionBtnFlash      = { r, g, b, 1 }
    Colors.accentSubtle        = { r, g, b, 0.20 }
    -- Button border: accent-tinted and solid. Recomputed (no `or`) so it follows
    -- a theme/accent change. Dim variant is used for empty slots.
    Colors.actionBtnBorder     = { r, g, b, 0.90 }
    Colors.actionBtnBorderDim  = { r, g, b, 0.35 }

    -- Proc glow (gold, theme-independent)
    Colors.goldEdge = Colors.goldEdge or { 1, 0.82, 0, 1 }
end

-- ============================================================
-- Defaults & saved-variable layout
-- ============================================================
-- Per-bar default values. A saved bar only needs to store the fields that
-- differ from these; GetBarConfig layers the saved values on top.
ActionBars.BAR_DEFAULTS = {
    buttons       = 12,
    columns       = 12,          -- buttons per LINE (a line is a row when horizontal,
                                 -- a column when vertical)
    buttonSize    = 36,
    buttonSpacing = 4,
    borderSize    = 1,           -- black border thickness in pixels (fixed; 0 = none)
    hideEmpty     = false,       -- fade out + disable mouse on slots with no action
    opacity       = 100,         -- bar opacity in PERCENT (see ApplyBarOpacity)
    alignment     = "LEFT",      -- alignment of a partial last line (LEFT/CENTER/RIGHT
                                 -- horizontal; TOP/CENTER/BOTTOM read for vertical)
    orientation   = "HORIZONTAL",-- HORIZONTAL (buttons flow along rows) | VERTICAL
    growth        = "RIGHT",     -- primary-axis growth: RIGHT/LEFT (horizontal) or
                                 -- DOWN/UP (vertical). Invalid-for-orientation = default.
    anchor        = "BOTTOM",
    relativePoint = "BOTTOM",
    anchorTo      = "screen",    -- "screen" or an anchor-pool id (e.g. "ActionBars:2")
    x             = 0,
    y             = 40,
}

-- ============================================================
-- Bar <-> action-slot <-> keybind mapping (retail/Midnight 12.0)
-- ============================================================
-- WoW's action slots are NOT laid out sequentially per visible bar: the MultiBars
-- occupy a scattered slot range, each tied to a fixed MULTIACTIONBARxBUTTON binding
-- command. To make our bars line up 1:1 with Blizzard's -- so the SAME key fires the
-- SAME spell whether the addon is on or off -- each addon bar index uses the REAL
-- start slot of the matching Edit Mode bar. (Verified live via /vuibars on 12.0.)
--   bar1 = Action Bar 1                  (ACTIONBUTTON)           slots 1-12
--   bar2 = Action Bar 2 / BottomLeft     (MULTIACTIONBAR1BUTTON)  slots 61-72
--   bar3 = Action Bar 3 / BottomRight    (MULTIACTIONBAR2BUTTON)  slots 49-60
--   bar4 = Action Bar 4 / Right          (MULTIACTIONBAR3BUTTON)  slots 25-36
--   bar5 = Action Bar 5 / Left           (MULTIACTIONBAR4BUTTON)  slots 37-48
--   bar6 = Action Bar 6                  (MULTIACTIONBAR5BUTTON)  slots 145-156
--   bar7 = Action Bar 7                  (MULTIACTIONBAR6BUTTON)  slots 157-168
--   bar8 = Action Bar 8                  (MULTIACTIONBAR7BUTTON)  slots 169-180
local BAR_SLOT_START = { 1, 61, 49, 25, 37, 145, 157, 169 }

-- Each native bar's button-1 slot paired with its binding command, used to resolve
-- any action slot back to its keybind command (GetBindingCommand). Order doesn't
-- matter; lookups scan for the 12-slot range containing the slot.
local SLOT_BINDINGS = {
    { 1,   "ACTIONBUTTON" },
    { 61,  "MULTIACTIONBAR1BUTTON" },
    { 49,  "MULTIACTIONBAR2BUTTON" },
    { 25,  "MULTIACTIONBAR3BUTTON" },
    { 37,  "MULTIACTIONBAR4BUTTON" },
    { 145, "MULTIACTIONBAR5BUTTON" },
    { 157, "MULTIACTIONBAR6BUTTON" },
    { 169, "MULTIACTIONBAR7BUTTON" },
}

-- The button-1 action slot for an addon bar index (its position in the bar grid).
function ActionBars:GetBarStartSlot(barIndex)
    return BAR_SLOT_START[barIndex] or (((barIndex - 1) * 12) + 1)
end

-- Register our DB sections. Must run AFTER VivisnaiUIDB has been populated for
-- this addon (i.e. inside our ADDON_LOADED), not at file scope: WoW reloads the
-- shared SavedVariable around our ADDON_LOADED, which would wipe file-scope
-- defaults before the loader reads them.
-- Each entry is a SPARSE override: only the fields that differ from BAR_DEFAULTS
-- need listing, GetBarConfig layers them on top. The number of entries is also what
-- decides how many bars a fresh profile starts with.
function ActionBars:RegisterDefaults()
    VivisnaiUI.Config:RegisterDefaults({
        actionBars = {
            -- Main bar: 11 buttons on a 6-wide grid (so it wraps to 6+5), large
            -- buttons, centred on screen well above the bottom edge.
            [1] = {
                buttons       = 11,
                columns       = 6,
                buttonSize    = 53,
                buttonHeight  = 33,
                buttonSpacing = 2,
                alignment     = "CENTER",
                anchorTo      = "screen",
                anchor        = "CENTER",
                relativePoint = "CENTER",
                x             = 0,
                y             = -306,
            },
        },
    })
end

-- Return a fully-resolved config for a bar: BAR_DEFAULTS with the saved
-- per-bar overrides applied on top. Returns nil if the bar does not exist.
function VivisnaiUI:GetBarConfig(barIndex)
    local saved = VivisnaiUI:GetProfile().actionBars and VivisnaiUI:GetProfile().actionBars[barIndex]
    if not saved then return nil end

    -- Migrate the legacy `relativeTo` (number/"screen") to the shared anchor-pool
    -- id `anchorTo` ("ActionBars:N"/"screen"). One-time, written back to persist.
    if saved.relativeTo ~= nil and saved.anchorTo == nil then
        if saved.relativeTo == "screen" then
            saved.anchorTo = "screen"
        else
            saved.anchorTo = "ActionBars:" .. tostring(saved.relativeTo)
        end
        saved.relativeTo = nil
    end

    local cfg = {}
    for k, v in pairs(ActionBars.BAR_DEFAULTS) do
        cfg[k] = v
    end
    for k, v in pairs(saved) do
        cfg[k] = v
    end

    -- Border thickness is a FIXED aesthetic default (no longer user-editable): always
    -- use the default so old saved/odd values can't make bars look inconsistent.
    cfg.borderSize = ActionBars.BAR_DEFAULTS.borderSize

    return cfg
end

function ActionBars:Initialize()
    if self.initialized then
        return
    end

    -- Defer hiding Blizzard bars until the UI is fully loaded
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("UPDATE_BINDINGS")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
    eventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
    -- Show/hide the empty-slot grid while a draggable action is on the cursor, so
    -- hidden empty buttons reappear (and become clickable) to drop a spell onto.
    eventFrame:RegisterEvent("ACTIONBAR_SHOWGRID")
    eventFrame:RegisterEvent("ACTIONBAR_HIDEGRID")
    -- Per-aspect button refresh events (replace the old per-button OnUpdate poll).
    eventFrame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")      -- contents (icon/charges/...)
    eventFrame:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")   -- cooldown start/end
    eventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    eventFrame:RegisterEvent("ACTIONBAR_UPDATE_USABLE")     -- usable / OOM
    eventFrame:RegisterEvent("SPELL_UPDATE_USABLE")
    eventFrame:RegisterEvent("ACTIONBAR_UPDATE_STATE")      -- current/active
    eventFrame:RegisterEvent("SPELL_UPDATE_ICON")           -- icon mutates without a slot change
    eventFrame:RegisterEvent("SPELL_UPDATE_CHARGES")        -- charge count
    eventFrame:RegisterEvent("START_AUTOREPEAT_SPELL")      -- auto-shot/attack toggle
    eventFrame:RegisterEvent("STOP_AUTOREPEAT_SPELL")
    eventFrame:RegisterEvent("PLAYER_ENTER_COMBAT")
    eventFrame:RegisterEvent("PLAYER_LEAVE_COMBAT")
    eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")       -- range tint + range watch
    -- Bar 1 paging onto bonus bars (forms/stealth/skyriding). These drive only the
    -- visual mirror; the secure action swap is handled by the pager's state driver.
    eventFrame:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
    eventFrame:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
    eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    eventFrame:SetScript("OnEvent", function(f, event, arg1)
        if event == "PLAYER_ENTERING_WORLD" then
            -- One-time setup (keep listening to PEW; do NOT unregister).
            if not ActionBars.initialized then
                ActionBars:HideBlizzardBars()
                ActionBars:CreateAllBars()
                ActionBars.initialized = true
                -- Paging/keybind diagnostics; output lands in /vuilog.
                SLASH_VUIPAGE1 = "/vuipage"
                SlashCmdList["VUIPAGE"] = function()
                    ActionBars:DiagnoseBar1()
                end
                SLASH_VUIBARS1 = "/vuibars"
                SlashCmdList["VUIBARS"] = function()
                    ActionBars:DiagnoseBars()
                end
            end
            -- Re-sync on EVERY loading screen (login, zone change, entering an
            -- instance). Entering a dungeon/raid force-dismounts you, but the bonus-bar
            -- state can settle across the loading screen without firing our mirror
            -- events, leaving bar 1 stuck on the mount/skyriding page. Re-applying here
            -- (and once more next frame, in case the offset settles a tick late) fixes
            -- it. ApplyBar1Page only swaps Lua actionID/icons in combat, so it's safe.
            ActionBars:ApplyBar1Page()
            ActionBars:UpdateRangeWatch()
            C_Timer.After(0, function() ActionBars:ApplyBar1Page() end)
        elseif event == "UPDATE_BONUS_ACTIONBAR" or event == "ACTIONBAR_PAGE_CHANGED"
            or event == "UPDATE_SHAPESHIFT_FORM" then
            ActionBars:ApplyBar1Page()
            -- GetBonusBarOffset() can settle a tick late (same race as PEW);
            -- a second pass next frame guarantees icons match the new page.
            C_Timer.After(0, function() ActionBars:ApplyBar1Page() end)
        elseif event == "UPDATE_BINDINGS" or event == "PLAYER_REGEN_ENABLED" then
            -- Re-apply override bindings when keys change or after combat ends
            for _, bar in ipairs(ActionBars.bars) do
                ActionBars:SetBarBindings(bar)
            end
            -- Apply any layout changes that were requested during combat.
            if event == "PLAYER_REGEN_ENABLED" and ActionBars._pendingRelayout then
                local pending = ActionBars._pendingRelayout
                ActionBars._pendingRelayout = nil
                for barIndex in pairs(pending) do
                    ActionBars:RelayoutBar(barIndex)
                end
            end
            -- Apply a profile-switch rebuild that was deferred during combat.
            if event == "PLAYER_REGEN_ENABLED" and ActionBars._pendingProfileRebuild then
                ActionBars._pendingProfileRebuild = nil
                ActionBars:OnProfileChanged()
            end
            -- Reconcile EnableMouse() on bar 1's buttons, skipped in combat above
            -- because it's protected on secure action buttons.
            if event == "PLAYER_REGEN_ENABLED" then
                ActionBars:ApplyBar1Page()
            end
        elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
            -- A proc fired or ended â€” refresh glow only.
            ActionBars:ForEachButton(function(b) ActionBars:UpdateGlow(b) end)
        elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
            -- A draggable action was picked up / dropped: reveal or re-hide the empty
            -- slots so they can receive a spell (uses a counter â€” multiple pickups).
            ActionBars:SetGridShown(event == "ACTIONBAR_SHOWGRID")
        elseif event == "ACTIONBAR_SLOT_CHANGED" then
            -- Slot contents changed (placed/removed/swapped) â€” full refresh of it.
            ActionBars:RefreshSlot(arg1)
        elseif event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
            ActionBars:ForEachButton(function(b) ActionBars:UpdateCooldown(b) end)
        elseif event == "ACTIONBAR_UPDATE_USABLE" or event == "SPELL_UPDATE_USABLE" then
            ActionBars:ForEachButton(function(b) ActionBars:UpdateUsable(b) end)
        elseif event == "SPELL_UPDATE_CHARGES" then
            ActionBars:ForEachButton(function(b) ActionBars:UpdateCount(b) end)
        elseif event == "SPELL_UPDATE_ICON" then
            -- An action's icon mutated without a slot change.
            ActionBars:RequestIconRefresh()
        elseif event == "ACTIONBAR_UPDATE_STATE" or event == "START_AUTOREPEAT_SPELL"
            or event == "STOP_AUTOREPEAT_SPELL" or event == "PLAYER_ENTER_COMBAT"
            or event == "PLAYER_LEAVE_COMBAT" then
            ActionBars:ForEachButton(function(b) ActionBars:UpdateState(b) end)
        elseif event == "PLAYER_TARGET_CHANGED" then
            -- Range may now differ; re-evaluate the tint and (re)arm/disarm the watch.
            ActionBars:ForEachButton(function(b) ActionBars:UpdateUsable(b) end)
            ActionBars:UpdateRangeWatch()
        end
    end)
end

-- ============================================================
-- React to a profile switch: rebuild bars from the new profile's config.
-- Registered as a profile-changed callback. The core defers profile switches
-- until out of combat, so this normally runs outside combat; the combat guard
-- is belt-and-suspenders (applied from the module's PLAYER_REGEN_ENABLED).
-- ============================================================
function ActionBars:OnProfileChanged()
    if not self.initialized then return end
    if InCombatLockdown() then
        self._pendingProfileRebuild = true
        return
    end
    self._pendingProfileRebuild = nil
    self:SetupColors()
    self:CreateAllBars()
end

-- ============================================================
-- Hide Blizzard default action bars
-- Uses the UIHider reparenting technique (same as Bartender4)
-- to avoid taint from EditMode
-- ============================================================
function ActionBars:HideBlizzardBars()
    -- Create a hidden parent frame - reparenting is taint-safe
    if not self.UIHider then
        self.UIHider = CreateFrame("Frame")
        self.UIHider:Hide()
    end

    -- Bar frames to hide (includes 12.0 MainActionBar)
    local barFrames = {
        "MainActionBar",        -- 12.0+ (Midnight)
        "MainMenuBar",          -- legacy (pre-11.2.7)
        "MultiBarBottomLeft",
        "MultiBarBottomRight",
        "MultiBarLeft",
        "MultiBarRight",
        "MultiBar5",
        "MultiBar6",
        "MultiBar7",
        "MicroButtonAndBagsBar",
        "StanceBar",
        "PossessActionBar",
        "PetActionBar",
        -- "StatusTrackingBarManager",
        "MultiCastActionBarFrame",
        "BagsBar",
        "MicroMenu",
        "OverrideActionBar",
    }

    for _, name in ipairs(barFrames) do
        local frame = _G[name]
        if frame then
            frame:UnregisterAllEvents()
            -- Use HideBase if available (EditMode-managed frames override Hide)
            if frame.HideBase then
                frame:HideBase()
            elseif frame.Hide then
                frame:Hide()
            end
            frame:SetParent(self.UIHider)
        end
    end

    -- Unregister specific MainMenuBar/MainActionBar events that force re-show
    local mainBar = _G["MainActionBar"] or _G["MainMenuBar"]
    if mainBar then
        pcall(function()
            mainBar:UnregisterEvent("PLAYER_REGEN_ENABLED")
            mainBar:UnregisterEvent("PLAYER_REGEN_DISABLED")
            mainBar:UnregisterEvent("ACTIONBAR_SHOWGRID")
            mainBar:UnregisterEvent("ACTIONBAR_HIDEGRID")
        end)
    end

    -- Disable the ActionBarController which manages page switching for slots 1-12.
    -- Without this, Blizzard's paging system can interfere with our bar 1 operations.
    local abController = _G["ActionBarController"]
    if abController then
        pcall(function()
            abController:UnregisterAllEvents()
            abController:SetParent(self.UIHider)
        end)
    end

    -- Disable action bar state drivers that might interfere with slot operations
    pcall(function()
        UnregisterStateDriver("ActionBarController", "page")
    end)

    -- Neutralize ALL shared event dispatchers that Blizzard_ActionBar uses
    -- to push ACTIONBAR_SLOT_CHANGED etc. to all action buttons
    local noop = function() end
    local eventsFrameNames = {
        "ActionBarButtonEventsFrame",
        "ActionBarActionEventsFrame",
        "MainMenuBarActionButtonEventsFrame",
    }
    for _, frameName in ipairs(eventsFrameNames) do
        local eventsFrame = _G[frameName]
        if eventsFrame then
            pcall(function()
                eventsFrame:UnregisterAllEvents()
                eventsFrame:SetScript("OnEvent", nil)
                eventsFrame.RegisterEvent = noop
                eventsFrame.RegisterUnitEvent = noop
                -- Clear the button registry so nothing gets dispatched
                if eventsFrame.actionButtons then
                    wipe(eventsFrame.actionButtons)
                end
            end)
        end
    end
    local eventsFrame = _G["ActionBarButtonEventsFrame"]

    -- Hide individual action buttons and lock their action attributes
    local buttonPrefixes = {
        "ActionButton",
        "MultiBarBottomLeftButton",
        "MultiBarBottomRightButton",
        "MultiBarRightButton",
        "MultiBarLeftButton",
        "MultiBar5Button",
        "MultiBar6Button",
        "MultiBar7Button",
    }

    for _, prefix in ipairs(buttonPrefixes) do
        for i = 1, 12 do
            local button = _G[prefix .. i]
            if button then
                button:Hide()
                button:UnregisterAllEvents()
                button:SetAttribute("statehidden", true)
                -- Kill all script handlers so Blizzard code never fires
                pcall(function() button:SetScript("OnEvent", nil) end)
                pcall(function() button:SetScript("OnAttributeChanged", nil) end)
                pcall(function() button:SetScript("OnUpdate", nil) end)
                -- Neutralize mixin methods that Blizzard may call
                pcall(function()
                    if button.UpdateState then button.UpdateState = function() end end
                    if button.UpdateAction then button.UpdateAction = function() end end
                    if button.OnEvent then button.OnEvent = function() end end
                    if button.OnAttributeChanged then button.OnAttributeChanged = function() end end
                    if button.Update then button.Update = function() end end
                    -- Prevent re-registration of events
                    button.RegisterEvent = function() end
                    button.RegisterUnitEvent = function() end
                end)
            end
        end
    end

    -- Also neutralize any buttons registered on ActionBarButtonEventsFrame
    -- These are Blizzard buttons that individually subscribe to slot-change events
    if eventsFrame and eventsFrame.actionButtons then
        for _, button in pairs(eventsFrame.actionButtons) do
            pcall(function()
                button:UnregisterAllEvents()
                button:SetScript("OnEvent", nil)
                if button.Update then button.Update = function() end end
                if button.UpdateAction then button.UpdateAction = function() end end
            end)
        end
    end

    -- Neutralize Blizzard action button mixins at the class level.
    -- This prevents taint errors from PickupAction/PlaceAction triggering
    -- Update() on any surviving Blizzard button we couldn't individually kill.
    local noop = function() end
    local mixins = {
        "ActionBarActionButtonMixin",
        "ActionButtonMixin",
        "ActionBarButtonMixin",
        "ActionBarActionEventsFrameMixin",
    }
    for _, name in ipairs(mixins) do
        local mixin = _G[name]
        if mixin then
            if mixin.Update then mixin.Update = noop end
            if mixin.UpdateAction then mixin.UpdateAction = noop end
            if mixin.OnEvent then mixin.OnEvent = noop end
            if mixin.UpdateState then mixin.UpdateState = noop end
        end
    end

    -- Also neutralize Update on the metatable __index of each Blizzard button,
    -- in case the mixin was applied via metatable chain rather than direct copy
    for _, prefix in ipairs(buttonPrefixes) do
        for i = 1, 12 do
            local button = _G[prefix .. i]
            if button then
                local mt = getmetatable(button)
                if mt and mt.__index and type(mt.__index) == "table" then
                    if mt.__index.Update then mt.__index.Update = noop end
                    if mt.__index.OnEvent then mt.__index.OnEvent = noop end
                    if mt.__index.UpdateAction then mt.__index.UpdateAction = noop end
                    if mt.__index.UpdateState then mt.__index.UpdateState = noop end
                end
            end
        end
    end

    -- Late pass: re-neutralize after Blizzard finishes loading (some frames
    -- get their events registered after addon init completes)
    C_Timer.After(1, function()
        for _, frameName in ipairs(eventsFrameNames) do
            local ef = _G[frameName]
            if ef then
                pcall(function()
                    ef:UnregisterAllEvents()
                    ef:SetScript("OnEvent", nil)
                    ef.RegisterEvent = noop
                    ef.RegisterUnitEvent = noop
                    if ef.actionButtons then wipe(ef.actionButtons) end
                end)
            end
        end
        for _, prefix in ipairs(buttonPrefixes) do
            for i = 1, 12 do
                local button = _G[prefix .. i]
                if button then
                    pcall(function()
                        button:UnregisterAllEvents()
                        button:SetScript("OnEvent", nil)
                        button.Update = noop
                        button.OnEvent = noop
                        button.UpdateAction = noop
                        button.UpdateState = noop
                    end)
                end
            end
        end
    end)
end

-- ============================================================
-- Destroy a bar and all its child buttons cleanly
-- ============================================================
function ActionBars:DestroyBar(bar)
    if not bar then return end

    -- Drop it from the anchor pool (its frame object is about to be retired).
    if bar.barIndex then
        VivisnaiUI.Anchors:Unregister("ActionBars:" .. bar.barIndex)
    end

    -- Release the keys this bar had claimed. Frames can never actually be
    -- destroyed in WoW -- everything below only hides and reparents them -- so
    -- without this the retired bar goes on owning live override bindings that
    -- still point at its own (now orphaned) buttons. The replacement bar then
    -- binds the same keys, and which of the two CLICK bindings wins is anyone's
    -- guess: that's how a keybind ended up firing the orphan's stale `action`
    -- (page 1, ground abilities) while the mouse hit the live, correctly paged
    -- button. Bars are rebuilt on every profile switch and twice on login, so
    -- this is the normal path, not an edge case.
    if not InCombatLockdown() then
        ClearOverrideBindings(bar)
    end

    -- Stop and clean up all child button frames
    local children = { bar:GetChildren() }
    for _, child in ipairs(children) do
        child:SetScript("OnUpdate", nil)
        child:SetScript("OnDragStart", nil)
        child:SetScript("OnReceiveDrag", nil)
        child:SetScript("OnEnter", nil)
        child:SetScript("OnLeave", nil)
        child:UnregisterAllEvents()
        child:Hide()
        child:SetParent(self.UIHider or nil)
    end

    bar:Hide()
    bar:SetParent(self.UIHider or nil)
end

-- ============================================================
-- Create all bars from saved config
-- ============================================================
function ActionBars:CreateAllBars()
    -- Clean up existing bars
    for i, bar in ipairs(self.bars) do
        self:DestroyBar(bar)
    end
    self.bars = {}

    -- Create bars from saved vars
    local barCount = #VivisnaiUI:GetProfile().actionBars
    for barIndex = 1, barCount do
        self:CreateActionBar(barIndex)
    end
end

-- ============================================================
-- Grid layout (orientation- and growth-aware)
-- ============================================================
-- Resolve a bar's grid footprint from its config, honoring orientation.
-- Returns: lineLen (buttons per line), lineCount (number of lines), width, height.
-- A "line" is a row when horizontal, a column when vertical; `columns` is the line
-- length either way. For vertical we just swap which axis the lines run along.
function ActionBars:GetBarFootprint(config)
    local n = config.buttons
    local lineLen   = math.max(1, math.min(config.columns, n))
    local lineCount = math.max(math.ceil(n / lineLen), 1)
    local across, down
    if config.orientation == "VERTICAL" then
        across, down = lineCount, lineLen   -- lines are columns
    else
        across, down = lineLen, lineCount   -- lines are rows
    end
    local width  = config.buttonSize * across + config.buttonSpacing * (across - 1)
    local height = ButtonHeight(config) * down + config.buttonSpacing * (down - 1)
    return lineLen, lineCount, width, height
end

-- Pixel offset (from the bar's TOPLEFT) of button `index`, honoring orientation and
-- growth direction. `bpr` is the line length (buttons per line). Buttons flow along
-- the primary axis (rows when horizontal, columns when vertical) and wrap onto the
-- next line on the natural perpendicular side (down for horizontal, right for
-- vertical). Growth flips the PRIMARY axis: RIGHT/LEFT (horizontal) or DOWN/UP
-- (vertical). Alignment positions a partial last line along the primary axis.
function ActionBars:GetGridPosition(index, totalInGrid, bpr, config)
    local cellW = config.buttonSize + config.buttonSpacing
    local cellH = ButtonHeight(config) + config.buttonSpacing
    local vertical = (config.orientation == "VERTICAL")

    local lineIdx   = math.floor((index - 1) / bpr)   -- which row (H) / column (V)
    local posInLine = (index - 1) % bpr               -- position along the primary axis
    local totalLines = math.max(math.ceil(totalInGrid / bpr), 1)

    -- Align a genuinely PARTIAL last line of a multi-line bar (a single full line is
    -- placed by the bar's own anchor, so aligning it would just shove it off-centre).
    local primary = posInLine
    if totalLines > 1 and lineIdx == totalLines - 1 and totalInGrid > 0 then
        local lastCount = totalInGrid - (totalLines - 1) * bpr
        if lastCount > 0 and lastCount < bpr then
            local align = config.alignment or "LEFT"
            if align == "RIGHT" then        -- "BOTTOM" for vertical
                primary = posInLine + (bpr - lastCount)
            elseif align == "CENTER" then
                primary = posInLine + (bpr - lastCount) / 2
            end
        end
    end

    -- Flip the primary axis for LEFT (horizontal) / UP (vertical) growth.
    local reversed = vertical and (config.growth == "UP") or (not vertical and config.growth == "LEFT")
    if reversed then primary = (bpr - 1) - primary end

    local col, row
    if vertical then
        col, row = lineIdx, primary
    else
        col, row = primary, lineIdx
    end
    return col * cellW, -(row * cellH)
end

function ActionBars:CreateActionBar(barIndex)
    local config = VivisnaiUI:GetBarConfig(barIndex)
    if not config then return end

    local bar = CreateFrame("Frame", "VivisnaiUIActionBar" .. barIndex, UIParent)
    bar.barIndex = barIndex

    -- Footprint (orientation-aware). bpr is the line length (clamped to the button
    -- count so a bar with fewer buttons than its line length isn't sized too wide).
    local bpr, _, width, height = self:GetBarFootprint(config)

    bar:SetSize(width, height)
    bar.bpr = bpr
    self:ApplyBarPosition(bar, barIndex, config)

    -- Each bar maps to the REAL action slots of the matching Blizzard bar (see
    -- BAR_SLOT_START), so keys correspond with the addon on or off.
    local startSlot = self:GetBarStartSlot(barIndex)

    -- Always create all 12 buttons; hide those beyond config.buttons.
    -- This allows RelayoutBar to show/hide smoothly without rebuilding.
    bar.buttons = {}
    for buttonNum = 1, 12 do
        local actionID = startSlot + (buttonNum - 1)
        local x, y = self:GetGridPosition(buttonNum, config.buttons, bpr, config)
        local btn = self:CreateActionButton(bar, actionID, x, y, config)
        bar.buttons[buttonNum] = btn
        if buttonNum > config.buttons then
            btn:Hide()
        end
    end

    -- Lay out the buttons in their fixed grid positions.
    self:ApplyBarMode(bar, config)

    self.bars[barIndex] = bar
    self:ApplyBarOpacity(barIndex)
    self:SetBarBindings(bar)

    -- Publish this bar to the shared anchor pool so other frames (other bars,
    -- resource bars, future modules) can anchor to it by its stable id.
    local L = VivisnaiUI.L
    VivisnaiUI.Anchors:Register("ActionBars:" .. barIndex, bar, {
        label    = string.format(L["bar_n"], barIndex),
        category = L["action_bars"],
        -- Sized by its button grid -> can be a match-size provider, not a consumer.
        fixedSize = true,
        -- GetBarConfig returns a fresh merged table each call, so the Edit Mode
        -- can't persist into it; hand it the live saved table instead.
        getConfig = function()
            local ab = VivisnaiUI:GetProfile().actionBars
            return ab and ab[barIndex]
        end,
    })

    -- Bar 1 pages onto bonus bars (forms/stealth/skyriding). (Re)wire the secure
    -- pager to the fresh button frames so clicks/keybinds re-page in combat, then
    -- mirror the current page on the visual side if we're already shifted/mounted.
    if barIndex == 1 then
        self:SetupBar1Pager(bar)
        if self:GetBar1Page() ~= 1 then
            self:ApplyBar1Page()
        end
    end
end

-- Get the WoW binding command name for an action slot ID. Uses the REAL (non-
-- sequential) slot->command mapping so the key shown/used by the addon matches the
-- one Blizzard binds natively to that slot.
function ActionBars:GetBindingCommand(actionID)
    for _, b in ipairs(SLOT_BINDINGS) do
        if actionID >= b[1] and actionID <= b[1] + 11 then
            return b[2] .. (actionID - b[1] + 1)
        end
    end
    return nil
end

-- Get the display key for an action slot
function ActionBars:GetBindingForAction(actionID)
    local cmd = self:GetBindingCommand(actionID)
    if not cmd then return nil end
    return GetBindingKey(cmd)
end

-- ============================================================
-- Override keybindings to redirect to our custom buttons
-- ============================================================
function ActionBars:SetBarBindings(bar)
    if InCombatLockdown() then return end
    ClearOverrideBindings(bar)
    if not bar.buttons then return end
    for _, button in ipairs(bar.buttons) do
        local cmd = self:GetBindingCommand(button.bindActionID or button.actionID)
        if cmd then
            local key1, key2 = GetBindingKey(cmd)
            -- Drive the click as a dedicated virtual button "HOTKEY" (not LeftButton)
            -- so the PostClick handler can tell a keybind apart from a real mouse click
            -- -- otherwise a Shift-modified keybind would trip the Shift+Click pickup and
            -- wipe the slot. The action still fires: the secure handler falls back to the
            -- generic `type`/`action` attributes for any button name.
            if key1 then
                SetOverrideBindingClick(bar, false, key1, button:GetName(), "HOTKEY")
            end
            if key2 then
                SetOverrideBindingClick(bar, false, key2, button:GetName(), "HOTKEY")
            end
        end
    end
end

-- ============================================================
-- Bar 1 paging (bonus bars: skyriding, forms, stealth, ...)
-- ============================================================
-- The effective action page for bar 1, mirroring Blizzard's main bar: a bonus bar
-- (GetBonusBarOffset 1-5: druid forms, rogue stealth, skyriding=5) maps to pages
-- 7-11; offset 0 is the normal page 1. The *secure* attribute swap is driven by a
-- state driver (SetupBar1Pager) so clicks/keybinds re-page even in combat; this
-- Lua value mirrors it for the visual side (icons).
function ActionBars:GetBar1Page()
    local offset = GetBonusBarOffset and GetBonusBarOffset() or 0
    if offset and offset > 0 then
        return 6 + offset
    end
    return 1
end

-- The macro-conditional driving the secure pager. Kept in lockstep with
-- GetBar1Page: [bonusbar:N] -> page 6+N, default page 1.
local BAR1_PAGE_DRIVER =
    "[bonusbar:5] 11; [bonusbar:4] 10; [bonusbar:3] 9; [bonusbar:2] 8; [bonusbar:1] 7; 1"

-- The body that re-points bar 1's twelve buttons at `page`, run inside the
-- restricted environment. Frame handles are pulled from the header's frame refs
-- on every run rather than cached in a snippet global: a global set by Execute is
-- only visible to later snippets if nothing has reset the header's environment,
-- and when it isn't, the handler silently pages nothing -- which is exactly the
-- bug this replaced (state-page correct at 11, every `action` still 1-12).
--
-- `page` arrives from the state driver as a STRING; the arithmetic below coerces
-- it. Done deliberately instead of tonumber(), which keeps the snippet to plain
-- operators and off the restricted environment's function whitelist entirely.
local PAGE_APPLY_BODY = [[
    for i = 1, 12 do
        local b = self:GetFrameRef("btn" .. i)
        if b then
            b:SetAttribute("action", (page - 1) * 12 + i)
        end
    end
]]

-- Driven by the state driver: `newstate` is the page it just resolved to.
local ONSTATE_PAGE_SNIPPET = "local page = newstate or 1\n" .. PAGE_APPLY_BODY

-- Run by hand after (re)wiring the refs, reading the page the driver already
-- settled on. RegisterStateDriver only invokes _onstate-page when the value
-- CHANGES, so re-registering while already mounted/shifted fires nothing and
-- would leave freshly built buttons stuck on page 1.
local REAPPLY_PAGE_SNIPPET = "local page = self:GetAttribute('state-page') or 1\n" .. PAGE_APPLY_BODY

-- Secure paging for bar 1: a SecureHandlerStateTemplate header swaps each button's
-- `action` attribute in the restricted environment when the bonus-bar state
-- changes. Because this runs securely, clicks/keybinds follow forms/stealth/
-- skyriding even mid-combat (plain Lua can't touch a secure attribute in combat).
-- Re-pointed whenever bar 1's buttons are (re)built, since a rebuild swaps the
-- button frame objects. Setting frame refs / state drivers is itself forbidden in
-- combat, but button (re)builds only happen out of combat.
function ActionBars:SetupBar1Pager(bar)
    if not bar or bar.barIndex ~= 1 or not bar.buttons then return end
    if InCombatLockdown() then return end

    local pager = self._pager
    if not pager then
        pager = CreateFrame("Frame", "VivisnaiUIBar1Pager", UIParent, "SecureHandlerStateTemplate")
        pager:SetAttribute("_onstate-page", ONSTATE_PAGE_SNIPPET)
        self._pager = pager
    end

    for i = 1, 12 do
        pager:SetFrameRef("btn" .. i, bar.buttons[i])
    end
    -- (Re)assert the driver, then apply whatever page it resolved to.
    RegisterStateDriver(pager, "page", BAR1_PAGE_DRIVER)
    pager:Execute(REAPPLY_PAGE_SNIPPET)
end

-- Mirror the current page on bar 1's VISUAL side. The secure `action` attribute
-- (clicks/keybinds) is owned by the pager's state driver; here we update the Lua
-- `actionID` (read by icons/cooldown) and the icons -- none of which is protected,
-- so it runs in combat too (a form/stealth/mount change mid-fight just swaps icons).
-- The keybind slot (bindActionID) is left alone so the keys stay the bar's own.
function ActionBars:ApplyBar1Page()
    local bar = self.bars and self.bars[1]
    if not bar or not bar.buttons then return end

    local page = self:GetBar1Page()
    bar._page = page
    local base = (page - 1) * 12
    for i, button in ipairs(bar.buttons) do
        local slot = base + i
        button.actionID = slot
        -- NB: we deliberately do NOT write the secure `action` attribute here. The
        -- pager's state driver ([bonusbar:N]) is its SOLE owner and stays atomically
        -- in step with the real bonus-bar state. The old "belt-and-suspenders"
        -- out-of-combat SetAttribute used GetBonusBarOffset() (insecure, event-timed),
        -- which can briefly disagree with [bonusbar:N] during a mount/form transition;
        -- a stale write then clobbered the pager's correct slot and stuck there until
        -- the next state change -- so a keybind/click fired the page-1 ground action
        -- ("you are mounted") while skyriding. This is purely the visual mirror now.
        self:UpdateActionButton(button)
    end

    -- Belt-and-braces for the secure side, and NOT a repeat of the stale-write
    -- mistake above: this re-runs the pager's own snippet, which reads the page
    -- from the header's `state-page` attribute. The source is the state driver
    -- itself, so it cannot disagree with [bonusbar:N] the way GetBonusBarOffset()
    -- could -- at worst it rewrites the value already there. It exists because a
    -- missed _onstate-page leaves the buttons silently on page 1 with correct
    -- icons, which is invisible until an ability fires from the wrong slot.
    -- Execute is protected, hence out of combat only; in combat the state driver
    -- is the only path, which is what it's there for.
    if self._pager and not InCombatLockdown() then
        self._pager:Execute(REAPPLY_PAGE_SNIPPET)
    end
end

-- Diagnostics (/vuipage -> output goes to /vuilog). Dumps, for each bar-1 button,
-- the keybind command, the key, what that key resolves to WITH overrides (so we can
-- see whether our SetOverrideBindingClick is winning or the key falls through to
-- Blizzard's frozen ACTIONBUTTON1), the secure `action` attribute (should be the
-- paged slot, e.g. 121 on skyriding) and the Lua actionID. Run it while the bug is
-- live (mounted, keybind firing the wrong action).
function ActionBars:DiagnoseBar1()
    VivisnaiUI:Info("|cff00ff00=== Bar1 paging diagnose ===|r")
    VivisnaiUI:Info(string.format("combat=%s  bonusOffset=%s  GetBar1Page=%s  pagerState=%s",
        tostring(InCombatLockdown()),
        tostring(GetBonusBarOffset and GetBonusBarOffset()),
        tostring(self:GetBar1Page()),
        tostring(self._pager and self._pager:GetAttribute("state-page"))))

    local bar = self.bars and self.bars[1]
    if not bar or not bar.buttons then
        VivisnaiUI:Info("|cffff0000bar1 or bar1.buttons is MISSING|r")
        if VivisnaiUI.Console then VivisnaiUI.Console:Toggle() end
        return
    end

    for i, b in ipairs(bar.buttons) do
        local cmd = self:GetBindingCommand(b.bindActionID or b.actionID)
        local key1 = cmd and GetBindingKey(cmd) or nil
        local override = key1 and GetBindingAction(key1, true) or nil
        VivisnaiUI:Info(string.format("btn%d  cmd=%s  key=%s  override=%s  action=%s  actionID=%s",
            i, tostring(cmd), tostring(key1), tostring(override),
            tostring(b:GetAttribute("action")), tostring(b.actionID)))
    end

    if VivisnaiUI.Console then VivisnaiUI.Console:Toggle() end
end

-- Diagnostics (/vuibars -> /vuilog). Dumps, side by side, what action SLOT the
-- addon assigns to each bar's button 1 (and the binding command it ligates) vs the
-- action slot Blizzard's own bar button 1 actually uses + its native binding key.
-- This reveals the on/off keybind mismatch: the addon assumes a sequential
-- bar->slot->command mapping, but Blizzard's MultiBars live in a non-sequential
-- slot range, so the same key fires a different slot with vs without the addon.
function ActionBars:DiagnoseBars()
    VivisnaiUI:Info("|cff00ff00=== Bar/slot mapping diagnose ===|r")

    VivisnaiUI:Info("-- ADDON (what we assign) --")
    for i = 1, 8 do
        local startSlot = self:GetBarStartSlot(i)
        local cmd = self:GetBindingCommand(startSlot)
        VivisnaiUI:Info(string.format("addon bar%d: btn1 slot=%d  cmd=%s  key=%s",
            i, startSlot, tostring(cmd), tostring(cmd and GetBindingKey(cmd))))
    end

    VivisnaiUI:Info("-- BLIZZARD (real slot per native bar button1) --")
    local blizBars = {
        { "ActionButton",              "ACTIONBUTTON" },
        { "MultiBarBottomLeftButton",  "MULTIACTIONBAR1BUTTON" },
        { "MultiBarBottomRightButton", "MULTIACTIONBAR2BUTTON" },
        { "MultiBarRightButton",       "MULTIACTIONBAR3BUTTON" },
        { "MultiBarLeftButton",        "MULTIACTIONBAR4BUTTON" },
        { "MultiBar5Button",           "MULTIACTIONBAR5BUTTON" },
        { "MultiBar6Button",           "MULTIACTIONBAR6BUTTON" },
        { "MultiBar7Button",           "MULTIACTIONBAR7BUTTON" },
    }
    for _, b in ipairs(blizBars) do
        local btn = _G[b[1] .. "1"]
        local slot
        if btn then
            if btn.CalculateAction then
                local ok, v = pcall(btn.CalculateAction, btn)
                if ok then slot = v end
            end
            slot = slot or (btn.action) or btn:GetAttribute("action")
        end
        VivisnaiUI:Info(string.format("%s1: slot=%s  cmd=%s  key=%s",
            b[1], tostring(slot), b[2], tostring((GetBindingKey(b[2])))))
    end

    if VivisnaiUI.Console then VivisnaiUI.Console:Toggle() end
end

-- Shorten a key name for display (e.g. "CTRL-SHIFT-1" -> "C-S-1")
function ActionBars:ShortenKeyText(key)
    if not key then return "" end
    key = key:gsub("CTRL%-", "C-")
    key = key:gsub("ALT%-", "A-")
    key = key:gsub("SHIFT%-", "S-")
    key = key:gsub("NUMPAD", "N")
    key = key:gsub("NMINUS", "-")
    key = key:gsub("NMULTIPLY", "*")
    key = key:gsub("NDIVIDE", "/")
    key = key:gsub("MOUSEWHEELUP", "MwU")
    key = key:gsub("MOUSEWHEELDOWN", "MwD")
    key = key:gsub("BUTTON", "M")
    key = key:gsub("SPACE", "Sp")
    key = key:gsub("ESCAPE", "Esc")
    key = key:gsub("INSERT", "Ins")
    key = key:gsub("DELETE", "Del")
    key = key:gsub("HOME", "Hm")
    key = key:gsub("END", "End")
    key = key:gsub("PAGEUP", "PgU")
    key = key:gsub("PAGEDOWN", "PgD")
    return key
end

-- ============================================================
-- Lay out a bar's buttons in a fixed grid (static, no animation).
-- Positions each button once via SetPoint; shows the configured slots and hides
-- the rest. Empty-but-shown slots are dimmed by UpdateActionButton.
--
-- Only ever called out of combat (CreateActionBar at login/PEW, RelayoutBar/
-- RebuildBar which both defer in combat), so showing/hiding the protected buttons
-- is safe. Once placed, the buttons never move again -- which is exactly why a
-- form/stealth/mount page change works mid-combat (only icons change, see
-- ApplyBar1Page).
-- ============================================================
function ActionBars:LayoutBarButtons(bar, config)
    if not bar.buttons then return end
    local bpr = self:GetBarFootprint(config)
    for i, btn in ipairs(bar.buttons) do
        if i <= config.buttons then
            local x, y = self:GetGridPosition(i, config.buttons, bpr, config)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", bar, "TOPLEFT", x, y)
            btn:Show()
        else
            btn:Hide()
        end
    end
end

-- Apply the current layout to a bar -- a static fixed grid (no animation, no
-- compaction). Single entry point called from CreateActionBar and RelayoutBar.
function ActionBars:ApplyBarMode(bar, config)
    self:LayoutBarButtons(bar, config)
end

-- Push the "hide empty slots" setting to a bar's buttons and refresh them.
-- Only touches button alpha/visuals (no show/hide of protected frames), so it is
-- combat-safe and never needs to defer.
function ActionBars:ApplyHideEmpty(barIndex)
    local bar = self.bars[barIndex]
    if not bar or not bar.buttons then return end
    local config = VivisnaiUI:GetBarConfig(barIndex)
    local hide = config and config.hideEmpty and true or false
    for _, button in ipairs(bar.buttons) do
        button.hideEmpty = hide
        self:UpdateActionButton(button)
    end
end

-- ============================================================
-- Bar opacity
-- ============================================================
-- Opacity is stored per bar as a PERCENT and applied to the BAR frame, never to
-- the buttons: the buttons own their own alpha (1 when usable, 0.5 unusable,
-- 0.45/0 empty -- see UpdateActionButton/UpdateUsable), so writing it there would
-- be overwritten on the next refresh. A parent frame's alpha multiplies its
-- children's, so setting it on the bar scales all of those states uniformly and
-- survives every button update.
--
-- 0 is allowed: a fully transparent bar is a legitimate setup (keybinds still
-- fire -- they're override bindings on the BAR, not on the buttons' mouse). Be
-- aware that alpha 0 does NOT disable the mouse, so an invisible bar still
-- swallows clicks over its footprint.
-- Shared with the pet/stance bars, which store the same `opacity` field.
ActionBars.OPACITY_MIN = 0
ActionBars.OPACITY_MAX = 100

-- Percent (or nil) -> a 0..1 alpha, clamped to the allowed range.
function ActionBars:OpacityToAlpha(percent)
    local p = tonumber(percent) or ActionBars.OPACITY_MAX
    p = math.max(ActionBars.OPACITY_MIN, math.min(ActionBars.OPACITY_MAX, p))
    return p / 100
end

-- Push a bar's opacity to its frame. Pure alpha, so it is combat-safe and never
-- needs to defer (unlike the layout changes, which move protected buttons).
function ActionBars:ApplyBarOpacity(barIndex)
    local bar = self.bars[barIndex]
    if not bar then return end
    local config = VivisnaiUI:GetBarConfig(barIndex)
    if not config then return end
    bar:SetAlpha(self:OpacityToAlpha(config.opacity))
end

-- Reveal/re-hide empty slots while a draggable action is on the cursor. ShowGrid/
-- HideGrid fire as a balanced pair per pickup, so we count them (multiple pickups
-- can overlap) and only refresh when the shown state actually flips. Pure alpha/
-- mouse changes via UpdateActionButton, so combat-safe.
function ActionBars:SetGridShown(show)
    self._gridCount = math.max(0, (self._gridCount or 0) + (show and 1 or -1))
    local shown = self._gridCount > 0
    if shown == self._gridShown then return end
    self._gridShown = shown
    self:ForEachButton(function(b) self:UpdateActionButton(b) end)
end

-- Tint a button's accent border overlay. No-op when the bar has no border (bs=0).
function ActionBars:SetButtonBorderColor(button, color)
    if not button.borderFrame then return end
    Border:SetColor(button.borderFrame, color[1], color[2], color[3], color[4] or 1)
end

-- Buttons must be globally NAMED (an override binding is a "CLICK <name>:<button>"
-- string, so a nameless button can't take a keybind at all) but that name must
-- never be reused. DestroyBar can only hide and reparent a retired button -- WoW
-- has no way to destroy a frame -- so a rebuilt bar leaves its predecessors alive,
-- and handing the new buttons the same names leaves two live frames answering to
-- each one. A keybind then resolves to whichever the client registered first,
-- which is the orphan, still holding the `action` it had when it was retired.
-- Serialising the names keeps every binding pointing at a frame that is actually
-- on screen.
local buttonSerial = 0

function ActionBars:CreateActionButton(bar, actionID, posX, posY, config)
    -- A CheckButton (not a plain Button), like real action buttons and every action
    -- bar addon: Blizzard's SpellFlyout (mage portals, dungeon-teleport flyouts, ...)
    -- calls CheckButton API on the owning button (e.g. SetChecked while the flyout is
    -- open). On a plain Button those methods are nil -> "attempt to call a nil value"
    -- in SpellFlyout.lua when toggling a flyout action.
    buttonSerial = buttonSerial + 1
    local buttonName = string.format("VivisnaiUIActionButton%dv%d", actionID, buttonSerial)
    local button = CreateFrame("CheckButton", buttonName, bar, "SecureActionButtonTemplate, BackdropTemplate")
    local sz = config.buttonSize
    local sh = ButtonHeight(config)
    -- Border thickness (px), clamped so it never exceeds the button. Drawn INSIDE the
    -- button (not centered on the edge) so the button's footprint is exactly its size
    -- and the spacing between buttons reads as real empty gap -- a centered/outside
    -- border ate into the spacing, so e.g. spacing 1 showed no visible gap.
    local bs = math.min(config.borderSize or ActionBars.BAR_DEFAULTS.borderSize,
                        math.floor(math.min(sz, sh) / 2) - 1)
    bs = math.max(bs, 0)
    -- Content inset: keep icon/textures clear of the (inside) border.
    local inset = math.max(bs + 1, 2)

    button:SetSize(sz, sh)
    button:SetPoint("TOPLEFT", bar, "TOPLEFT", posX, posY)

    -- Backdrop: dark fill only; the border is the bordered child frame below.
    button:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    button:SetBackdropColor(unpack(Colors.actionBtnBg))

    if bs > 0 then
        -- The shared core primitive (VivisnaiUI.Border) draws the edges, so the
        -- thickness is converted to real screen pixels for us. It's applied to a
        -- dedicated child frame rather than to the button itself: the button holds
        -- the icon, cooldown and glow layers, and this frame level is what keeps
        -- the border above them.
        local bf = CreateFrame("Frame", nil, button)
        bf:SetAllPoints(button)
        bf:SetFrameLevel(button:GetFrameLevel() + 1)
        Border:Add(bf)
        Border:SetSize(bf, bs)
        button.borderFrame = bf
    end
    button.borderSize = bs
    -- Whether empty slots fade out entirely (read by UpdateActionButton).
    button.hideEmpty = config.hideEmpty and true or false
    -- Per-button border colors (always black). Stored on the button so
    -- UpdateActionButton can re-apply occupied/dim without recomputing.
    local cr, cg, cb = self:GetBorderRGB()
    button.borderColor    = { cr, cg, cb, BORDER_ALPHA }
    button.borderColorDim = { cr, cg, cb, BORDER_DIM_ALPHA }
    self:SetButtonBorderColor(button, button.borderColor)

    -- Inner top highlight (subtle light edge for depth)
    local topEdge = button:CreateTexture(nil, "BORDER")
    topEdge:SetPoint("TOPLEFT", button, "TOPLEFT", inset + 1, -(inset + 1))
    topEdge:SetPoint("TOPRIGHT", button, "TOPRIGHT", -(inset + 1), -(inset + 1))
    topEdge:SetHeight(1)
    topEdge:SetColorTexture(unpack(Colors.actionBtnTopEdge))

    -- Inner bottom shadow
    local botEdge = button:CreateTexture(nil, "BORDER")
    botEdge:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", inset + 1, inset + 1)
    botEdge:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -(inset + 1), inset + 1)
    botEdge:SetHeight(1)
    botEdge:SetColorTexture(unpack(Colors.actionBtnBotEdge))

    button:SetAttribute("type", "action")
    button:SetAttribute("action", actionID)
    -- Prevent the action from firing on Shift+Click (used for pickup)
    button:SetAttribute("shift-type1", "")
    -- Direction Blizzard's SpellFlyout opens (mage portals, dungeon teleports). Our
    -- bars sit low, so flyouts expand upward; without this it reads nil.
    button:SetAttribute("flyoutDirection", "UP")

    -- We never want the CheckButton's checked highlight (SpellFlyout toggles it while
    -- a flyout is open); a transparent texture keeps the API working with no visual.
    local checkedTex = button:CreateTexture(nil, "OVERLAY")
    checkedTex:SetColorTexture(0, 0, 0, 0)
    button:SetCheckedTexture(checkedTex)

    -- Flyout support (mage portals, dungeon-teleport flyouts, etc.). Blizzard's
    -- SpellFlyout:Toggle calls GetPopupDirection() + TogglePopup() on the owning
    -- button; real action buttons inherit these from FlyoutButtonMixin. We don't need
    -- the arrow visuals -- just enough for the SpellFlyout popup to attach & position.
    -- AttachToButton reads GetPopupDirection(), popupOffset and popupCrossAxisSize.
    button.popupOffset = 4          -- gap between the button and the flyout
    button.popupCrossAxisSize = sz  -- button width, for centring the flyout
    function button:GetPopupDirection()
        return self:GetAttribute("flyoutDirection") or "UP"
    end
    function button:TogglePopup()
        local flyout = SpellFlyout
        if not flyout then return end
        if flyout:IsAttachedToButton(self) then
            flyout:DetatchFromButton()
        else
            -- AttachToButton asserts if the popup is still bound to another button.
            if flyout.flyoutButton then pcall(flyout.DetatchFromButton, flyout) end
            flyout:AttachToButton(self)
        end
    end
    -- Closing path: SpellFlyout:Close() -> flyoutButton:ClosePopup() -> (if open)
    -- TogglePopup(). Needed so re-clicking the button (or selecting a flyout spell)
    -- closes the popup instead of erroring in Flyout.lua:Close.
    function button:IsPopupOpen()
        local flyout = SpellFlyout
        return flyout and flyout:IsAttachedToButton(self) or false
    end
    function button:ClosePopup()
        if self:IsPopupOpen() then
            self:TogglePopup()
        end
    end

    -- Remove Blizzard's inherited event handling from SecureActionButtonTemplate.
    button:UnregisterAllEvents()
    pcall(function()
        UnregisterStateDriver(button, "actionpage")
        UnregisterStateDriver(button, "page")
    end)

    -- Icon texture.
    -- Base crop of 0.07..0.93 trims the icon's built-in border. For non-square
    -- buttons we crop the *shorter* axis further (keeping the longer axis at the
    -- base crop) so the icon fills the button at its native aspect ratio â€” i.e.
    -- center-cropped instead of stretched.
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", inset, -inset)
    icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    local baseExtent = 0.86  -- 0.93 - 0.07
    local extentU, extentV = baseExtent, baseExtent
    if sz >= sh then
        extentV = baseExtent * sh / sz
    else
        extentU = baseExtent * sz / sh
    end
    icon:SetTexCoord(0.5 - extentU / 2, 0.5 + extentU / 2,
                     0.5 - extentV / 2, 0.5 + extentV / 2)
    icon:Hide()

    -- Normal texture (invisible, needed by SecureActionButtonTemplate)
    local normalTex = button:CreateTexture(nil, "OVERLAY")
    normalTex:SetAllPoints()
    normalTex:SetColorTexture(unpack(Colors.actionBtnNormal))
    button:SetNormalTexture(normalTex)

    -- Highlight: soft white bloom on hover
    local hl = button:CreateTexture()
    hl:SetPoint("TOPLEFT", inset, -inset)
    hl:SetPoint("BOTTOMRIGHT", -inset, inset)
    hl:SetColorTexture(unpack(Colors.actionBtnHighlight))
    button:SetHighlightTexture(hl)

    -- Pushed: darken on press
    local pushed = button:CreateTexture()
    pushed:SetPoint("TOPLEFT", inset, -inset)
    pushed:SetPoint("BOTTOMRIGHT", -inset, inset)
    pushed:SetColorTexture(unpack(Colors.actionBtnPressed))
    button:SetPushedTexture(pushed)

    -- Active border: thin cyan edge lines (shows when ability is active/channeling).
    -- Hand-rolled rather than the Border primitive because these are ADD-blended
    -- glow edges, which it doesn't do; the thickness still goes through
    -- Border.ToUnits so it's one real pixel like every other edge in the UI.
    local activeFrame = CreateFrame("Frame", nil, button)
    activeFrame:SetPoint("TOPLEFT", -1, 1)
    activeFrame:SetPoint("BOTTOMRIGHT", 1, -1)
    activeFrame:SetFrameLevel(button:GetFrameLevel() + 2)
    local aEdge = Border.ToUnits(activeFrame, 1)

    local aTop = activeFrame:CreateTexture(nil, "OVERLAY")
    aTop:SetPoint("TOPLEFT"); aTop:SetPoint("TOPRIGHT")
    aTop:SetHeight(aEdge)
    aTop:SetColorTexture(unpack(Colors.actionBtnActiveEdge))
    aTop:SetBlendMode("ADD")

    local aBot = activeFrame:CreateTexture(nil, "OVERLAY")
    aBot:SetPoint("BOTTOMLEFT"); aBot:SetPoint("BOTTOMRIGHT")
    aBot:SetHeight(aEdge)
    aBot:SetColorTexture(unpack(Colors.actionBtnActiveEdge))
    aBot:SetBlendMode("ADD")

    local aLeft = activeFrame:CreateTexture(nil, "OVERLAY")
    aLeft:SetPoint("TOPLEFT"); aLeft:SetPoint("BOTTOMLEFT")
    aLeft:SetWidth(aEdge)
    aLeft:SetColorTexture(unpack(Colors.actionBtnActiveEdge))
    aLeft:SetBlendMode("ADD")

    local aRight = activeFrame:CreateTexture(nil, "OVERLAY")
    aRight:SetPoint("TOPRIGHT"); aRight:SetPoint("BOTTOMRIGHT")
    aRight:SetWidth(aEdge)
    aRight:SetColorTexture(unpack(Colors.actionBtnActiveEdge))
    aRight:SetBlendMode("ADD")

    activeFrame:Hide()
    button.activeBorder = activeFrame

    -- Cooldown
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetPoint("TOPLEFT", inset, -inset)
    cooldown:SetPoint("BOTTOMRIGHT", -inset, inset)
    cooldown:SetDrawEdge(true)
    cooldown:SetDrawSwipe(true)
    cooldown:SetSwipeColor(0, 0, 0, 0.55)

    -- Flash overlay (plays when ability is used) â€” cyan-tinted
    local flash = button:CreateTexture(nil, "OVERLAY")
    flash:SetPoint("TOPLEFT", inset, -inset)
    flash:SetPoint("BOTTOMRIGHT", -inset, inset)
    flash:SetColorTexture(unpack(Colors.actionBtnFlash))
    flash:SetBlendMode("ADD")
    flash:SetAlpha(0)   -- invisible at rest; animations raise/lower it on use
    button.flashTexture = flash

    -- Flash animation group
    local flashAnim = flash:CreateAnimationGroup()
    local fadeIn = flashAnim:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(0.5)
    fadeIn:SetDuration(0.08)
    fadeIn:SetOrder(1)
    local fadeOut = flashAnim:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(0.5)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(0.25)
    fadeOut:SetOrder(2)
    button.flashAnim = flashAnim

    -- Auto-attack / auto-repeat pulsing animation
    local autoAnim = flash:CreateAnimationGroup()
    autoAnim:SetLooping("REPEAT")
    local pulseIn = autoAnim:CreateAnimation("Alpha")
    pulseIn:SetFromAlpha(0)
    pulseIn:SetToAlpha(0.35)
    pulseIn:SetDuration(0.5)
    pulseIn:SetOrder(1)
    local pulseOut = autoAnim:CreateAnimation("Alpha")
    pulseOut:SetFromAlpha(0.35)
    pulseOut:SetToAlpha(0)
    pulseOut:SetDuration(0.5)
    pulseOut:SetOrder(2)
    button.autoAttackAnim = autoAnim

    -- Proc glow (spell activation overlay) â€” contained within button bounds
    local glowFrame = CreateFrame("Frame", nil, button)
    glowFrame:SetAllPoints(button)
    glowFrame:SetFrameLevel(button:GetFrameLevel() + 3)

    -- Inner fill glow (soft golden tint over the icon)
    local innerGlow = glowFrame:CreateTexture(nil, "ARTWORK")
    innerGlow:SetAllPoints()
    innerGlow:SetColorTexture(unpack(Colors.goldEdge))
    innerGlow:SetAlpha(0.2)
    innerGlow:SetBlendMode("ADD")

    -- Border edges (inside the button). ADD-blended like the active border, so
    -- also hand-rolled, but sized in real pixels through Border.ToUnits.
    local edgeSize = Border.ToUnits(glowFrame, 2)
    local glowTop = glowFrame:CreateTexture(nil, "OVERLAY")
    glowTop:SetPoint("TOPLEFT"); glowTop:SetPoint("TOPRIGHT")
    glowTop:SetHeight(edgeSize)
    glowTop:SetColorTexture(unpack(Colors.goldEdge))
    glowTop:SetBlendMode("ADD")

    local glowBottom = glowFrame:CreateTexture(nil, "OVERLAY")
    glowBottom:SetPoint("BOTTOMLEFT"); glowBottom:SetPoint("BOTTOMRIGHT")
    glowBottom:SetHeight(edgeSize)
    glowBottom:SetColorTexture(unpack(Colors.goldEdge))
    glowBottom:SetBlendMode("ADD")

    local glowLeft = glowFrame:CreateTexture(nil, "OVERLAY")
    glowLeft:SetPoint("TOPLEFT"); glowLeft:SetPoint("BOTTOMLEFT")
    glowLeft:SetWidth(edgeSize)
    glowLeft:SetColorTexture(unpack(Colors.goldEdge))
    glowLeft:SetBlendMode("ADD")

    local glowRight = glowFrame:CreateTexture(nil, "OVERLAY")
    glowRight:SetPoint("TOPRIGHT"); glowRight:SetPoint("BOTTOMRIGHT")
    glowRight:SetWidth(edgeSize)
    glowRight:SetColorTexture(unpack(Colors.goldEdge))
    glowRight:SetBlendMode("ADD")

    -- Glow pulse animation â€” stronger range for more visible pulsing
    local glowAnim = glowFrame:CreateAnimationGroup()
    glowAnim:SetLooping("REPEAT")
    local glowIn = glowAnim:CreateAnimation("Alpha")
    glowIn:SetFromAlpha(0.4)
    glowIn:SetToAlpha(1)
    glowIn:SetDuration(0.5)
    glowIn:SetOrder(1)
    local glowOut = glowAnim:CreateAnimation("Alpha")
    glowOut:SetFromAlpha(1)
    glowOut:SetToAlpha(0.4)
    glowOut:SetDuration(0.5)
    glowOut:SetOrder(2)

    glowFrame:Hide()
    button.glowFrame = glowFrame
    button.glowAnim = glowAnim

    -- Font sizes scale with button size (base: 36px)
    local scale = sz / 36
    local countFontSize = math.max(math.floor(10 * scale + 0.5), 7)
    local keybindFontSize = math.max(math.floor(9 * scale + 0.5), 6)
    local pad = math.max(math.floor(2 * scale + 0.5), 1)

    -- Count text (stacks / charges) â€” cyan tinted
    local countText = button:CreateFontString(nil, "OVERLAY")
    countText:SetFont(Fonts:Regular(), countFontSize, "OUTLINE")
    countText:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -pad - 1, pad + 1)
    countText:SetTextColor(unpack(Colors.White))
    countText:SetText("")

    -- Keybind text â€” subtle with shadow for readability
    local keybindText = button:CreateFontString(nil, "OVERLAY")
    keybindText:SetFont(Fonts:Regular(), keybindFontSize, "OUTLINE")
    keybindText:SetPoint("TOPLEFT", button, "TOPLEFT", pad + 1, -pad - 1)
    keybindText:SetTextColor(unpack(Colors.actionBtnKeybind))
    keybindText:SetShadowOffset(1, -1)
    keybindText:SetShadowColor(0, 0, 0, 0.8)
    keybindText:SetText("")

    button.icon = icon
    button.cooldownFrame = cooldown
    button.countText = countText
    button.keybindText = keybindText
    button.actionID = actionID
    -- Slot used for KEYBINDS. Stays fixed at the button's base bar slot even when
    -- the action slot is paged (e.g. bar 1 -> page 11 while skyriding), so the keys
    -- remain the bar's own (ACTIONBUTTON1..12) instead of following the paged slot.
    button.bindActionID = actionID
    button.isFlashing = false
    button.wasActive = false

    -- Click registration (drag pickup is handled via Shift+Click, not drag)
    button:RegisterForClicks("AnyUp", "AnyDown")

    self:UpdateActionButton(button)
    self:HookActionButtonEvents(button)

    return button
end

-- ============================================================
-- Granular button refreshers. Each updates ONE visual aspect, so the matching
-- Blizzard event can refresh just that instead of recomputing everything on a
-- per-frame poll. All read `button.actionID`; the secret-returning APIs (12.0
-- returns secret values in combat) stay wrapped in pcall. Safe on empty slots.
-- ============================================================

-- Cooldown swipe. In 12.0 (Midnight) GetActionCooldown returns "secret"
-- start/duration in combat which Cooldown:SetCooldown rejects from tainted code,
-- so we prefer the duration-object API (GetActionCooldownDuration +
-- SetCooldownFromDurationObject) which is secret-safe; clearIfZero clears the
-- swipe when there's no cooldown.
-- ============================================================
-- Assisted Combat (single-button assistant) icon
-- ============================================================
-- The "one-button assistant" action shows the icon of the NEXT recommended spell
-- (C_AssistedCombat.GetNextCastSpell), which changes continuously, so we poll it on
-- a throttled ticker rather than reacting to an event. All guarded so it no-ops if
-- the API isn't present.
local function AssistIconTexture()
    if not (C_AssistedCombat and C_AssistedCombat.GetNextCastSpell) then return nil end
    local spellID = C_AssistedCombat.GetNextCastSpell()
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(spellID) end
    return GetSpellTexture and GetSpellTexture(spellID) or nil
end

local function IsAssistedAction(actionID)
    return C_ActionBar and C_ActionBar.IsAssistedCombatAction
        and C_ActionBar.IsAssistedCombatAction(actionID) or false
end

local assistTicker = CreateFrame("Frame")
assistTicker:Hide()
local assistElapsed = 0
assistTicker:SetScript("OnUpdate", function(_, e)
    assistElapsed = assistElapsed + e
    local rate = tonumber(GetCVar and GetCVar("assistedCombatIconUpdateRate") or "") or 0.1
    if rate <= 0 then rate = 0.1 end
    if assistElapsed < rate then return end
    assistElapsed = 0
    ActionBars:RefreshAssistIcons()
end)

-- Repaint every assisted button to the current next-cast icon; stop the ticker when
-- no assisted button is shown anymore.
function ActionBars:RefreshAssistIcons()
    local tex = AssistIconTexture()
    local any = false
    self:ForEachButton(function(b)
        if b._assisted then
            any = true
            local t = tex or GetActionTexture(b.actionID)
            if t then b.icon:SetTexture(t); b.icon:Show() else b.icon:Hide() end
        end
    end)
    if not any then assistTicker:Hide() end
end

-- Icon texture. Its own aspect so SPELL_UPDATE_ICON (abilities whose icon mutates
-- without a slot change) can refresh just the icon. The single-button assistant is
-- special: its icon is the live next-cast spell, kept current by assistTicker.
function ActionBars:UpdateIcon(button)
    local id = button.actionID
    local assisted = IsAssistedAction(id)
    button._assisted = assisted
    local texture
    if assisted then
        texture = AssistIconTexture() or GetActionTexture(id)
        assistTicker:Show() -- poll the changing next-cast icon
    else
        texture = GetActionTexture(id)
    end
    if texture then
        button.icon:SetTexture(texture)
        button.icon:Show()
    else
        button.icon:Hide()
    end
end

-- Coalesced icon sweep for SPELL_UPDATE_ICON: it can fire in bursts and a hair
-- before the new texture settles, so refresh every button's icon once on a short timer.
function ActionBars:RequestIconRefresh()
    if self._iconRefreshPending then return end
    self._iconRefreshPending = true
    C_Timer.After(0.1, function()
        self._iconRefreshPending = false
        self:ForEachButton(function(b) self:UpdateIcon(b) end)
    end)
end

function ActionBars:UpdateCooldown(button)
    local cd = button.cooldownFrame
    if not cd then return end
    local actionID = button.actionID
    if not HasAction(actionID) then cd:Clear(); return end
    if C_ActionBar and C_ActionBar.GetActionCooldownDuration and cd.SetCooldownFromDurationObject then
        pcall(function()
            cd:SetCooldownFromDurationObject(C_ActionBar.GetActionCooldownDuration(actionID), true)
        end)
    else
        pcall(function()
            local start, duration = GetActionCooldown(actionID)
            cd:SetCooldown(start, duration)
        end)
    end
end

-- Stack / charge count.
function ActionBars:UpdateCount(button)
    local actionID = button.actionID
    local displayText = ""
    if HasAction(actionID) then
        pcall(function()
            if C_ActionBar and C_ActionBar.GetActionDisplayCount then
                displayText = C_ActionBar.GetActionDisplayCount(actionID) or ""
            elseif GetActionCount then
                local count = GetActionCount(actionID)
                if count and count > 1 then
                    displayText = tostring(count)
                end
            end
        end)
    end
    button.countText:SetText(displayText)
end

-- Usability tint AND range tint together: both write button.icon's vertex color,
-- so they must be resolved in one pass (out-of-range red overrides the usability
-- colour). This is also what the range watch re-runs while we have a target.
function ActionBars:UpdateUsable(button)
    local actionID = button.actionID
    if not HasAction(actionID) then return end
    button.icon:SetDesaturated(false)
    button.icon:SetVertexColor(1, 1, 1)
    button:SetAlpha(1)
    pcall(function()
        local isUsable, notEnoughMana = IsUsableAction(actionID)
        if not isUsable then
            if notEnoughMana then
                button.icon:SetVertexColor(0.25, 0.25, 0.85) -- OOM blue
            else
                button.icon:SetDesaturated(true)             -- unusable
                button:SetAlpha(0.5)
            end
        end
    end)
    pcall(function()
        if IsActionInRange(actionID) == false then
            button.icon:SetVertexColor(0.9, 0.2, 0.2)        -- out of range red
        end
    end)
end

-- Active state: current/auto-repeat border + auto-attack pulse. The Is* APIs
-- return secret values in combat (12.0), so the whole block is pcall'd.
function ActionBars:UpdateState(button)
    local actionID = button.actionID
    if not HasAction(actionID) then
        button.activeBorder:Hide()
        if button.autoAttackAnim then button.autoAttackAnim:Stop() end
        return
    end
    pcall(function()
        local isActive = IsCurrentAction(actionID)
        local isAutoRepeat = IsAutoRepeatAction(actionID)
        local isAttack = IsAttackAction and IsAttackAction(actionID)

        if isActive or isAutoRepeat then
            button.activeBorder:Show()
        else
            button.activeBorder:Hide()
        end

        if isAutoRepeat or (isAttack and isActive) then
            if not button.autoAttackAnim:IsPlaying() then
                button.autoAttackAnim:Play()
            end
        else
            if button.autoAttackAnim:IsPlaying() then
                button.autoAttackAnim:Stop()
                button.flashTexture:SetAlpha(0)
            end
        end
    end)
end

-- Proc glow (spell activation overlay). Driven by the GLOW_SHOW/HIDE events.
function ActionBars:UpdateGlow(button)
    local actionID = button.actionID
    local IsOverlayed = C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed or IsSpellOverlayed
    local showGlow = false
    if HasAction(actionID) and IsOverlayed then
        local actionType, id, subType = GetActionInfo(actionID)
        local spellId
        if actionType == "spell" then
            spellId = id
        elseif actionType == "macro" then
            if subType == "spell" then
                spellId = id
            elseif GetMacroSpell then
                spellId = GetMacroSpell(id)
            end
        end
        if spellId then
            showGlow = IsOverlayed(spellId)
        end
    end

    if showGlow then
        if not button.glowFrame:IsShown() then
            button.glowFrame:Show()
            button.glowAnim:Play()
        end
    else
        if button.glowFrame:IsShown() then
            button.glowFrame:Hide()
            button.glowAnim:Stop()
        end
    end
end

-- Full refresh: keybind + icon/contents + every visual aspect. Used on (re)build,
-- page change and ACTIONBAR_SLOT_CHANGED. Frequent in-combat events use the
-- per-aspect refreshers above instead of redoing all of this.
function ActionBars:UpdateActionButton(button)
    local actionID = button.actionID

    -- Keybind text (shown even on empty slots). bindActionID is the bar's own fixed
    -- slot so the key stays put even when bar 1 pages onto a bonus bar.
    local key = self:GetBindingForAction(button.bindActionID or actionID)
    button.keybindText:SetText(self:ShortenKeyText(key))

    if not HasAction(actionID) then
        button.icon:Hide()
        button.countText:SetText("")
        if button.hideEmpty and not self._gridShown then
            -- Fade the slot out AND make it non-interactive (no clicks/hover, so it
            -- doesn't swallow the mouse or accept drops while hidden). SetAlpha is
            -- unprotected, but EnableMouse on a secure action button is protected in
            -- combat -- skip it there and let PLAYER_REGEN_ENABLED reconcile it.
            -- While the grid is shown (a spell is on the cursor) we skip this so the
            -- empty slot reappears and can receive the drop.
            button:SetAlpha(0)
            if not InCombatLockdown() then button:EnableMouse(false) end
        else
            button:SetAlpha(0.45)
            if not InCombatLockdown() then button:EnableMouse(true) end
            self:SetButtonBorderColor(button, button.borderColorDim or Colors.actionBtnBorderDim)
            button.keybindText:SetTextColor(unpack(Colors.actionBtnKeybindDim))
        end
        button.activeBorder:Hide()
        if button.cooldownFrame then button.cooldownFrame:Clear() end
        if button.glowFrame then button.glowFrame:Hide(); button.glowAnim:Stop() end
        if button.autoAttackAnim then button.autoAttackAnim:Stop() end
        return
    end

    -- Occupied slot: restore interactivity/border/opacity + icon, then each aspect.
    button:SetAlpha(1)
    if not InCombatLockdown() then button:EnableMouse(true) end
    self:SetButtonBorderColor(button, button.borderColor or Colors.actionBtnBorder)
    button.keybindText:SetTextColor(unpack(Colors.actionBtnKeybind))

    self:UpdateIcon(button)

    self:UpdateCooldown(button)
    self:UpdateCount(button)
    self:UpdateUsable(button)
    self:UpdateState(button)
    self:UpdateGlow(button)
end

-- ============================================================
-- Event dispatch helpers
-- ============================================================
-- Run fn(button) for every shown button across all bars.
function ActionBars:ForEachButton(fn)
    for _, bar in ipairs(self.bars) do
        if bar.buttons then
            for _, button in ipairs(bar.buttons) do
                if button.actionID and button:IsShown() then
                    fn(button)
                end
            end
        end
    end
end

-- Full-refresh the button(s) bound to an action slot (ACTIONBAR_SLOT_CHANGED gives
-- the slot, or 0/nil for "all"). Bar 1's buttons carry their live paged actionID,
-- so matching on actionID hits the right button on any page.
function ActionBars:RefreshSlot(slot)
    if not slot or slot == 0 then
        self:ForEachButton(function(b) self:UpdateActionButton(b) end)
    else
        self:ForEachButton(function(b)
            if b.actionID == slot then self:UpdateActionButton(b) end
        end)
    end
end

-- ============================================================
-- Range watch -- the ONLY visual that genuinely needs polling (no reliable
-- "entered/left range" event). A single SHARED OnUpdate (not one per button) runs
-- only while we have a target, re-evaluating the range/usability tint a few times
-- a second. No target -> the watch is stopped, so it costs nothing at rest.
-- ============================================================
function ActionBars:StartRangeWatch()
    if self._rangeWatching then return end
    if not self._rangeFrame then self._rangeFrame = CreateFrame("Frame") end
    local acc = 0
    self._rangeFrame:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.15 then return end
        acc = 0
        ActionBars:ForEachButton(function(b)
            if HasAction(b.actionID) then ActionBars:UpdateUsable(b) end
        end)
    end)
    self._rangeWatching = true
end

function ActionBars:StopRangeWatch()
    if not self._rangeWatching then return end
    self._rangeFrame:SetScript("OnUpdate", nil)
    self._rangeWatching = false
    -- Clear any lingering out-of-range tint now that we won't re-evaluate.
    self:ForEachButton(function(b)
        if HasAction(b.actionID) then self:UpdateUsable(b) end
    end)
end

-- Start/stop the range watch based on whether we currently have a target.
function ActionBars:UpdateRangeWatch()
    if UnitExists("target") then
        self:StartRangeWatch()
    else
        self:StopRangeWatch()
    end
end

function ActionBars:HookActionButtonEvents(button)
    -- No per-button OnUpdate: button visuals are refreshed by Blizzard events
    -- (cooldown / usable / state / charges / slot-changed / glow) dispatched in
    -- the module's OnEvent, plus the shared range watch. See ActionBars:Initialize.

    -- Shift+Click: pick up action; Normal click: flash + place if cursor has something
    button:HookScript("PostClick", function(self, mouseButton)
        -- Pickup/place are MOUSE interactions only. Keybinds fire via the "HOTKEY"
        -- virtual button (see SetBarBindings), so a Shift-modified keybind must never
        -- reach the pickup path and wipe the slot.
        local isMouse = mouseButton == "LeftButton" or mouseButton == "RightButton"
            or mouseButton == "MiddleButton" or mouseButton == "Button4" or mouseButton == "Button5"

        if isMouse and IsShiftKeyDown() then
            -- Shift+Click: pick up (or swap) the action from this slot
            if not InCombatLockdown() and HasAction(self.actionID) then
                PickupAction(self.actionID)
                ActionBars:UpdateActionButton(self)
            end
            return
        end

        -- Normal click with cursor holding something: place it in this slot
        if isMouse and not InCombatLockdown() and GetCursorInfo() then
            PlaceAction(self.actionID)
            ActionBars:UpdateActionButton(self)
            return
        end

        -- Flash on use
        if HasAction(self.actionID) then
            if self.flashAnim and not self.flashAnim:IsPlaying() then
                self.flashAnim:Play()
            end
        end
    end)

    -- Drop: place the cursor action into this slot (e.g. from spellbook drag)
    button:SetScript("OnReceiveDrag", function(self)
        if InCombatLockdown() then return end
        PlaceAction(self.actionID)
        ActionBars:UpdateActionButton(self)
    end)

    -- Tooltip
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetAction(self.actionID)
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)
end

-- Resolve the relative frame for a bar config from the shared anchor pool.
-- "screen"/self/unknown -> UIParent. Cross-module targets (e.g. resource bars)
-- resolve through the same registry.
function ActionBars:ResolveRelativeFrame(barIndex, config)
    local anchorTo = config.anchorTo or "screen"
    if anchorTo == "screen" or anchorTo == ("ActionBars:" .. barIndex) then
        return UIParent
    end
    return VivisnaiUI.Anchors:GetFrame(anchorTo) or UIParent
end

-- Apply position to a bar frame. Delegates to the shared anchor helper, which
-- guards against dependency cycles (falls back to the screen on a cyclic anchor).
function ActionBars:ApplyBarPosition(bar, barIndex, config)
    VivisnaiUI.Anchors:ApplyPoint(bar, config, "ActionBars:" .. barIndex)
end

-- Reposition a single bar live (no reload needed)
function ActionBars:RepositionBar(barIndex)
    local bar = self.bars[barIndex]
    if not bar then return end

    local config = VivisnaiUI:GetBarConfig(barIndex)
    if not config then return end

    self:ApplyBarPosition(bar, barIndex, config)
    -- Frames anchored to this bar (other bars, resource bars, ...) follow it
    -- automatically through WoW's live anchor chain; no manual reposition needed.
    -- Frame *replacement* on a rebuild is handled via the anchor-pool callback.
end

-- The anchor pool changed (a target frame appeared, or was destroyed/recreated
-- on a rebuild). Re-anchor any of our bars that point at a pool frame so they
-- track the new frame object instead of a stale one.
function ActionBars:OnAnchorsChanged()
    if not self.bars then return end
    for barIndex, bar in pairs(self.bars) do
        local config = VivisnaiUI:GetBarConfig(barIndex)
        if config and (config.anchorTo or "screen") ~= "screen" then
            self:ApplyBarPosition(bar, barIndex, config)
        end
    end
end

-- Relayout a bar in place: re-position its buttons in the static grid (no
-- animation). Used when columns/alignment/spacing change. Falls back to
-- RebuildBar when button size/height/border thickness changed, since those are
-- baked at fixed pixel sizes on creation.
function ActionBars:RelayoutBar(barIndex)
    -- Relayout shows/hides/recreates the protected action buttons, which is
    -- forbidden in combat. Defer the change until combat ends (the saved-var
    -- value is already stored by the caller, so nothing is lost).
    if InCombatLockdown() then
        self._pendingRelayout = self._pendingRelayout or {}
        self._pendingRelayout[barIndex] = true
        return
    end

    local bar = self.bars[barIndex]
    if not bar or not bar.buttons then
        self:RebuildBar(barIndex)
        return
    end

    local config = VivisnaiUI:GetBarConfig(barIndex)
    if not config then return end

    -- Button size or border thickness changed: must rebuild (textures/backdrops
    -- and the border overlay are built at fixed pixel sizes on creation).
    if bar.buttons[1] then
        local curSize = bar.buttons[1]:GetWidth()
        local curHeight = bar.buttons[1]:GetHeight()
        if math.abs(curSize - config.buttonSize) > 0.5
            or math.abs(curHeight - ButtonHeight(config)) > 0.5
            or (bar.buttons[1].borderSize or 0) ~= (config.borderSize or ActionBars.BAR_DEFAULTS.borderSize) then
            self:RebuildBar(barIndex)
            return
        end
    end

    -- Footprint (orientation-aware) -- see GetBarFootprint.
    local bpr, _, width, height = self:GetBarFootprint(config)

    bar.bpr = bpr
    bar:SetSize(width, height)
    self:ApplyBarPosition(bar, barIndex, config)

    -- Re-lay out the buttons in their fixed grid (shows config.buttons, hides rest).
    self:ApplyBarMode(bar, config)
    self:ApplyBarOpacity(barIndex)

    -- Reposition dependent bars
    self:RepositionBar(barIndex)

    -- The bar's footprint may have changed (columns/buttons/size/spacing) -- let
    -- anything anchored to it with matchSize re-equalise live.
    VivisnaiUI.Anchors:NotifyResized("ActionBars:" .. barIndex)
end

-- Rebuild a bar completely (destroy + recreate from current config)
function ActionBars:RebuildBar(barIndex)
    self:DestroyBar(self.bars[barIndex])
    self.bars[barIndex] = nil
    self:CreateActionBar(barIndex)
end

-- Add a new bar (creates the saved-var entry + the live frame).
-- Returns the new bar index. New bars stack upward from the default position.
-- Hard cap at 8 bars (one per real Blizzard action bar with a defined slot mapping).
local MAX_BARS = #BAR_SLOT_START
function ActionBars:AddBar()
    local bars = VivisnaiUI:GetProfile().actionBars
    if #bars >= MAX_BARS then return nil end
    local newIndex = #bars + 1
    bars[newIndex] = { y = (ActionBars.BAR_DEFAULTS.y or 40) + (newIndex - 1) * 50 }
    if self.initialized and not InCombatLockdown() then
        self:CreateActionBar(newIndex)
    end
    return newIndex
end

-- Remove a bar. Removing from the middle of the array shifts every later bar's
-- index, and bars cache their index (bar.barIndex, action-slot mapping, etc.),
-- so we rebuild all bars afterwards to keep frames in sync with the saved vars.
-- Before a bar is removed, fix up every anchor that referenced it by its stable id.
-- `table.remove` shifts the indices of all higher bars down by one, so their ids
-- ("ActionBars:k") would otherwise become stale -- a child could end up anchored to
-- the wrong bar or even to itself, sending it flying. We:
--   * detach DIRECT children of the removed bar to the screen IN PLACE (ClearAnchor
--     reads the still-live position, so they keep their current spot), and
--   * decrement any "ActionBars:k" reference with k > removed to k-1.
-- Runs BEFORE table.remove so positions are still valid and ids still resolve.
function ActionBars:RemapAnchorsForRemoval(removed)
    local Anchors = VivisnaiUI.Anchors
    local removedId = "ActionBars:" .. removed
    -- Snapshot ids first: ClearAnchor fires pool callbacks that re-apply anchors.
    local ids = {}
    for id in pairs(Anchors._registry) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        if id ~= removedId then
            local cfg = Anchors:WritableConfig(id)
            local target = cfg and cfg.anchorTo
            if type(target) == "string" then
                if target == removedId then
                    Anchors:ClearAnchor(id)   -- keep position, detach to screen
                else
                    local k = tonumber(target:match("^ActionBars:(%d+)$"))
                    if k and k > removed then
                        cfg.anchorTo = "ActionBars:" .. (k - 1)
                    end
                end
            end
        end
    end
end

function ActionBars:RemoveBar(barIndex)
    local bars = VivisnaiUI:GetProfile().actionBars
    if not bars[barIndex] then return end
    if self.initialized and not InCombatLockdown() then
        self:RemapAnchorsForRemoval(barIndex)
    end
    table.remove(bars, barIndex)
    if self.initialized and not InCombatLockdown() then
        self:CreateAllBars()
    end
end

function ActionBars:Register()
    VivisnaiUI:RegisterModule("ActionBars")
end

-- Contribute the global action-bar actions (Add bar / Edit keybinds) to the Edit
-- Mode toolbar. Bar SELECTION now lives only in Edit Mode (click a bar), so the
-- floating config window is purely per-bar; these two global actions move here.
function ActionBars:RegisterEditModeTools()
    local EM = VivisnaiUI.EditMode
    if not (EM and EM.RegisterToolButton) then return end
    local L = VivisnaiUI.L
    EM:RegisterToolButton("actionbars_add", L["add_bar"], function()
        if InCombatLockdown() then
            return
        end
        if #VivisnaiUI:GetProfile().actionBars >= MAX_BARS then
            return
        end
        local idx = ActionBars:AddBar()
        -- Open the new bar's config straight away so it can be tweaked.
        if idx and VivisnaiUI.Settings and EM.overlay then
            VivisnaiUI.Settings:OpenModuleWindow("actionbars", EM.overlay, "ActionBars:" .. idx)
        end
    end, 110)
    EM:RegisterToolButton("actionbars_keybinds", L["edit_keybinds"], function()
        ActionBars:ToggleKeybindMode(true)
    end, 110)
end



-- Event handling
-- We listen for THIS subaddon's own ADDON_LOADED. The base VivisnaiUI addon is
-- a hard dependency, so by the time we load it has already fired its own
-- ADDON_LOADED and run InitDB â€” meaning waiting for "VivisnaiUI" here would
-- never fire (that event is already in the past).
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")

eventFrame:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName == SUBADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        ActionBars:RegisterDefaults()
        ActionBars:SetupColors()
        -- Rebuild on profile switch.
        VivisnaiUI:RegisterReloadCallback(function() ActionBars:OnProfileChanged() end)
        -- Re-anchor when the shared anchor pool changes (cross-module targets).
        VivisnaiUI:RegisterAnchorsCallback(function() ActionBars:OnAnchorsChanged() end)
        ActionBars:Register()
        ActionBars:Initialize()
        ActionBars:RegisterEditModeTools()
    end
end)
