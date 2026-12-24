---@class marauth.recognition
marauth.recognition = marauth.recognition or {}
marauth.recognition.known = marauth.recognition.known or {}

--- Returns whether the target's face or apparent identity prevents ordinary recognition.
---@param target Player Target player.
---@param viewer Player Viewing player.
---@return boolean
function marauth.recognition:IsConcealed(target, viewer)
    local override = hook.Run("IsPlayerIdentityConcealed", target, viewer)
    if ( override != nil ) then return override == true end
    if ( target:GetApparentName(viewer) ) then return true end

    return target:GetSyncVar("identityConcealed", false) == true
end

--- Returns the key an introduction to this player is stored under, and the name it reveals. Both come from the character unless the `GetPlayerRecognitionIdentity(target)` hook returns its own `key, name`, which keeps a second identity of the same character apart from the first. A custom key must not be a plain number.
---@realm shared
---@param target Player Player with a character loaded.
---@return string key
---@return string name
function marauth.recognition:GetIdentity(target)
    local key, name = hook.Run("GetPlayerRecognitionIdentity", target)
    if ( isstring(key) and isstring(name) ) then return key, name end

    return tostring(target:GetCharacter():GetID()), target:GetName()
end

--- Tests directional character recognition without sharing anyone else's recognition map.
---@param viewer Player Viewing player.
---@param target Player Target player.
---@return boolean
function marauth.recognition:Knows(viewer, target)
    local character = IsValid(viewer) and viewer:GetCharacter()
    local other = IsValid(target) and target:GetCharacter()
    if ( !istable(character) or !istable(other) ) then return false end
    if ( viewer == target ) then return true end
    if ( character:GetID() <= 0 or other:GetID() <= 0 ) then return false end

    local known = SERVER and character:GetStoredSyncVar("recognition", {}) or (self.characterID == character:GetID() and self.known or {})

    local key = self:GetIdentity(target)

    return known[key] == true or known[tonumber(key)] == true
end

--- Returns the placeholder name for someone the viewer does not know. A server returns the phrase reference, so the client that shows it resolves it in its own language; a client returns the text in its language.
---@realm shared
---@param key string Phrase key of the placeholder.
---@return string name
local function unknownName(key)
    if ( SERVER ) then return "@" .. key end

    return marauth.language:Get(key)
end

--- Supplies a name only after apparent identities and external concealment have been resolved.
function ADDON:GetPlayerDisplayName(target, viewer, context)
    if ( !IsValid(viewer) or viewer == target or !istable(target:GetCharacter()) ) then return end

    local apparent = target:GetApparentName(viewer)
    if ( apparent ) then return apparent end

    if ( marauth.recognition:IsConcealed(target, viewer) or !marauth.recognition:Knows(viewer, target) ) then
        if ( context == "action" ) then return unknownName("recognition.name.someone") end
        if ( context == "world" ) then return unknownName("recognition.name.unrecognized") end

        return unknownName("recognition.name.somebody")
    end
end

if ( CLIENT ) then
    net.Receive("marauth.recognition.snapshot", function()
        local characterID = net.ReadUInt(32)
        local bCompressed = net.ReadBool()
        local known = net.ReadData(net.ReadUInt(16))

        if ( bCompressed ) then
            known = util.Decompress(known)
        end

        known = sfs.decode(known)

        if ( !isnumber(characterID) or !istable(known) ) then return end

        marauth.recognition.characterID = characterID
        marauth.recognition.known = known
    end)
end
