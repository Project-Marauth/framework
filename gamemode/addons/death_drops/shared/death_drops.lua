---@class marauth.deathDrops
--- Death drops: items whose definition sets `dropOnDeath` leave a character when they die and stay on their body as a searchable container. A downed (near-death) body can be searched too. Contents are a regular `marauth.storage` record of type `MARAUTH_DEATHDROPS_STORAGE_TYPE`, so persistence, sessions, transfers and the container grid are all reused; access is granted only by a completed search, exactly as `marauth.lootable` does it. This shared file holds the body-state query, the storage type and the entity menu action; the server half lives in `sv_death_drops.lua` (belongings) and `server/search.lua` (searching).
marauth.deathDrops = marauth.deathDrops or {}

--- Returns whether a body can be searched, and as what. A corpse is any player body the server marked when it became one; a downed body is a near-death casualty's living body. Baton knockouts and other unconscious attachments are neither.
---@realm shared
---@param entity Entity|nil Entity to test.
---@return string|nil state `MARAUTH_DEATHDROPS_STATE_CORPSE`, `MARAUTH_DEATHDROPS_STATE_DOWNED`, or nil when it is not a searchable body.
function marauth.deathDrops:GetBodyState(entity)
    if ( !IsValid(entity) or !marauth.ragdoll:IsPlayerRagdoll(entity) ) then return nil end

    if ( entity:GetSyncVar("deathDrops.corpse", false) == true ) then
        return MARAUTH_DEATHDROPS_STATE_CORPSE
    end

    if ( istable(marauth.nearDeath) and IsValid(marauth.nearDeath:GetBodyOwner(entity)) ) then
        return MARAUTH_DEATHDROPS_STATE_DOWNED
    end

    return nil
end

marauth.storage:RegisterType(MARAUTH_DEATHDROPS_STORAGE_TYPE, {
    name = "@deathdrops.storage.name",
    title = "@deathdrops.storage.title",
    access = MARAUTH_STORAGE_ACCESS_PRIVATE,

    --- Only a searcher holding a live grant for this body may open it; see `marauth.deathDrops:CanAccessRecord`.
    ---@realm shared
    ---@param client Player Player opening the record.
    ---@param record table Body record.
    ---@return boolean bAllowed
    CanAccess = function(client, record)
        return SERVER and marauth.deathDrops:CanAccessRecord(client, record) or false
    end,

    --- Nothing goes onto a body; it only gives up what it was carrying.
    ---@realm shared
    ---@return boolean bAllowed
    ---@return string reason
    CanDeposit = function()
        return false, "@deathdrops.reason.deposit"
    end,

    --- What the person on the ground had equipped and wore, held in the same slots on the body.
    ---@realm server
    ---@param record table Body record.
    ---@return table|nil slots `{ equipment, apparel }`
    GetSlots = function(record)
        return marauth.deathDrops:GetRecordSlots(record)
    end,

    --- Lets go of the row in one of the body's slots for a searcher to take.
    ---@realm server
    ---@param client Player Searcher.
    ---@param record table Body record.
    ---@param slotKind string `"equipment"` or `"apparel"`.
    ---@param slotKey string Slot key.
    ---@param miscIndex number|nil Misc slot index.
    ---@return boolean bReleased
    ---@return string|nil code
    ReleaseSlot = function(client, record, slotKind, slotKey, miscIndex)
        return marauth.deathDrops:ReleaseRecordSlot(record, slotKind, slotKey, miscIndex)
    end,
})

--- Registers the search action when the entity menu is installed. Deferred to `OnSchemaLoaded` because `entity_menu` loads after this addon alphabetically; a Lua refresh, where it already exists, registers straight away.
---@realm shared
local function registerActions()
    local menu = marauth.entityMenu
    if ( !istable(menu) or !isfunction(menu.RegisterAction) ) then return end

    menu:RegisterAction("deathDrops.search", {
        Label = "@deathdrops.action.search",
        description = "@deathdrops.action.search.description",
        order = 20,
        Supports = function(_, target)
            return marauth.deathDrops:GetBodyState(target) != nil
        end,
        CanRun = function(client, target)
            return ( marauth.deathDrops:CanSearch(client, target) )
        end,
        OnRun = function(client, target)
            net.Start("marauth.entityMenu.close")
            net.Send(client)

            marauth.deathDrops:BeginSearch(client, target)
        end,
    })

    menu:RegisterAction("deathDrops.harvest", {
        Label = "@deathdrops.action.harvest",
        description = "@deathdrops.action.harvest.description",
        order = 19,
        Supports = function(_, target)
            return SERVER and marauth.deathDrops:RequiresHarvest(target) and !marauth.deathDrops:IsHarvested(target)
        end,
        CanRun = function(client, target)
            return ( marauth.deathDrops:CanHarvest(client, target) )
        end,
        OnRun = function(client, target)
            net.Start("marauth.entityMenu.close")
            net.Send(client)

            marauth.deathDrops:BeginHarvest(client, target)
        end,
    })

    menu:RegisterAction("deathDrops.mutilate", {
        Label = "@deathdrops.action.mutilate",
        description = "@deathdrops.action.mutilate.description",
        order = 21,
        Supports = function(_, target)
            return SERVER and marauth.deathDrops:GetBodyState(target) == MARAUTH_DEATHDROPS_STATE_CORPSE and !marauth.deathDrops:IsMutilated(target)
        end,
        CanRun = function(client, target)
            return ( marauth.deathDrops:CanMutilate(client, target) )
        end,
        OnRun = function(client, target)
            net.Start("marauth.entityMenu.close")
            net.Send(client)

            marauth.deathDrops:BeginMutilate(client, target)
        end,
    })
end

hook.Add("OnSchemaLoaded", "marauth.deathDrops.entityActions", registerActions)
registerActions()
