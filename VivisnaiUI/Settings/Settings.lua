-- VivisnaiUI Settings UI
-- Configuration window with vertical sidebar navigation
-- Widget functions are loaded from Widgets/*.lua files
-- Tab panels are loaded from Settings/*.lua files

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.Settings = {}
local Settings = VivisnaiUI.Settings
local Colors = VivisnaiUI.Colors

local SIDEBAR_W = 130

-- Floating module window auto-sizing: the window grows with its content up to a
-- maximum, beyond which the scroll frame takes over. CHROME is the vertical space
-- the title bar + body insets consume (body sits at -36 from the top and +12 from
-- the bottom of the window), i.e. how much taller than the content the window is.
local MODULE_WIN_CHROME = 48
local MODULE_WIN_MIN_H = 120
local MODULE_WIN_MAX_H = 560

Settings.tabs = {}
Settings.tabOrder = {}
Settings.panels = {}
Settings.activeTab = nil

-- Reusable per-module config panels. A module registers a render(root, panel)
-- function once; it's used both for the tab inside this window AND for the
-- floating auxiliary window opened from Edit Mode. id -> { name, render }.
Settings.modulePanels = {}
-- Optional anchorId -> panelId overrides. By default the panel id is derived
-- from the anchor id prefix lowercased ("Minimap:frame" -> "minimap"), which
-- matches every module's tab id; overrides are only needed if that ever breaks.
Settings.anchorOverrides = {}

-- Module panels that still get a tab in the /vui window. Everything else is
-- reached by clicking the element in Edit Mode, keeping /vui uncluttered. Only
-- non-spatial modules (no draggable frame) belong here -- e.g. Chat is a skin
-- with no anchor-pool frame, so it has no Edit Mode handle. (General, Profiles
-- and About are built directly by CreateSettingsWindow, not through here.)
Settings.tabbedPanels = { chat = true }

-- ============================================================
-- Main window
-- ============================================================
function Settings:CreateSettingsWindow()
    if self.window then
        self.window:Show()
        return
    end

    local L = VivisnaiUI.L
    local Widgets = VivisnaiUI.Widgets
    local window, _ = Widgets:CreateWindow("VivisnaiUISettingsWindow", L["VivisnaiUI Settings"], 680, 530)

    -- Center the title text
    window.titleText:ClearAllPoints()
    window.titleText:SetPoint("CENTER", window.titleBg, "CENTER")

    -- Sidebar
    local sidebar = CreateFrame("Frame", nil, window, "BackdropTemplate")
    sidebar:SetWidth(SIDEBAR_W)
    sidebar:SetPoint("TOPLEFT", window, "TOPLEFT", 4, -30)
    sidebar:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 4, 4)
    sidebar:SetBackdrop({
        bgFile = "Interface/BUTTONS/WHITE8X8",
    })
    sidebar:SetBackdropColor(unpack(Colors.background))

    window.sidebar = sidebar

    -- Override content container (right of sidebar, with padding)
    local pad = 10
    window.content:ClearAllPoints()
    window.content:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", pad, -pad)
    window.content:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -4 - pad, 30 + pad)
    local content = window.content

    self.window = window

    -- Built-in tabs
    self:CreateTab(sidebar, "general", L["General"])
    self:CreateGeneralPanel(content)

    -- Pending tabs from external addons
    if self._pendingTabs then
        for _, pending in ipairs(self._pendingTabs) do
            self:CreateTab(sidebar, pending.id, pending.name)
            pending.builder(content)
        end
        self._pendingTabs = nil
    end

    -- Bottom-anchored tabs (stacked upward, in creation order: About at the very
    -- bottom, Profiles just above it).
    self:CreateTab(sidebar, "about", L["about_tab_name"], "BOTTOM")
    self:CreateAboutPanel(content)

    self:CreateTab(sidebar, "profiles", L["Profiles"], "BOTTOM")
    self:CreateProfilesPanel(content)

    self:SelectTab("general")
    window:Show()
end

-- ============================================================
-- Public API: Register a tab from an external addon
-- ============================================================
function Settings:RegisterTab(tabId, tabName, panelBuilder)
    if self.window then
        self:CreateTab(self.window.sidebar, tabId, tabName)
        panelBuilder(self.window.content)
    else
        if not self._pendingTabs then
            self._pendingTabs = {}
        end
        table.insert(self._pendingTabs, { id = tabId, name = tabName, builder = panelBuilder })
    end
end

-- ============================================================
-- Sidebar tabs
-- ============================================================
function Settings:CreateTab(parent, id, label, anchor)
    local Widgets = VivisnaiUI.Widgets
    local tab = Widgets:CreateButton(parent, label, function()
        Settings:SelectTab(id)
    end, SIDEBAR_W - 8, 26)

    if anchor == "BOTTOM" then
        -- Bottom-anchored tabs stack upward in creation order: the first sits at
        -- the very bottom, each subsequent one above the previous.
        if self._lastBottomTab then
            tab:SetPoint("BOTTOMLEFT", self._lastBottomTab, "TOPLEFT", 0, 4)
        else
            tab:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 4, 4)
        end
        self._lastBottomTab = tab
    else
        local yOffset = -4
        for _, existingId in ipairs(self.tabOrder) do
            local existing = self.tabs[existingId]
            if existing and existing._anchor ~= "BOTTOM" then
                yOffset = yOffset - 28
            end
        end
        tab:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, yOffset)
    end

    tab._anchor = anchor
    tab:SetActive(false)

    self.tabs[id] = tab
    table.insert(self.tabOrder, id)
    return tab
end

function Settings:SelectTab(id)
    self.activeTab = id

    for tabId, tab in pairs(self.tabs) do
        tab:SetActive(tabId == id)
    end

    for panelId, panel in pairs(self.panels) do
        if panelId == id then
            panel:Show()
        else
            panel:Hide()
        end
    end
end

-- ============================================================
-- Helpers
-- ============================================================
function Settings:CreatePanel(parent, id)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    panel:Hide()
    self.panels[id] = panel
    return panel
end

-- ============================================================
-- Reusable module panels (shared by the settings tab and the Edit Mode window)
-- ============================================================
-- Mount a module's render into a container: a scroll frame + a VLayout root, plus
-- a `panel` handle whose :Sync() keeps the scroll child's height in step with the
-- content. The render closes over the `root`/`panel` it's given, so the same
-- render function can be mounted in two places at once (tab + aux window).
function Settings:MountPanel(container, render)
    local Widgets = VivisnaiUI.Widgets
    local _, content = Widgets:CreateScrollFrame(container)
    local root = Widgets:CreateVLayout(content, 8)
    local panel = { content = content, root = root }
    function panel:Sync()
        content:SetHeight(math.max(root:GetHeight(), 1))
    end
    render(root, panel)
    panel:Sync()
    C_Timer.After(0, function() panel:Sync() end)
    -- Re-render whenever this tab is shown again. Modules that keep a shared
    -- root/contentFrame upvalue (most of them) point it back at THIS panel on
    -- show, so a tab still works after the Edit Mode window borrowed those
    -- upvalues. Cheap and idempotent.
    container:SetScript("OnShow", function()
        render(root, panel)
        panel:Sync()
    end)
    return panel
end

-- Register a module's config so it appears BOTH as a tab here and as a floating
-- window from Edit Mode. def = { id, name, render = function(root, panel) end,
-- anchorIds = { optional explicit anchor->panel overrides } }.
function Settings:RegisterModulePanel(def)
    self.modulePanels[def.id] = def
    if def.anchorIds then
        for _, aid in ipairs(def.anchorIds) do
            self.anchorOverrides[aid] = def.id
        end
    end
    -- Only whitelisted (non-spatial) panels get a tab; spatial modules are
    -- configured by clicking their element in Edit Mode. The render is registered
    -- above either way, so OpenModuleWindow still works for all of them.
    if self.tabbedPanels[def.id] then
        self:RegisterTab(def.id, def.name, function(parent)
            local panel = self:CreatePanel(parent, def.id)
            self:MountPanel(panel, def.render)
        end)
    end
end

-- Floating auxiliary window (one, reused) that hosts a module's panel. Parent it
-- to `host` (the Edit Mode overlay) with a high frame level so it sits above the
-- handles; it hides with the overlay, which is the desired behaviour.
-- anchorId (optional) is forwarded to the render as a third argument so a panel
-- can focus the clicked element (e.g. Action Bars selects "ActionBars:3" -> bar 3).
function Settings:OpenModuleWindow(id, host, anchorId)
    local def = self.modulePanels[id]
    if not def or not def.render then return false end
    local Widgets = VivisnaiUI.Widgets

    if not self.moduleWindow then
        local win = Widgets:CreateWindow("VivisnaiUIModuleConfig", "", 440, 520)
        local body = CreateFrame("Frame", nil, win)
        body:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -36)
        body:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -10, 12)
        local scroll, content = Widgets:CreateScrollFrame(body)
        local root = Widgets:CreateVLayout(content, 8)
        local panel = { content = content, root = root }
        function panel:Sync()
            local h = math.max(root:GetHeight(), 1)
            content:SetHeight(h)
            -- Grow the window to fit the content up to MODULE_WIN_MAX_H; past that
            -- the height is capped and the scroll frame handles the overflow.
            local target = math.min(math.max(h + MODULE_WIN_CHROME, MODULE_WIN_MIN_H), MODULE_WIN_MAX_H)
            win:SetHeight(target)
        end
        win._root, win._panel, win._scroll = root, panel, scroll
        self.moduleWindow = win
    end

    local win = self.moduleWindow
    if host then
        win:SetParent(host)
        win:SetFrameStrata("FULLSCREEN_DIALOG")
        win:SetFrameLevel(3000)
    end
    win._panelId, win._anchorId = id, anchorId
    win.titleText:SetText(def.name or (def.nameKey and VivisnaiUI.L[def.nameKey]) or id)
    win._root:ClearElements()
    def.render(win._root, win._panel, anchorId)
    win._panel:Sync()
    C_Timer.After(0, function() win._panel:Sync() end)
    win:Show()
    win:Raise()
    return true
end

-- Re-render the open module window if it's showing the panel for `anchorId`'s
-- module (used by Edit Mode to reflect live x/y as a frame is dragged/nudged).
-- Scroll position is preserved so the panel doesn't jump while editing.
function Settings:RefreshOpenModuleWindow(anchorId)
    local win = self.moduleWindow
    if not win or not win:IsShown() then return end
    local id = self:PanelIdForAnchor(anchorId)
    if not id or id ~= win._panelId then return end
    local def = self.modulePanels[id]
    if not def then return end
    local pos = win._scroll and win._scroll.GetScrollPos and win._scroll.GetScrollPos() or 0
    win._root:ClearElements()
    def.render(win._root, win._panel, win._anchorId)
    win._panel:Sync()
    if win._scroll and win._scroll.SetScrollPos then
        win._scroll.SetScrollPos(pos)
        C_Timer.After(0, function()
            if win:IsShown() then win._scroll.SetScrollPos(pos) end
        end)
    end
end

-- Resolve an anchor id to a panel id (explicit override, else prefix lowercased).
function Settings:PanelIdForAnchor(anchorId)
    if not anchorId then return nil end
    if self.anchorOverrides[anchorId] then return self.anchorOverrides[anchorId] end
    local prefix = anchorId:match("^(%a+)")
    return prefix and prefix:lower() or nil
end

-- Open the config for an anchor id. Returns "aux" if it opened the floating
-- window (module exposes a reusable panel), or "tab" if it fell back to the big
-- settings window on the module's tab (caller should then leave Edit Mode, since
-- that window sits below the overlay). Returns nil if nothing matched.
function Settings:OpenForAnchor(anchorId, host)
    local id = self:PanelIdForAnchor(anchorId)
    if not id then return nil end
    if self.modulePanels[id] and self.modulePanels[id].render then
        self:OpenModuleWindow(id, host, anchorId)
        return "aux"
    end
    self:CreateSettingsWindow()
    if self.tabs[id] then self:SelectTab(id) end
    return "tab"
end

-- ============================================================
-- Toggle
-- ============================================================
function Settings:Toggle()
    if self.window then
        if self.window:IsVisible() then
            self.window:Hide()
        else
            self.window:Show()
        end
    else
        self:CreateSettingsWindow()
    end
end
