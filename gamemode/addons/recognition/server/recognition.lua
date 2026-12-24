--- Sends the recognition map only to the character's current owner.
---@param client Player Owner.
---@param character table Character.
function marauth.recognition:Sync(client, character)
    if ( !IsValid(client) or client:GetCharacter() != character ) then return end

    local packed = sfs.encode(character:GetStoredSyncVar("recognition", {}))
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.recognition.snapshot")
        net.WriteUInt(character:GetID(), 32)
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end

--- Persists a one-way introduction and refreshes the recipient's owner-only snapshot, then fires `OnPlayerIntroduced(client, target)`.
---@param client Player Introducing player.
---@param target Player Recipient.
function marauth.recognition:Introduce(client, target, token)
    if ( self:IsConcealed(client, target) or self:Knows(target, client) ) then return end

    local character = target:GetCharacter()
    local known = table.Copy(character:GetStoredSyncVar("recognition", {}))
    local key = self:GetIdentity(client)
    known[key] = true
    character:SetStoredSyncVar("recognition", known, marauth.sync.enums.TYPE.RECIPIENTS, target)
    marauth.character:Save(character)
    self:Sync(target, character)
    hook.Run("OnPlayerIntroduced", client, target)
    marauth.entityMenu:Result(client, "@recognition.result.title", marauth.language:Pack("recognition.result.introduced", target:GetDisplayName(client)), token)

    if ( marauth.notifications ) then
        marauth.notifications:Send(target, marauth.language:Pack("recognition.notice.introduced", client:GetDisplayName(target)), MARAUTH_TYPE_NOTICE, 5)
    end
end

--- Rewrites the recognition map with string keys in place. `util.JSONToTable` turns numeric-looking keys back into numbers when a character row is decoded, so a map saved as `{ ["12"] = true }` comes back as `{ [12] = true }` and every `tostring(charID)` lookup misses after a reconnect.
---@param character table Character.
function marauth.recognition:Normalize(character)
    local known = character:GetStoredSyncVar("recognition", nil)
    if ( !istable(known) ) then return end

    local normalized = {}

    for key, value in pairs(known) do
        if ( value == true and (isstring(key) or isnumber(key)) ) then
            normalized[tostring(key)] = true
        end
    end

    character.data.recognition = normalized
end

--- Restores private recognition when a character loads.
function ADDON:OnCharacterLoaded(client, character)
    marauth.recognition:Normalize(character)
    marauth.recognition:Sync(client, character)
end

--- Repairs private snapshots for characters already online during reload.
function ADDON:OnReloaded()
    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( istable(character) ) then
            marauth.recognition:Normalize(character)
            marauth.recognition:Sync(client, character)
        end
    end
end
