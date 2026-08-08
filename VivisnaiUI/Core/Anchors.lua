-- VivisnaiUI anchor registry (core).
-- A shared, opt-in pool of positionable frames that modules register under a
-- stable string id (e.g. "ActionBars:1", "ResourceBars:frame"). Other modules
-- can then anchor their own frames to any registered frame, across module
-- boundaries -- e.g. anchoring the resource bars to action bar 1.
--
-- Only frames a module *explicitly* registers appear in the pool; it is not an
-- automatic registry of every CreateFrame. Each entry carries a stable string id
-- (persisted in saved vars) and a human label (shown in the anchor dropdowns).

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.Anchors = {}
local Anchors = VivisnaiUI.Anchors

-- Reserved id meaning "the screen" (UIParent). Always selectable.
Anchors.SCREEN = "screen"

-- id -> { frame=, label=, category=, order= }
Anchors._registry = {}
Anchors._order = 0

-- ============================================================
-- Pool-changed callbacks (modules re-resolve their anchors when the pool moves:
-- a target frame appearing late, or being destroyed/recreated on rebuild).
-- ============================================================
VivisnaiUI._anchorCallbacks = VivisnaiUI._anchorCallbacks or {}

function VivisnaiUI:RegisterAnchorsCallback(fn)
    table.insert(self._anchorCallbacks, fn)
end

function Anchors:FireChanged()
    for _, fn in ipairs(VivisnaiUI._anchorCallbacks) do
        pcall(fn)
    end
end

-- A registered frame whose SIZE changed (not its position) calls this so anything
-- anchored to it with matchSize re-equalises live. Same dispatch as FireChanged
-- (dependents re-apply their own anchors), just a clearer name at the call site.
function Anchors:NotifyResized(id)
    self:FireChanged()
end

-- ============================================================
-- Registration
-- ============================================================
-- Register (or re-register) a positionable frame under a stable string id.
-- Re-registering the same id (e.g. after a rebuild swaps the frame object)
-- keeps its list position and notifies dependents so they re-anchor.
--   opts = { label = "Action bar 1", category = "Action Bars",
--            getConfig = function() return <live profile table> end }
-- getConfig (optional) returns the LIVE profile table to persist x/y into. Pass it
-- when the table given to ApplyPoint isn't the persistent one (e.g. Action Bars
-- builds a merged defaults+saved table per call); the Edit Mode prefers it over
-- the auto-captured desc. Re-registering preserves the captured desc and getConfig
-- if the caller doesn't supply new ones.
function Anchors:Register(id, frame, opts)
    if not id or not frame then return end
    opts = opts or {}
    local existing = self._registry[id]
    local order
    if existing then
        order = existing.order
    else
        self._order = self._order + 1
        order = self._order
    end
    self._registry[id] = {
        frame     = frame,
        label     = opts.label or id,
        category  = opts.category,
        order     = order,
        desc      = existing and existing.desc or nil,
        getConfig = opts.getConfig or (existing and existing.getConfig) or nil,
        -- Proxy frames (e.g. chat) move/resize natively and persist via onCommit
        -- instead of a profile x/y. resizable adds a resize grip in Edit Mode.
        resizable = opts.resizable or (existing and existing.resizable) or nil,
        onCommit  = opts.onCommit or (existing and existing.onCommit) or nil,
        -- Optional size accessors for the "match size" feature (see ApplyPoint).
        -- A frame whose effective size isn't its native GetWidth/SetWidth (e.g. a
        -- bar sized by its buttons) can override how its size is read/applied.
        -- All optional; nil falls back to the native Frame methods.
        getWidth  = opts.getWidth  or (existing and existing.getWidth)  or nil,
        getHeight = opts.getHeight or (existing and existing.getHeight) or nil,
        setWidth  = opts.setWidth  or (existing and existing.setWidth)  or nil,
        setHeight = opts.setHeight or (existing and existing.setHeight) or nil,
        -- fixedSize: this frame manages its own size (e.g. a button grid), so it
        -- must NOT be a match-size *consumer* -- a native SetWidth/SetHeight would
        -- desync its layout. It can still be a *provider* others match to. Hides the
        -- toggle and short-circuits the match for this id.
        fixedSize = opts.fixedSize or (existing and existing.fixedSize) or nil,
    }
    self:FireChanged()
end

function Anchors:Unregister(id)
    if id and self._registry[id] then
        self._registry[id] = nil
        self:FireChanged()
    end
end

-- ============================================================
-- Resolution / queries
-- ============================================================
-- Resolve an id to a live frame. "screen"/nil -> UIParent. Unknown id -> nil
-- (caller decides the fallback, usually UIParent).
function Anchors:GetFrame(id)
    if not id or id == self.SCREEN then return UIParent end
    local e = self._registry[id]
    return e and e.frame or nil
end

function Anchors:GetLabel(id)
    if not id or id == self.SCREEN then return nil end
    local e = self._registry[id]
    return e and e.label or nil
end

-- Ordered list of { id, frame, desc, getConfig, label } for every registered frame
-- that can be moved -- it has a live frame and either a captured desc or a
-- getConfig (the live profile table). Used by the Edit Mode to build a handle per
-- element. The Edit Mode persists into getConfig() if present, else desc.
function Anchors:GetMovable()
    local list = {}
    for id, e in pairs(self._registry) do
        if e.frame and (e.desc or e.getConfig or e.onCommit) then
            list[#list + 1] = { id = id, frame = e.frame, desc = e.desc,
                                getConfig = e.getConfig, resizable = e.resizable,
                                onCommit = e.onCommit, label = e.label, order = e.order }
        end
    end
    table.sort(list, function(a, b) return a.order < b.order end)
    return list
end

-- Anchor relationships are edited visually in Edit Mode (see Core/EditMode.lua),
-- which writes them through Anchors:SetAnchor / Anchors:ClearAnchor above. There is
-- no settings-panel anchor UI anymore.

-- ============================================================
-- Match size (igualar tamaño por eje de apilamiento)
-- ============================================================
-- Decide which dimension to equalise from the two anchor points: opposite vertical
-- sides (TOP<->BOTTOM, a vertical stack) -> match WIDTH ("W"); opposite horizontal
-- sides (LEFT<->RIGHT, a horizontal stack) -> match HEIGHT ("H"); anything else
-- (CENTER, same side...) -> nil. Vertical takes priority on crossed corners.
local function vside(p) return p:find("TOP") and "TOP" or (p:find("BOTTOM") and "BOTTOM" or nil) end
local function hside(p) return p:find("LEFT") and "LEFT" or (p:find("RIGHT") and "RIGHT" or nil) end

function Anchors:_matchAxis(point, relPt)
    local pv, rv = vside(point), vside(relPt)
    if pv and rv and pv ~= rv then return "W" end
    local ph, rh = hside(point), hside(relPt)
    if ph and rh and ph ~= rh then return "H" end
    return nil
end

-- The match axis a descriptor would use ("W"/"H"/nil), from its anchor/relative
-- points (same resolution as the actual match). Used for the toggle's label.
function Anchors:MatchAxisForDesc(desc)
    return self:_matchAxis(desc.anchor or "CENTER", desc.relativePoint or desc.anchor or "CENTER")
end

-- The provider frame's size for the given axis, via its registered getter or the
-- native method. Returns nil if unavailable / non-positive.
function Anchors:_providerSize(targetId, relFrame, axis)
    local e = targetId and self._registry[targetId]
    local v
    if axis == "W" then
        v = (e and e.getWidth and e.getWidth(relFrame)) or relFrame:GetWidth()
    else
        v = (e and e.getHeight and e.getHeight(relFrame)) or relFrame:GetHeight()
    end
    if v and v > 0 then return v end
    return nil
end

-- Whether a descriptor should match a dimension, and the dimension/value to use.
-- Returns axis ("W"/"H") and size, or nil. Only matches with matchSize set, a real
-- (non-screen) provider that exists, and an axis derivable from the points.
function Anchors:_resolveMatch(frame, desc, ownId)
    if not desc.matchSize then return nil end
    -- A fixed-size frame (button grid) can't be a consumer; ignore even if a stale
    -- desc still has matchSize set.
    local oe = ownId and self._registry[ownId]
    if oe and oe.fixedSize then return nil end
    local targetId = desc.anchorTo or self.SCREEN
    if targetId == self.SCREEN or targetId == ownId then return nil end
    local relFrame = self:GetFrame(targetId)
    if not relFrame then return nil end
    local axis = self:MatchAxisForDesc(desc)
    if not axis then return nil end
    local size = self:_providerSize(targetId, relFrame, axis)
    if not size then return nil end
    return axis, size
end

-- Public: the width/height a frame should adopt from its match-size anchor, or nil.
-- For frames that rebuild their contents from their size (e.g. resource bars) and
-- need the value BEFORE laying out, instead of being SetWidth'd after the fact.
function Anchors:ResolveMatchedWidth(frame, desc, ownId)
    local axis, size = self:_resolveMatch(frame, desc, ownId)
    return (axis == "W") and size or nil
end

function Anchors:ResolveMatchedHeight(frame, desc, ownId)
    local axis, size = self:_resolveMatch(frame, desc, ownId)
    return (axis == "H") and size or nil
end

-- Apply the matched size to a frame, via its registered setter or the native method.
local function applySize(entry, frame, axis, size)
    if axis == "W" then
        if entry and entry.setWidth then entry.setWidth(frame, size) else frame:SetWidth(size) end
    else
        if entry and entry.setHeight then entry.setHeight(frame, size) else frame:SetHeight(size) end
    end
end

-- Anchor a frame from a descriptor, guarded against dependency cycles. A cyclic
-- SetPoint (A anchored to B anchored back to A) errors in WoW; on failure we fall
-- back to the screen so the frame never ends up anchorless.
--   ownId may be nil; if set, a descriptor pointing at itself resolves to screen.
function Anchors:ApplyPoint(frame, desc, ownId)
    -- Remember the live config table behind each registered frame. Every module
    -- routes its positioning through here on build/refresh, so this captures the
    -- profile table (with x/y/anchor/...) without any module opting in -- the Edit
    -- Mode then reads/writes x/y through it. Re-captured on profile switch because
    -- the table identity changes with the active profile.
    if ownId then
        local e = self._registry[ownId]
        if e then e.desc = desc end
    end

    local point   = desc.anchor or "CENTER"
    local relPt   = desc.relativePoint or point
    local targetId = desc.anchorTo or self.SCREEN
    local relFrame = UIParent
    if targetId ~= self.SCREEN and targetId ~= ownId then
        relFrame = self:GetFrame(targetId) or UIParent
    end
    frame:ClearAllPoints()
    local ok = pcall(frame.SetPoint, frame, point, relFrame, relPt, desc.x or 0, desc.y or 0)
    if not ok then
        frame:ClearAllPoints()
        frame:SetPoint(point, UIParent, relPt, desc.x or 0, desc.y or 0)
    end

    -- Optional: equalise the dimension perpendicular to the stacking axis with the
    -- anchor target. Native SetWidth/SetHeight (or the frame's registered setter),
    -- so this never re-enters ApplyPoint.
    local axis, size = self:_resolveMatch(frame, desc, ownId)
    if axis then
        applySize(ownId and self._registry[ownId] or nil, frame, axis, size)
    end
end

-- ============================================================
-- Commit helpers (used by the Edit Mode visual anchor editor)
-- ============================================================
-- The live config table to persist into for a registered id: getConfig() if the
-- module supplied one (its ApplyPoint table may be a per-call merge), else the
-- auto-captured desc. Mirrors EditMode's WriteCfg.
function Anchors:WritableConfig(id)
    local e = id and self._registry[id]
    if not e then return nil end
    return (e.getConfig and e.getConfig()) or e.desc
end

-- Physical-pixel coords of a named point ("TOP"/"BOTTOMLEFT"/...) of a frame.
local function PointPhysical(frame, point)
    local l, b, w, h = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
    if not l then return nil end
    local s = frame:GetEffectiveScale()
    l, b, w, h = l * s, b * s, w * s, h * s
    local x = point:find("LEFT") and l or (point:find("RIGHT") and (l + w)) or (l + w / 2)
    local y = point:find("BOTTOM") and b or (point:find("TOP") and (b + h)) or (b + h / 2)
    return x, y
end

-- Anchor `childId` to `parentId`: the child's `anchorPoint` is tied to the parent's
-- `relativePoint`, but the x/y offset is computed so the frame STAYS where it is
-- (it doesn't snap onto the parent). Re-applies immediately and fires the pool
-- callbacks so dependents / the owning module re-resolve (e.g. matchSize).
function Anchors:SetAnchor(childId, parentId, anchorPoint, relativePoint)
    if not childId or childId == parentId then return end
    local e = self._registry[childId]
    local cfg = self:WritableConfig(childId)
    if not e or not e.frame or not cfg then return end
    local parentFrame = self:GetFrame(parentId) or UIParent
    -- Offset that keeps the current on-screen position: distance between the child's
    -- anchor point and the parent's relative point, in the child's own units.
    local cax, cay = PointPhysical(e.frame, anchorPoint)
    local pax, pay = PointPhysical(parentFrame, relativePoint)
    cfg.anchorTo      = parentId or self.SCREEN
    cfg.anchor        = anchorPoint
    cfg.relativePoint = relativePoint
    if cax and pax then
        local fs = e.frame:GetEffectiveScale()
        if fs == 0 then fs = 1 end
        cfg.x = (cax - pax) / fs
        cfg.y = (cay - pay) / fs
    else
        cfg.x, cfg.y = 0, 0
    end
    self:ApplyPoint(e.frame, cfg, childId)
    self:FireChanged()
end

-- Detach `id` back to the screen WITHOUT moving it: convert its current on-screen
-- centre into a CENTER-to-CENTER screen offset so it stays put, then re-apply.
function Anchors:ClearAnchor(id)
    local e = self._registry[id]
    local cfg = self:WritableConfig(id)
    if not e or not e.frame or not cfg then return end
    local frame = e.frame
    local l, b, w, h = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
    if l then
        local fs = frame:GetEffectiveScale()
        local us = UIParent:GetEffectiveScale()
        local cx = (l + w / 2) * fs / us           -- frame centre in UIParent units
        local cy = (b + h / 2) * fs / us
        cfg.x = cx - UIParent:GetWidth() / 2       -- offset from UIParent CENTER
        cfg.y = cy - UIParent:GetHeight() / 2
    else
        cfg.x, cfg.y = 0, 0
    end
    cfg.anchorTo      = self.SCREEN
    cfg.anchor        = "CENTER"
    cfg.relativePoint = "CENTER"
    cfg.matchSize     = nil
    self:ApplyPoint(frame, cfg, id)
    self:FireChanged()
end
