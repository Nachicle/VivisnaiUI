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
    local labels = { VALUE = L["value"], PERCENT = L["percent"], BOTH = L["both"] }
    local list, labelToToken = {}, {}
    for _, t in ipairs({ "VALUE", "PERCENT", "BOTH" }) do
        list[#list + 1] = labels[t]
        labelToToken[labels[t]] = t
    end
    Widgets:CreateDropdown(root, L["text_format"], list, labels[current] or labels.VALUE, function(label)
        onPick(labelToToken[label] or "VALUE")
    end)
end

-- ============================================================
-- Distribution: how the frame's total height is split between the two bars.
-- Weights are relative, so the slider's percentages go straight into them. Only
-- worth showing when there are two bars to share it -- with the power bar hidden
-- the health bar takes the whole height and there is nothing to distribute.
-- ============================================================
local DIST_W       = 350
local DIST_H       = 30
local DIST_MIN_PCT = 5 -- floor per bar, so neither segment stops being grabbable

local HEALTH_COLOR = { 0.20, 0.70, 0.25 }
local POWER_COLOR  = { 0.25, 0.42, 0.90 }

local function RenderDistribution(L, uc)
    if uc.showPower == false then return end

    local hw = (type(uc.healthWeight) == "number" and uc.healthWeight > 0) and uc.healthWeight or 26
    local pw = (type(uc.powerWeight) == "number" and uc.powerWeight > 0) and uc.powerWeight or 6
    local healthPct = math.floor(hw / (hw + pw) * 100 + 0.5)

    Widgets:CreateLabel(root, L["distribution"])

    local pctLabels = {}
    Widgets:CreateDistributionSlider(root, {
        { label = L["health_bar"], value = healthPct,       color = HEALTH_COLOR },
        { label = L["power_bar"],  value = 100 - healthPct, color = POWER_COLOR },
    }, function(values)
        uc.healthWeight, uc.powerWeight = values[1], values[2]
        for i = 1, 2 do
            if pctLabels[i] then pctLabels[i]:SetText(values[i] .. "%") end
        end
        Apply()
    end, DIST_W, DIST_H, DIST_MIN_PCT)

    local legend = {
        { L["health_bar"], healthPct, HEALTH_COLOR },
        { L["power_bar"], 100 - healthPct, POWER_COLOR },
    }
    for i, entry in ipairs(legend) do
        local row = Widgets:CreateHLayout(root, 8)
        Widgets:CreateLabel(row, entry[1], 12, entry[3])
        pctLabels[i] = Widgets:CreateLabel(row, entry[2] .. "%")
    end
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
    Widgets:CreateLabel(root, L["layout"], 12, Colors.textAccent)

    local mrRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(mrRow, L["mirror_name_on_right"])
    Widgets:CreateToggleSwitch(mrRow, uc.mirror == true, function(on) uc.mirror = on; Apply() end)

    Widgets:CreateLabel(root, L["width"])
    Widgets:CreateSlider(root, 80, 400, uc.width, function(v) uc.width = v; Apply() end, 320)

    -- One height for the whole frame, spacing included; the bars divide it below.
    -- Frames that equalise their height with their anchor take it from there
    -- instead, and this slider stops having an effect (hence the hint).
    Widgets:CreateLabel(root, L["total_height"])
    Widgets:CreateSlider(root, 8, 120, uc.height, function(v) uc.height = v; Apply() end, 320)
    if VivisnaiUI.Anchors:MatchAxisForDesc(uc) == "H" and uc.matchSize then
        Widgets:CreateParagraph(root, L["height_matched_hint"], 320)
    end

    Widgets:CreateLabel(root, L["spacing"])
    Widgets:CreateSlider(root, 0, 10, uc.spacing, function(v) uc.spacing = v; Apply() end, 320)

    RenderDistribution(L, uc)

    -- ============================== Unit name ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["unit_name"], 12, Colors.textAccent)

    local snRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(snRow, L["show_name"])
    Widgets:CreateToggleSwitch(snRow, uc.showName ~= false, function(on) uc.showName = on; Apply() end)

    Widgets:CreateLabel(root, L["font_size"])
    Widgets:CreateSlider(root, 6, 22, uc.nameFontSize, function(v) uc.nameFontSize = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["name_offset_x"])
    Widgets:CreateSlider(root, -100, 100, uc.nameOffsetX, function(v) uc.nameOffsetX = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["name_offset_y"])
    Widgets:CreateSlider(root, -50, 50, uc.nameOffsetY, function(v) uc.nameOffsetY = v; Apply() end, 320)

    -- ============================== Health text ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["health_text"], 12, Colors.textAccent)

    local shRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(shRow, L["show_health_text"])
    Widgets:CreateToggleSwitch(shRow, uc.showHealthText ~= false, function(on) uc.showHealthText = on; Apply() end)

    TextFormatDropdown(L, uc.healthTextFormat, function(t) uc.healthTextFormat = t; Apply() end)

    Widgets:CreateLabel(root, L["font_size"])
    Widgets:CreateSlider(root, 6, 22, uc.healthFontSize, function(v) uc.healthFontSize = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["health_offset_x"])
    Widgets:CreateSlider(root, -100, 100, uc.healthOffsetX, function(v) uc.healthOffsetX = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["health_offset_y"])
    Widgets:CreateSlider(root, -50, 50, uc.healthOffsetY, function(v) uc.healthOffsetY = v; Apply() end, 320)

    -- ============================== Health bar ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["health_bar"], 12, Colors.textAccent)

    -- No height here: it comes out of the frame's total, via the distribution
    -- slider in the Layout section above.
    local chRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(chRow, L["color_health_by_class"])
    Widgets:CreateToggleSwitch(chRow, uc.classColorHealth, function(on) uc.classColorHealth = on; Apply() end)

    -- ============================== Power bar ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["power_bar"], 12, Colors.textAccent)

    local pwRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(pwRow, L["show_power_bar"])
    -- Toggling this changes what the height is shared between, so re-render the
    -- panel: the distribution slider above appears/disappears with the power bar.
    Widgets:CreateToggleSwitch(pwRow, uc.showPower ~= false, function(on)
        uc.showPower = on
        Apply()
        Render()
    end)

    -- ============================== Role icon ==============================
    -- Only ever shows on the player frame (see UnitFrames.lua:LayoutName).
    if selectedUnit == "player" then
        Widgets:CreateSectionLine(root)
        Widgets:CreateLabel(root, L["role_icon"], 12, Colors.textAccent)

        local riRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(riRow, L["unitframes_show_role_icon"])
        Widgets:CreateToggleSwitch(riRow, uc.showRoleIcon ~= false, function(on) uc.showRoleIcon = on; Apply() end)

        Widgets:CreateLabel(root, L["role_icon_size"])
        Widgets:CreateSlider(root, 8, 32, uc.roleIconSize, function(v) uc.roleIconSize = v; Apply() end, 320)

        -- ============================== Leader icon ==============================
        -- Player-only as well: it marks YOU as the group leader.
        Widgets:CreateSectionLine(root)
        Widgets:CreateLabel(root, L["leader_icon"], 12, Colors.textAccent)

        local liRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(liRow, L["unitframes_show_leader_icon"])
        Widgets:CreateToggleSwitch(liRow, uc.showLeaderIcon ~= false, function(on) uc.showLeaderIcon = on; Apply() end)

        Widgets:CreateLabel(root, L["leader_icon_size"])
        Widgets:CreateSlider(root, 8, 32, uc.leaderIconSize, function(v) uc.leaderIconSize = v; Apply() end, 320)

        -- ============================== State icons ==============================
        -- Resting and combat are player-only states sharing ONE slot (same size,
        -- same offset, never both at once), so they share a section too.
        Widgets:CreateSectionLine(root)
        Widgets:CreateLabel(root, L["state_icons"], 12, Colors.textAccent)

        local restRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(restRow, L["show_rest_icon"])
        Widgets:CreateToggleSwitch(restRow, uc.showRestIcon ~= false, function(on) uc.showRestIcon = on; Apply() end)

        local combatRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(combatRow, L["show_combat_icon"])
        Widgets:CreateToggleSwitch(combatRow, uc.showCombatIcon ~= false, function(on) uc.showCombatIcon = on; Apply() end)

        -- Sizes the shared slot; both icons fill it.
        Widgets:CreateLabel(root, L["rest_icon_size"])
        Widgets:CreateSlider(root, 8, 48, uc.restIconSize or 14, function(v) uc.restIconSize = v; Apply() end, 320)

        -- Offsets are from the health bar's LEFT edge, independent of the name.
        -- Ranged well past the frame itself (which caps at 400 wide) so the Z's can
        -- be parked anywhere around it, not just inside the bar.
        Widgets:CreateLabel(root, L["rest_offset_x"])
        Widgets:CreateSlider(root, -400, 400, uc.restOffsetX or 0, function(v) uc.restOffsetX = v; Apply() end, 320)

        Widgets:CreateLabel(root, L["rest_offset_y"])
        Widgets:CreateSlider(root, -200, 200, uc.restOffsetY or 0, function(v) uc.restOffsetY = v; Apply() end, 320)
    end

    -- ============================== Raid marker ==============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["raid_marker"], 12, Colors.textAccent)

    local rmRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(rmRow, L["show_raid_marker"])
    Widgets:CreateToggleSwitch(rmRow, uc.showRaidMarker ~= false, function(on) uc.showRaidMarker = on; Apply() end)

    -- No size slider: the icon scales itself to 80% of the health bar's height
    -- (see LayoutName), so bar height is the only knob that governs it.

    -- The side is now relative to the NAME, not to the bar's edges -- hence the
    -- renamed key (see UF.DEFAULTS) and the reworded label.
    local sideLabels = { LEFT = L["left"], RIGHT = L["right"] }
    Widgets:CreateDropdown(root, L["raid_marker_side"],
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
    Widgets:CreateLabel(root, L["general"], 12, Colors.textAccent)

    local hbRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(hbRow, L["hide_blizzard_frames"])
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
    name   = VivisnaiUI.L["unit_frames"],
    render = Render,
})
