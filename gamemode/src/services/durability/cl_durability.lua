--- Client mirror of item condition. The server is authoritative and pushes only what has actually been worn, so this cache holds an entry per damaged row and nothing at all for the rest; a row with no entry resolves as full through `marauth.durability:Resolve`. Two writers feed it: the full map that rides along with every inventory reload, and the single-entry patches a charge produces.
---@realm client

--- Merges a `{ rowID = condition }` map into the cache, leaving rows it does not mention alone. What a charge sends, so a landed hit costs one small message rather than an inventory round trip.
---@realm client
---@param values table Map of row id to condition. Keys may arrive as strings; both forms are accepted.
function marauth.durability:Merge(values)
    if ( !istable(values) ) then return end

    for rowID, value in pairs(values) do
        local id = tonumber(rowID)
        local condition = tonumber(value)
        if ( !id or !condition ) then continue end

        self.values[id] = condition

        hook.Run("OnItemDurabilityUpdated", id, condition)
    end
end

--- Replaces the cache outright. What an inventory reload sends: the payload covers everything the player is currently holding, so rows missing from it are rows they no longer have and their stale conditions should go with them.
---@realm client
---@param values table|nil Map of row id to condition. A nil or non-table clears the cache.
function marauth.durability:Replace(values)
    self.values = {}

    self:Merge(values)
end

net.Receive("marauth.durability.set", function()
    local values = net.ReadTable()

    marauth.durability:Merge(values)
end)
