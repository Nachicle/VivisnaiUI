-- VivisnaiUI_UnitFrames: configuration panel
-- Each unit frame (Player/Target/Target of Target/Pet) gets its own fully
-- independent config panel, mirroring Action Bars: there's no shared "global
-- style" section, the panel just focuses whichever frame was clicked in Edit
-- Mode (anchorId "UnitFrames:<unit>" -> that unit's own uc table).
--
-- Within a unit's panel, controls are grouped by ELEMENT (Layout, Unit name,
-- Health text, Health bar, Power bar, Role icon) rather than by a single
-- shared "style" blob -- each element owns its own size/offset/etc.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors

local contentFrame  -- scroll content frame
local root          -- VLayout that holds the (rebuilt) controls
local Render        -- forward declaration

local UNIT_LABEL_KEY = { player = "Player", target = "Target", targettarget = "Target of Target", focus = "Focus", pet = "Pet" }

-- Which unit's panel is showing. Chosen by CLICKING that frame in Edit Mode
-- (the anchorId below), so there's no in-panel unit selector.
local selectedUnit = "player"

local function cfg() return VivisnaiUI:GetProfile().unitFrames end

local function Apply()
    local uf = VivisnaiUI.UnitFrames
    if uf and uf.frames then uf:Refresh() end
end

local function SyncContentHeight()
    if contentFrame and root then
        contentFrame:SetHeight(math.max(root:GetHeight(), 1))
    end
end

-- Localized "text format" dropdown (Value / Percent / Both) bound to a config key.
local function TextFormatDropdown(L, current, onPick)
    local labels = { VALUE = L["Value"], PERCENT = L["Percent"], BOTH = L["Both"] }
    local list, labelToToken = {}, {}
    for _, t in ipairs({ "VALUE", "PERCENT", "BOTH" }) do
        list[#list + 1] = labels[t]
        labelToToken[labels[t]] = t
    end
    Widgets:CreateDropdown(root, L["Text format"], list, labels[current] or labels.VALUE, function(label)
        onPick(labelToToken[label] or "VALUE")
    end)
end

Render = function(mountRoot, panel, anchorId)
    root = mountRoot or root
    if panel then contentFrame = panel.content end
    if not root then return end
    -- Opened from Edit Mode on a specific frame ("UnitFrames:target") -> focus it.
    if anchorId then
        local unit = anchorId:match("^UnitFrames:(%a+)$")
        if unit and UNIT_LABEL_KEY[unit] then selectedUnit = unit end
    end
    local L = VivisnaiUI.L
    local c = cfg()
    root:ClearElements()

    local uc = c.units[selectedUnit]
    if not uc then
        SyncContentHeight()
        return
    end

    -- Show which unit this is in the floating window's title bar (no redundant label).
    local win = VivisnaiUI.Settings and VivisnaiUI.Settings.moduleWindow
    if win and win.titleText then
        win.titleText:SetText(L[UNIT_LABEL_KEY[selectedUnit]])
    end

    -- ============================== Layout ==============================
    -- Frame-wide geometry: shared by both bars, so it doesn't belong to any
    -- single element below.
    Widgets:CreateLabel(root, L["Layout"], 12, Colors.textAccent)

    local mrRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(mrRow, L["Mirror (name on right)"])
    Widgets:CreateToggleSwitch(mrRow, uc.mirror == true, function(on) uc.mirror = on; Apply() end)

    Widgets:CreateLabel(root, L["Width"])
    Widgets:CreateSlider(root, 80, 400, uc.width, function(v) uc.width = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Spacing"])
    Widgets:CreateSlider(root, 0, 10, uc.spacing, function(v) uc.spacing = v; Apply() end, 320)

    -- ============================== Unit name ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Unit name"], 12, Colors.textAccent)

    local snRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(snRow, L["Show name"])
    Widgets:CreateToggleSwitch(snRow, uc.showName ~= false, function(on) uc.showName = on; Apply() end)

    Widgets:CreateLabel(root, L["Font size"])
    Widgets:CreateSlider(root, 6, 22, uc.nameFontSize, function(v) uc.nameFontSize = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Name offset X"])
    Widgets:CreateSlider(root, -100, 100, uc.nameOffsetX, function(v) uc.nameOffsetX = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Name offset Y"])
    Widgets:CreateSlider(root, -50, 50, uc.nameOffsetY, function(v) uc.nameOffsetY = v; Apply() end, 320)

    -- ============================== Health text ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Health text"], 12, Colors.textAccent)

    local shRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(shRow, L["Show health text"])
    Widgets:CreateToggleSwitch(shRow, uc.showHealthText ~= false, function(on) uc.showHealthText = on; Apply() end)

    TextFormatDropdown(L, uc.healthTextFormat, function(t) uc.healthTextFormat = t; Apply() end)

    Widgets:CreateLabel(root, L["Font size"])
    Widgets:CreateSlider(root, 6, 22, uc.healthFontSize, function(v) uc.healthFontSize = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Health offset X"])
    Widgets:CreateSlider(root, -100, 100, uc.healthOffsetX, function(v) uc.healthOffsetX = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["Health offset Y"])
    Widgets:CreateSlider(root, -50, 50, uc.healthOffsetY, function(v) uc.healthOffsetY = v; Apply() end, 320)

    -- ============================== Health bar ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Health bar"], 12, Colors.textAccent)

    Widgets:CreateLabel(root, L["Health height"])
    Widgets:CreateSlider(root, 10, 50, uc.healthHeight, function(v) uc.healthHeight = v; Apply() end, 320)

    local chRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(chRow, L["Color health by class"])
    Widgets:CreateToggleSwitch(chRow, uc.classColorHealth, function(on) uc.classColorHealth = on; Apply() end)

    -- ============================== Power bar ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Power bar"], 12, Colors.textAccent)

    local pwRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(pwRow, L["Show power bar"])
    Widgets:CreateToggleSwitch(pwRow, uc.showPower ~= false, function(on) uc.showPower = on; Apply() end)

    Widgets:CreateLabel(root, L["Power height"])
    Widgets:CreateSlider(root, 2, 20, uc.powerHeight, function(v) uc.powerHeight = v; Apply() end, 320)

    -- ============================== Role icon ==============================
    -- Only ever shows on the player frame (see UnitFrames.lua:LayoutName).
    if selectedUnit == "player" then
        Widgets:CreateSectionLine(root)
        Widgets:CreateLabel(root, L["Role icon"], 12, Colors.textAccent)

        local riRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(riRow, L["Show role icon"])
        Widgets:CreateToggleSwitch(riRow, uc.showRoleIcon ~= false, function(on) uc.showRoleIcon = on; Apply() end)

        Widgets:CreateLabel(root, L["Role icon size"])
        Widgets:CreateSlider(root, 8, 32, uc.roleIconSize, function(v) uc.roleIconSize = v; Apply() end, 320)

        -- ============================== Leader icon ==============================
        -- Player-only as well: it marks YOU as the group leader.
        Widgets:CreateSectionLine(root)
        Widgets:CreateLabel(root, L["Leader icon"], 12, Colors.textAccent)

        local liRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(liRow, L["Show leader icon"])
        Widgets:CreateToggleSwitch(liRow, uc.showLeaderIcon ~= false, function(on) uc.showLeaderIcon = on; Apply() end)

        Widgets:CreateLabel(root, L["Leader icon size"])
        Widgets:CreateSlider(root, 8, 32, uc.leaderIconSize, function(v) uc.leaderIconSize = v; Apply() end, 320)

        -- ============================== State icons ==============================
        -- Resting and combat are player-only states sharing ONE slot (same size,
        -- same offset, never both at once), so they share a section too.
        Widgets:CreateSectionLine(root)
        Widgets:CreateLabel(root, L["State icons"], 12, Colors.textAccent)

        local restRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(restRow, L["Show rest icon"])
        Widgets:CreateToggleSwitch(restRow, uc.showRestIcon ~= false, function(on) uc.showRestIcon = on; Apply() end)

        local combatRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(combatRow, L["Show combat icon"])
        Widgets:CreateToggleSwitch(combatRow, uc.showCombatIcon ~= false, function(on) uc.showCombatIcon = on; Apply() end)

        -- Sizes the shared slot; both icons fill it.
        Widgets:CreateLabel(root, L["Rest icon size"])
        Widgets:CreateSlider(root, 8, 48, uc.restIconSize or 14, function(v) uc.restIconSize = v; Apply() end, 320)

        -- Offsets are from the health bar's LEFT edge, independent of the name.
        -- Ranged well past the frame itself (which caps at 400 wide) so the Z's can
        -- be parked anywhere around it, not just inside the bar.
        Widgets:CreateLabel(root, L["Rest offset X"])
        Widgets:CreateSlider(root, -400, 400, uc.restOffsetX or 0, function(v) uc.restOffsetX = v; Apply() end, 320)

        Widgets:CreateLabel(root, L["Rest offset Y"])
        Widgets:CreateSlider(root, -200, 200, uc.restOffsetY or 0, function(v) uc.restOffsetY = v; Apply() end, 320)
    end

    -- ============================== Raid marker ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["Raid marker"], 12, Colors.textAccent)

    local rmRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(rmRow, L["Show raid marker"])
    Widgets:CreateToggleSwitch(rmRow, uc.showRaidMarker ~= false, function(on) uc.showRaidMarker = on; Apply() end)

    -- No size slider: the icon scales itself to 80% of the health bar's height
    -- (see LayoutName), so bar height is the only knob that governs it.

    -- The side is now relative to the NAME, not to the bar's edges -- hence the
    -- renamed key (see UF.DEFAULTS) and the reworded label.
    local sideLabels = { LEFT = L["Left"], RIGHT = L["Right"] }
    Widgets:CreateDropdown(root, L["Raid marker side (of the name)"],
        { sideLabels.LEFT, sideLabels.RIGHT },
        sideLabels[uc.raidMarkerNameSide] or sideLabels.LEFT,
        function(label)
            uc.raidMarkerNameSide = (label == sideLabels.LEFT) and "LEFT" or "RIGHT"
            Apply()
        end)

    -- Border is a fixed 1px black outline for every unit (not user-configurable).

    -- ============================== General ==============================
    -- Hides ALL THREE default Blizzard frames at once, so this stays a single
    -- shared toggle rather than a per-unit one -- reachable from any panel.
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["General"], 12, Colors.textAccent)

    local hbRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(hbRow, L["Hide Blizzard frames"])
    Widgets:CreateToggleSwitch(hbRow, c.hideBlizzard, function(on)
        c.hideBlizzard = on
        -- Enabling hides them now; disabling only restores after a /reload.
        if on then
            local uf = VivisnaiUI.UnitFrames
            if uf then uf:HideBlizzardFrames() end
        end
    end)
    Widgets:CreateLabel(root, L["hide_blizzard_hint"])

    SyncContentHeight()
    -- Heights of some widgets settle after a frame; recompute once more.
    C_Timer.After(0, SyncContentHeight)
end

Settings:RegisterModulePanel({
    id     = "unitframes",
    name   = VivisnaiUI.L["Unit Frames"],
    render = Render,
})
