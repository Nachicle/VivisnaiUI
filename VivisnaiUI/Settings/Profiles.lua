-- VivisnaiUI Settings: Profiles tab
-- Manage account-wide profiles and assign them to the current character's specs.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local Config = VivisnaiUI.Config

local contentFrame   -- scroll content frame
local root           -- VLayout holding the rebuilt controls
local Render         -- forward declaration

local function P() return VivisnaiUI.Profiles end

local function SyncContentHeight()
    if contentFrame and root then
        contentFrame:SetHeight(math.max(root:GetHeight(), 1))
    end
end

-- The StaticPopup edit box, robust across client variants.
local function PopupEditBox(self)
    return self.editBox or self.EditBox
        or (self.GetName and self:GetName() and _G[self:GetName() .. "EditBox"])
end

-- Export: a read-only-ish box pre-filled with the string, selected for copy.
-- `text` is filled lazily before showing: the locale table isn't ready when this
-- file loads.
StaticPopupDialogs["VUI_PROFILE_EXPORT"] = {
    text         = "",
    button1      = CLOSE,
    hasEditBox   = true,
    editBoxWidth = 350,
    maxLetters   = 0,
    OnShow = function(self, data)
        local eb = PopupEditBox(self)
        if eb then
            eb:SetText((data and data.text) or "")
            eb:HighlightText()
            eb:SetFocus()
        end
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- Import: paste a string and accept to create a new profile from it.
StaticPopupDialogs["VUI_PROFILE_IMPORT"] = {
    text         = "",
    button1      = ACCEPT,
    button2      = CANCEL,
    hasEditBox   = true,
    editBoxWidth = 350,
    maxLetters   = 0,
    OnShow = function(self)
        local eb = PopupEditBox(self)
        if eb then eb:SetText(""); eb:SetFocus() end
    end,
    OnAccept = function(self)
        local eb = PopupEditBox(self)
        local text = eb and eb:GetText() or ""
        local name = VivisnaiUI.Profiles:Import(text)
        if name and Render then
            Render()
        end
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        StaticPopup_OnClick(parent, 1)
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

Render = function(mountRoot, panel)
    root = mountRoot or root
    if panel then contentFrame = panel.content end
    if not root then return end
    local L = VivisnaiUI.L
    local Profiles = P()
    root:ClearElements()

    local names = Profiles:GetNames()
    local active = Profiles:GetActiveName()
    local isGlobal = (active == Config.GLOBAL_PROFILE)

    -- ----------------------------------------------------------------
    -- Active profile
    -- ----------------------------------------------------------------
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["profiles"], 12, Colors.textAccent)

    Widgets:CreateDropdown(root, L["active_profile"], names, active, function(val)
        Profiles:SwitchTo(val)
        -- Persist the choice: profiles are resolved per-spec on login, so assign
        -- this profile to the current spec, otherwise the switch is lost on reload.
        local specID = Profiles:CurrentSpecID()
        if specID then
            Profiles:SetSpecProfile(specID, val == Config.GLOBAL_PROFILE and nil or val)
        end
        Render()
    end)

    -- ----------------------------------------------------------------
    -- Create / duplicate
    -- ----------------------------------------------------------------
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["create_profile"], 12, Colors.textAccent)

    local createRow = Widgets:CreateHLayout(root, 6)
    local nameBox = Widgets:CreateEditBox(createRow, 150, L["new_profile_name"])
    Widgets:CreateButton(createRow, L["create"], function()
        local text = nameBox:GetText()
        local ok = Profiles:Create(text)
        if ok then
            Render()
        end
    end, 80, 22)
    Widgets:CreateButton(createRow, L["duplicate_active"], function()
        local text = nameBox:GetText()
        local ok = Profiles:Copy(active, text)
        if ok then
            Render()
        end
    end, 120, 22)

    -- ----------------------------------------------------------------
    -- Rename / delete the active profile (Global is protected)
    -- ----------------------------------------------------------------
    if not isGlobal then
        local renameRow = Widgets:CreateHLayout(root, 6)
        local renameBox = Widgets:CreateEditBox(renameRow, 150, active)
        Widgets:CreateButton(renameRow, L["rename"], function()
            local text = renameBox:GetText()
            local ok = Profiles:Rename(active, text)
            if ok then
                Render()
            end
        end, 80, 22)

        Widgets:CreateButton(root, string.format(L["delete_profile_confirm"], active), function()
            local ok = Profiles:Delete(active)
            if ok then
                Render()
            end
        end, 220, 24)
    end

    -- ----------------------------------------------------------------
    -- Import / export (portable text strings)
    -- ----------------------------------------------------------------
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["share_profile"], 12, Colors.textAccent)

    local shareRow = Widgets:CreateHLayout(root, 6)
    Widgets:CreateButton(shareRow, L["export_active"], function()
        local str = Profiles:Export(active)
        if str then
            StaticPopupDialogs["VUI_PROFILE_EXPORT"].text = L["export_popup_text"]
            StaticPopup_Show("VUI_PROFILE_EXPORT", active, nil, { text = str })
        end
    end, 130, 22)
    Widgets:CreateButton(shareRow, L["import"], function()
        StaticPopupDialogs["VUI_PROFILE_IMPORT"].text = L["import_popup_text"]
        StaticPopup_Show("VUI_PROFILE_IMPORT")
    end, 100, 22)

    -- ----------------------------------------------------------------
    -- Per-spec assignment (current character)
    -- ----------------------------------------------------------------
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["spec_assignments"], 12, Colors.textAccent)
    Widgets:CreateLabel(root, L["spec_assign_hint"])

    local numSpecs = GetNumSpecializations and GetNumSpecializations() or 0
    local currentSpecID = Profiles:CurrentSpecID()
    for i = 1, numSpecs do
        local specID, specName = GetSpecializationInfo(i)
        if specID then
            local assigned = Profiles:GetSpecProfile(specID) or Config.GLOBAL_PROFILE
            local labelName = specName
            if specID == currentSpecID then
                labelName = specName .. " *"
            end
            Widgets:CreateDropdown(root, labelName, names, assigned, function(val)
                Profiles:SetSpecProfile(specID, val == Config.GLOBAL_PROFILE and nil or val)
                if specID == Profiles:CurrentSpecID() then
                    Profiles:ApplyForCurrentSpec()
                end
                Render()
            end)
        end
    end

    SyncContentHeight()
    C_Timer.After(0, SyncContentHeight)
end

function Settings:CreateProfilesPanel(parent)
    local panel = self:CreatePanel(parent, "profiles")
    self:MountPanel(panel, Render)
end

-- Expose the same render as a reusable floating panel (Edit Mode's Profiles
-- button), without a duplicate tab. nameKey is resolved lazily since the locale
-- isn't built yet when this file loads.
Settings.modulePanels["profiles"] = { nameKey = "Profiles", render = Render }
