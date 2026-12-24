local BUILDER = marauth.builder

--- Resolves live spawn points authored for a faction or class.
---@param roleKind string
---@param roleID string
---@param map? string
---@return table|nil
function BUILDER:GetSpawnZones(roleKind, roleID, map)
    if ( map and map != game.GetMap() ) then return nil end

    local registry = self.spawnRegistry
    if ( !istable(registry) or !istable(registry[roleKind]) ) then return nil end

    return registry[roleKind][roleID]
end

if ( SERVER ) then
    --- Rebuilds the public spawn-point projection from enabled layout records.
    ---@param target? Player
    function BUILDER:SyncSpawnRegistry(target)
        local registry = { faction = {}, class = {} }

        for _, record in pairs(self.layout and self.layout.placements or {}) do
            if ( record.kind != "spawn" or !self:IsLayerEnabled(record.layer) ) then continue end

            local config = record.config or {}
            local roles = registry[config.roleKind]
            if ( !roles or !isstring(config.roleID) or !isstring(config.label) or !isvector(record.pos) ) then continue end

            roles[config.roleID] = roles[config.roleID] or {}
            local labels = roles[config.roleID]
            labels[config.label] = labels[config.label] or {}
            labels[config.label][#labels[config.label] + 1] = record.pos
        end

        self.spawnRegistry = registry

        local packed = sfs.encode(registry)
        local bCompressed = #packed > 60000

        if ( bCompressed ) then
            packed = util.Compress(packed)
        end

        net.Start("marauth.builder.spawnRegistry")
            net.WriteBool(bCompressed)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)

        if ( target ) then
            net.Send(target)
        else
            net.Broadcast()
        end
    end

    --- Sends live spawn data after the client has completed initialization.
    ---@param client Player
    local function RequestSpawnRegistry(client)
        if ( !IsValid(client) ) then return end

        BUILDER:SyncSpawnRegistry(client)
    end

    net.Receive("marauth.builder.requestSpawns", function(len, client)
        RequestSpawnRegistry(client)
    end)
else
    --- Updates the public spawn-point projection used by character loading and the picker.
    ---@param registry table
    local function ReceiveSpawnRegistry(registry)
        if ( !istable(registry) ) then return end

        BUILDER.spawnRegistry = registry
    end

    --- Requests live spawn data when the client is ready to receive network state.
    local function RequestSpawnRegistry()
        net.Start("marauth.builder.requestSpawns")
        net.SendToServer()
    end

    net.Receive("marauth.builder.spawnRegistry", function()
        local bCompressed = net.ReadBool()
        local registry = net.ReadData(net.ReadUInt(16))

        if ( bCompressed ) then
            registry = util.Decompress(registry)
        end

        registry = sfs.decode(registry)
        ReceiveSpawnRegistry(registry)
    end)
    hook.Add("InitPostEntity", "marauth.builder.RequestSpawnRegistry", RequestSpawnRegistry)
end
