local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

-- ============================================================
-- Flat border primitive
-- ============================================================
-- A thin border drawn as four OVERLAY edge textures on an existing frame, kept
-- above any ARTWORK fill so it stays visible at every value (a backdrop border
-- would be hidden by the fill). Used by the action/pet/stance bars, the
-- vehicle-exit button, the resource bars and the unit frames.
--
-- The thickness is given in real screen pixels, not frame units (see ToUnits),
-- which is the whole point of routing every border through here: a raw
-- SetHeight(1) is NOT one pixel and comes out uneven across the four sides.
--
-- Add it to the frame that should carry the edges. Where the border has to sit
-- above the owner's own content (the action buttons put icon/cooldown/glow layers
-- on the button itself), give it a dedicated child frame at a higher frame level
-- and border THAT -- the primitive doesn't care which frame it draws on.
local Border = {}
VivisnaiUI.Border = Border

local SIDES = { "TOP", "BOTTOM", "LEFT", "RIGHT" }
local FLAT  = "Interface/Buttons/WHITE8X8"

-- Border thickness is specified in SCREEN PIXELS, but SetWidth/SetHeight take
-- frame units, which don't map 1:1 to pixels: WoW's virtual screen is always
-- UI_HEIGHT units tall at scale 1, whatever the resolution, so one unit covers
-- (physicalHeight / UI_HEIGHT) pixels, and the frame's effective scale multiplies
-- that again. A raw SetHeight(1) therefore lands on some fraction of a pixel --
-- and since each edge sits at a different sub-pixel offset, the four sides of the
-- SAME frame round to different widths.
--
-- pixels per unit = scale * physicalHeight / UI_HEIGHT
--   => units      = pixels * UI_HEIGHT / (physicalHeight * scale)
-- Both factors matter: dividing by the scale alone overshoots by
-- physicalHeight/UI_HEIGHT (1.4x at 1080p, 1.9x at 1440p).
local UI_HEIGHT = 768

local function ToUnits(frame, pixels)
    local s = frame:GetEffectiveScale()
    if not s or s <= 0 then s = 1 end
    local _, physicalHeight = GetPhysicalScreenSize()
    if not physicalHeight or physicalHeight <= 0 then physicalHeight = UI_HEIGHT end
    return pixels * UI_HEIGHT / (physicalHeight * s)
end
Border.ToUnits = ToUnits

-- Every bordered frame, so the thickness can be re-snapped for all of them when
-- the effective scale changes. Weak-keyed: modules that retire and rebuild their
-- widgets (the action bars do, on every size change) would otherwise pile up
-- references to frames nothing else points at any more.
Border._frames = setmetatable({}, { __mode = "k" })

-- Create the four edge textures on `frame` (stored as frame.border). Idempotent.
function Border:Add(frame)
    if frame.border then return frame.border end
    local t = {}
    for _, side in ipairs(SIDES) do
        t[side] = frame:CreateTexture(nil, "OVERLAY")
        t[side]:SetTexture(FLAT)
    end
    t.TOP:SetPoint("TOPLEFT");       t.TOP:SetPoint("TOPRIGHT")
    t.BOTTOM:SetPoint("BOTTOMLEFT"); t.BOTTOM:SetPoint("BOTTOMRIGHT")
    t.LEFT:SetPoint("TOPLEFT");      t.LEFT:SetPoint("BOTTOMLEFT")
    t.RIGHT:SetPoint("TOPRIGHT");    t.RIGHT:SetPoint("BOTTOMRIGHT")
    frame.border = t
    self._frames[frame] = true
    self:SetSize(frame, 1) -- sane default until the owner applies its own
    return t
end

function Border:SetColor(frame, r, g, b, a)
    if not frame.border then return end
    for _, side in ipairs(SIDES) do
        frame.border[side]:SetVertexColor(r, g, b, a or 1)
    end
end

-- `size` is a thickness in whole screen pixels (see ToUnits above).
function Border:SetSize(frame, size)
    if not frame.border then return end
    -- A 0-size texture still draws a hairline; hide outright when disabled.
    local shown = (size or 0) > 0
    for _, side in ipairs(SIDES) do
        frame.border[side]:SetShown(shown)
    end
    if not shown then return end

    local t = ToUnits(frame, size)
    frame.border.TOP:SetHeight(t)
    frame.border.BOTTOM:SetHeight(t)
    frame.border.LEFT:SetWidth(t)
    frame.border.RIGHT:SetWidth(t)
    -- Remember it so the thickness can be recomputed if the effective scale
    -- changes (UI scale slider, resolution change) without the caller re-passing it.
    frame.border._pixels = size
end

-- Re-snap every border to the CURRENT effective scale. The unit thickness is
-- derived from the scale at the time it was set, so a UI scale / resolution
-- change would otherwise leave every border off a whole pixel again -- the exact
-- uneven-edges bug this primitive exists to avoid. Handled here so no module has
-- to listen for it.
function Border:RescaleAll()
    for frame in pairs(self._frames) do
        local px = frame.border and frame.border._pixels
        if px then self:SetSize(frame, px) end
    end
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("UI_SCALE_CHANGED")
watcher:RegisterEvent("DISPLAY_SIZE_CHANGED")
watcher:SetScript("OnEvent", function()
    -- The new scale isn't applied to the frame tree until after the event, so
    -- recompute on the next frame rather than reading a stale value now.
    C_Timer.After(0, function() Border:RescaleAll() end)
end)
