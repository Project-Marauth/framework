---@class marauth.npc
--- Generic NPC registry and type-plugin surface. Schemas describe reusable NPC templates through `marauth.npc:Define(defKey, definition)`: every definition becomes a spawnmenu entry, and placing one stamps a world record via `marauth.npc:Register(id, data)` (map configs call `marauth.npc:Spawn(id, defKey, pos, ang)` to do this declaratively). Each NPC's behavior is owned by a "type plugin" registered with `marauth.npc:RegisterType(id, definition)`: the plugin gates registration, handles +use server-side, and spawns the right UI client-side.
-- These persist across reloads rather than resetting, because their contents come from elsewhere: world records are registered by the schema's map configs, definitions and type plugins by whichever addon or schema file declares them. Wiping them here would drop every entry whose declaring file did not happen to re-run in the same pass. `RegisterType`, `Register` and `Define` are all idempotent (each overwrites its keyed entry and only appends to the order array on first sight), so re-running a declaring file updates in place. The cost is that an entry deleted from disk lingers until the map restarts.
marauth.npc = marauth.npc or {}
marauth.npc.registered      = marauth.npc.registered or {}
marauth.npc.order           = marauth.npc.order or {}
marauth.npc.types           = marauth.npc.types or {}
marauth.npc.typeOrder       = marauth.npc.typeOrder or {}
marauth.npc.definitions     = marauth.npc.definitions or {}
marauth.npc.definitionOrder = marauth.npc.definitionOrder or {}
marauth.npc.spawnable       = marauth.npc.spawnable or {}
marauth.npc.spawnCounter    = marauth.npc.spawnCounter or 0

--- Default proximity gate (units squared) used by the entity's USE callback. Type plugins may apply additional checks inside their `onUse`.
marauth.npc.USE_RANGE_SQR = 160 * 160

local DEFAULT_MODEL = "models/humans/group01/male_07.mdl"
local SPAWNABLE_CATEGORY = "Marauth: NPCs"
local SPAWNABLE_CLASS_PREFIX = "marauth_npc_"

--- Recovers asset paths from legacy PNG material names while preserving authored paths for replication and persistence.
---@realm shared
---@param icon string|IMaterial|nil
---@return string|nil path
function marauth.npc:GetIconPath(icon)
    if ( TypeID(icon) == TYPE_MATERIAL ) then
        if ( icon:IsError() ) then return end

        icon = icon:GetName()
    end

    if ( !isstring(icon) or icon == "" ) then return end

    if ( file.Exists("materials/" .. icon, "GAME") or file.Exists("materials/" .. icon .. ".vmt", "GAME") ) then
        return icon
    end

    local generated = string.match(icon, "^%d%d%d%d%d%d%d(.+)$")

    if ( generated ) then
        for _, extension in ipairs({".png", ".jpg"}) do
            local path = generated .. extension

            if ( file.Exists("materials/" .. path, "GAME") ) then return path end
        end
    end
end

local function buildSpawnableClass(defKey)
    return SPAWNABLE_CLASS_PREFIX .. string.gsub(defKey, "[^%w]", "_")
end

--- Resolves the spawnmenu label for a definition: explicit `name` → type plugin display name → the definition key.
---@realm shared
---@param defKey string Definition key.
---@param definition table Definition table passed to `Define`.
---@return string label The resolved spawnmenu label.
local function definitionDisplayName(defKey, definition)
    if ( isstring(definition.name) and definition.name != "" ) then return definition.name end

    local typeDef = marauth.npc:GetType(definition.type)
    if ( typeDef and isfunction(typeDef.getDisplayName) ) then
        local ok, name = pcall(typeDef.getDisplayName, definition)
        if ( ok and isstring(name) and name != "" ) then return name end
    end

    return defKey
end

--- Resolves the spawnmenu label for a definition. A phrase reference becomes an engine token that follows the language, since the spawnmenu reads its label through the engine.
---@realm shared
---@param defKey string Definition key.
---@param definition table Definition table passed to `Define`.
---@return string printName The label, or an engine token for a phrase reference.
local function spawnPrintName(defKey, definition)
    local name = definitionDisplayName(defKey, definition)
    if ( !marauth.language:IsPhrase(name) ) then return name end

    local token = "marauth.npc." .. defKey
    if ( CLIENT ) then marauth.language:AddEngine(token, string.sub(name, 2)) end

    return "#" .. token
end

--- Resolves valid spawnmenu artwork through explicit, template, type, and bundled icon paths.
---@realm shared
---@param definition table Definition table passed to `Define`.
---@return string|nil iconPath The spawnmenu icon material path, or nil if unresolved.
local function resolveSpawnIcon(definition)
    local typeDef = marauth.npc:GetType(definition.type)
    local candidates = {definition.spawnIcon, definition.icon, typeDef and typeDef.icon, "marauth/icons/businessman.png"}

    for index = 1, 4 do
        local path = marauth.npc:GetIconPath(candidates[index])

        if ( path and ( SERVER or !marauth.ui:GetMaterial(path):IsError() ) ) then return path end
    end
end

local function buildSpawnableEntity(defKey, definition)
    local ENT = {
        Type       = "anim",
        Base       = "marauth_npc",
        PrintName  = spawnPrintName(defKey, definition),
        Category   = SPAWNABLE_CATEGORY,
        Spawnable  = true,
        AdminOnly  = true,
        npcDefKey  = defKey,
    }

    local iconPath = resolveSpawnIcon(definition)
    if ( iconPath ) then ENT.IconOverride = iconPath end

    if ( SERVER ) then
        function ENT:SpawnFunction(client, trace, class)
            if ( !trace.Hit ) then return end

            local angles = client:EyeAngles()
            angles.pitch = 0
            angles.roll = 0
            angles.yaw = angles.yaw + 180

            return marauth.npc:SpawnFromMenu(self.npcDefKey, trace.HitPos, angles, client)
        end
    end

    return ENT
end

--- Installs (or refreshes) the spawnmenu entry for a definition. Re-registering an existing key updates the entry in place.
---@realm shared
---@param defKey string Definition key.
---@param definition table Definition table passed to `Define`.
local function registerSpawnable(defKey, definition)
    if ( !isstring(defKey) or !istable(definition) ) then return end

    scripted_ents.Register(buildSpawnableEntity(defKey, definition), buildSpawnableClass(defKey))
    marauth.npc.spawnable[defKey] = true
end

--- Removes the spawnmenu entry for a definition.
---@realm shared
---@param defKey string Definition key.
local function unregisterSpawnable(defKey)
    if ( !isstring(defKey) or !marauth.npc.spawnable[defKey] ) then return end

    list.Set("SpawnableEntities", buildSpawnableClass(defKey), nil)
    marauth.npc.spawnable[defKey] = nil
end

--- Registers an NPC type plugin. The `definition` table may carry: `label` (string label for the debug HUD), `defaultModel` (string fallback model), `defaultColor` (Color fallback), `validate` (function(record)->bool,err registration check), `onSpawn` (function(entity, record) server-side post-spawn init), `onUse` (function(client, entity, record) server-side +use handler, should call `marauth.npc:OpenClient`), `onOpen` (function(entity, record, payload) client-side UI spawner), `onAction` (function(client, entity, record, actionId, ...) server-side handler for `marauth.npc:RequestAction`), and `buildPhrase` (function(record)->string +use prompt override).
---@realm shared
---@param id string Unique type identifier (e.g. `"class_picker"`, `"dialogue"`, `"vendor"`, `"custom"`).
---@param definition table Type plugin definition (see summary for recognized fields).
function marauth.npc:RegisterType(id, definition)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintWarning("[NPC] RegisterType: invalid id")
        return
    end

    if ( !istable(definition) ) then
        marauth.util:PrintWarning("[NPC] RegisterType: invalid definition for " .. id)
        return
    end

    if ( !self.types[id] ) then
        self.typeOrder[#self.typeOrder + 1] = id
    end

    definition.id = id
    definition.label = tostring(definition.label or id)
    self.types[id] = definition
end

--- Returns a registered type plugin by id.
---@realm shared
---@param id string Type identifier.
---@return table|nil definition The type plugin definition, or nil if unknown.
function marauth.npc:GetType(id)
    if ( !isstring(id) ) then return nil end

    return self.types[id]
end

--- Returns the ordered array of registered type plugins.
---@realm shared
---@return table results Array of type plugin definitions in registration order.
function marauth.npc:GetTypes()
    local results = {}
    for i = 1, #self.typeOrder do
        local def = self.types[self.typeOrder[i]]
        if ( istable(def) ) then results[#results + 1] = def end
    end

    return results
end

--- Registers a world NPC with a type, position, optional display overrides, a string or material icon, a use phrase, and type-specific data.
---@realm shared
---@param id string Globally-unique id (e.g. `"cp.enlistment"`).
---@param data table NPC record fields (see summary for recognized fields).
---@return table|nil record The stored record, or nil on failure.
function marauth.npc:Register(id, data)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintWarning("[NPC] Register: invalid id")
        return nil
    end

    if ( !istable(data) ) then
        marauth.util:PrintWarning("[NPC] Register: invalid data for " .. id)
        return nil
    end

    if ( !isstring(data.type) or data.type == "" ) then
        marauth.util:PrintWarning("[NPC] Register: " .. id .. " is missing a type")
        return nil
    end

    local typeDef = self:GetType(data.type)
    if ( !istable(typeDef) ) then
        marauth.util:PrintWarning("[NPC] Register: " .. id .. " has unknown type \"" .. data.type .. "\"")
        return nil
    end

    if ( isfunction(typeDef.validate) ) then
        local ok, err = typeDef.validate(data)
        if ( ok == false ) then
            marauth.util:PrintWarning("[NPC] Register: " .. id .. " rejected by type \"" .. data.type .. "\": " .. tostring(err or "invalid"))
            return nil
        end
    end

    local record = {
        id           = id,
        type         = data.type,
        defKey       = data.defKey,
        pos          = data.pos,
        ang          = data.ang or angle_zero,
        name         = data.name,
        description  = data.description,
        color        = data.color,
        model        = data.model,
        icon         = self:GetIconPath(data.icon) or (TypeID(data.icon) == TYPE_MATERIAL and data.icon or nil),
        phrase       = data.phrase,
        skin         = data.skin,
        bodygroups   = data.bodygroups,
        submaterials = data.submaterials,
        material     = data.material,
        scale        = data.scale,
        bLocked      = data.bLocked == true,
        lockedReason = isstring(data.lockedReason) and data.lockedReason or nil,
        data         = istable(data.data) and data.data or {},
    }

    if ( !self.registered[id] ) then
        self.order[#self.order + 1] = id
    end

    self.registered[id] = record
    hook.Run("OnNpcRegistered", record)

    return record
end

--- Stores a reusable NPC template keyed by `defKey` and registers a spawnmenu entry for it (category "Marauth: NPCs"). A definition holds every field that's identical across spawns (type, name, description, color, model, icon, data): but no `pos`/`ang`. Spawning the menu entry places one at the crosshair; map configs do the same declaratively via `marauth.npc:Spawn(id, defKey, pos, ang)`.
---@realm shared
---@param defKey string Short, lookup-friendly key (e.g. `"cp_enlistment"`).
---@param definition table Same shape as `Register`'s `data`, minus `pos`/`ang`.
---@return table|nil definition The stored definition, or nil on failure.
function marauth.npc:Define(defKey, definition)
    if ( !isstring(defKey) or defKey == "" ) then
        marauth.util:PrintWarning("[NPC] Define: invalid defKey")
        return nil
    end

    if ( !istable(definition) ) then
        marauth.util:PrintWarning("[NPC] Define: invalid definition for " .. defKey)
        return nil
    end

    if ( !self.definitions[defKey] ) then
        self.definitionOrder[#self.definitionOrder + 1] = defKey
    end

    self.definitions[defKey] = definition
    registerSpawnable(defKey, definition)

    return definition
end

--- Looks up a definition by key.
---@realm shared
---@param defKey string Key previously passed to `Define`.
---@return table|nil definition The stored definition, or nil if unknown.
function marauth.npc:GetDefinition(defKey)
    if ( !isstring(defKey) ) then return nil end

    return self.definitions[defKey]
end

--- Registers an NPC from a reusable template and authored overrides, merging type data recursively to retain template callbacks after a saved-layout round trip.
---@realm shared
---@param id string Globally-unique id passed through to `Register`.
---@param defKey string Key previously passed to `Define`.
---@param pos Vector World position.
---@param ang? Angle Defaults to `angle_zero`.
---@param overrides? table Optional per-spawn field overrides.
---@return table|nil record The stored record, or nil on failure.
function marauth.npc:Spawn(id, defKey, pos, ang, overrides)
    local def = self:GetDefinition(defKey)
    if ( !istable(def) ) then
        marauth.util:PrintWarning("[NPC] Spawn: unknown definition \"" .. tostring(defKey) .. "\" for " .. tostring(id))
        return nil
    end

    local record = table.Copy(def)
    record.defKey = defKey
    record.pos = pos
    record.ang = ang or angle_zero

    if ( istable(overrides) ) then
        for k, v in pairs(overrides) do
            if ( k == "data" and istable(v) ) then
                record.data = table.Merge(istable(record.data) and record.data or {}, table.Copy(v))
            else
                record[k] = v
            end
        end
    end

    return self:Register(id, record)
end

--- Removes a previously-registered NPC by id. Does not despawn live entities; call `marauth.npc:RespawnAll` server-side after unregistering.
---@realm shared
---@param id string Registration id to remove.
function marauth.npc:Remove(id)
    if ( !isstring(id) or !self.registered[id] ) then return end

    self.registered[id] = nil

    for i = #self.order, 1, -1 do
        if ( self.order[i] == id ) then
            table.remove(self.order, i)
            break
        end
    end

    hook.Run("OnNpcRemoved", id)
end

--- Drops a stored definition and its spawnmenu entry. Existing records spawned from it are untouched.
---@realm shared
---@param defKey string Definition key previously passed to `Define`.
function marauth.npc:Undefine(defKey)
    if ( !isstring(defKey) or !self.definitions[defKey] ) then return end

    self.definitions[defKey] = nil

    for i = #self.definitionOrder, 1, -1 do
        if ( self.definitionOrder[i] == defKey ) then
            table.remove(self.definitionOrder, i)
            break
        end
    end

    unregisterSpawnable(defKey)
end

--- Looks up an NPC record by id.
---@realm shared
---@param id string Registration id.
---@return table|nil record The stored record, or nil if unknown.
function marauth.npc:Get(id)
    if ( !isstring(id) ) then return nil end

    return self.registered[id]
end

--- Returns every registered NPC in registration order.
---@realm shared
---@return table results Array of NPC records in registration order.
function marauth.npc:GetAll()
    local results = {}
    for i = 1, #self.order do
        local record = self.registered[self.order[i]]
        if ( istable(record) ) then results[#results + 1] = record end
    end

    return results
end

--- Resolves the display name: record override → type plugin → id.
---@realm shared
---@param record table NPC record.
---@return string name The resolved display name.
function marauth.npc:GetDisplayName(record)
    if ( !istable(record) ) then return "" end
    if ( isstring(record.name) and record.name != "" ) then return record.name end

    local typeDef = self:GetType(record.type)
    if ( typeDef and isfunction(typeDef.getDisplayName) ) then
        local ok, name = pcall(typeDef.getDisplayName, record)
        if ( ok and isstring(name) and name != "" ) then return name end
    end

    return record.id or "NPC"
end

--- Resolves the display description: record override → type plugin → empty.
---@realm shared
---@param record table NPC record.
---@return string description The resolved display description, or empty string.
function marauth.npc:GetDisplayDescription(record)
    if ( !istable(record) ) then return "" end
    if ( isstring(record.description) ) then return record.description end

    local typeDef = self:GetType(record.type)
    if ( typeDef and isfunction(typeDef.getDisplayDescription) ) then
        local ok, desc = pcall(typeDef.getDisplayDescription, record)
        if ( ok and isstring(desc) ) then return desc end
    end

    return ""
end

--- Resolves the accent color: record override → type plugin → white.
---@realm shared
---@param record table NPC record.
---@return Color color The resolved accent color.
function marauth.npc:GetDisplayColor(record)
    if ( istable(record) and IsColor(record.color) ) then return record.color end

    local typeDef = self:GetType(record and record.type or "")
    if ( typeDef ) then
        if ( isfunction(typeDef.getDisplayColor) ) then
            local ok, color = pcall(typeDef.getDisplayColor, record)
            if ( ok and IsColor(color) ) then return color end
        end

        if ( IsColor(typeDef.defaultColor) ) then return typeDef.defaultColor end
    end

    return MARAUTH_COLOR_WHITE
end

--- Resolves valid client artwork through the record, template, type plugin, and bundled fallback without retaining error materials.
---@realm client
---@param record table NPC record.
---@return IMaterial|nil icon Valid client artwork, or nil when no candidate can be loaded.
function marauth.npc:GetDisplayIcon(record)
    if ( SERVER ) then return end

    local definition = self:GetDefinition(record and record.defKey)
    local typeDef = self:GetType(record and record.type or "")
    local candidates = {record and record.icon, definition and definition.icon, typeDef and typeDef.icon, "marauth/icons/businessman.png"}

    for index = 1, 4 do
        local icon = candidates[index]

        if ( TypeID(icon) == TYPE_MATERIAL and !icon:IsError() ) then return icon end

        local path = self:GetIconPath(icon)
        local material = path and marauth.ui:GetMaterial(path)

        if ( material and !material:IsError() ) then return material end
    end
end

--- Resolves the world model: record override → type plugin getter → type plugin `defaultModel` → generic citizen.
---@realm shared
---@param record table NPC record.
---@return string model The resolved world model path.
function marauth.npc:GetDisplayModel(record)
    if ( istable(record) and isstring(record.model) and record.model != "" ) then
        return record.model
    end

    local typeDef = self:GetType(record and record.type or "")
    if ( typeDef ) then
        if ( isfunction(typeDef.getDisplayModel) ) then
            local ok, model = pcall(typeDef.getDisplayModel, record)
            if ( ok and isstring(model) and model != "" ) then return model end
        end

        if ( isstring(typeDef.defaultModel) and typeDef.defaultModel != "" ) then
            return typeDef.defaultModel
        end
    end

    return DEFAULT_MODEL
end

--- Whether the record has been locked in the world editor. A locked NPC stays in the world but refuses every use and action, which is how unfinished terminals are kept closed without deleting their placement.
---@realm shared
---@param record table NPC record.
---@return boolean bLocked
function marauth.npc:IsLocked(record)
    return istable(record) and record.bLocked == true
end

--- Returns the sentence shown to a player who uses a locked NPC.
---@realm shared
---@param record table NPC record.
---@return string reason
function marauth.npc:GetLockedReason(record)
    if ( istable(record) and isstring(record.lockedReason) and record.lockedReason != "" ) then return record.lockedReason end

    return marauth.language:Pack("npcs.offline", self:GetDisplayName(record))
end

--- Resolves the +use prompt: record `phrase` (string or function) → type plugin `buildPhrase` → "Talk to <name>". The optional `entity` arg lets type plugins vary the prompt by live entity state (e.g. dispenser availability) without rerouting through a hook of their own.
---@realm shared
---@param record table NPC record.
---@param entity? Entity Optional live NPC entity for state-dependent prompts.
---@return string phrase The resolved +use prompt text.
function marauth.npc:GetDisplayPhrase(record, entity)
    if ( !istable(record) ) then return "" end
    if ( self:IsLocked(record) ) then return marauth.language:Get("npcs.phrase.offline", self:GetDisplayName(record)) end

    local phrase = record.phrase
    if ( isstring(phrase) ) then return phrase end

    if ( isfunction(phrase) ) then
        local results = { phrase(record, entity) }
        local pattern = results[1]
        if ( !isstring(pattern) ) then return "" end
        if ( #results <= 1 ) then return pattern end

        local ok, formatted = pcall(string.format, pattern, unpack(results, 2, #results))
        if ( ok and isstring(formatted) ) then return formatted end

        return pattern
    end

    local typeDef = self:GetType(record.type)
    if ( typeDef and isfunction(typeDef.buildPhrase) ) then
        local ok, prompt = pcall(typeDef.buildPhrase, record, entity)
        if ( ok and isstring(prompt) ) then return prompt end
    end

    return marauth.language:Get("npcs.phrase.talk", self:GetDisplayName(record))
end

--- Looks up the live `marauth_npc` entity bound to a registration id, or nil when no spawned NPC matches. Walks every `marauth_npc` once: fine for the small number of entities the registry typically holds, but type plugins that call it on tight loops should cache.
---@realm shared
---@param id string Registration id passed to `marauth.npc:Register`.
---@return Entity|nil entity The live NPC entity, or nil if none matches.
function marauth.npc:FindEntity(id)
    if ( !isstring(id) or id == "" ) then return nil end

    local entities = ents.FindByClass("marauth_npc")
    for i = 1, #entities do
        local entity = entities[i]
        if ( IsValid(entity) and entity:GetSyncVar("npcId", "") == id ) then
            return entity
        end
    end

    return nil
end

if ( SERVER ) then
    --- Spawns the live entity for one already-registered record. The single-record half of `RespawnAll`, exposed so callers that add one NPC at a time (the spawnmenu entry, the world builder) do not have to despawn and rebuild every other NPC on the map to see their own appear.
    ---@realm server
    ---@param record table Registered NPC record, as returned by `Register`/`Spawn`.
    ---@return Entity|nil entity The spawned `marauth_npc`, or nil when the record has no usable position.
    function marauth.npc:SpawnRecord(record)
        if ( !istable(record) or !isvector(record.pos) ) then return nil end

        local ent = ents.Create("marauth_npc")
        if ( !IsValid(ent) ) then return nil end

        ent:SetPos(record.pos)
        ent:SetAngles(isangle(record.ang) and record.ang or angle_zero)
        ent:Spawn()
        ent:Activate()
        ent:SetNpcId(record.id)

        local typeDef = marauth.npc:GetType(record.type)
        if ( typeDef and isfunction(typeDef.onSpawn) ) then
            local ok, err = pcall(typeDef.onSpawn, ent, record)
            if ( !ok ) then
                marauth.util:PrintWarning("[NPC] onSpawn for " .. record.id .. " errored: " .. tostring(err))
            end
        end

        return ent
    end

    --- Spawnmenu placement: registers a fresh record from the definition `defKey` at `pos`/`ang` (id auto-generated as `<defKey>#<n>`) and spawns its live entity. Returns the spawned entity, or nil on failure.
    ---@realm server
    ---@param defKey string Definition key previously passed to `Define`.
    ---@param pos Vector World position.
    ---@param ang? Angle Defaults to `angle_zero`.
    ---@param client? Player Player receiving ownership of the temporary spawn.
    ---@return Entity|nil entity The spawned `marauth_npc`, or nil on failure.
    function marauth.npc:SpawnFromMenu(defKey, pos, ang, client)
        if ( !self:GetDefinition(defKey) ) then
            marauth.util:PrintWarning("[NPC] SpawnFromMenu: unknown definition \"" .. tostring(defKey) .. "\"")
            return nil
        end

        self.spawnCounter = self.spawnCounter + 1
        local id = defKey .. "#" .. self.spawnCounter

        local record = self:Spawn(id, defKey, pos, ang)
        if ( !istable(record) ) then return nil end

        local entity = self:SpawnRecord(record)

        if ( IsValid(entity) and IsValid(client) ) then
            entity:SetCreator(client)
        end

        return entity
    end

    --- Restores authored NPC placements through the layout, leaving temporary spawnmenu records temporary.
    ---@realm server
    function marauth.npc:RespawnAll()
        if ( marauth.builder and marauth.builder.Restore ) then marauth.builder:Restore() end
    end

    --- Server-side helper: route a +use to the entity's type plugin after the generic proximity gate has passed. Type plugins typically end their `onUse` by calling `marauth.npc:OpenClient(client, entity, payload)`.
    ---@realm server
    ---@param client Player The player who used the NPC.
    ---@param entity Entity The `marauth_npc` entity being used.
    function marauth.npc:HandleUse(client, entity)
        if ( !IsValid(client) or !IsValid(entity) ) then return end
        if ( client:GetPos():DistToSqr(entity:GetPos()) > self.USE_RANGE_SQR ) then return end

        local record = entity:GetRecord()
        if ( !istable(record) ) then
            marauth.util:PrintWarning("[NPC] HandleUse: entity " .. entity:EntIndex() .. " has no registration record")
            return
        end

        if ( self:IsLocked(record) ) then
            self:SendResult(client, false, self:GetLockedReason(record))
            return
        end

        local typeDef = self:GetType(record.type)
        if ( !typeDef ) then return end

        if ( isfunction(typeDef.onUse) ) then
            typeDef.onUse(client, entity, record)
            return
        end

        self:OpenClient(client, entity)
    end

    --- Server-side helper: tell `client` to open the menu for `entity`. The optional `payload` is forwarded to the type's `onOpen` on the client.
    ---@realm server
    ---@param client Player The player to open the menu for.
    ---@param entity Entity The `marauth_npc` entity to open.
    ---@param payload? any Optional payload forwarded to the type's client-side `onOpen`.
    function marauth.npc:OpenClient(client, entity, payload)
        if ( !IsValid(client) or !IsValid(entity) ) then return end

        net.Start("marauth.npc.open")
            net.WriteEntity(entity)
            net.WriteType(payload)
        net.Send(client)
    end

    --- Server-side helper: send an action result back to the client.
    ---@realm server
    ---@param client Player The player to send the result to.
    ---@param bSuccess boolean Whether the action succeeded.
    ---@param reason? string Optional human-readable failure reason.
    function marauth.npc:SendResult(client, bSuccess, reason)
        if ( !IsValid(client) ) then return end

        net.Start("marauth.npc.result")
            net.WriteBool(bSuccess and true or false)
            net.WriteBool(reason != nil)
            if ( reason != nil ) then
                net.WriteString(reason)
            end
        net.Send(client)
    end
end

if ( CLIENT ) then
    --- Client-side helper: send an action request to the server. Dispatches to the type plugin's `onAction(client, entity, record, actionId, ...)`.
    ---@realm client
    ---@param entity Entity The `marauth_npc` entity to act on.
    ---@param actionId string The action identifier handled by the type plugin's `onAction`.
    ---@param ... any Extra payload arguments forwarded to `onAction`.
    function marauth.npc:RequestAction(entity, actionId, ...)
        if ( !IsValid(entity) or !isstring(actionId) ) then return end

        net.Start("marauth.npc.action")
            net.WriteEntity(entity)
            net.WriteString(actionId)
            net.WriteType(...)
        net.SendToServer()
    end
end
