-- VivisnaiUI_ActionBars: configuration panel
-- Registers an "Action Bars" tab inside the base VivisnaiUI settings window.
-- The panel lets you enable the module, add/remove bars, and configure the
-- currently selected bar.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local C = VivisnaiUI.Colors

local selectedBar = 1
local contentFrame   -- scroll content frame
local root           -- VLayout that holds the (rebuilt) controls
local Render         -- forward declaration

local function AB() return VivisnaiUI.ActionBars end

-- A dropdown over enum VALUES shown with localized LABELS. CreateDropdown displays
-- option strings verbatim, but we want stable saved values, so we feed it the labels
-- and map the chosen label back to its value (and the current value to its label).
local function EnumDropdown(parent, label, values, labels, current, onSet)
    local curLabel = labels[1]
    for i, v in ipairs(values) do
        if v == current then curLabel = labels[i] end
    end
    return Widgets:CreateDropdown(parent, label, labels, curLabel, function(chosen)
        for i, lbl in ipairs(labels) do
            if lbl == chosen then onSet(values[i]); return end
        end
    end)
end

-- Live-apply a layout change (size/columns/spacing/alignment).
local function ApplyLayout(index)
    local ab = AB()
    if ab and ab.initialized and ab.bars and ab.bars[index] then
        ab:RelayoutBar(index)
    end
end

-- Live-apply the "hide empty slots" toggle (alpha only, combat-safe).
local function ApplyHideEmpty(index)
    local ab = AB()
    if ab and ab.initialized and ab.bars and ab.bars[index] then
        ab:ApplyHideEmpty(index)
    end
end

-- Live-apply the opacity slider (alpha only, combat-safe -- no relayout).
local function ApplyOpacity(index)
    local ab = AB()
    if ab and ab.initialized and ab.bars and ab.bars[index] then
        ab:ApplyBarOpacity(index)
    end
end

local function ClampSelected()
    local n = #VivisnaiUI:GetProfile().actionBars
    selectedBar = math.max(1, math.min(selectedBar, math.max(n, 1)))
end

-- Resize the scroll content to fit the laid-out controls so scrolling works.
local function SyncContentHeight()
    if contentFrame and root then
        contentFrame:SetHeight(math.max(root:GetHeight(), 1))
    end
end

Render = function(mountRoot, panel, anchorId)
    root = mountRoot or root
    if panel then contentFrame = panel.content end
    if not root then return end
    -- Opened from Edit Mode on a specific bar ("ActionBars:3") -> focus that bar.
    if anchorId then
        local idx = tonumber(anchorId:match("^ActionBars:(%d+)$"))
        if idx then selectedBar = idx end
    end
    local L = VivisnaiUI.L
    root:ClearElements()
    ClampSelected()

    -- ----------------------------------------------------------------
    -- Selected bar configuration. The bar is chosen by CLICKING it in Edit Mode
    -- (the anchorId above), so there's no in-panel selector. The global actions
    -- (Add bar / Edit keybinds) live on the Edit Mode toolbar instead.
    -- ----------------------------------------------------------------
    local index = selectedBar
    local bar = VivisnaiUI:GetProfile().actionBars[index]
    if not bar then
        SyncContentHeight()
        return
    end
    local D = VivisnaiUI.ActionBars.BAR_DEFAULTS

    -- Show which bar this is in the floating window's title bar (no redundant label).
    local win = VivisnaiUI.Settings and VivisnaiUI.Settings.moduleWindow
    if win and win.titleText then
        win.titleText:SetText(string.format(L["bar_n"], index))
    end

    -- ============================ Layout ===========================
    Widgets:CreateLabel(root, L["section_layout"], 12, C.textAccent)

    Widgets:CreateLabel(root, L["buttons"])
    Widgets:CreateSlider(root, 1, 12, bar.buttons or D.buttons, function(val)
        bar.buttons = val
        ApplyLayout(index)
    end, 320)

    -- Orientation: switching it resets the growth direction to that orientation's
    -- default (the growth value space differs) and re-renders so the growth dropdown
    -- and the contextual "buttons per row/column" label update.
    local orientation = bar.orientation or D.orientation
    EnumDropdown(root, L["orientation"],
        { "HORIZONTAL", "VERTICAL" },
        { L["horizontal"], L["vertical"] },
        orientation,
        function(val)
            bar.orientation = val
            bar.growth = (val == "VERTICAL") and "DOWN" or "RIGHT"
            ApplyLayout(index)
            Render()
        end)

    -- Growth direction: options depend on orientation (Right/Left vs Down/Up).
    local vertical = (orientation == "VERTICAL")
    local gValues  = vertical and { "DOWN", "UP" }          or { "RIGHT", "LEFT" }
    local gLabels  = vertical and { L["down"], L["up"] }    or { L["right"], L["left"] }
    local growth = bar.growth or D.growth
    local growthValid = false
    for _, v in ipairs(gValues) do if v == growth then growthValid = true end end
    if not growthValid then growth = gValues[1] end
    EnumDropdown(root, L["growth_direction"], gValues, gLabels, growth, function(val)
        bar.growth = val
        ApplyLayout(index)
    end)

    Widgets:CreateLabel(root, vertical and L["buttons_per_column"] or L["buttons_per_row"])
    Widgets:CreateSlider(root, 1, 12, bar.columns or D.columns, function(val)
        bar.columns = val
        ApplyLayout(index)
    end, 320)

    -- Alignment of a partial last line. For vertical bars the same LEFT/CENTER/RIGHT
    -- value reads as top/center/bottom along the column.
    EnumDropdown(root,
        vertical and L["last_column_alignment"] or L["last_row_alignment"],
        { "LEFT", "CENTER", "RIGHT" },
        vertical and { L["top"], L["center"], L["bottom"] } or { L["left"], L["center"], L["right"] },
        bar.alignment or D.alignment,
        function(val)
            bar.alignment = val
            ApplyLayout(index)
        end)

    local hideEmptyRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(hideEmptyRow, L["hide_empty_buttons"])
    Widgets:CreateToggleSwitch(hideEmptyRow, bar.hideEmpty or false, function(on)
        bar.hideEmpty = on
        ApplyHideEmpty(index)
    end)

    -- ============================= Size ============================
    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["section_size"], 12, C.textAccent)

    Widgets:CreateLabel(root, L["button_width"])
    Widgets:CreateSlider(root, 20, 64, bar.buttonSize or D.buttonSize, function(val)
        bar.buttonSize = val
        ApplyLayout(index)
    end, 320)

    Widgets:CreateLabel(root, L["button_height"])
    Widgets:CreateSlider(root, 20, 64, bar.buttonHeight or bar.buttonSize or D.buttonSize, function(val)
        bar.buttonHeight = val
        ApplyLayout(index)
    end, 320)

    Widgets:CreateLabel(root, L["spacing"])
    Widgets:CreateSlider(root, 0, 16, bar.buttonSpacing or D.buttonSpacing, function(val)
        bar.buttonSpacing = val
        ApplyLayout(index)
    end, 320)

    Widgets:CreateLabel(root, L["opacity"])
    Widgets:CreateSlider(root, AB().OPACITY_MIN, AB().OPACITY_MAX,
        bar.opacity or D.opacity, function(val)
            bar.opacity = val
            ApplyOpacity(index)
        end, 320)

    -- Remove button (keep at least one bar)
    if #VivisnaiUI:GetProfile().actionBars > 1 then
        Widgets:CreateSectionLine(root)
        Widgets:CreateButton(root, L["remove_bar"], function()
            if InCombatLockdown() then
                VivisnaiUI:Print(L["actionbars_combat"])
                return
            end
            local ab = AB()
            if ab then
                ab:RemoveBar(index)
            else
                table.remove(VivisnaiUI:GetProfile().actionBars, index)
            end
            -- The bar we were configuring is gone -> close the window (you pick the
            -- next bar by clicking it in Edit Mode) rather than show an unrelated one.
            local win = VivisnaiUI.Settings and VivisnaiUI.Settings.moduleWindow
            if win then win:Hide() else Render() end
        end, 140, 24)
    end

    SyncContentHeight()
    -- Heights of some widgets settle after a frame; recompute once more.
    C_Timer.After(0, SyncContentHeight)
end

Settings:RegisterModulePanel({
    id     = "actionbars",
    name   = VivisnaiUI.L["action_bars"],
    render = Render,
})
