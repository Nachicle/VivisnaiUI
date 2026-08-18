-- VivisnaiUI Widget: DistributionSlider
-- A horizontal track split into one coloured segment per item, with a draggable
-- separator between every pair of neighbours. Dragging a separator takes size from
-- one side and gives it to the other, so the segments always add up to 100 -- which
-- is what makes it the natural control for "share this total between these things".
--
-- segments = { { label = "Power", value = 46, color = { r, g, b } }, ... }
--   `value` is a percentage; the values are expected to add up to 100.
-- onChanged(values) fires while dragging, with the new percentages in segment order.
--
-- Returns a frame sized at (width x height) with :SetSegments(segments) and
-- :GetValues().

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]
local Widgets = VivisnaiUI.Widgets
local Colors = VivisnaiUI.Colors
local Fonts = VivisnaiUI.Fonts

local INSET    = 2  -- backdrop edge: the segments live inside it
local HANDLE_W = 7
-- A segment only gets text once it is wide enough to hold it without clipping.
local PCT_MIN  = 30 -- px needed for "46%"
local NAME_MIN = 78 -- ... and for "Power  46%"

function Widgets:CreateDistributionSlider(parent, segments, onChanged, width, height, minValue)
    width  = width or 350
    height = height or 28
    local minPct = minValue or 3

    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(width, height)

    -- Sized and anchored explicitly rather than SetAllPoints(container): a layout
    -- container stretches its elements to its own width, and the segments are laid
    -- out against the width asked for here.
    local track = CreateFrame("Frame", nil, container, "BackdropTemplate")
    track:SetSize(width, height)
    track:SetPoint("LEFT", container, "LEFT", 0, 0)
    track:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        edgeSize = 6,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    track:SetBackdropColor(unpack(Colors.background))
    track:SetBackdropBorderColor(unpack(Colors.border))

    -- Fixed geometry: derived from the requested size, never from GetWidth(), so the
    -- segments can be drawn before the layout pass has resolved anything.
    local trackW = width - INSET * 2
    local segH   = height - INSET * 2

    local segs    = {} -- [i] = { tex, fs, label }
    local handles = {} -- [i] = separator between segment i and i+1
    local values  = {} -- [i] = percentage
    local bounds  = {} -- [i] = cumulative percentage at the RIGHT edge of segment i
    local dragging

    local function StopDrag()
        dragging = nil
        container:SetScript("OnUpdate", nil)
    end

    local function Redraw()
        local n = #values
        local from = 0
        for i = 1, n do
            local seg = segs[i]
            local x = INSET + from / 100 * trackW
            local w = math.max((bounds[i] - from) / 100 * trackW, 1)

            seg.tex:ClearAllPoints()
            seg.tex:SetPoint("TOPLEFT", track, "TOPLEFT", x, -INSET)
            seg.tex:SetSize(w, segH)
            seg.tex:Show()

            local text = ""
            if w >= NAME_MIN and seg.label then
                text = seg.label .. "  " .. values[i] .. "%"
            elseif w >= PCT_MIN then
                text = values[i] .. "%"
            end
            seg.fs:SetText(text)
            seg.fs:ClearAllPoints()
            seg.fs:SetPoint("CENTER", track, "TOPLEFT", x + w / 2, -height / 2)
            seg.fs:Show()

            from = bounds[i]
        end

        for i = 1, #handles do
            local handle = handles[i]
            if i < n then
                handle:ClearAllPoints()
                handle:SetPoint("CENTER", track, "TOPLEFT",
                    INSET + bounds[i] / 100 * trackW, -height / 2)
                handle:Show()
            else
                handle:Hide()
            end
        end
    end

    -- Move the separator between segments i and i+1 to the cursor, capped so neither
    -- neighbour shrinks past minPct. Only these two segments change, so the total is
    -- preserved without touching anything else.
    local function DragTo(i)
        local left = track:GetLeft()
        if not left then return end -- not laid out yet

        local x   = GetCursorPosition() / track:GetEffectiveScale() - left - INSET
        local pct = math.floor(x / trackW * 100 + 0.5)
        local lo  = (bounds[i - 1] or 0) + minPct
        local hi  = (bounds[i + 1] or 100) - minPct
        if hi < lo then hi = lo end -- no room left: pin instead of inverting
        if pct < lo then pct = lo end
        if pct > hi then pct = hi end
        if pct == bounds[i] then return end

        bounds[i]     = pct
        values[i]     = bounds[i] - (bounds[i - 1] or 0)
        values[i + 1] = (bounds[i + 1] or 100) - bounds[i]
        Redraw()
        if onChanged then onChanged(values) end
    end

    local function CreateHandle(i)
        local handle = CreateFrame("Button", nil, track)
        handle:SetSize(HANDLE_W, height)
        handle:EnableMouse(true)

        local tex = handle:CreateTexture(nil, "OVERLAY")
        tex:SetPoint("CENTER")
        tex:SetSize(3, height - INSET * 2)
        tex:SetColorTexture(unpack(Colors.accent))
        handle.tex = tex

        handle:SetScript("OnEnter", function() tex:SetSize(5, height - INSET * 2) end)
        handle:SetScript("OnLeave", function()
            if dragging ~= i then tex:SetSize(3, height - INSET * 2) end
        end)
        handle:SetScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" then return end
            dragging = i
            -- The mouse is released wherever the cursor happens to be, which is
            -- routinely off the handle, so poll the button rather than waiting for an
            -- OnMouseUp that would never arrive.
            container:SetScript("OnUpdate", function()
                if not IsMouseButtonDown("LeftButton") then
                    StopDrag()
                    tex:SetSize(3, height - INSET * 2)
                    return
                end
                DragTo(i)
            end)
        end)
        return handle
    end

    function container:SetSegments(newSegments)
        StopDrag()
        wipe(values)
        wipe(bounds)

        local acc = 0
        for i, s in ipairs(newSegments) do
            values[i] = s.value or 0
            acc = acc + values[i]
            bounds[i] = acc

            local seg = segs[i]
            if not seg then
                seg = {
                    tex = track:CreateTexture(nil, "ARTWORK"),
                    fs  = track:CreateFontString(nil, "OVERLAY"),
                }
                segs[i] = seg
            end
            local col = s.color or Colors.gray
            seg.tex:SetColorTexture(col[1], col[2], col[3], 0.85)
            seg.fs:SetFont(Fonts:Regular(), 11, "OUTLINE")
            seg.fs:SetTextColor(1, 1, 1)
            seg.label = s.label
        end
        -- Rounding upstream can leave the last edge a point or two off 100; pin it so
        -- the segments always fill the track exactly.
        if #values > 0 then
            bounds[#values] = 100
            values[#values] = 100 - (bounds[#values - 1] or 0)
        end

        for i = #newSegments + 1, #segs do
            segs[i].tex:Hide()
            segs[i].fs:Hide()
        end
        for i = 1, #newSegments - 1 do
            handles[i] = handles[i] or CreateHandle(i)
        end
        Redraw()
    end

    function container:GetValues()
        return values
    end

    -- A hidden panel keeps its scripts, so a re-render mid-drag would leave the
    -- OnUpdate running against a frame nobody can see.
    container:SetScript("OnHide", StopDrag)

    container:SetSegments(segments or {})

    Widgets._AutoRegister(container, parent)
    return container
end
