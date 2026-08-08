local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

-- Shared media (textures) that any module/subaddon can reference, so assets like
-- the role icons live in one place (the core Assets folder) instead of being
-- duplicated per subaddon.
local BASE = "Interface\\AddOns\\VivisnaiUI\\Assets\\"

VivisnaiUI.Media = VivisnaiUI.Media or {}
local Media = VivisnaiUI.Media

-- Role icons, keyed by the token UnitGroupRolesAssigned returns.
-- Files live in VivisnaiUI\Assets\Icons\Roles\ (Tank/Healer/DPS, .tga 64x64).
Media.RoleIcons = {
    TANK    = BASE .. "Icons\\Roles\\Tank",
    HEALER  = BASE .. "Icons\\Roles\\Healer",
    DAMAGER = BASE .. "Icons\\Roles\\DPS",
}

-- Texture path for a role token ("TANK"/"HEALER"/"DAMAGER"), or nil for NONE/nil.
--
-- 12.1: UnitGroupRolesAssigned returns a SECRET token whenever the unit's identity
-- is secret. A secret can be neither truth-tested nor used as a table key, so both
-- halves of the old `role and self.RoleIcons[role]` would raise. type() only
-- reflects the slot (never observes the value), so it separates a plain nil from an
-- unreadable token; issecretvalue then rejects what's left. There is no secret-aware
-- "role -> texture" sink, so an unreadable role simply shows no icon.
function Media:GetRoleIcon(role)
    if type(role) ~= "string" then return nil end
    if issecretvalue and issecretvalue(role) then return nil end
    return self.RoleIcons[role]
end

-- ============================================================
-- Status icons (ready check / dead / disconnected) -- Blizzard built-ins, reused
-- by the unit & group frames so the look is consistent. Globals are read with a
-- literal fallback in case a constant is missing on some client.
-- ============================================================
Media.ReadyCheckTextures = {
    ready    = READY_CHECK_READY_TEXTURE     or "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = READY_CHECK_NOT_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-NotReady",
    waiting  = READY_CHECK_WAITING_TEXTURE   or "Interface\\RaidFrame\\ReadyCheck-Waiting",
}

-- Texture for a ready-check status string ("ready"/"notready"/"waiting"), or nil.
function Media:GetReadyCheckTexture(status)
    return status and self.ReadyCheckTextures[status] or nil
end

Media.DeadIcon       = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
Media.DisconnectIcon = "Interface\\CharacterFrame\\Disconnect-Icon"

-- ============================================================
-- Group leader crown
-- ============================================================
-- Retail draws the leader crown from an atlas; the standalone texture is the
-- pre-atlas file, still shipped. Applied through this helper (rather than
-- exposing a path) because the two need different setters -- SetAtlas brings its
-- own coords, SetTexture needs them reset in case the texture was used before.
Media.LeaderAtlas   = "UI-HUD-UnitFrame-Player-Group-LeaderIcon"
Media.LeaderTexture = "Interface\\GroupFrame\\UI-Group-LeaderIcon"

function Media:ApplyLeaderIcon(texture)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(self.LeaderAtlas) then
        texture:SetAtlas(self.LeaderAtlas)
        return
    end
    texture:SetTexture(self.LeaderTexture)
    texture:SetTexCoord(0, 1, 0, 1)
end
