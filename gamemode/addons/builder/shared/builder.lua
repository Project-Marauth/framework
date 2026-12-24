local BUILDER = marauth.builder

--- Classes that belong to other systems and are never offered for authoring or saved into the layout, keyed by class. Extend it with `RegisterInternalClass`.
BUILDER.internalClasses = BUILDER.internalClasses or {}

for _, class in ipairs({
    "marauth_base_item", "marauth_base_currency", "marauth_zone_trigger", "marauth_spawn_marker", "marauth_portable_cookware",
    "keyframe_rope", "move_rope", "predicted_viewmodel", "viewmodel", "logic_collision_pair",
    "phys_constraint", "phys_constraintsystem", "phys_lengthconstraint", "phys_spring", "phys_keepupright",
    "phys_slideconstraint", "phys_hinge", "phys_ragdollconstraint", "phys_pulleyconstraint", "phys_ballsocket",
    "phys_torque", "phys_thruster", "phys_motor", "gmod_winch_controller", "gmod_anchor",
}) do
    BUILDER.internalClasses[class] = true
end

--- Marks an entity class as owned by another system, so Build Mode never offers it for authoring or saves it into the layout. Call it in both realms; schemas and addons use it for their helper entities, such as cards dealt on a table.
---@param class string
function BUILDER:RegisterInternalClass(class)
    if ( isstring(class) and class != "" ) then
        self.internalClasses[class] = true
    end
end

--- Returns whether an entity class belongs to another system.
---@param class string
---@return boolean
function BUILDER:IsInternalClass(class)
    return self.internalClasses[class] == true
end

--- Returns whether the player has map authoring permission.
---@param client Player
---@return boolean
function BUILDER:CanUse(client)
    return IsValid(client) and client:IsPlayer() and client:HasPrivilege(MARAUTH_PRIV_EDIT_BUILDER)
end

--- Returns the player's ephemeral build session.
---@param client Player
---@return table
function BUILDER:GetState(client)
    if ( CLIENT ) then
        return self.state or { enabled = false, safety = false, layer = "base" }
    end

    self.states = self.states or {}
    local key = IsValid(client) and client:SteamID64() or ""
    self.states[key] = self.states[key] or { enabled = false, safety = false, layer = "base" }

    return self.states[key]
end

--- Returns whether persistent editing is currently enabled for a permitted player.
---@param client Player
---@return boolean
function BUILDER:IsBuilding(client)
    return self:CanUse(client) and self:GetState(client).enabled == true
end

if ( CLIENT ) then
    --- Checks mirrored owner protection before presenting Sandbox actions.
    ---@param client Player
    ---@param entity Entity
    ---@return boolean
    function BUILDER:CanManipulate(client, entity)
        if ( !self.GetEntityRecord ) then
            return true
        end

        local record = self:GetEntityRecord(entity)

        return !record or !record.protected or record.owner == client:SteamID64()
    end

    --- Mirrors the server's movement lock for prediction, so the physics gun beam does not latch on to something the server will refuse. Placement identity rides NW2 for every player; objects connected to a placement are left to the server.
    ---@param client Player
    ---@param entity Entity
    ---@return boolean
    function BUILDER:CanMove(client, entity)
        if ( !self:CanManipulate(client, entity) ) then
            return false
        end

        return self:IsBuilding(client) or !IsValid(entity) or entity:GetNW2String("builder.id", "") == ""
    end
end

--- Returns a collision-resistant identifier independent of entity position.
---@return string
function BUILDER:NewID()
    self.serial = (self.serial or 0) + 1
    return "build." .. util.CRC(tostring(SysTime()) .. ":" .. tostring(self.serial) .. ":" .. tostring(math.random()))
end

--- Resolves the authoritative schema-and-map layout path.
---@return string
function BUILDER:GetSessionPath()
    return marauth.util:BuildDataPath(MARAUTH_BUILDER_SESSION_KEY, { scope = "map" })
end

--- Resolves this map's layout directory.
---@return string
function BUILDER:GetMapDirectory()
    return string.GetPathFromFilename(self:GetSessionPath())
end

--- Returns a named layout snapshot path.
---@param name string
---@return string
function BUILDER:GetSnapshotPath(name)
    return self:GetMapDirectory() .. "build_snapshots/" .. marauth.util:SanitizeKey(name) .. ".json"
end

--- Returns whether a transform contains finite, bounded world coordinates.
---@param value Vector|Angle
---@return boolean
function BUILDER:IsFiniteTransform(value)
    if ( !isvector(value) and !isangle(value) ) then
        return false
    end

    local components = isvector(value) and { value.x, value.y, value.z } or { value.p, value.y, value.r }

    for i = 1, 3 do
        if ( !isnumber(components[i]) or components[i] != components[i] or math.abs(components[i]) > 131072 ) then
            return false
        end
    end

    return true
end

--- Applies authored appearance without depending on scenery placement services.
---@param entity Entity
---@param data table
function BUILDER:ApplyAppearance(entity, data)
    if ( !IsValid(entity) or !istable(data) ) then
        return
    end

    if ( data.skin != nil ) then
        entity:SetSkin(data.skin)
    end

    for index, value in pairs(data.bodygroups or {}) do
        entity:SetBodygroup(tonumber(index), value)
    end

    for index, value in pairs(data.submaterials or {}) do
        entity:SetSubMaterial(tonumber(index), value)
    end

    if ( data.material != nil ) then
        entity:SetMaterial(data.material)
    end

    if ( data.scale != nil ) then
        entity:SetModelScale(data.scale, 0)
    end

    if ( data.solid != nil ) then
        entity:SetSolid(data.solid)
    end

    if ( data.collisionGroup != nil ) then
        entity:SetCollisionGroup(data.collisionGroup)
    end

    if ( IsColor(data.color) ) then
        entity:SetColor(data.color)
        entity:SetRenderMode(data.color.a < 255 and RENDERMODE_TRANSALPHA or RENDERMODE_NORMAL)
    end
end
