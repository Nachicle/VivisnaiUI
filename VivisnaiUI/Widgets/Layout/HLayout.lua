-- VivisnaiUI Widget: HLayout
-- Horizontal layout container that arranges children left-to-right

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets

function Widgets:CreateHLayout(parent, spacing)
    spacing = spacing or 0

    local container = CreateFrame("Frame", nil, parent)
    container._elements = {}
    container._spacing = spacing

    local function Refresh(self)
        local x = 0
        local maxH = 0
        for i, element in ipairs(self._elements) do
            element:ClearAllPoints()
            element:SetPoint("LEFT", self, "LEFT", x, 0)
            x = x + element:GetWidth() + (i < #self._elements and self._spacing or 0)
            local h = element:GetHeight()
            if h > maxH then maxH = h end
        end
        self:SetSize(math.max(x, 1), math.max(maxH, 1))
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
