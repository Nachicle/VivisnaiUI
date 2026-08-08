-- VivisnaiUI profile manager (core).
-- Profiles are account-wide (stored in VivisnaiUIAccountDB.profiles); the spec
-- -> profile assignment is per character (VivisnaiUIDB.specProfiles). When the
-- player changes specialization the associated profile is loaded automatically.

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.Profiles = {}
local Profiles = VivisnaiUI.Profiles
local Config = VivisnaiUI.Config

-- ============================================================
-- Portable string encoding (profile <-> shareable text)
-- ============================================================
-- Format: "VUIP:<version>:<base64>" where the base64 payload is JSON. Built on
-- Blizzard's C_EncodingUtil (available since 11.1); no external libraries.
local SHARE_TAG = "VUIP"
local SHARE_VERSION = 1

local function CanEncode()
    return C_EncodingUtil and C_EncodingUtil.SerializeJSON and C_EncodingUtil.EncodeBase64
        and C_EncodingUtil.DeserializeJSON and C_EncodingUtil.DecodeBase64
end

local function EncodePayload(payload)
    if not CanEncode() then return nil, "noapi" end
    local okJ, json = pcall(C_EncodingUtil.SerializeJSON, payload)
    if not okJ or type(json) ~= "string" then return nil, "serialize" end
    local okB, b64 = pcall(C_EncodingUtil.EncodeBase64, json)
    if not okB or type(b64) ~= "string" then return nil, "encode" end
    return string.format("%s:%d:%s", SHARE_TAG, SHARE_VERSION, b64)
end

local function DecodePayload(str)
    if type(str) ~= "string" then return nil, "format" end
    str = str:gsub("%s+", "")  -- tolerate wrapped/pasted whitespace
    local b64 = str:match("^" .. SHARE_TAG .. ":%d+:(.+)$")
    if not b64 or b64 == "" then return nil, "format" end
    if not CanEncode() then return nil, "noapi" end
    local okB, json = pcall(C_EncodingUtil.DecodeBase64, b64)
    if not okB or type(json) ~= "string" then return nil, "decode" end
    local okJ, tbl = pcall(C_EncodingUtil.DeserializeJSON, json)
    if not okJ or type(tbl) ~= "table" then return nil, "parse" end
    return tbl
end

-- ============================================================
-- Queries
-- ============================================================
local function Trim(s)
    return s and s:match("^%s*(.-)%s*$") or ""
end

function Profiles:Exists(name)
    return VivisnaiUIAccountDB.profiles[name] ~= nil
end

function Profiles:GetActiveName()
    return VivisnaiUI._activeProfileName
end

-- All profile names, Global first then the rest alphabetically.
function Profiles:GetNames()
    local names = {}
    for name in pairs(VivisnaiUIAccountDB.profiles) do
        if name ~= Config.GLOBAL_PROFILE then
            names[#names + 1] = name
        end
    end
    table.sort(names)
    table.insert(names, 1, Config.GLOBAL_PROFILE)
    return names
end

-- ============================================================
-- Management (return true, or false + reason token)
-- ============================================================
function Profiles:Create(name)
    name = Trim(name)
    if name == "" then return false, "empty" end
    if self:Exists(name) then return false, "exists" end
    local p = {}
    Config.DeepMerge(p, Config.registeredDefaults)
    VivisnaiUIAccountDB.profiles[name] = p
    return true
end

function Profiles:Copy(from, newName)
    newName = Trim(newName)
    if newName == "" then return false, "empty" end
    if not self:Exists(from) then return false, "missing" end
    if self:Exists(newName) then return false, "exists" end
    local p = Config.DeepCopy(VivisnaiUIAccountDB.profiles[from])
    Config.DeepMerge(p, Config.registeredDefaults)
    VivisnaiUIAccountDB.profiles[newName] = p
    return true
end

function Profiles:Delete(name)
    if name == Config.GLOBAL_PROFILE then return false, "reserved" end
    if not self:Exists(name) then return false, "missing" end
    VivisnaiUIAccountDB.profiles[name] = nil
    -- Drop this character's spec assignments that pointed at it.
    for specID, pname in pairs(VivisnaiUIDB.specProfiles) do
        if pname == name then VivisnaiUIDB.specProfiles[specID] = nil end
    end
    -- If it was active, fall back to the spec's profile (or Global).
    if VivisnaiUI._activeProfileName == name then
        self:ApplyForCurrentSpec()
    end
    return true
end

function Profiles:Rename(old, new)
    if old == Config.GLOBAL_PROFILE then return false, "reserved" end
    new = Trim(new)
    if new == "" then return false, "empty" end
    if not self:Exists(old) then return false, "missing" end
    if self:Exists(new) then return false, "exists" end
    -- Move the same table so the active-profile reference stays valid.
    VivisnaiUIAccountDB.profiles[new] = VivisnaiUIAccountDB.profiles[old]
    VivisnaiUIAccountDB.profiles[old] = nil
    for specID, pname in pairs(VivisnaiUIDB.specProfiles) do
        if pname == old then VivisnaiUIDB.specProfiles[specID] = new end
    end
    if VivisnaiUI._activeProfileName == old then
        VivisnaiUI._activeProfileName = new
    end
    return true
end

-- ============================================================
-- Import / export
-- ============================================================
-- A name not yet taken: `base`, else `base (2)`, `base (3)`, ...
function Profiles:UniqueName(base)
    if not self:Exists(base) then return base end
    local i = 2
    while self:Exists(base .. " (" .. i .. ")") do i = i + 1 end
    return base .. " (" .. i .. ")"
end

-- Serialize a profile to a portable string. Defaults to the active profile.
-- Returns string, or nil + reason token.
function Profiles:Export(name)
    name = name or self:GetActiveName()
    if not name or not self:Exists(name) then return nil, "missing" end
    return EncodePayload({
        v       = SHARE_VERSION,
        name    = name,
        profile = Config.DeepCopy(VivisnaiUIAccountDB.profiles[name]),
    })
end

-- Create a new profile from a portable string. Never overwrites: the imported
-- profile is stored under its embedded name, suffixed if that name is taken (or
-- if it collides with the reserved Global). Returns the final name, or nil +
-- reason token. Does not switch to it.
function Profiles:Import(str)
    local payload, err = DecodePayload(str)
    if not payload then return nil, err end
    if type(payload.profile) ~= "table" then return nil, "parse" end

    local base = (type(payload.name) == "string") and Trim(payload.name) or ""
    if base == "" or base == Config.GLOBAL_PROFILE then base = "Imported" end
    local name = self:UniqueName(base)

    local p = Config.DeepCopy(payload.profile)
    Config.DeepMerge(p, Config.registeredDefaults)  -- backfill any missing structure
    VivisnaiUIAccountDB.profiles[name] = p
    return name
end

-- ============================================================
-- Spec assignment
-- ============================================================
function Profiles:CurrentSpecID()
    local idx = GetSpecialization and GetSpecialization()
    if not idx then return nil end
    return (GetSpecializationInfo(idx))
end

function Profiles:GetSpecProfile(specID)
    return VivisnaiUIDB.specProfiles[specID]
end

function Profiles:SetSpecProfile(specID, name)
    if not specID then return end
    if name == nil or name == "" then
        VivisnaiUIDB.specProfiles[specID] = nil
    else
        VivisnaiUIDB.specProfiles[specID] = name
    end
end

-- Profile name to use for the current spec (assigned one, or Global as fallback).
function Profiles:ResolveForCurrentSpec()
    local specID = self:CurrentSpecID()
    local name = specID and VivisnaiUIDB.specProfiles[specID] or nil
    if not name or not self:Exists(name) then
        name = Config.GLOBAL_PROFILE
    end
    return name
end

-- ============================================================
-- Switching
-- ============================================================
-- Activate a profile and notify modules. Deferred while in combat (rebuilding
-- protected frames is forbidden); applied on PLAYER_REGEN_ENABLED.
function Profiles:SwitchTo(name)
    if not self:Exists(name) then name = Config.GLOBAL_PROFILE end
    if name == VivisnaiUI._activeProfileName then return end

    if InCombatLockdown() then
        self._pending = name
        return
    end
    self._pending = nil

    Config:ActivateProfile(name)
    VivisnaiUI:ApplyCoreProfileSettings()
    VivisnaiUI:FireReload()
end

-- Resolve the current spec's profile and switch to it.
function Profiles:ApplyForCurrentSpec()
    self:SwitchTo(self:ResolveForCurrentSpec())
end

-- Apply a switch that was deferred because of combat.
function Profiles:ApplyPending()
    if self._pending then
        self:SwitchTo(self._pending)
    end
end
