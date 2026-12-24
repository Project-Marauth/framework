--- Shared reads: how tired a rest level is, and whether a player is blacked out.
---@realm shared

local EXHAUSTION = marauth.exhaustion

--- Maps a rest level onto how tired it reads, from 0 (not at all) to 1 (about to drop). Zero above the top of the "Tired" tier, then a straight line from the floor down to the point a character passes out.
---@realm shared
---@param level number
---@return number fatigue
function EXHAUSTION:GetFatigueForLevel(level)
    if ( level > MARAUTH_EXHAUSTION_TIRED_LEVEL ) then return 0 end

    local depth = ( MARAUTH_EXHAUSTION_TIRED_LEVEL - level ) / ( MARAUTH_EXHAUSTION_TIRED_LEVEL - MARAUTH_EXHAUSTION_THRESHOLD )

    return Lerp(math.Clamp(depth, 0, 1), MARAUTH_EXHAUSTION_FATIGUE_FLOOR, 1)
end

--- Returns how tired a player's character is. Needs are private, so on a client this only answers for the local player. Factions with `bIgnoreNeeds` are never tired.
---@realm shared
---@param client Player
---@return number fatigue
function EXHAUSTION:GetFatigue(client)
    local character = client:GetCharacter()
    if ( !istable(character) or marauth.needs:IsIgnored(character) ) then return 0 end

    return self:GetFatigueForLevel(marauth.needs:GetLevel(character, MARAUTH_NEED_ENERGY))
end

--- Whether a player is lying unconscious from exhaustion rather than from anything else.
---@realm shared
---@param client Player
---@return boolean
function EXHAUSTION:IsBlackedOut(client)
    return client:GetSyncVar("ragdoll.reason", "") == MARAUTH_EXHAUSTION_RAGDOLL_REASON
end
