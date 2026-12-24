--- ITEM accessors for condition. Thin wrappers over `marauth.durability` so an item definition can be asked about its own wear directly (`definition:IsDurable()`) rather than threading the service through every call site, matching how the needs accessors are hung off the character meta. Loaded from the durability service rather than the item service because the item metatable has to exist before these can attach to it.
---@realm shared

local ITEM = marauth.item.meta

--- Whether rows of this item carry a condition. See `marauth.durability:IsTracked` for what qualifies.
---@realm shared
---@return boolean bDurable
function ITEM:IsDurable()
    return marauth.durability:IsTracked(self)
end

--- Returns the condition an untouched row of this item starts at, which is also its ceiling.
---@realm shared
---@return number max
function ITEM:GetMaxDurability()
    return marauth.durability:GetMax(self)
end

--- Returns what one unit of work in `context` costs this item. Items wanting a cost that depends on who is working or on which row declare `function ITEM:GetDurabilityCost(context, client, rowID)` instead of calling this; that override is one of the sources this reads.
---@realm shared
---@param context string A `MARAUTH_DURABILITY_CONTEXT_*` value.
---@param client? Player The player doing the work, when there is one.
---@param rowID? number The row being worked.
---@return number cost
function ITEM:ResolveDurabilityCost(context, client, rowID)
    return marauth.durability:GetCost(self, context, client, rowID)
end
