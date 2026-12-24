--- Records loot containers searched or emptied by someone in noclip, or within ten minutes of leaving it, with the container's record id, its name and where it stands, so staff using noclip to farm loot show up in the item logs.
---
--- Noclip is sampled once a second as well as caught on the toggle, because staff leave it through more doors than the noclip key: going off duty, dying, a ragdoll, or any script that sets the move type. The trail is keyed by account and outlives a disconnect, so rejoining does not wipe it.
---@realm server

local logs = marauth.admin.logs

local GRACE_SECONDS = 600
local SAMPLE_INTERVAL = 1
local LOOT_WINDOW = 30
local SAMPLE_TIMER = "marauth.admin.logs.noclip"

-- When each account was last seen in noclip, by SteamID64, in `CurTime`. Entries past the grace window are dropped by the sampler.
logs.noclipSeenAt = logs.noclipSeenAt or {}

--- Notes everyone in noclip right now and forgets anyone whose last noclip is past the grace window.
---@realm server
function logs:SampleNoclip()
    local now = CurTime()

    for _, client in player.Iterator() do
        if ( client:GetMoveType() == MOVETYPE_NOCLIP and self:IsHuman(client) ) then
            self.noclipSeenAt[client:SteamID64()] = now
        end
    end

    for steamID64, seenAt in pairs(self.noclipSeenAt) do
        if ( now - seenAt > GRACE_SECONDS ) then
            self.noclipSeenAt[steamID64] = nil
        end
    end
end

--- Where a player stands with noclip: in it now, or left it within the grace window.
---@realm server
---@param client Player
---@return boolean|nil bNoclip True while noclipped, false after leaving it recently, nil when neither applies.
---@return number seconds Seconds since they left noclip, 0 while still in it.
function logs:GetNoclipState(client)
    if ( client:GetMoveType() == MOVETYPE_NOCLIP ) then return true, 0 end

    local seenAt = self.noclipSeenAt[client:SteamID64()]
    if ( !isnumber(seenAt) ) then return nil, 0 end

    local seconds = CurTime() - seenAt
    if ( seconds < 0 or seconds > GRACE_SECONDS ) then return nil, 0 end

    return false, seconds
end

--- The live entity standing for a loot container's storage record, found through the record's binding key.
---@realm server
---@param record table
---@return Entity|nil entity
local function lootableEntity(record)
    local key = record:GetData().bindingKey
    if ( !isstring(key) or !istable(marauth.lootable) or !istable(marauth.lootable.instances) ) then return nil end

    local instance = marauth.lootable.instances[key]
    if ( !istable(instance) or !IsValid(instance.entity) ) then return nil end

    return instance.entity
end

--- The name players see on a loot container, from its type, falling back to the record's title.
---@realm server
---@param record table
---@param entity Entity|nil
---@return string name
local function lootableName(record, entity)
    if ( IsValid(entity) and isstring(MARAUTH_LOOTABLE_NW_NAME) ) then
        local name = entity:GetNW2String(MARAUTH_LOOTABLE_NW_NAME, "")
        if ( name != "" ) then return name end
    end

    local lootType = record:GetData().lootType
    local typeDef = isstring(lootType) and istable(marauth.lootable) and marauth.lootable:GetType(lootType) or nil
    if ( istable(typeDef) and isstring(typeDef.name) ) then return typeDef.name end

    return isfunction(record.GetTitle) and tostring(record:GetTitle() or "") or ""
end

--- Opens the record for one player at one loot container, while noclipped or after leaving noclip.
---@realm server
---@param client Player
---@param record table
---@param bNoclip boolean
---@param seconds number Seconds since leaving noclip.
---@return table payload
function logs:OpenNoclipLootRecord(client, record, bNoclip, seconds)
    local entity = lootableEntity(record)
    local position = IsValid(entity) and entity:GetPos() or client:GetPos()

    local payload = self:Snapshot(client)
    payload.lootableID = record:GetID()
    payload.containerName = lootableName(record, entity)
    payload.lootableClass = IsValid(entity) and entity:GetClass() or nil
    payload.x = math.Round(position.x)
    payload.y = math.Round(position.y)
    payload.z = math.Round(position.z)
    payload.position = payload.x .. ", " .. payload.y .. ", " .. payload.z
    payload.bNoclip = bNoclip
    payload.bAtPlayer = !IsValid(entity) or nil

    if ( !bNoclip ) then
        payload.secondsSinceOffNoclip = math.floor(seconds)
        payload.minutesSinceOffNoclip = math.floor(seconds / 6 + 0.5) / 10
    end

    payload.items = {}
    payload.count = 0

    return payload
end

--- The running record for a player at a loot container, or nil when they are neither noclipped nor recently out of it.
---@realm server
---@param client Player
---@param record table
---@return table|nil payload
function logs:NoclipLootRecord(client, record)
    if ( !self:IsHuman(client) or !istable(record) or record:GetType() != "lootable" ) then return nil end

    local bNoclip, seconds = self:GetNoclipState(client)
    if ( bNoclip == nil ) then return nil end

    local key = client:SteamID64() .. ":" .. record:GetID() .. ":" .. ( bNoclip and "noclip" or "recent" )

    return self:Coalesce("noclip_container_looted", key, LOOT_WINDOW, function()
        return logs:OpenNoclipLootRecord(client, record, bNoclip, seconds)
    end)
end

--- Counts a row taken out of a loot container by someone noclipped or recently out of noclip. Rows put into a container are not looting and are left to the ordinary transfer record.
---@realm server
---@param client Player
---@param record table
---@param definition table
---@param direction string
function logs:OnNoclipLootTaken(client, record, definition, direction)
    if ( direction != "toBackpack" or !istable(definition) ) then return end

    local payload = self:NoclipLootRecord(client, record)
    if ( !payload ) then return end

    local name = tostring(definition.name or definition.id)
    payload.items[name] = ( payload.items[name] or 0 ) + 1
    payload.count = payload.count + 1
end

hook.Add("PlayerNoClip", "marauth.admin.logs.trackNoclip", function(client, bEntering)
    if ( bEntering == true or !IsValid(client) ) then return end
    if ( client:GetMoveType() != MOVETYPE_NOCLIP ) then return end

    logs.noclipSeenAt[client:SteamID64()] = CurTime()
end)

timer.Create(SAMPLE_TIMER, SAMPLE_INTERVAL, 0, function()
    logs:SampleNoclip()
end)

logs:Listen("OnLootableSearched", "items.noclip.searched", function(client, entity, record)
    logs:NoclipLootRecord(client, record)
end)

logs:Listen("OnStorageItemTransferred", "items.noclip.taken", function(client, record, definition, rowID, direction)
    logs:OnNoclipLootTaken(client, record, definition, direction)
end)
