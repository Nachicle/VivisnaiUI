-- VivisnaiUI Widget: VLayout
-- Vertical layout container that arranges children top-to-bottom

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets

function Widgets:CreateVLayout(parent, spacing, padding)
    spacing = spacing or 10
    padding = padding or 0

    local container = CreateFrame("Frame", nil, parent)
    container:SetPoint("TOPLEFT", parent, "TOPLEFT", padding, -padding)
    container:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -padding, -padding)
    container._elements = {}
    container._spacing = spacing

    local function Refresh(self)
        local y = 0
        for i, element in ipairs(self._elements) do
            element:ClearAllPoints()
            element:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
            element:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -y)
            y = y + element:GetHeight() + (i < #self._elements and self._spacing or 0)
        end
        self:SetHeight(math.max(y, 1))
    end

    function container:AddElement(element)
        element:SetParent(self)
        table.insert(self._elements, element)
        Refresh(self)
        return element
    end

    function container:SetSpacing(s)
        self._spacing = s
        Refresh(self)
    end

    function container:Refresh()
        Refresh(self)
    end

    function container:GetElements()
        return self._elements
    end

    function container:ClearElements()
        for _, el in ipairs(self._elements) do
            el:Hide()
            el:ClearAllPoints()
        end
        wipe(self._elements)
        Refresh(self)
    end

    Widgets._AutoRegister(container, parent)
    return container
end
