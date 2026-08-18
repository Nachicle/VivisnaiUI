-- VivisnaiUI_ResourceBars: configuration panel
-- Vertical tab list on the left (Stack, Distribution, and one tab per available
-- bar) with ▲/▼ buttons to reorder the bars in the stack. Only the selected tab's
-- controls are shown below the list, mirroring the action-bar panel philosophy.
--
-- Heights are not set per bar: the Stack tab sets the total height of the block and
-- the Distribution tab shares it out between the bars that are currently shown.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Settings = VivisnaiUI.Settings
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local RB = VivisnaiUI.ResourceBars

local contentFrame
local root
local Render

local selectedSection = "stack"

local function cfg() return RB:Config() end

local function Apply()
    if RB and RB.frame then RB:Refresh() end
end

local function SyncContentHeight()
    if contentFrame and root then
        contentFrame:SetHeight(math.max(root:GetHeight(), 1))
    end
end

local function SyncTitle(L)
    local win = VivisnaiUI.Settings and VivisnaiUI.Settings.moduleWindow
    if not (win and win.titleText) then return end
    if selectedSection == "stack" then
        win.titleText:SetText(L["resource_bars"])
    elseif selectedSection == "distribution" then
        win.titleText:SetText(L["distribution"])
    else
        local def = RB.barsById[selectedSection]
        win.titleText:SetText(def and L[def.label] or L["resource_bars"])
    end
end

-- Available bars for the current spec, sorted by profile order (BarConfig.order)
-- with each bar's definition order as fallback.
local function GetAvailableBars()
    local ctx = RB:BuildContext()
    local available = {}
    for _, def in ipairs(RB.bars) do
        local ok, avail = pcall(def.IsAvailable, def, ctx)
        if ok and avail then available[#available + 1] = def end
    end
    return RB:SortByOrder(available)
end

-- Swap the order of two adjacent bars in the profile and re-render.
local function SwapBars(available, idxA, idxB)
    if idxA < 1 or idxB < 1 or idxA > #available or idxB > #available then return end
    local defA, defB = available[idxA], available[idxB]
    local oa = RB:BarConfig(defA.id).order or defA.order or (idxA * 10)
    local ob = RB:BarConfig(defB.id).order or defB.order or (idxB * 10)
    RB:BarConfig(defA.id).order = ob
    RB:BarConfig(defB.id).order = oa
    Apply()
    Render()
end

-- Text-format dropdown (VALUE / PERCENT / BOTH).
local function TextFormatDropdown(L, current, onPick)
    local tokens = { "VALUE", "PERCENT", "BOTH" }
    local labels = { VALUE = L["value"], PERCENT = L["percent"], BOTH = L["both"] }
    local list, labelToToken = {}, {}
    for _, t in ipairs(tokens) do
        list[#list + 1] = labels[t]
        labelToToken[labels[t]] = t
    end
    Widgets:CreateDropdown(root, L["text_format"], list, labels[current] or labels.VALUE, function(label)
        onPick(labelToToken[label] or "VALUE")
    end)
end

-- ============================================================
-- Tab list
-- Stack/Distribution tabs: full-width buttons (no arrows — nothing to reorder).
-- Bar tabs:  [label button][▲][▼] in a horizontal row.
-- TAB_BTN_W + 2 × ARROW_GAP + 2 × ARROW_W = total row width = STACK_W.
-- ============================================================
local ARROW_W   = 22
local ARROW_GAP = 4
local TAB_BTN_W = 298
local STACK_W   = TAB_BTN_W + ARROW_GAP + ARROW_W + ARROW_GAP + ARROW_W  -- 350

local function RenderTabList(L, available)
    -- Stack tab
    local stackBtn = Widgets:CreateButton(root, L["stack"], function()
        selectedSection = "stack"
        Render()
    end, STACK_W, 22)
    stackBtn:SetActive(selectedSection == "stack")

    -- Distribution tab
    local distBtn = Widgets:CreateButton(root, L["distribution"], function()
        selectedSection = "distribution"
        Render()
    end, STACK_W, 22)
    distBtn:SetActive(selectedSection == "distribution")

    -- Bar tabs
    for i, def in ipairs(available) do
        local row = Widgets:CreateHLayout(root, ARROW_GAP)

        local tabBtn = Widgets:CreateButton(row, L[def.label], function()
            selectedSection = def.id
            Render()
        end, TAB_BTN_W, 22)
        tabBtn:SetActive(selectedSection == def.id)

        Widgets:CreateButton(row, "▲", function()
            SwapBars(available, i, i - 1)
        end, ARROW_W, 22)

        Widgets:CreateButton(row, "▼", function()
            SwapBars(available, i, i + 1)
        end, ARROW_W, 22)
    end
end

-- ============================================================
-- Section content
-- ============================================================
local function RenderStack(L, c)
    Widgets:CreateLabel(root, L["section_layout"], 12, Colors.textAccent)

    -- Height of the whole block, spacing included. How it is shared out between the
    -- individual bars is the Distribution tab's job.
    Widgets:CreateLabel(root, L["total_height"])
    Widgets:CreateSlider(root, 10, 200, c.height, function(v) c.height = v; Apply() end, 320)

    if not c.matchSize then
        Widgets:CreateLabel(root, L["width"])
        Widgets:CreateSlider(root, 80, 400, c.width, function(v) c.width = v; Apply() end, 320)
    end

    Widgets:CreateLabel(root, L["spacing"])
    Widgets:CreateSlider(root, 0, 12, c.spacing, function(v) c.spacing = v; Apply() end, 320)

    Widgets:CreateLabel(root, L["font_size"])
    Widgets:CreateSlider(root, 6, 22, c.fontSize, function(v) c.fontSize = v; Apply() end, 320)

    Widgets:CreateSectionLine(root)
    Widgets:CreateLabel(root, L["border"], 12, Colors.textAccent)

    Widgets:CreateLabel(root, L["border_thickness"])
    Widgets:CreateSlider(root, 0, 6, c.borderSize, function(v) c.borderSize = v; Apply() end, 320)
end

-- ============================================================
-- Distribution: how the stack's total height is shared between the bars that are
-- actually on screen. Weights are relative, so writing the slider's percentages
-- straight into them is exactly right -- and a hidden bar keeps the weight it had,
-- to be re-normalised against the others if it is switched back on.
-- ============================================================
local DIST_W       = STACK_W
local DIST_H       = 30
local DIST_MIN_PCT = 3 -- floor per bar, so a segment always stays grabbable

-- The visible bars' weights as whole percentages adding up to 100. Rounds the
-- cumulative edges rather than each share, so the rounding error can't accumulate.
local function Percentages(visible)
    local sum = 0
    for _, def in ipairs(visible) do sum = sum + RB:BarWeight(def.id) end

    local pcts, acc, edge = {}, 0, 0
    for i, def in ipairs(visible) do
        acc = acc + RB:BarWeight(def.id) / sum
        local next_edge = math.floor(acc * 100 + 0.5)
        pcts[i] = next_edge - edge
        edge = next_edge
    end
    return pcts
end

local function RenderDistribution(L)
    Widgets:CreateLabel(root, L["distribution"], 12, Colors.textAccent)
    Widgets:CreateParagraph(root, L["distribution_hint"], DIST_W)

    -- Straight from the layout engine, so the slider is showing exactly the bars the
    -- stack is currently made of, in the order they are stacked in.
    local visible = RB:VisibleBars()
    if #visible == 0 then
        Widgets:CreateLabel(root, L["distribution_empty"])
        return
    end

    local pcts = Percentages(visible)
    local segments = {}
    for i, def in ipairs(visible) do
        segments[i] = { label = L[def.label], value = pcts[i], color = RB:BarColor(def) }
    end

    -- Legend: the name→colour key for segments too narrow to be labelled, and the
    -- readable percentage for all of them. Kept in sync during the drag.
    local pctLabels = {}

    Widgets:CreateDistributionSlider(root, segments, function(values)
        for i, def in ipairs(visible) do
            RB:BarConfig(def.id).weight = values[i]
            if pctLabels[i] then pctLabels[i]:SetText(values[i] .. "%") end
        end
        Apply()
    end, DIST_W, DIST_H, DIST_MIN_PCT)

    for i, def in ipairs(visible) do
        local row = Widgets:CreateHLayout(root, 8)
        Widgets:CreateLabel(row, L[def.label], 12, RB:BarColor(def))
        pctLabels[i] = Widgets:CreateLabel(row, pcts[i] .. "%")
    end
end

local function RenderBar(L, def)
    local s  = def.settings or {}
    local bc = RB:BarConfig(def.id)

    local showRow = Widgets:CreateHLayout(root, 10)
    Widgets:CreateLabel(showRow, L["show_bar"])
    Widgets:CreateToggleSwitch(showRow, bc.show, function(on) bc.show = on; Apply() end)

    -- No height here: it comes out of the stack's total, via the Distribution tab.

    -- Pip bars (runes, combo points, ...) can space their cells independently.
    if s.hasPips then
        Widgets:CreateLabel(root, L["pip_spacing"])
        Widgets:CreateSlider(root, 0, 12, bc.pipSpacing or RB.DEFAULT_PIP_SPACING,
            function(v) bc.pipSpacing = v; Apply() end, 320)
    end

    if s.hasText then
        local textRow = Widgets:CreateHLayout(root, 10)
        Widgets:CreateLabel(textRow, L["show_text"])
        Widgets:CreateToggleSwitch(textRow, bc.showText, function(on) bc.showText = on; Apply() end)
    end

    if s.hasTextFormat then
        TextFormatDropdown(L, bc.textFormat, function(t) bc.textFormat = t; Apply() end)
    end

    if def.RenderExtraSettings then
        def:RenderExtraSettings(RB, {
            Widgets = Widgets, root = root, L = L, c = bc, Apply = Apply, Render = Render,
        })
    end

    if s.hint then
        Widgets:CreateLabel(root, L[s.hint])
    end
end

-- ============================================================
-- Main render
-- ============================================================
Render = function(mountRoot, panel, anchorId)
    root = mountRoot or root
    if panel then contentFrame = panel.content end
    if not root then return end
    local L = VivisnaiUI.L
    local c = cfg()
    root:ClearElements()

    if anchorId then
        local id = anchorId:match("^ResourceBars:(.+)$")
        selectedSection = (id and id ~= "frame") and id or "stack"
    end

    local available = GetAvailableBars()

    -- If the selected bar is no longer available (spec change), fall back to stack.
    if selectedSection ~= "stack" and selectedSection ~= "distribution" then
        local valid = false
        for _, def in ipairs(available) do
            if def.id == selectedSection then valid = true; break end
        end
        if not valid then selectedSection = "stack" end
    end

    SyncTitle(L)
    RenderTabList(L, available)
    Widgets:CreateSectionLine(root)

    if selectedSection == "stack" then
        RenderStack(L, c)
    elseif selectedSection == "distribution" then
        RenderDistribution(L)
    else
        local def = RB.barsById[selectedSection]
        if def then RenderBar(L, def) end
    end

    SyncContentHeight()
    C_Timer.After(0, SyncContentHeight)
end

Settings:RegisterModulePanel({
    id     = "resourcebars",
    name   = VivisnaiUI.L["resource_bars"],
    render = Render,
})
