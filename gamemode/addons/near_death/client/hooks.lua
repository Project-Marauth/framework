local ADDON = ADDON

marauth.nearDeath = marauth.nearDeath or {}

local BREATH_PERIOD = 2
local BREATH_EXPANSION = 0.1
local CHEST_BONES = {
    "ValveBiped.Bip01_Spine2",
    "ValveBiped.Bip01_Spine1",
}

if ( marauth.nearDeath.ResetChestBreathing ) then marauth.nearDeath:ResetChestBreathing() end
marauth.nearDeath.breathingBodies = {}

--- Restores the body's original chest proportions when breathing ends.
---@realm client
---@param body Entity
function marauth.nearDeath:StopChestBreathing(body)
    local entry = self.breathingBodies[body]
    if ( !entry ) then return end

    if ( IsValid(body) and body:GetModel() == entry.model ) then
        body:ManipulateBoneScale(entry.bone, entry.scale)
    end

    self.breathingBodies[body] = nil
end

--- Restores all chest scales before cleanup, shutdown, or a code reload.
---@realm client
function marauth.nearDeath:ResetChestBreathing()
    for body in pairs(self.breathingBodies or {}) do self:StopChestBreathing(body) end
    self.nextBreathingScan = nil
end

--- Finds newly downed bodies and preserves their existing chest bone scale.
---@realm client
function marauth.nearDeath:FindBreathingBodies()
    for _, client in player.Iterator() do
        if ( !client:Alive() or !self:IsDown(client) ) then continue end

        local body = self:GetBody(client)
        if ( !IsValid(body) or self.breathingBodies[body] ) then continue end

        for _, name in ipairs(CHEST_BONES) do
            local bone = body:LookupBone(name)
            if ( bone == nil ) then continue end

            local scale = body:GetManipulateBoneScale(bone)
            self.breathingBodies[body] = {
                client = client,
                model = body:GetModel(),
                bone = bone,
                scale = Vector(scale.x, scale.y, scale.z),
                started = CurTime(),
            }
            break
        end
    end
end

--- Smoothly expands the chest from its original scale to 110 percent and back once every two seconds.
---@realm client
function marauth.nearDeath:UpdateChestBreathing()
    local now = CurTime()
    if ( now >= ( self.nextBreathingScan or 0 ) ) then
        self:FindBreathingBodies()
        self.nextBreathingScan = now + 0.25
    end

    for body, entry in pairs(self.breathingBodies) do
        local client = entry.client
        if ( !IsValid(body) or !IsValid(client) or !client:Alive() or !self:IsDown(client)
            or self:GetBody(client) != body or body:GetModel() != entry.model ) then
            self:StopChestBreathing(body)
            continue
        end

        local phase = ( now - entry.started ) * math.pi * 2 / BREATH_PERIOD
        local expansion = 1 + ( 1 - math.cos(phase) ) * 0.5 * BREATH_EXPANSION
        body:ManipulateBoneScale(entry.bone, entry.scale * expansion)
    end
end

--- Animates breathing on downed bodies without sending bone updates over the network.
---@realm client
function ADDON:Think()
    marauth.nearDeath:UpdateChestBreathing()
end

--- Restores original chest proportions before map cleanup.
---@realm client
function ADDON:PreCleanupMap()
    marauth.nearDeath:ResetChestBreathing()
end

--- Releases client bone changes when the session ends.
---@realm client
function ADDON:ShutDown()
    marauth.nearDeath:ResetChestBreathing()
end

-- Engine HUD elements hidden while down or dead. Mirrors the director addon's cutscene list: anything drawn by the engine that would sit on top of the overlay.
local HIDDEN_ELEMENTS = {
    ["CHudHistoryResource"] = true,
    ["CHudHealth"] = true,
    ["CHudBattery"] = true,
    ["CHudAmmo"] = true,
    ["CHudSecondaryAmmo"] = true,
    ["CHudCrosshair"] = true,
    ["CHudChat"] = true,
    ["CHudWeaponSelection"] = true,
    ["CHudSquadStatus"] = true,
    ["CHudPoisonDamageIndicator"] = true,
    ["CHudDamageIndicator"] = true,
    ["CHudVoiceStatus"] = true,
}

local activeFrame, bActiveCached = -1, false

--- True while the medical or unconscious overlay owns the local player's screen. Answered once per frame, since the HUD, crosshair and weapon selection gates all ask several times a frame and each answer costs a few synced reads.
---@realm client
---@return boolean bActive
local function isActive()
    local frame = FrameNumber()
    if ( frame != activeFrame ) then
        activeFrame = frame
        bActiveCached = marauth.nearDeath:GetState(marauth.client) != MARAUTH_NEARDEATH_STATE_NONE or marauth.nearDeath:IsUnconscious(marauth.client)
    end

    return bActiveCached
end

--- Follows the body's eye orientation while unconscious, preserving mouse-look for medical casualties.
---@realm client
---@param client Player
---@param body Entity
---@param angles Angle
---@return Angle|nil
function ADDON:GetPlayerRagdollViewAngles(client, body, angles)
    if ( !marauth.nearDeath:IsUnconscious(client) ) then return end

    return marauth.ragdoll:GetBodyEyeAngles(body, angles)
end

--- Hides the engine HUD while the overlay is up. Returns nothing for elements it does not care about, so other addons' opinions survive. The element name is checked first: the engine asks about some sixty elements a frame and the overlay state costs several synced reads.
---@realm client
---@param name string Engine HUD element name.
---@return boolean|nil bDraw
function ADDON:HUDShouldDraw(name)
    if ( !HIDDEN_ELEMENTS[name] ) then return end
    if ( !isActive() ) then return end

    return false
end

--- Hides the framework's crosshair while the overlay is up.
---@realm client
---@return boolean|nil bDraw
function ADDON:ShouldDrawCrosshair()
    if ( !isActive() ) then return end

    return false
end

--- Hides the weapon-select column while the overlay is up.
---@realm client
---@return boolean|nil bDraw
function ADDON:ShouldDrawWeaponSelect()
    if ( !isActive() ) then return end

    return false
end

--- Suppresses the framework HUD (the use prompt and its trace) while the overlay is up.
---@realm client
---@return boolean|nil bDraw
function ADDON:ShouldDrawMarauthHUD()
    if ( !isActive() ) then return end

    return false
end
