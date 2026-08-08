-- VivisnaiUI Edit Mode (core).
-- A lightweight, in-house "move things around" overlay built on the shared anchor
-- registry. It does NOT use Blizzard's EditModeManager: our frames are our own and
-- already persist their position in the active profile (anchorTo/anchor/x/y). The
-- overlay just draws a grid and a draggable handle over every registered frame,
-- translating a drag into a fresh x/y offset that keeps the frame's existing
-- anchor relationship -- so a child anchored to its parent stays attached and
-- follows the parent when the parent is moved (that part is free: the engine's
-- SetPoint already chains the real frames).
--
-- Combat: moving secure frames (action bars, group header) via SetPoint is
-- forbidden in combat, so the whole overlay refuses to open in combat and closes
-- itself on PLAYER_REGEN_DISABLED.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.EditMode = {}
local EditMode = VivisnaiUI.EditMode
local Anchors = VivisnaiUI.Anchors
local Fonts = VivisnaiUI.Fonts

local FLAT = "Interface/Buttons/WHITE8X8"

-- Edit-mode preferences live in the active profile (grid size + snap toggle).
EditMode.DEFAULTS = {
    gridSize = 32,
    snap     = true,
}

local function cfg()
    local p = VivisnaiUI:GetProfile()
    if not p.editMode then
        p.editMode = { gridSize = EditMode.DEFAULTS.gridSize, snap = EditMode.DEFAULTS.snap }
    end
    return p.editMode
end

local function Accent()
    local a = VivisnaiUI.Colors and VivisnaiUI.Colors.accent
    return a and a[1] or 0, a and a[2] or 1, a and a[3] or 0.6
end

-- ============================================================
-- Geometry helpers (scale-correct)
-- ============================================================
-- GetLeft()/GetBottom()/... are in the frame's own coordinate space; multiplying
-- by its effective scale yields physical pixels, the only space where two frames
-- of different scale can be compared. We do all positioning math in physical px
-- and convert to/from UIParent units only at the edges.
local function UIScale() return UIParent:GetEffectiveScale() end

-- Physical-pixel coords of a named point ("TOPLEFT", "CENTER", ...) of a frame.
local function PointPx(frame, point)
    local l, b, w, h = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
    if not l then return nil end
    local s = frame:GetEffectiveScale()
    l, b, w, h = l * s, b * s, w * s, h * s
    local x
    if point:find("LEFT") then x = l
    elseif point:find("RIGHT") then x = l + w
    else x = l + w / 2 end
    local y
    if point:find("BOTTOM") then y = b
    elseif point:find("TOP") then y = b + h
    else y = b + h / 2 end
    return x, y
end

-- The frame's live anchor (point, relativeFrame, relativePoint, xOfs, yOfs) read
-- straight off SetPoint. We drive moves from this rather than the config desc so
-- the maths is correct even when the desc lacks anchor fields (e.g. Action Bars,
-- whose anchor lives in merged defaults, not the saved table).
local function FramePoint(frame)
    local point, relTo, relPoint, ox, oy = frame:GetPoint(1)
    return point or "CENTER", relTo or UIParent, relPoint or point or "CENTER",
           ox or 0, oy or 0
end

-- The live profile table to persist x/y into: getConfig() if the module supplied
-- one (its merged table isn't persistent), else the auto-captured desc.
local function WriteCfg(entry)
    return (entry.getConfig and entry.getConfig()) or entry.desc
end

-- ============================================================
-- Grid
-- ============================================================
local function BuildGrid()
    local overlay = EditMode.overlay
    if not overlay.gridLines then overlay.gridLines = {} end
    for _, t in ipairs(overlay.gridLines) do t:Hide() end

    local grid = (cfg().gridSize or 32)
    if grid < 8 then grid = 8 end
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local cx, cy = w / 2, h / 2
    local r, g, b = Accent()
    local n = 0

    local function line(vertical, offset, center)
        n = n + 1
        local t = overlay.gridLines[n]
        if not t then
            t = overlay:CreateTexture(nil, "BACKGROUND")
            overlay.gridLines[n] = t
        end
        t:SetTexture(FLAT)
        if center then
            t:SetVertexColor(r, g, b, 0.35)
        else
            t:SetVertexColor(1, 1, 1, 0.05)
        end
        t:ClearAllPoints()
        if vertical then
            t:SetWidth(center and 2 or 1)
            t:SetPoint("TOP", overlay, "TOPLEFT", offset, 0)
            t:SetPoint("BOTTOM", overlay, "BOTTOMLEFT", offset, 0)
        else
            t:SetHeight(center and 2 or 1)
            t:SetPoint("LEFT", overlay, "BOTTOMLEFT", 0, offset)
            t:SetPoint("RIGHT", overlay, "BOTTOMRIGHT", 0, offset)
        end
        t:Show()
    end

    -- Vertical lines from the centre outward, then horizontal -- so the grid stays
    -- symmetric around the screen centre (where most anchoring is relative to).
    local x = 0
    while cx + x <= w do
        line(true, cx + x, x == 0)
        if x ~= 0 then line(true, cx - x, false) end
        x = x + grid
    end
    local y = 0
    while cy + y <= h do
        line(false, cy + y, y == 0)
        if y ~= 0 then line(false, cy - y, false) end
        y = y + grid
    end
end

-- ============================================================
-- Handles
-- ============================================================
local function StyleHandle(handle)
    local r, g, b = Accent()
    if EditMode.selected == handle then
        -- Selected: white border so keyboard nudges have a clear target.
        handle.bg:SetVertexColor(r, g, b, 0.50)
        handle:SetBackdropBorderColor(1, 1, 1, 1)
    elseif handle._hot then
        handle.bg:SetVertexColor(r, g, b, 0.45)
        handle:SetBackdropBorderColor(r, g, b, 1)
    else
        handle.bg:SetVertexColor(r, g, b, 0.20)
        handle:SetBackdropBorderColor(r, g, b, 0.7)
    end
end

-- Selecting a handle makes it the target for arrow-key nudging.
function EditMode:Select(handle)
    local prev = self.selected
    self.selected = handle
    if prev and prev ~= handle then StyleHandle(prev) end
    StyleHandle(handle)
    self:UpdateReadout(handle.entry)
end

-- Move the selected element by `step` UIParent units in the given direction.
-- Offsets are screen-oriented regardless of the frame's anchor point (SetPoint
-- +x = right, +y = up always).
function EditMode:NudgeSelected(key, step)
    local h = self.selected
    if not h or InCombatLockdown() then return end
    local entry = h.entry
    local writeCfg = WriteCfg(entry)
    if not writeCfg then return end
    local frame = entry.frame
    local point, relFrame, relPoint, ox, oy = FramePoint(frame)
    if key == "UP" then oy = oy + step
    elseif key == "DOWN" then oy = oy - step
    elseif key == "LEFT" then ox = ox - step
    elseif key == "RIGHT" then ox = ox + step end
    writeCfg.x, writeCfg.y = ox, oy
    frame:ClearAllPoints()
    frame:SetPoint(point, relFrame, relPoint, ox, oy)
    self:UpdateReadout(entry)
    self:UpdateArrows()
    VivisnaiUI.Settings:RefreshOpenModuleWindow(entry.id)
end

-- The handle is permanently pinned to the centre of its frame, so when the frame
-- moves (whether dragged directly or because its anchor parent was dragged) the
-- handle follows for free. A minimum size keeps even a 1x1 origin frame (e.g. the
-- aura groups) grabbable.
local MIN_W, MIN_H = 64, 22
local function PinHandle(h)
    local f = h.entry.frame
    -- Match the frame's VISUAL size, not its raw size. A frame with its own
    -- SetScale (e.g. the minimap holder) reports GetWidth in its own scale space,
    -- which differs from the handle's (the overlay = UIParent scale). Convert via
    -- the ratio of effective scales so the rectangle covers the same pixels.
    local hs = h:GetEffectiveScale()
    if not hs or hs == 0 then hs = 1 end
    local ratio = (f:GetEffectiveScale() or 1) / hs

    -- A frame may declare an Edit-Mode "footprint" (w, h in its own units): the size
    -- it WOULD occupy regardless of its current live size -- e.g. the group/raid
    -- headers, which collapse to nothing when empty but whose handle should show the
    -- full grid implied by their config. Such frames grow from their TOPLEFT, so the
    -- handle covers that corner instead of centring on the (empty) frame.
    local fw, fh = f:GetWidth() or 0, f:GetHeight() or 0
    local point = "CENTER"
    if f._vuiEditFootprint then
        local ew, eh = f._vuiEditFootprint()
        if ew and ew > 0 then fw = ew end
        if eh and eh > 0 then fh = eh end
        point = "TOPLEFT"
    end

    h:ClearAllPoints()
    h:SetSize(math.max(fw * ratio, MIN_W), math.max(fh * ratio, MIN_H))
    h:SetPoint(point, f, point, 0, 0)

    -- Track the frame's live size AND scale: when the config resizes (SetSize) or
    -- rescales (SetScale) it, re-pin so the rectangle matches. Hook once per frame;
    -- the hook re-pins whatever handle the frame currently owns, while Edit Mode is
    -- active. (Re-pinning sets the HANDLE's size, not the frame's, so no recursion.)
    f._vuiHandle = h
    if not f._vuiSizeHooked then
        f._vuiSizeHooked = true
        f:HookScript("OnSizeChanged", function(self)
            if EditMode:IsActive() and self._vuiHandle then
                PinHandle(self._vuiHandle)
                EditMode:UpdateArrows() -- nodes moved with the resized frame
            end
        end)
        hooksecurefunc(f, "SetScale", function(self)
            if EditMode:IsActive() and self._vuiHandle then
                PinHandle(self._vuiHandle)
                EditMode:UpdateArrows()
            end
        end)
    end
end

-- Public: re-pin a frame's handle (e.g. its footprint override changed because the
-- module's config did). No-op unless Edit Mode is active and the frame has a handle.
function EditMode:RepinFrame(frame)
    if self:IsActive() and frame and frame._vuiHandle then
        PinHandle(frame._vuiHandle)
    end
end

-- Public: show/hide a frame's handle (e.g. a module hides its rectangle while test-
-- previewing). No-op unless Edit Mode is active and the frame has a handle.
function EditMode:SetFrameHandleShown(frame, shown)
    if not self:IsActive() then return end
    local h = frame and frame._vuiHandle
    if h then h:SetShown(shown and true or false) end
end

local function HandleUpdate(handle)
    local entry = handle.entry
    local frame = entry.frame
    local writeCfg = WriteCfg(entry)
    if not writeCfg then return end

    -- Keep the frame's existing anchor (point/relative frame/relative point) and
    -- only recompute the x/y offset, so a child stays tied to its parent.
    local point, relFrame, relPoint = FramePoint(frame)

    -- New target position (physical px) of the FRAME's anchor point: its position
    -- when the drag started plus the cursor delta. We move the frame, not the
    -- handle -- the handle is pinned to the frame and follows on its own.
    local cx, cy = GetCursorPosition()
    local nx = handle._startX + (cx - handle._dragCX)
    local ny = handle._startY + (cy - handle._dragCY)

    -- Snap in UIParent units so it lines up with the drawn grid (origin at the
    -- screen centre). Hold Shift for free movement.
    if cfg().snap and not IsShiftKeyDown() then
        local grid = cfg().gridSize or 32
        local s = UIScale()
        local cw, ch = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
        local ux = cw + math.floor((nx / s - cw) / grid + 0.5) * grid
        local uy = ch + math.floor((ny / s - ch) / grid + 0.5) * grid
        nx, ny = ux * s, uy * s
    end

    local rx, ry = PointPx(relFrame, relPoint)
    if not rx then return end

    local fs = frame:GetEffectiveScale()
    local newX = (nx - rx) / fs
    local newY = (ny - ry) / fs
    writeCfg.x, writeCfg.y = newX, newY
    frame:ClearAllPoints()
    frame:SetPoint(point, relFrame, relPoint, newX, newY)
    -- Live x/y feedback during the drag goes to the Edit Mode panel's readout (a
    -- cheap SetText). The config window's sliders are refreshed on drop (EndDrag)
    -- rather than every frame, since rebuilding the panel mid-drag flickers.
    EditMode:UpdateReadout(entry)
    EditMode:UpdateArrows() -- this frame moved -> its anchor curves follow live
end

local function BeginDrag(handle)
    if InCombatLockdown() then return end
    local frame = handle.entry.frame
    local point = (FramePoint(frame))
    local sx, sy = PointPx(frame, point)
    if not sx then return end
    handle._startX, handle._startY = sx, sy
    handle._dragCX, handle._dragCY = GetCursorPosition()
    handle:SetScript("OnUpdate", HandleUpdate)
    EditMode._dragging = true
    EditMode:Select(handle)
end

-- ============================================================
-- Proxy drag (e.g. chat -> ChatFrame1)
-- ============================================================
-- Proxy frames persist via onCommit (FCF_SavePositionAndDimensions) rather than a
-- profile x/y. We move them OURSELVES (not WoW's StartMoving) so the same live
-- grid snap the regular handles use applies frame-by-frame instead of only on
-- drop. We anchor BOTTOMLEFT -> UIParent BOTTOMLEFT, which is exactly what the
-- chat module's Save/ApplyChatPosition assume.
--
-- All maths is in physical px (cursor space): the frame's bottom-left corner is
-- GetLeft/GetBottom * effective scale; the snap converts to UIParent units (the
-- space the grid is drawn in) and back; the SetPoint offset is in the frame's own
-- units, so we divide the physical target by the frame's effective scale.
local function ProxyHandleUpdate(handle)
    local frame = handle.entry.frame
    local cx, cy = GetCursorPosition()
    local nx = handle._startX + (cx - handle._dragCX)
    local ny = handle._startY + (cy - handle._dragCY)
    if cfg().snap and not IsShiftKeyDown() then
        local grid = cfg().gridSize or 32
        if grid < 8 then grid = 8 end
        local s = UIScale()
        local cw, ch = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
        local ux = cw + math.floor((nx / s - cw) / grid + 0.5) * grid
        local uy = ch + math.floor((ny / s - ch) / grid + 0.5) * grid
        nx, ny = ux * s, uy * s
    end
    local fs = frame:GetEffectiveScale() or 1
    if fs == 0 then fs = 1 end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", nx / fs, ny / fs)
end

local function ProxyBeginDrag(handle)
    if InCombatLockdown() then return end
    local frame = handle.entry.frame
    local l, b = frame:GetLeft(), frame:GetBottom()
    if not l then return end
    local fs = frame:GetEffectiveScale() or 1
    if fs == 0 then fs = 1 end
    handle._startX, handle._startY = l * fs, b * fs -- physical px of bottom-left
    handle._dragCX, handle._dragCY = GetCursorPosition()
    handle:SetScript("OnUpdate", ProxyHandleUpdate)
    EditMode._dragging = true
    EditMode:Select(handle)
end

local function ProxyEndDrag(handle)
    handle:SetScript("OnUpdate", nil)
    EditMode._dragging = false
    if handle.entry.onCommit then handle.entry.onCommit() end
    PinHandle(handle)
    StyleHandle(handle)
end

local function EndDrag(handle)
    handle:SetScript("OnUpdate", nil)
    EditMode._dragging = false
    PinHandle(handle) -- re-sync size in case the frame's dimensions changed
    StyleHandle(handle)
    EditMode:UpdateArrows() -- settle the curves at the final position
    VivisnaiUI.Settings:RefreshOpenModuleWindow(handle.entry.id)
end

-- ============================================================
-- Visual anchor editing (anchor nodes + arrows)
-- ============================================================
-- Each handle gets eight round nodes: one per edge midpoint and one per corner,
-- i.e. every named SetPoint anchor except CENTER. Dragging from a CHILD node to a
-- PARENT node anchors the child's point onto the parent's point: the origin point
-- becomes `anchor`, the target point `relativePoint` (1:1, transparent to the
-- user). Existing anchors are drawn as child->parent arrows; clicking an arrow's
-- midpoint button detaches (Anchors:ClearAnchor). All combat-gated by the overlay,
-- like every other Edit Mode op.
local NODE_POINTS = {
    "TOP", "BOTTOM", "LEFT", "RIGHT",
    "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT",
}
local NODE_SIZE  = 9                    -- node diameter
local RING_PX    = 2                    -- accent rim thickness (the visible circle)
local HOLE_ALPHA = 0.30                 -- translucent dark centre (lower = less black)
local CIRCLE_MASK = "Interface/CHARACTERFRAME/TempPortraitAlphaMask"
local CURVE_SEGS = 25                   -- max segments per curve (scaled down by length)
local ARROW_THICK = 1.75                -- anchor curve thickness
-- Off-white reads better against the accent-coloured nodes/grid than accent itself.
local ARROW_R, ARROW_G, ARROW_B = 0.9, 0.95, 1
-- The head is pure white so the tip reads clearly against everything.
local HEAD_R, HEAD_G, HEAD_B = 1, 1, 1

-- Outward unit direction for an anchor point's edge ("TOP" -> up, corners -> diag);
-- nil for CENTER/none so callers fall back to the chord.
local function EdgeDir(point)
    if not point then return nil end
    local x = (point:find("LEFT") and -1) or (point:find("RIGHT") and 1) or 0
    local y = (point:find("TOP") and 1) or (point:find("BOTTOM") and -1) or 0
    if x == 0 and y == 0 then return nil end
    local m = math.sqrt(x * x + y * y)
    return x / m, y / m
end

-- Cubic control points for a curve leaving (x0,y0) along d0 and arriving at (x3,y3)
-- along d3 (the "node-graph wire" look). Missing dirs fall back to the chord.
local function CurveControls(x0, y0, d0x, d0y, x3, y3, d3x, d3y)
    local dx, dy = x3 - x0, y3 - y0
    local len = math.sqrt(dx * dx + dy * dy)
    local h = math.max(28, len * 0.45) -- handle length
    if not d0x then d0x, d0y = (len > 0 and dx / len or 1), (len > 0 and dy / len or 0) end
    if not d3x then d3x, d3y = (len > 0 and -dx / len or -1), (len > 0 and -dy / len or 0) end
    return x0 + d0x * h, y0 + d0y * h, x3 + d3x * h, y3 + d3y * h
end

local function dist(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    return math.sqrt(dx * dx + dy * dy)
end

-- Draw a cubic Bezier into `segs` (up to CURVE_SEGS line objects on the arrow layer).
-- The segment COUNT scales with the curve's length so each piece stays several px
-- long: a short curve (frames very close) split into many segments would produce
-- sub-pixel lines that WoW refuses to draw, making the whole curve vanish.
local function DrawBezier(segs, x0, y0, c1x, c1y, c2x, c2y, x3, y3)
    local layer = EditMode.arrowLayer
    -- Rough length estimate: average of the chord and the control polygon.
    local est = (dist(x0, y0, x3, y3)
        + dist(x0, y0, c1x, c1y) + dist(c1x, c1y, c2x, c2y) + dist(c2x, c2y, x3, y3)) / 2
    local n = math.max(4, math.min(#segs, math.ceil(est / 8))) -- ~8px per segment
    local px, py = x0, y0
    for s = 1, n do
        local t = s / n
        local u = 1 - t
        local a0, a1, a2, a3 = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
        local bx = a0 * x0 + a1 * c1x + a2 * c2x + a3 * x3
        local by = a0 * y0 + a1 * c1y + a2 * c2y + a3 * y3
        local ln = segs[s]
        ln:SetStartPoint("BOTTOMLEFT", layer, px, py)
        ln:SetEndPoint("BOTTOMLEFT", layer, bx, by)
        ln:Show()
        px, py = bx, by
    end
    for s = n + 1, #segs do segs[s]:Hide() end -- hide leftovers from a longer curve
end

local function StyleNode(node)
    local r, g, b = Accent()
    if node._hot then
        node.tex:SetVertexColor(1, 1, 1, 1)
    else
        node.tex:SetVertexColor(r, g, b, 0.95)
    end
end

-- The first shown node of another handle under the cursor, or nil. Used on drop to
-- resolve the parent edge; the origin handle is excluded so you can't self-anchor.
local function FindTargetNode(origin)
    for _, h in pairs(EditMode.handles) do
        if h ~= origin._handle and h:IsShown() and h.nodes then
            for _, n in pairs(h.nodes) do
                if n:IsShown() and n:IsMouseOver() then return n end
            end
        end
    end
end

local function NodeBeginDrag(node)
    if InCombatLockdown() then return end
    EditMode._dragging = true -- suppress handle rebuilds mid-drag
    EditMode._anchorDragNode = node
    -- Preview the SAME cubic curve as a committed anchor: it leaves the node's point
    -- and ends at the cursor (cursor end falls back to the chord direction).
    node:SetScript("OnUpdate", function()
        local layer = EditMode.arrowLayer
        local s = layer:GetEffectiveScale()
        local mx, my = GetCursorPosition()
        mx, my = mx / s, my / s
        local x0, y0 = node:GetCenter()
        if not x0 then return end
        local d0x, d0y = EdgeDir(node._point)
        local c1x, c1y, c2x, c2y = CurveControls(x0, y0, d0x, d0y, mx, my, nil, nil)
        DrawBezier(EditMode._dragSegs, x0, y0, c1x, c1y, c2x, c2y, mx, my)
        local head = EditMode._dragHead
        head:ClearAllPoints()
        head:SetPoint("CENTER", layer, "BOTTOMLEFT", mx, my)
        head:SetRotation(math.atan2(my - c2y, mx - c2x))
        head:Show()
    end)
end

local function HideDragArrow()
    if EditMode._dragSegs then
        for _, ln in ipairs(EditMode._dragSegs) do ln:Hide() end
    end
    if EditMode._dragHead then EditMode._dragHead:Hide() end
end

local function NodeEndDrag(node)
    node:SetScript("OnUpdate", nil)
    EditMode._dragging = false
    EditMode._anchorDragNode = nil
    HideDragArrow()
    local target = FindTargetNode(node)
    if target then
        VivisnaiUI.Anchors:SetAnchor(node._handle.entry.id, target._handle.entry.id,
            node._point, target._point)
        EditMode:RefreshArrows()
        EditMode:Select(node._handle) -- reveals the match-size toggle for the child
        VivisnaiUI.Settings:RefreshOpenModuleWindow(node._handle.entry.id)
    end
end

local function CreateNode(h, point)
    local node = CreateFrame("Button", nil, h)
    node:SetSize(NODE_SIZE, NODE_SIZE)
    node:SetPoint("CENTER", h, point, 0, 0)
    node:SetFrameLevel(h:GetFrameLevel() + 5)
    node:RegisterForDrag("LeftButton")
    node:EnableMouse(true)
    node._point, node._handle = point, h

    -- Ring built from two masked circles: an accent disc, with a translucent dark
    -- disc inset on top so only the outer RING_PX rim of accent shows (the visible
    -- circle) and the centre reads as a faint hole rather than solid black.
    local tex = node:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(FLAT)
    tex:SetAllPoints()
    local rmask = node:CreateMaskTexture()
    rmask:SetAllPoints(tex)
    rmask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    tex:AddMaskTexture(rmask)
    node.tex = tex

    local hole = node:CreateTexture(nil, "OVERLAY")
    hole:SetPoint("CENTER")
    hole:SetSize(NODE_SIZE - 2 * RING_PX, NODE_SIZE - 2 * RING_PX)
    hole:SetTexture(FLAT)
    hole:SetVertexColor(0, 0, 0, HOLE_ALPHA)
    local hmask = node:CreateMaskTexture()
    hmask:SetAllPoints(hole)
    hmask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    hole:AddMaskTexture(hmask)
    node.hole = hole

    node:SetScript("OnEnter", function(self) self._hot = true; StyleNode(self) end)
    node:SetScript("OnLeave", function(self) self._hot = false; StyleNode(self) end)
    node:SetScript("OnDragStart", NodeBeginDrag)
    node:SetScript("OnDragStop", NodeEndDrag)
    StyleNode(node)
    return node
end

local function CreateNodes(h)
    h.nodes = h.nodes or {}
    for _, point in ipairs(NODE_POINTS) do
        if not h.nodes[point] then h.nodes[point] = CreateNode(h, point) end
    end
end

-- A handle's node for an anchor point, or the handle itself for points with no node
-- (CENTER, the only anchor point without one): still draws a sensible arrow from the
-- frame centre and stays detachable.
local function AnchorNode(h, point)
    return (h.nodes and h.nodes[point]) or h
end

local function AcquireArrow(i)
    EditMode._arrows = EditMode._arrows or {}
    local a = EditMode._arrows[i]
    if a then return a end
    local layer = EditMode.arrowLayer

    -- The curve is drawn as a fan of short line segments (recomputed in UpdateArrows)
    -- so it reads as a smooth arc rather than a straight grid line.
    local segs = {}
    for s = 1, CURVE_SEGS do
        local ln = layer:CreateLine(nil, "ARTWORK")
        ln:SetThickness(ARROW_THICK)
        ln:SetColorTexture(ARROW_R, ARROW_G, ARROW_B, 0.9)
        ln:Hide()
        segs[s] = ln
    end

    local head = layer:CreateTexture(nil, "OVERLAY")
    head:SetTexture("Interface/CHATFRAME/ChatFrameExpandArrow") -- points right at rotation 0
    head:SetDesaturated(true) -- the texture is yellow; desaturate so the tint takes
    head:SetSize(14, 14)
    head:SetVertexColor(HEAD_R, HEAD_G, HEAD_B, 1)

    local btn = CreateFrame("Button", nil, layer)
    btn:SetSize(14, 14)
    btn:SetFrameLevel(layer:GetFrameLevel() + 2)
    local bt = btn:CreateTexture(nil, "BACKGROUND")
    bt:SetAllPoints(); bt:SetTexture(FLAT); bt:SetVertexColor(0, 0, 0, 0.7)
    local bx = btn:CreateFontString(nil, "OVERLAY")
    bx:SetFont(Fonts:Bold(), 12, "OUTLINE")
    bx:SetPoint("CENTER"); bx:SetText("x"); bx:SetTextColor(1, 1, 1)
    btn:SetScript("OnClick", function(self)
        if not self._childId then return end
        VivisnaiUI.Anchors:ClearAnchor(self._childId)
        EditMode:RefreshArrows()
        if EditMode.selected and EditMode.selected.entry.id == self._childId then
            EditMode:UpdateReadout(EditMode.selected.entry)
        end
        VivisnaiUI.Settings:RefreshOpenModuleWindow(self._childId)
    end)

    a = { segs = segs, head = head, btn = btn }
    EditMode._arrows[i] = a
    return a
end

-- Rebuild the persistent arrow set from every handle whose frame is anchored to
-- another registered (also-handled) frame. The curve geometry itself is recomputed
-- each frame in UpdateArrows (so it follows the frames live).
function EditMode:RefreshArrows()
    self._arrows = self._arrows or {}
    self._activeArrows = self._activeArrows or {}
    for _, a in ipairs(self._arrows) do
        for _, ln in ipairs(a.segs) do ln:Hide() end
        a.head:Hide(); a.btn:Hide()
    end
    wipe(self._activeArrows)
    if not self.handles then return end

    local i = 0
    for id, h in pairs(self.handles) do
        local cfg = WriteCfg(h.entry)
        local parentId = cfg and cfg.anchorTo
        if parentId and parentId ~= VivisnaiUI.Anchors.SCREEN then
            local ph = self.handles[parentId]
            if ph then
                i = i + 1
                local a = AcquireArrow(i)
                a._cn = AnchorNode(h, cfg.anchor or "CENTER")
                a._pn = AnchorNode(ph, cfg.relativePoint or "CENTER")
                a._cpoint = cfg.anchor         -- child point the curve leaves from
                a._ppoint = cfg.relativePoint   -- parent point the curve arrives at
                a.btn._childId = id
                a.head:Show(); a.btn:Show()
                self._activeArrows[#self._activeArrows + 1] = a
            end
        end
    end

    self:UpdateArrows() -- place the (re)built arrows once; moves re-trigger it
end

-- Draw each arrow as a cubic Bezier whose control handles leave the child point and
-- enter the parent point along their outward normals (the "node-graph wire" look), so
-- the curve emanates perpendicular to each frame instead of a flat symmetric arc.
-- The head sits at the parent end (rotated to the curve's tangent) and the detach
-- button at the curve midpoint. Node centres share the layer's scale, so GetCenter
-- is already in layer (UIParent) units.
--
-- Called only when a node could have moved (handle drag, keyboard nudge, frame
-- resize, anchor create/detach) rather than every frame -- the curves are static
-- while nothing moves.
function EditMode:UpdateArrows()
    local arr = self._activeArrows
    if not arr then return end
    local layer = self.arrowLayer
    for _, a in ipairs(arr) do
        local x0, y0 = a._cn:GetCenter()
        local x3, y3 = a._pn:GetCenter()
        if x0 and x3 then
            -- Control handles leave the child point and enter the parent point.
            local d0x, d0y = EdgeDir(a._cpoint)
            local d3x, d3y = EdgeDir(a._ppoint)
            local c1x, c1y, c2x, c2y = CurveControls(x0, y0, d0x, d0y, x3, y3, d3x, d3y)
            DrawBezier(a.segs, x0, y0, c1x, c1y, c2x, c2y, x3, y3)

            a.head:ClearAllPoints()
            a.head:SetPoint("CENTER", layer, "BOTTOMLEFT", x3, y3)
            a.head:SetRotation(math.atan2(y3 - c2y, x3 - c2x)) -- tangent at the parent end
            a.btn:ClearAllPoints()
            a.btn:SetPoint("CENTER", layer, "BOTTOMLEFT",
                0.125 * x0 + 0.375 * c1x + 0.375 * c2x + 0.125 * x3,
                0.125 * y0 + 0.375 * c1y + 0.375 * c2y + 0.125 * y3)
        end
    end
end

local function CreateHandle(entry)
    local h = CreateFrame("Button", nil, EditMode.overlay, "BackdropTemplate")
    h.entry = entry
    h:SetFrameStrata("FULLSCREEN_DIALOG")
    h:SetBackdrop({ edgeFile = FLAT, edgeSize = 1 })
    h:RegisterForDrag("LeftButton")
    h:EnableMouse(true)

    local bg = h:CreateTexture(nil, "ARTWORK")
    bg:SetTexture(FLAT)
    bg:SetAllPoints(h)
    h.bg = bg

    local label = h:CreateFontString(nil, "OVERLAY")
    label:SetFont(Fonts:Regular(), 11, "OUTLINE")
    label:SetPoint("CENTER")
    label:SetText(entry.label or entry.id)
    label:SetTextColor(1, 1, 1)
    h.label = label

    StyleHandle(h)

    h:SetScript("OnEnter", function(self) self._hot = true; StyleHandle(self) end)
    h:SetScript("OnLeave", function(self)
        self._hot = false
        if not self:GetScript("OnUpdate") then StyleHandle(self) end
    end)
    h:SetScript("OnClick", function(self)
        EditMode:Select(self)
        -- Modules with a reusable panel open a floating window over the overlay;
        -- the rest fall back to the big settings window, which lives below the
        -- overlay, so we leave Edit Mode in that case to reveal it.
        local mode = VivisnaiUI.Settings:OpenForAnchor(self.entry.id, EditMode.overlay)
        if mode == "tab" then EditMode:Disable() end
    end)
    if entry.onCommit then
        -- Proxy frame (e.g. chat -> ChatFrame1): we MOVE it ourselves (so the live
        -- grid snap applies), then persist via onCommit (FCF_SavePositionAndDimensions).
        -- Resize still uses WoW's native StartSizing. The handle is pinned to the
        -- frame, so it follows; the OnSizeChanged hook keeps the rectangle in step.
        local f = entry.frame
        if f.SetMovable then f:SetMovable(true) end
        if f.SetResizable then pcall(f.SetResizable, f, true) end
        h:SetScript("OnDragStart", ProxyBeginDrag)
        h:SetScript("OnDragStop", ProxyEndDrag)

        if entry.resizable then
            local grip = CreateFrame("Button", nil, h)
            grip:SetSize(16, 16)
            grip:SetPoint("BOTTOMRIGHT", 0, 0)
            grip:SetFrameLevel(h:GetFrameLevel() + 2)
            local gt = grip:CreateTexture(nil, "OVERLAY")
            gt:SetTexture(FLAT)
            gt:SetAllPoints(grip)
            local gr, gg, gb = Accent()
            gt:SetVertexColor(gr, gg, gb, 0.9)
            grip:SetScript("OnEnter", function() gt:SetVertexColor(1, 1, 1, 1) end)
            grip:SetScript("OnLeave", function() gt:SetVertexColor(gr, gg, gb, 0.9) end)
            grip:RegisterForDrag("LeftButton")
            grip:SetScript("OnDragStart", function()
                if InCombatLockdown() then return end
                EditMode._dragging = true
                pcall(f.StartSizing, f, "BOTTOMRIGHT")
            end)
            grip:SetScript("OnDragStop", function()
                pcall(f.StopMovingOrSizing, f)
                EditMode._dragging = false
                entry.onCommit()
                PinHandle(h)
            end)
            h.grip = grip
        end
    else
        h:SetScript("OnDragStart", BeginDrag)
        h:SetScript("OnDragStop", EndDrag)
        -- Anchor nodes only for real (non-proxy) frames: proxies persist their own
        -- position natively and aren't part of the anchor descriptor system.
        CreateNodes(h)
    end

    PinHandle(h)
    return h
end

-- ============================================================
-- Control panel (top of screen)
-- ============================================================
-- Show the match-size toggle only when the selected frame is anchored to another
-- frame on a real stacking axis and can consume an imposed size (not a button grid).
function EditMode:UpdateMatchToggle(entry)
    local p = self.panel
    if not p or not p.matchToggle then return end
    local Anchors = VivisnaiUI.Anchors
    local cfg = entry and WriteCfg(entry)
    local oe = entry and Anchors._registry[entry.id]
    local axis = cfg and cfg.anchorTo and cfg.anchorTo ~= Anchors.SCREEN
        and Anchors:MatchAxisForDesc(cfg) or nil
    if not axis or (oe and oe.fixedSize) then
        p._matchEntry = nil
        p.matchToggle:Hide()
        p.matchLabel:Hide()
        return
    end
    p._matchEntry = entry
    p.matchLabel:SetText(axis == "W" and VivisnaiUI.L["match_anchor_width"]
        or VivisnaiUI.L["match_anchor_height"])
    p.matchToggle:SetState(cfg.matchSize and true or false)
    p.matchLabel:Show()
    p.matchToggle:Show()
end

function EditMode:UpdateReadout(entry)
    if not self.panel then return end
    self:UpdateMatchToggle(entry)
    local ro = self.panel.readout
    if not entry then
        ro:SetText(VivisnaiUI.L["editmode_no_selection"])
        ro:SetTextColor(0.5, 0.5, 0.5)
        return
    end
    local d = WriteCfg(entry)
    local r, g, b = Accent()
    local hex = string.format("%02x%02x%02x",
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    ro:SetTextColor(0.85, 0.85, 0.85)
    if not d then
        -- Proxy frame (e.g. chat): no profile x/y to show, just the name.
        ro:SetText("|cff" .. hex .. (entry.label or entry.id) .. "|r")
        return
    end
    ro:SetText(string.format("|cff%s%s|r     X %d     Y %d",
        hex, entry.label or entry.id,
        math.floor((d.x or 0) + 0.5), math.floor((d.y or 0) + 0.5)))
end

-- Module-contributed toolbar buttons (e.g. Action Bars "Add bar" / "Edit keybinds").
-- A subaddon registers a global button here so the base Edit Mode doesn't need to
-- know about it; they're laid out on the panel's bottom row. Registration happens at
-- module load, before the panel is first built (on the first Edit Mode entry).
EditMode._toolButtons = EditMode._toolButtons or {}
function EditMode:RegisterToolButton(id, label, onClick, width)
    for _, b in ipairs(self._toolButtons) do
        if b.id == id then
            b.label, b.onClick, b.width = label, onClick, width
            return
        end
    end
    table.insert(self._toolButtons, { id = id, label = label, onClick = onClick, width = width })
end

local function BuildPanel()
    local Widgets, L = VivisnaiUI.Widgets, VivisnaiUI.L
    local p = CreateFrame("Frame", nil, EditMode.overlay, "BackdropTemplate")
    p:SetSize(680, 162)
    p:SetPoint("TOP", UIParent, "TOP", 0, -120)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetFrameLevel(1000) -- above the handles so its buttons stay clickable
    p:SetBackdrop({
        bgFile = FLAT, edgeFile = FLAT, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    p:SetBackdropColor(0.06, 0.06, 0.06, 0.95)
    local r, g, b = Accent()
    p:SetBackdropBorderColor(r, g, b, 1)
    p:EnableMouse(true)

    local PAD = 14

    -- Header row: title (left) + Snap / Close buttons (right).
    local title = p:CreateFontString(nil, "OVERLAY")
    title:SetFont(Fonts:Bold(), 14, "OUTLINE")
    title:SetPoint("TOPLEFT", PAD, -13)
    title:SetText(L["editmode_title"])
    title:SetTextColor(r, g, b)

    -- Header buttons (top-right): Snap toggle + Save + Cancel.
    local cancelBtn = Widgets:CreateButton(p, L["editmode_cancel"], function()
        EditMode:Cancel()
    end, 84, 24)
    cancelBtn:ClearAllPoints()
    cancelBtn:SetPoint("TOPRIGHT", -PAD, -10)

    local saveBtn = Widgets:CreateButton(p, L["editmode_save"], function()
        EditMode:Disable()
    end, 84, 24)
    saveBtn:ClearAllPoints()
    saveBtn:SetPoint("TOPRIGHT", cancelBtn, "TOPLEFT", -8, 0)

    local snapBtn = Widgets:CreateButton(p, "", function()
        cfg().snap = not cfg().snap
        EditMode:RefreshSnapButton()
    end, 110, 24)
    snapBtn:ClearAllPoints()
    snapBtn:SetPoint("TOPRIGHT", saveBtn, "TOPLEFT", -8, 0)
    p.snapBtn = snapBtn

    -- Divider under the header.
    local divider = p:CreateTexture(nil, "ARTWORK")
    divider:SetTexture(FLAT)
    divider:SetVertexColor(r, g, b, 0.35)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -44)
    divider:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD, -44)

    -- Selected-element readout (its own row).
    local readout = p:CreateFontString(nil, "OVERLAY")
    readout:SetFont(Fonts:Regular(), 12, "OUTLINE")
    readout:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -9)
    readout:SetPoint("TOPRIGHT", divider, "BOTTOMRIGHT", 0, -9)
    readout:SetJustifyH("LEFT")
    readout:SetWordWrap(false)
    readout:SetText(L["editmode_no_selection"])
    readout:SetTextColor(0.5, 0.5, 0.5)
    p.readout = readout

    -- Match-size toggle (right of the readout row). Only shown for the selected frame
    -- when it's stacked edge-to-edge on another frame (set in UpdateMatchToggle).
    local matchToggle = Widgets:CreateToggleSwitch(p, false, function(on)
        local entry = p._matchEntry
        local cfg = entry and WriteCfg(entry)
        if not cfg then return end
        cfg.matchSize = on or nil
        VivisnaiUI.Anchors:ApplyPoint(entry.frame, cfg, entry.id)
        VivisnaiUI.Anchors:FireChanged()
    end)
    matchToggle:ClearAllPoints()
    matchToggle:SetPoint("RIGHT", readout, "TOPRIGHT", 0, -2)
    matchToggle:Hide()
    p.matchToggle = matchToggle

    local matchLabel = p:CreateFontString(nil, "OVERLAY")
    matchLabel:SetFont(Fonts:Regular(), 11, "OUTLINE")
    matchLabel:SetPoint("RIGHT", matchToggle, "LEFT", -8, 0)
    matchLabel:SetTextColor(0.85, 0.85, 0.85)
    matchLabel:Hide()
    p.matchLabel = matchLabel

    -- Grid size row.
    local gridLabel = p:CreateFontString(nil, "OVERLAY")
    gridLabel:SetFont(Fonts:Regular(), 12, "OUTLINE")
    gridLabel:SetPoint("TOPLEFT", readout, "BOTTOMLEFT", 0, -13)
    gridLabel:SetText(L["editmode_grid"])
    gridLabel:SetTextColor(0.85, 0.85, 0.85)

    local gridSlider = Widgets:CreateSlider(p, 8, 128, cfg().gridSize or 32, function(val)
        cfg().gridSize = val
        BuildGrid()
    end, 320)
    gridSlider:ClearAllPoints()
    gridSlider:SetPoint("LEFT", gridLabel, "RIGHT", 10, 0)

    -- Bottom row: hint (left) + Profiles / About buttons (bottom-right).
    local aboutBtn = Widgets:CreateButton(p, L["about_tab_name"], function()
        VivisnaiUI.Settings:OpenModuleWindow("about", EditMode.overlay)
    end, 92, 24)
    aboutBtn:ClearAllPoints()
    aboutBtn:SetPoint("BOTTOMRIGHT", -PAD, 12)

    local profilesBtn = Widgets:CreateButton(p, L["Profiles"], function()
        VivisnaiUI.Settings:OpenModuleWindow("profiles", EditMode.overlay)
    end, 84, 24)
    profilesBtn:ClearAllPoints()
    profilesBtn:SetPoint("BOTTOMRIGHT", aboutBtn, "BOTTOMLEFT", -8, 0)

    -- Module-contributed tool buttons, stacked right-to-left to the left of Profiles.
    local leftmost = profilesBtn
    for _, tb in ipairs(EditMode._toolButtons) do
        local btn = Widgets:CreateButton(p, tb.label, tb.onClick, tb.width or 110, 24)
        btn:ClearAllPoints()
        btn:SetPoint("BOTTOMRIGHT", leftmost, "BOTTOMLEFT", -8, 0)
        leftmost = btn
    end

    local hint = p:CreateFontString(nil, "OVERLAY")
    hint:SetFont(Fonts:Regular(), 10)
    hint:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", PAD, 16)
    hint:SetPoint("RIGHT", leftmost, "LEFT", -12, 0)
    hint:SetJustifyH("LEFT")
    hint:SetSpacing(2)
    hint:SetText(L["editmode_hint"])
    hint:SetTextColor(0.6, 0.6, 0.6)

    EditMode.panel = p
    EditMode:RefreshSnapButton()
end

function EditMode:RefreshSnapButton()
    if not self.panel then return end
    local L = VivisnaiUI.L
    self.panel.snapBtn:SetText(L["editmode_snap"] .. ": " ..
        (cfg().snap and L["editmode_on"] or L["editmode_off"]))
end

-- ============================================================
-- Build / enable / disable
-- ============================================================
function EditMode:Build()
    if self.overlay then return end
    local overlay = CreateFrame("Frame", "VivisnaiUI_EditOverlay", UIParent)
    overlay:SetAllPoints(UIParent)
    overlay:SetFrameStrata("FULLSCREEN_DIALOG")
    overlay:Hide()
    self.overlay = overlay
    self.handles = {}
    self._arrows = {}
    self._activeArrows = {}

    -- Anchor visuals (lines/heads/detach buttons) live on a layer above the handles
    -- but below the panel, so arrows draw over the frames instead of behind them.
    -- Not mouse-enabled itself, so node/handle clicks pass through; only its small
    -- detach buttons capture the mouse.
    local arrowLayer = CreateFrame("Frame", nil, overlay)
    arrowLayer:SetAllPoints(overlay)
    arrowLayer:SetFrameStrata("FULLSCREEN_DIALOG")
    arrowLayer:SetFrameLevel(600)
    self.arrowLayer = arrowLayer

    -- Curve preview shown while drawing a new anchor (same cubic as a real one).
    self._dragSegs = {}
    for s = 1, CURVE_SEGS do
        local ln = arrowLayer:CreateLine(nil, "OVERLAY")
        ln:SetThickness(ARROW_THICK)
        ln:SetColorTexture(ARROW_R, ARROW_G, ARROW_B, 0.9)
        ln:Hide()
        self._dragSegs[s] = ln
    end
    local dh = arrowLayer:CreateTexture(nil, "OVERLAY")
    dh:SetTexture("Interface/CHATFRAME/ChatFrameExpandArrow")
    dh:SetDesaturated(true)
    dh:SetSize(14, 14)
    dh:SetVertexColor(HEAD_R, HEAD_G, HEAD_B, 1)
    dh:Hide()
    self._dragHead = dh

    -- Combat aborts edit mode (can't move secure frames while locked down).
    overlay:RegisterEvent("PLAYER_REGEN_DISABLED")
    overlay:SetScript("OnEvent", function() EditMode:Disable() end)

    -- Arrow keys nudge the selected element 1px (Shift = one grid step). We only
    -- swallow the arrows (so they don't turn the character) when something is
    -- selected; every other key is propagated so chat/hotkeys keep working.
    overlay:EnableKeyboard(true)
    overlay:SetPropagateKeyboardInput(true)
    overlay:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            -- Swallow ESC so it doesn't also pop the game menu, then close NEXT frame.
            -- Closing inline runs Disable's own SetPropagateKeyboardInput(true), which
            -- would re-enable propagation for THIS very ESC and open the game menu.
            self:SetPropagateKeyboardInput(false)
            C_Timer.After(0, function() EditMode:RequestClose() end)
            return
        end
        local arrow = (key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT")
        if arrow and EditMode.selected then
            self:SetPropagateKeyboardInput(false)
            local step = IsShiftKeyDown() and (cfg().gridSize or 32) or 1
            EditMode:NudgeSelected(key, step)
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)

    -- The anchor pool changed while editing (e.g. a bar was rebuilt into a new
    -- frame on a button-size/columns change). Re-link handles to the new frames,
    -- deferred to coalesce bursts and skipped mid-drag. The OnSizeChanged hook
    -- handles plain SetSize resizes; this covers destroy+recreate.
    VivisnaiUI:RegisterAnchorsCallback(function()
        if not EditMode:IsActive() or EditMode._dragging then return end
        EditMode._rebuildPending = true
        C_Timer.After(0, function()
            if EditMode._rebuildPending and EditMode:IsActive() and not EditMode._dragging then
                EditMode._rebuildPending = false
                EditMode:RebuildHandles()
            end
        end)
    end)

    BuildPanel()
end

-- (Re)build a handle for every currently-movable registered frame. Handles are
-- pooled by id and reused (frames can't be destroyed in WoW); the movable set can
-- change between sessions (e.g. aura groups, target/pet frames appearing).
function EditMode:RebuildHandles()
    self.handles = self.handles or {}
    self._pool = self._pool or {}
    for _, h in pairs(self.handles) do h:Hide() end
    wipe(self.handles)

    for _, entry in ipairs(Anchors:GetMovable()) do
        local h = self._pool[entry.id]
        if h then
            h.entry = entry -- the frame object may have been swapped on a rebuild
            h.label:SetText(entry.label or entry.id)
            h._hot = false
            PinHandle(h)
            StyleHandle(h)
            h:SetScript("OnUpdate", nil)
            h:Show()
        else
            h = CreateHandle(entry)
            self._pool[entry.id] = h
        end
        self.handles[entry.id] = h
    end

    -- Drop the selection if its handle is no longer active.
    if self.selected and not self.handles[self.selected.entry.id] then
        self.selected = nil
    end

    self:RefreshArrows()
end

function EditMode:IsActive()
    return self.overlay and self.overlay:IsShown()
end

function EditMode:Enable()
    if InCombatLockdown() then
        return
    end
    self:Build()
    if self:IsActive() then return end
    -- Snapshot the active profile so Cancel can roll back every change made during
    -- the session (moves, resizes, config tweaks). Save just keeps what's applied.
    self._snapshot = VivisnaiUI.Config.DeepCopy(VivisnaiUI:GetProfile())
    self._snapshotProfile = VivisnaiUI.Profiles:GetActiveName()
    -- The big settings window lives below the overlay; close it so it isn't
    -- stranded behind the grid when entering Edit Mode.
    local S = VivisnaiUI.Settings
    if S and S.window and S.window:IsShown() then S.window:Hide() end
    BuildGrid()
    self:RebuildHandles()
    self:RefreshSnapButton()
    self:UpdateReadout(self.selected and self.selected.entry or nil)
    self.overlay:Show()
end

function EditMode:Disable()
    if not self.overlay or not self.overlay:IsShown() then return end
    -- Cancel an in-progress anchor drag (e.g. combat closed us mid-drag).
    if self._anchorDragNode then
        self._anchorDragNode:SetScript("OnUpdate", nil)
        self._anchorDragNode = nil
    end
    HideDragArrow()
    self._dragging = false
    if self.selected then
        local prev = self.selected
        self.selected = nil
        StyleHandle(prev)
    end
    self.overlay:SetPropagateKeyboardInput(true)
    local S = VivisnaiUI.Settings
    if S and S.moduleWindow then S.moduleWindow:Hide() end
    self.overlay:Hide()
    self._snapshot = nil
end

-- Roll back every change made during the session to the snapshot taken on Enable,
-- then close. Tool prefs (grid size / snap) are kept, not reverted.
function EditMode:Cancel()
    local snap = self._snapshot
    local canRevert = snap
        and self._snapshotProfile == VivisnaiUI.Profiles:GetActiveName()
        and not InCombatLockdown()
    self:Disable()
    if canRevert then
        local prof = VivisnaiUI:GetProfile()
        local toolPrefs = prof.editMode -- keep current grid/snap, don't revert
        wipe(prof)
        for k, v in pairs(VivisnaiUI.Config.DeepCopy(snap)) do prof[k] = v end
        prof.editMode = toolPrefs
        VivisnaiUI:ApplyCoreProfileSettings()
        VivisnaiUI:FireReload()
    end
end

-- Deep value equality (plain data tables: numbers/strings/bools/nested tables).
local function DeepEqual(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do
        if not DeepEqual(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- True if the active profile differs from the snapshot taken on Enable, i.e. the
-- session made changes that Cancel would roll back. The `editMode` tool prefs
-- (grid/snap) are excluded -- they're intentionally kept, not reverted.
function EditMode:HasUnsavedChanges()
    local snap = self._snapshot
    if not snap then return false end
    if self._snapshotProfile ~= VivisnaiUI.Profiles:GetActiveName() then return false end
    local prof = VivisnaiUI:GetProfile()
    for k, v in pairs(prof) do
        if k ~= "editMode" and not DeepEqual(v, snap[k]) then return true end
    end
    for k in pairs(snap) do
        if k ~= "editMode" and prof[k] == nil then return true end
    end
    return false
end

-- A confirm dialog shown when closing (Escape) with unsaved changes: discard +
-- close, or keep editing. Parented to the overlay above the panel/handles/config.
function EditMode:ShowUnsavedDialog()
    local L = VivisnaiUI.L
    local Widgets = VivisnaiUI.Widgets
    local d = self._unsavedDialog
    if not d then
        d = Widgets:CreateWindow("VivisnaiUI_EditUnsaved", L["editmode_unsaved_title"], 380, 130)
        d:SetParent(self.overlay)
        d:SetFrameStrata("FULLSCREEN_DIALOG")
        d:SetFrameLevel(5000)

        local msg = d:CreateFontString(nil, "OVERLAY")
        msg:SetFont(Fonts:Regular(), 12)
        msg:SetPoint("TOPLEFT", d, "TOPLEFT", 16, -40)
        msg:SetPoint("TOPRIGHT", d, "TOPRIGHT", -16, -40)
        msg:SetJustifyH("LEFT")
        msg:SetWordWrap(true)
        msg:SetText(L["editmode_unsaved_msg"])
        msg:SetTextColor(0.85, 0.85, 0.85)

        local discard = Widgets:CreateButton(d, L["editmode_discard"], function()
            d:Hide()
            EditMode:Cancel()
        end, 150, 24)
        discard:ClearAllPoints()
        discard:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -14, 14)

        local stay = Widgets:CreateButton(d, L["editmode_keep_editing"], function()
            d:Hide()
        end, 130, 24)
        stay:ClearAllPoints()
        stay:SetPoint("BOTTOMRIGHT", discard, "BOTTOMLEFT", -8, 0)

        self._unsavedDialog = d
    end
    d:Show()
    d:Raise()
end

-- Escape handler: close Edit Mode, but confirm first if there are unsaved changes.
function EditMode:RequestClose()
    if not self:IsActive() then return end
    if self._unsavedDialog and self._unsavedDialog:IsShown() then return end
    if self:HasUnsavedChanges() then
        self:ShowUnsavedDialog()
    else
        self:Disable()
    end
end

function EditMode:Toggle()
    if self:IsActive() then self:Disable() else self:Enable() end
end
