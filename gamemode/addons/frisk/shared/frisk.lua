---@class marauth.frisk
--- Searching restrained people: anyone with a character may go through the bag of a living person the schema reports as restrained, from the entity action menu. The search looks straight onto the detainee's own backpack through a transient `marauth.storage` record, so nothing leaves them unless the searcher takes it, and the loot view and transfers are the storage pipeline's own. Their equipment, misc and apparel slots are shown beside the bag through the type's `GetSlots`, and taken through `ReleaseSlot`. This shared file holds the restraint query, the storage type and the entity menu action; the server half lives in `sv_frisk.lua`.
marauth.frisk = marauth.frisk or {}

--- Returns whether a player is restrained, as the schema answers `IsPlayerRestrained(client)`. The framework has no restraints of its own, so nobody is restrained until a schema says so.
---@realm shared
---@param client Player|nil Player to test.
---@return boolean bRestrained
function marauth.frisk:IsRestrained(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    return hook.Run("IsPlayerRestrained", client) == true
end

--- Resolves the person a search of `entity` would go through: a living, restrained player, standing or lying unconscious in their body. A downed casualty is left to the body search and a corpse to death drops, so only one search is ever offered.
---@realm shared
---@param entity Entity|nil Entity the searcher is aiming at.
---@return Player|nil detainee
function marauth.frisk:GetDetainee(entity)
    if ( !IsValid(entity) ) then return nil end

    local target = entity
    if ( !entity:IsPlayer() ) then
        target = marauth.ragdoll:GetOwner(entity)
        if ( !IsValid(target) or marauth.ragdoll:GetBody(target) != entity ) then return nil end
    end

    if ( !target:Alive() ) then return nil end
    if ( target.IsNearDeath and target:IsNearDeath() ) then return nil end
    if ( !self:IsRestrained(target) ) then return nil end

    return target
end

marauth.storage:RegisterType(MARAUTH_FRISK_STORAGE_TYPE, {
    name = "@frisk.storage.name",
    title = "@frisk.storage.title",
    access = MARAUTH_STORAGE_ACCESS_PRIVATE,

    --- Only a searcher holding a live grant for this record may open it; see `marauth.frisk:CanAccessRecord`.
    ---@realm shared
    ---@param client Player Player opening the record.
    ---@param record table Search record.
    ---@return boolean bAllowed
    CanAccess = function(client, record)
        return SERVER and marauth.frisk:CanAccessRecord(client, record) or false
    end,

    --- Nothing goes into a detainee's bag; a search only takes.
    ---@realm shared
    ---@return boolean bAllowed
    ---@return string reason
    CanDeposit = function()
        return false, "@frisk.refuse.deposit"
    end,

    --- Issued and bound items stay with the detainee; see `marauth.frisk:CanTake`.
    ---@realm shared
    ---@param rowID number Row being taken.
    ---@param definition table|nil Its item definition.
    ---@return boolean bAllowed
    ---@return string|nil reason
    CanWithdraw = function(_, _, rowID, definition)
        if ( CLIENT ) then return true end

        return marauth.frisk:CanTake(rowID, definition)
    end,

    --- The detainee's live equipment, misc and apparel slots, shown beside their bag.
    ---@realm server
    ---@param record table Search record.
    ---@return table|nil slots `{ equipment, apparel }`
    GetSlots = function(record)
        return marauth.frisk:GetRecordSlots(record)
    end,

    --- Lets go of whatever the detainee holds or wears in one slot, so the searcher can take it.
    ---@realm server
    ---@param client Player Searcher.
    ---@param record table Search record.
    ---@param slotKind string `"equipment"` or `"apparel"`.
    ---@param slotKey string Slot key.
    ---@param miscIndex number|nil Misc slot index.
    ---@return boolean bReleased
    ---@return string|nil code
    ---@return string|nil reason
    ReleaseSlot = function(client, record, slotKind, slotKey, miscIndex)
        return marauth.frisk:ReleaseRecordSlot(record, slotKind, slotKey, miscIndex)
    end,
})

--- Registers the search action when the entity menu is installed. `entity_menu` loads before this addon, so it registers straight away; `OnSchemaLoaded` registers it again in case the menu only arrives with the schema.
---@realm shared
local function registerActions()
    local menu = marauth.entityMenu
    if ( !istable(menu) or !isfunction(menu.RegisterAction) ) then return end

    menu:RegisterAction("frisk.search", {
        Label = "@frisk.action.search.label",
        description = "@frisk.action.search.description",
        order = 20,
        Supports = function(_, target)
            return marauth.frisk:GetDetainee(target) != nil
        end,
        CanRun = function(client, target)
            return ( marauth.frisk:CanSearch(client, target) )
        end,
        OnRun = function(client, target)
            net.Start("marauth.entityMenu.close")
            net.Send(client)

            marauth.frisk:BeginSearch(client, target)
        end,
    })
end

hook.Add("OnSchemaLoaded", "marauth.frisk.entityActions", registerActions)
registerActions()
