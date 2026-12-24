--- Server half of the Entities tab's lootables category. Lootable types are registered server-side only, so the client asks for a slim catalogue (spawn class, name and model per tile, never drops or gates) when the category first opens. Each tile is a server-only scripted entity stub whose `SpawnFunction` places a real `marauth_base_lootable`, so a click goes through `gm_spawnsent` and keeps its privilege gate, limits, undo, cleanup and spawn logging.
---@realm server

local SPAWN_CLASS_PREFIX = "marauth_lootable_"

-- Model a lootable type with no `models` list is placed with, the same crate `marauth_base_lootable` falls back to.
local FALLBACK_MODEL = "models/props_junk/wood_crate002a.mdl"

--- Returns the stub class a tile spawns through: the type id made class-safe, then the model index.
---@realm server
---@param typeID string Registered lootable type id.
---@param modelIndex number Index into the type's `models`, or 0 for the fallback model.
---@return string spawnClass
local function getSpawnClass(typeID, modelIndex)
    local safeID = string.gsub(string.lower(typeID), "[^%w_]", "_")

    return SPAWN_CLASS_PREFIX .. safeID .. "_" .. modelIndex
end

--- Returns the world model a tile places: the type's model at `modelIndex`, or the fallback model for index 0 on a type without models.
---@realm server
---@param typeDef table Lootable type definition.
---@param modelIndex number Index into the type's `models`, or 0 for the fallback model.
---@return string|nil model
local function getTypeModel(typeDef, modelIndex)
    local models = istable(typeDef.models) and typeDef.models or {}

    if ( modelIndex == 0 ) then
        return #models == 0 and FALLBACK_MODEL or nil
    end

    local model = models[modelIndex]
    if ( !isstring(model) or model == "" ) then return nil end

    return model
end

--- Places a lootable container of a registered type where the spawn trace hit, turned to face the player and sat flush on the surface. The type is set explicitly, so the container does not depend on its model resolving back to the type.
---@realm server
---@param client Player Player spawning it.
---@param typeID string Registered lootable type id.
---@param modelIndex number Index into the type's `models`, or 0 for the fallback model.
---@param trace table Spawn trace from the spawnmenu.
---@return Entity|nil entity The placed container, or nil when the type or model no longer exists.
function marauth.spawnmenu:SpawnLootable(client, typeID, modelIndex, trace)
    if ( !marauth.lootable or !istable(trace) or !trace.Hit ) then return nil end

    local typeDef = marauth.lootable:GetType(typeID)
    if ( !istable(typeDef) ) then return nil end

    local model = getTypeModel(typeDef, modelIndex)
    if ( !model ) then return nil end

    local entity = ents.Create("marauth_base_lootable")
    if ( !IsValid(entity) ) then return nil end

    entity:SetModel(model)
    entity.lootType = typeDef.id
    entity:SetPos(trace.HitPos)
    entity:SetAngles(Angle(0, client:EyeAngles().yaw + 180, 0))
    entity:Spawn()
    entity:Activate()

    local flushPoint = entity:NearestPoint(trace.HitPos - trace.HitNormal * 512)
    entity:SetPos(trace.HitPos + entity:GetPos() - flushPoint)

    return entity
end

--- Registers, or refreshes, the server-only scripted entity stub one tile spawns through. The stub only carries the type id and model index; everything else is read from the type when it is spawned.
---@realm server
---@param typeID string Registered lootable type id.
---@param typeDef table Lootable type definition.
---@param modelIndex number Index into the type's `models`, or 0 for the fallback model.
---@return string spawnClass
local function registerStub(typeID, typeDef, modelIndex)
    local spawnClass = getSpawnClass(typeID, modelIndex)

    local ENT = {
        Type           = "anim",
        Base           = "base_anim",
        PrintName      = marauth.language:Translate(typeDef.name or typeID),
        Category       = MARAUTH_SPAWNMENU_LOOTABLE_CATEGORY,
        Spawnable      = true,
        AdminOnly      = true,
        lootTypeID     = typeID,
        lootModelIndex = modelIndex,
    }

    function ENT:SpawnFunction(client, trace)
        return marauth.spawnmenu:SpawnLootable(client, self.lootTypeID, self.lootModelIndex, trace)
    end

    scripted_ents.Register(ENT, spawnClass)

    return spawnClass
end

--- Builds the catalogue the lootables category shows, one entry per type and model, registering the stub each entry spawns through. Entries carry only the spawn class, the type's name (a phrase reference stays one, for the client to translate) and the model.
---@realm server
---@return table entries Array of `{ class = string, name = string, model = string }`.
function marauth.spawnmenu:BuildLootableCatalogue()
    local entries = {}
    if ( !marauth.lootable ) then return entries end

    for typeID, typeDef in SortedPairs(marauth.lootable:GetAllTypes()) do
        if ( !isstring(typeID) or !istable(typeDef) ) then continue end

        local modelCount = istable(typeDef.models) and #typeDef.models or 0
        local firstIndex = modelCount == 0 and 0 or 1

        for modelIndex = firstIndex, modelCount do
            local model = getTypeModel(typeDef, modelIndex)
            if ( !model ) then continue end

            entries[#entries + 1] = {
                class = registerStub(typeID, typeDef, modelIndex),
                name = isstring(typeDef.name) and typeDef.name or typeID,
                model = model,
            }
        end
    end

    return entries
end

--- Answers the lootables category's catalogue request, for players who may open the spawnmenu.
---@realm server
---@param client Player Requesting player.
net.Receive("marauth.spawnmenu.lootables.request", function(len, client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !game.SinglePlayer() and !client:HasPrivilege(MARAUTH_PRIV_SPAWNMENU) ) then return end

    local packed = sfs.encode(marauth.spawnmenu:BuildLootableCatalogue())
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.spawnmenu.lootables")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end)
