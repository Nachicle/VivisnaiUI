local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.Widgets = {}

-- Registry of modules (including those provided by subaddons like
-- VivisnaiUI_ActionBars). Modules call VivisnaiUI:RegisterModule(name) so the
-- base addon has a record of what is active.
VivisnaiUI.modules = VivisnaiUI.modules or {}

function VivisnaiUI:RegisterModule(name)
    self.modules[name] = true
end

function VivisnaiUI:IsModuleRegistered(name)
    return self.modules[name] == true
end

-- Auto-register a widget into its parent layout if the parent supports it
local function AutoRegister(frame, parent)
    if parent and parent.AddElement then
        parent:AddElement(frame)
    end
end
VivisnaiUI.Widgets._AutoRegister = AutoRegister

-- ============================================================
-- Reload callbacks -- modules subscribe to rebuild/restyle themselves
-- whenever something core-level changes (a profile switch, a font finishing
-- its load, Edit Mode discarding changes, ...). Not tied to any one cause,
-- so callers just ask for a reload instead of routing through whichever
-- subsystem happened to trigger it.
-- ============================================================
VivisnaiUI._reloadCallbacks = VivisnaiUI._reloadCallbacks or {}

function VivisnaiUI:RegisterReloadCallback(fn)
    table.insert(self._reloadCallbacks, fn)
end

-- Rebuilding secure/protected frames is forbidden in combat, so a reload
-- requested mid-fight waits here instead of erroring -- the timer keeps
-- re-checking InCombatLockdown() until it's safe, then runs the callbacks.
local RELOAD_COMBAT_RETRY_DELAY_SECONDS = 1

function VivisnaiUI:FireReload()
    if InCombatLockdown() then
        C_Timer.After(RELOAD_COMBAT_RETRY_DELAY_SECONDS, function()
            self:FireReload()
        end)
        return
    end

    for _, fn in ipairs(self._reloadCallbacks) do
        pcall(fn)
    end
end

function VivisnaiUI:Initialize()
    self.VERSION = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"
    self:InitLocale()
    self.Config:InitDB()

    self:RegisterSlashCommands()

    self:ApplyCoreProfileSettings()
end

-- Re-apply the core settings that depend on the active profile (theme). Called
-- on init and whenever the active profile changes.
function VivisnaiUI:ApplyCoreProfileSettings()
    local profile = self:GetProfile()
    if profile.theme and profile.theme.useClassColor then
        local _, classToken = UnitClass("player")
        self.Colors:SetClassTheme(classToken)
    else
        self.Colors:SetClassTheme(nil)
    end
end

-- ============================================================
-- /vui reset
-- ============================================================
-- `text` is filled in lazily right before showing: the locale table doesn't exist
-- yet when this file loads (InitLocale runs later, from Initialize).
StaticPopupDialogs["VUI_RESET_ALL"] = {
    text      = "",
    button1   = ACCEPT,
    button2   = CANCEL,
    showAlert = true,   -- it's destructive; give it the warning icon
    OnAccept  = function() VivisnaiUI.Config:ResetAll() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- Confirmation gate for the reset. It deletes every profile on the ACCOUNT (not
-- just this character's) and can't be undone, so it never fires straight off the
-- slash command -- a mistyped `/vui reset` should cost a click, not a whole setup.
function VivisnaiUI:PromptResetAll()
    local L = self.L
    -- ResetAll ends in ReloadUI. That isn't protected, so it would technically
    -- work mid-fight, but silently yanking the UI out from under someone in combat
    -- is never what they meant -- refuse and let them re-run it after.
    if InCombatLockdown() then
        return
    end
    StaticPopupDialogs["VUI_RESET_ALL"].text = L["reset_confirm"]
    StaticPopup_Show("VUI_RESET_ALL")
end

function VivisnaiUI:RegisterSlashCommands()
    SLASH_VIVISNAIUI1 = "/vui"
    SlashCmdList["VIVISNAIUI"] = function(msg)
        msg = strtrim(msg or ""):lower()
        if msg == "edit" then
            VivisnaiUI.EditMode:Toggle()
        elseif msg == "reset" then
            VivisnaiUI:PromptResetAll()
        else
            VivisnaiUI.Settings:Toggle()
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            VivisnaiUI:Initialize()
        end
    elseif event == "PLAYER_LOGIN" then
        -- Spec is known now: switch from the tentative Global to the spec's profile.
        VivisnaiUI.Profiles:ApplyForCurrentSpec()
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        if arg1 == "player" then
            VivisnaiUI.Profiles:ApplyForCurrentSpec()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Apply a profile switch that was deferred during combat.
        VivisnaiUI.Profiles:ApplyPending()
    end
end)
