local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI.Config = {}
local Config = VivisnaiUI.Config

-- Reserved, undeletable default profile.
Config.GLOBAL_PROFILE = "Global"

-- Core defaults. Module/subaddon defaults are contributed at runtime through
-- RegisterDefaults (e.g. the Action Bars subaddon adds its own sections).
Config.defaults = {
    theme = {
        useClassColor = true,
    },
    editMode = {
        gridSize = 10,
        snap     = true,
    },
}

-- Accumulated defaults from core + every module. Applied to any profile that
-- becomes active so a freshly created or switched-to profile always has the
-- full config structure, even for modules that loaded earlier.
Config.registeredDefaults = {}

local function DeepMerge(target, other)
    for otherKey, otherValue in pairs(other) do
        if target[otherKey] == nil then
            if type(otherValue) == "table" then
                target[otherKey] = {}
                DeepMerge(target[otherKey], otherValue)
            else
                target[otherKey] = otherValue
            end
        elseif type(target[otherKey]) == "table" and type(otherValue) == "table" then
            DeepMerge(target[otherKey], otherValue)
        end
    end
end
Config.DeepMerge = DeepMerge

local function DeepCopy(src)
    if type(src) ~= "table" then return src end
    local copy = {}
    for k, v in pairs(src) do
        copy[k] = DeepCopy(v)
    end
    return copy
end
Config.DeepCopy = DeepCopy

-- Pre-profiles config lived flat in VivisnaiUIDB. On first run after the profile
-- system is added, move those sections into the Global profile so existing
-- setups are preserved, then clear them so the migration only happens once.
local LEGACY_SECTIONS = { "theme", "modules", "actionBars" }
local function MigrateLegacy(into)
    for _, section in ipairs(LEGACY_SECTIONS) do
        if VivisnaiUIDB[section] ~= nil then
            into[section] = VivisnaiUIDB[section]
            VivisnaiUIDB[section] = nil
        end
    end
end

function Config:InitDB()
    -- Account-wide store: holds the shared profiles.
    VivisnaiUIAccountDB = VivisnaiUIAccountDB or {}
    VivisnaiUIAccountDB.profiles = VivisnaiUIAccountDB.profiles or {}

    -- Per-character store: holds the spec -> profile assignment (a spec belongs
    -- to a character, so this mapping is inherently per-character).
    VivisnaiUIDB = VivisnaiUIDB or {}
    VivisnaiUIDB.specProfiles = VivisnaiUIDB.specProfiles or {}

    local profiles = VivisnaiUIAccountDB.profiles

    -- Ensure the reserved Global profile exists, seeding it from any legacy flat
    -- config the first time around.
    if not profiles[self.GLOBAL_PROFILE] then
        profiles[self.GLOBAL_PROFILE] = {}
        MigrateLegacy(profiles[self.GLOBAL_PROFILE])
    end

    -- Seed the accumulator with the core defaults.
    DeepMerge(self.registeredDefaults, self.defaults)

    -- Activate Global tentatively. The player's spec isn't known at ADDON_LOADED;
    -- Main resolves and switches to the real profile at PLAYER_LOGIN.
    self:ActivateProfile(self.GLOBAL_PROFILE)
end

-- Make a profile the active config target. Ensures it exists and has the full
-- default structure merged in. Does not fire profile-changed callbacks; callers
-- (Profiles:SwitchTo) decide when to notify modules.
function Config:ActivateProfile(name)
    local profiles = VivisnaiUIAccountDB.profiles
    profiles[name] = profiles[name] or {}
    DeepMerge(profiles[name], self.registeredDefaults)
    VivisnaiUI._activeProfile = profiles[name]
    VivisnaiUI._activeProfileName = name
end

-- Merge additional defaults (from subaddons/modules that load after InitDB) into
-- the accumulator and the live active profile.
function Config:RegisterDefaults(extra)
    DeepMerge(self.registeredDefaults, extra)
    if VivisnaiUI._activeProfile then
        DeepMerge(VivisnaiUI._activeProfile, extra)
    end
end

-- Active profile config accessor. Code reads/writes config through this rather
-- than VivisnaiUIDB directly, because the active table changes on profile switch.
function VivisnaiUI:GetProfile()
    return self._activeProfile
end

-- ============================================================
-- Full reset (/vui reset)
-- ============================================================
-- Throw away BOTH saved-variable stores and reload, so the next load rebuilds
-- everything from the registered defaults. Irreversible -- callers must confirm
-- first (see VivisnaiUI:PromptResetAll).
--
-- Empty tables rather than nil: InitDB tolerates either (`X = X or {}`), but an
-- empty table doesn't depend on how the client serialises an absent global.
--
-- The RELOAD is the point, not a convenience. A live profile refresh can't undo
-- everything a session has already done: the Blizzard frames were reparented into
-- a hidden holder one-way, `hideBlizzard` is documented as reload-only, and the
-- action bars' button/bar COUNT is built at load. Reloading is the only way to
-- honestly guarantee "the defaults are what you're now looking at".
--
-- Modules still hold a reference to the old active profile table, now orphaned.
-- That's deliberate: it stays fully populated, so anything that reads config in
-- the frames before the reload lands (OnUpdate pollers, etc.) keeps working
-- instead of erroring on a nil, and any write goes to a table nobody saves.
function Config:ResetAll()
    VivisnaiUIAccountDB = {}
    VivisnaiUIDB = {}
    ReloadUI()
end
