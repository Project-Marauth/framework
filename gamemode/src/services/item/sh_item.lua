---@class marauth.item
--- Item registry and base item definition. Items are declarative tables registered once at boot and looked up by id. Each `slotData` entry inside an inventory references a definition via its `id` field; the definition is the source of truth for category, model, stack rules, lifecycle callbacks, etc. Meta accessors live in `src/services/item/sh_meta.lua`.
marauth.item = marauth.item or {}
marauth.item.stored = marauth.item.stored or {}
marauth.item.bases = marauth.item.bases or {}
marauth.item.byName = marauth.item.byName or {}
marauth.item.meta = marauth.item.meta or {}
marauth.item.meta.__index = marauth.item.meta
marauth.item.issued = marauth.item.issued or {}

---@type table<string, table<string, table>> Child definitions grouped by the base id they declare, each group keyed by child id. Lets a base registration re-parent exactly its own children instead of sweeping the whole registry, and keyed by id so a reload replacing a definition replaces its entry rather than stacking a duplicate.
marauth.item.children = marauth.item.children or {}

---@type table<string, table> Derived lookups built from the registry on first use and dropped whenever it changes.
marauth.item.lookups = marauth.item.lookups or {}

--- Drops every derived lookup cached off the registry. Called by `Register`, so a lookup only has to be correct for the registry as it stood when it was built.
---@realm shared
function marauth.item:InvalidateLookups()
    self.lookups = {}
end

--- Returns a lookup table built once from the registry and cached until the next registration. `builder` receives this service and must return the table to cache. Use for anything that would otherwise sweep `GetAll()` on a hot path.
---@realm shared
---@param key string Cache key, unique per lookup.
---@param builder fun(item: table): table Builds the lookup when it is missing.
---@return table lookup The cached lookup.
function marauth.item:GetLookup(key, builder)
    local cached = self.lookups[key]
    if ( cached ) then return cached end

    cached = builder(self)
    self.lookups[key] = cached

    return cached
end

--- Builds a fresh, unregistered item definition table. Sets only the identity fields (`id`, `name`, `description`) and attaches the item metatable so accessor methods resolve. Every gameplay field (category, model, dimensions, stack rules, lifecycle callbacks, ...) is left unset so authors can declare exactly what their item needs without inheriting silent defaults. Registration time will fill in the few structural invariants `Register` cares about (e.g. clamping `maxStack` for non-stackables).
---@realm shared
---@param id string Unique item id (lower_snake_case, plugin-prefixed).
---@param name? string Display name. Defaults to `id`.
---@param description? string Display description. Defaults to "".
---@return table definition The new item definition.
function marauth.item:New(id, name, description)
    local definition = setmetatable({}, self.meta)
    definition.id          = id
    definition.name        = name or id
    definition.description = description or ""

    return definition
end

--- Registers an item definition. Logs and rejects entries with no id; warns on duplicate ids unless we are in a Lua refresh. Treats an explicit `stackable = true` or a numeric `maxStack > 1` as stackable, forces `maxStack = 1` on non-stackables, and otherwise enforces a minimum of 5. Caches by id and by display name.
--
-- Inheritance is a metatable snapshot of the parent taken here, so two orderings have to be repaired rather than assumed: a definition naming a base that has not registered yet inherits nothing, and a base re-registering during a Lua refresh is a brand new table its existing children are not pointing at. Both are handled by `marauth.item.children`, which groups every definition under the base id it declares: registering a base re-parents exactly that group. The cost is one insert per item and one drain per base, rather than a sweep of the whole registry on every single registration.
---@realm shared
---@param itemTable table The definition produced by `marauth.item:New`.
---@return boolean success Whether registration succeeded.
function marauth.item:Register(itemTable)
    if ( !istable(itemTable) ) then
        marauth.util:PrintError("[ITEM] Register called with non-table")
        return false
    end

    if ( !isstring(itemTable.id) or itemTable.id == "" ) then
        marauth.util:PrintError("[ITEM] Register: missing or invalid id")
        return false
    end

    local bStackable = itemTable.stackable == true or ( itemTable.stackable == nil and isnumber(itemTable.maxStack) and itemTable.maxStack > 1 )
    if ( !bStackable ) then
        itemTable.stackable = false
        itemTable.maxStack = 1
    elseif ( !isnumber(itemTable.maxStack) or itemTable.maxStack < 5 ) then
        itemTable.stackable = true
        itemTable.maxStack = math.max(5, MARAUTH_DEFAULT_MAX_STACK)
    else
        itemTable.stackable = true
    end

    if ( isstring(itemTable.apparelSlot) and isstring(itemTable.equipSlot) ) then
        marauth.util:PrintWarning("[ITEM] \"" .. itemTable.id .. "\" declares both apparelSlot and equipSlot; only one is honoured")
    end

    if ( itemTable.isBase ) then
        self.bases[itemTable.id] = itemTable
    elseif ( !isstring(itemTable.base) ) then
        local defaultBase = "base_item"
        if ( isstring(itemTable.apparelSlot) ) then
            defaultBase = "base_apparel"
        elseif ( isstring(itemTable.equipSlot) ) then
            defaultBase = "base_equipment"
        elseif ( isfunction(itemTable.OnUse) ) then
            defaultBase = "base_consumable"
        end

        if ( self.stored[defaultBase] ) then
            itemTable.base = defaultBase
        end
    end

    local superseded = self.stored[itemTable.id]
    if ( superseded ) then
        local formerBase = rawget(superseded, "base")
        if ( isstring(formerBase) and self.children[formerBase] ) then
            self.children[formerBase][itemTable.id] = nil
        end
    end

    if ( isstring(itemTable.base) ) then
        local siblings = self.children[itemTable.base]
        if ( !siblings ) then
            siblings = {}
            self.children[itemTable.base] = siblings
        end

        siblings[itemTable.id] = itemTable
    end

    setmetatable(itemTable, {
        __index = ( itemTable.base != nil and self.stored[itemTable.base] ) or self.meta
    })

    self.stored[itemTable.id] = itemTable

    if ( isstring(itemTable.name) ) then
        self.byName[string.lower(itemTable.name)] = itemTable
    end

    local children = self.children[itemTable.id]
    if ( children ) then
        for _, child in pairs(children) do
            setmetatable(child, { __index = itemTable })
        end
    end

    self:InvalidateLookups()

    hook.Run("OnItemRegistered", itemTable)

    return true
end

--- Resolves an item definition by id, exact name, or pass-through table.
---@realm shared
---@param identifier string|table Item id, display name, or a definition table carrying an `id`.
---@return table|nil definition The resolved item definition, or nil when unknown.
function marauth.item:Get(identifier)
    if ( istable(identifier) and isstring(identifier.id) ) then
        return self.stored[identifier.id]
    end

    if ( !isstring(identifier) ) then return nil end

    local byId = self.stored[identifier]
    if ( byId ) then return byId end

    local byDisplay = self:GetLookup("displayNames." .. marauth.language:GetCode(), function(item)
        local names = {}

        for _, definition in pairs(item.stored) do
            local name = marauth.language:Translate(definition.name)
            if ( isstring(name) ) then names[string.lower(name)] = definition end
        end

        return names
    end)

    return self.byName[string.lower(identifier)] or byDisplay[string.lower(identifier)]
end

--- Returns a table of all registered items.
---@realm shared
---@return table stored Map of `id → definition` for every registered item.
function marauth.item:GetAll()
    return self.stored
end

--- Resolves a category id to its display name. Falls back to title-casing the id so a schema that invents a category still reads as words rather than as a raw key, which is what the spawn menu used to show.
---@realm shared
---@param category string|nil A `MARAUTH_ITEM_*` category id.
---@return string label Human-readable name, never empty.
function marauth.item:GetCategoryLabel(category)
    if ( !isstring(category) or category == "" ) then return marauth.language:Get("item.category.miscellaneous") end

    local label = MARAUTH_ITEM_CATEGORY_LABELS and MARAUTH_ITEM_CATEGORY_LABELS[category]
    if ( isstring(label) and label != "" ) then return marauth.language:Translate(label) end

    return string.upper(string.sub(category, 1, 1)) .. string.sub(category, 2)
end

--- Walks the `definition` inheritance chain via `__index` and returns a flat, ordered list of every action declared along the way. Dedupes by `name` (first-seen wins: derived items override an inherited action by re-declaring it with the same `name`). Sort key is `order`, default 50; ties keep insertion order. Actions declare `{ name, label?, order?, OnCanRun(item, origin, ctx), OnRun(item, origin, ctx) }`; `bAllowContainer = true` enables take-and-act requests through storage, using `OnReceived(entry, client, rowID)` after transfer. A false return rejects the action, optionally followed by a failure code and reason.
---@realm shared
---@param definition table An item definition table.
---@return table actions Array of action tables, deduped and sorted by order.
function marauth.item:CollectActions(definition)
    if ( !istable(definition) ) then return {} end

    local seen = {}
    local out = {}

    local node = definition
    while istable(node) and node != self.meta do
        local own = rawget(node, "actions")
        if ( istable(own) ) then
            for i = 1, #own do
                local action = own[i]
                if ( istable(action) and isstring(action.name) and !seen[action.name] ) then
                    seen[action.name] = true
                    out[#out + 1] = action
                end
            end
        end

        local mt = getmetatable(node)
        local parent = mt and mt.__index or nil
        if ( !istable(parent) ) then break end

        node = parent
    end

    table.sort(out, function(a, b)
        return ( tonumber(a.order) or 50 ) < ( tonumber(b.order) or 50 )
    end)

    return out
end

--- Loads item files from a directory. Walks `path/*` for `.lua` files and recurses into every subdirectory. Each file runs with a global `ITEM` in scope, primed via `marauth.item:New` so the metatable is attached and the id/name/description fields are set from the filename; the file then sets whatever gameplay fields it needs. Filename → id derivation strips the realm prefix (`sh_`/`sv_`/`cl_`) and the `.lua` extension.
--
-- Note: uses `path/*` rather than `path/*.lua` because `file.Find`'s pattern filters BOTH files and folders; using `*.lua` would silently drop every subdirectory and skip nested item trees (the HL2RP schema's `items/<category>/sh_*.lua` layout depends on this).
---@realm shared
---@param path string LUA-relative directory path.
---@return boolean success
function marauth.item:Include(path)
    if ( !isstring(path) or path == "" ) then
        marauth.util:PrintError("Include: Invalid path parameter provided")
        return false
    end

    if ( marauth.util:IsDirectoryUnchanged(path) ) then return true end

    if ( marauth.util:GetDeveloperMode() ) then
        marauth.util:PrintDebug("Including item files from path: " .. path)
    end

    local entries, directories = marauth.util:FindCached(path .. "/*")

    for i = 1, #directories do
        if ( directories[i] == "base" ) then
            self:Include(path .. "/" .. directories[i])
        end
    end

    for i = 1, #entries do
        local fileName = entries[i]
        if ( !string.EndsWith(fileName, ".lua") ) then continue end

        local filePath = path .. "/" .. fileName

        if ( marauth.util:IsFileUnchanged(filePath) ) then continue end

        local id = string.StripExtension(fileName)
        local prefix = string.sub(id, 1, 3)
        if ( prefix == "sh_" or prefix == "sv_" or prefix == "cl_" ) then
            id = string.sub(id, 4)
        end

        ITEM = self:New(id)

        marauth.util:PushForcedIncludes()
        marauth.util:Include(filePath, "shared")
        marauth.util:PopForcedIncludes()

        local definition = ITEM
        ITEM = nil

        if ( istable(definition) ) then
            self:Register(definition)
        end
    end

    for i = 1, #directories do
        if ( directories[i] != "base" ) then
            self:Include(path .. "/" .. directories[i])
        end
    end

    return true
end

-- ---------------------------------------------------------------------------
-- marauth.item.issued: shared resolution helpers
-- ---------------------------------------------------------------------------
-- Both the faction and the class definition may carry an `issuedItems` array. Each entry is either a bare item class id (count = 1) or a `{class = "...", count = N}` table. The two lists merge into one `{class → count}` map: faction declarations form the baseline, then class declarations layer on top: for the same class id the class count overrides the faction count outright, so a class entry is the final word on how many of that item the character should hold. Duplicated class ids within a single list sum together, so listing `"consumable_stimdose"` twice in the same faction array is identical to declaring `{class = "consumable_stimdose", count = 2}`. The server-only mint / cleanup primitives (Issue / RemoveAll / Refresh / Reconcile) live in `sv_item.lua`.

-- Pulls (class, count) from a list entry. Returns nil for malformed entries so callers can `continue` past them.
local function parseIssuedEntry(entry)
    if ( isstring(entry) and entry != "" ) then return entry, 1 end
    if ( !istable(entry) or !isstring(entry.class) or entry.class == "" ) then return nil end

    return entry.class, math.max(1, tonumber(entry.count) or 1)
end

-- Folds an array into a `{class → totalCount}` map. Same-class entries in the same list sum.
local function aggregateIssuedList(list)
    local map = {}
    if ( !istable(list) ) then return map end

    for i = 1, #list do
        local class, count = parseIssuedEntry(list[i])
        if ( class ) then
            map[class] = ( map[class] or 0 ) + count
        end
    end

    return map
end

--- Returns a `{class → count}` map describing every item the character should currently hold as part of their issued loadout. Faction items form the baseline; class items override any overlapping entry. An empty class list still inherits the faction's loadout: to opt a class out entirely, simply don't declare `issuedItems` on it.
---@realm shared
---@param character Character
---@return table merged `{class → count}` map (may be empty).
function marauth.item.issued:Resolve(character)
    if ( !istable(character) ) then return {} end

    local merged = {}

    local factionIndex = isfunction(character.GetFaction) and character:GetFaction() or 0
    if ( isnumber(factionIndex) and factionIndex > 0 ) then
        local faction = marauth.faction:GetByIndex(factionIndex)
        if ( istable(faction) ) then
            for class, count in pairs(aggregateIssuedList(faction.issuedItems)) do
                merged[class] = count
            end
        end
    end

    local classIndex = isfunction(character.GetClass) and character:GetClass() or 0
    if ( isnumber(classIndex) and classIndex > 0 ) then
        local class = marauth.class:GetByIndex(classIndex)
        if ( istable(class) ) then
            for cls, count in pairs(aggregateIssuedList(class.issuedItems)) do
                merged[cls] = count
            end
        end
    end

    return merged
end

-- ---------------------------------------------------------------------------
-- Framework bases
-- ---------------------------------------------------------------------------
-- Registered programmatically (rather than via file discovery) so the dependency order between `base_item` and its three descendants is guaranteed without file-naming gymnastics. Schemas can still ship their own base items under `items/base/`: the `base/` subdirectory shortcut in `marauth.item:Include` registers schema-side bases before any sibling that derives from them.
--
-- Each base's `actions` array contributes verbs to the standard inspect-panel action column via `marauth.item:CollectActions`. Action entries are: `{ name, label?, order?, OnCanRun(item, origin, ctx), OnRun(item, origin, ctx) }`. `ctx` carries `panel`, `rowID`, and `stackCount`; derived items can add new entries or shadow inherited ones by re-using the same `name`.
-- TODO: Move to their own respective files in the framework.

--- Whether the storage service is present and able to move rows between the backpack and an open container. Checked at action time rather than include time so a schema that strips the storage service just loses the verbs instead of erroring, and so no load-order dependency is introduced between the item and storage services.
---@realm shared
---@return boolean bAvailable True when transfers can be requested.
local function canTransferStorage()
    return istable(marauth.storage) and isfunction(marauth.storage.RequestTransfer)
end

--- Whether a container is currently open in the F1 inventory tab. Gates the Store verb so it only appears when there's somewhere to store to.
---@realm shared
---@return boolean bOpen True when a container session is on screen.
local function hasOpenContainer()
    if ( !canTransferStorage() or !isfunction(marauth.storage.GetActiveSession) ) then return false end

    return istable(marauth.storage:GetActiveSession())
end

local baseItem = marauth.item:New("base_item", "@item.base.item.name", "@item.base.item.description")
baseItem.isBase = true

baseItem.actions = {
    {
        -- Container origins only exist while the F1 tab is showing an open container, so this is the inspect-panel equivalent of double-clicking a row out of the container grid.
        name  = "Take",
        label = "@item.action.take",
        order = 5,
        OnCanRun = function(item, origin)
            return origin.kind == "container" and canTransferStorage()
        end,
        OnRun = function(item, origin, ctx)
            marauth.storage:RequestTransfer("toBackpack", ctx.rowID, nil, nil)
        end,
    },
    {
        name  = "Store",
        label = "@item.action.store",
        order = 25,
        OnCanRun = function(item, origin)
            return origin.kind == "backpack" and hasOpenContainer()
        end,
        OnRun = function(item, origin, ctx)
            marauth.storage:RequestTransfer("toContainer", ctx.rowID, nil, nil)
        end,
    },
    {
        -- Offered from equipment and apparel slots as well as the backpack: an equipped item goes to the ground in one action instead of making the player unequip it first (which a full backpack would block outright). The server releases the slot on the way out, so the unequip side effects still happen.
        name  = "Drop",
        label = "@item.action.drop",
        order = 30,
        OnCanRun = function(item, origin)
            if ( item.permanent or item.soulBound ) then return false end

            return origin.kind == "backpack" or origin.kind == "equipment" or origin.kind == "apparel"
        end,
        OnRun = function(item, origin, ctx)
            if ( origin.kind == "equipment" ) then
                return marauth.inventory:RequestDropEquipped(origin.slot, origin.miscIndex)
            end

            if ( origin.kind == "apparel" ) then
                return marauth.inventory:RequestDropWorn(origin.slot)
            end

            marauth.inventory:RequestDrop(ctx.rowID)
        end,
    },
    {
        name  = "Split",
        label = "@item.action.split",
        order = 40,
        OnCanRun = function(item, origin, ctx)
            return origin.kind == "backpack" and ( tonumber(ctx.stackCount) or 0 ) > 1
        end,
        OnRun = function(item, origin, ctx)
            marauth.inventory.OpenSplitDialog(ctx.rowID, ctx.stackCount, item)
        end,
    },
}

marauth.item:Register(baseItem)

local baseConsumable = marauth.item:New("base_consumable", "@item.base.consumable.name", "@item.base.consumable.description")
baseConsumable.isBase = true
baseConsumable.base = "base_item"

baseConsumable.actions = {
    {
        name  = "Use",
        label = "@item.action.use",
        order = 10,
        bAllowContainer = true,
        OnCanRun = function(item, origin, ctx)
            return (origin.kind == "backpack" or (origin.kind == "container" and canTransferStorage()))
                and isfunction(item.OnUse) and !ctx.bBroken and !marauth.durability:IsBroken(ctx.rowID)
        end,
        OnRun = function(item, origin, ctx)
            if ( origin.kind == "container" ) then
                return marauth.storage:RequestTransfer("toBackpack", ctx.rowID, nil, nil, "Use")
            end

            marauth.inventory:RequestUse(ctx.rowID)
        end,
        OnReceived = function(item, client, rowID)
            return marauth.item.use:Begin(client, rowID)
        end,
    },
}

marauth.item:Register(baseConsumable)

local baseEquipment = marauth.item:New("base_equipment", "@item.base.equipment.name", "@item.base.equipment.description")
baseEquipment.isBase = true
baseEquipment.base = "base_item"

baseEquipment.actions = {
    {
        name  = "Equip",
        order = 20,
        label = function(item)
            return item.equipSlot == MARAUTH_EQUIPMENT_MISC and "@item.action.equip_misc" or "@item.action.equip"
        end,
        OnCanRun = function(item, origin, ctx)
            return origin.kind == "backpack" and isstring(item.equipSlot) and !marauth.durability:IsBroken(ctx.rowID)
        end,
        OnRun = function(item, origin, ctx)
            local miscIndex = nil
            if ( item.equipSlot == MARAUTH_EQUIPMENT_MISC ) then
                miscIndex = ctx.panel:FindFirstFreeMiscIndex()
                if ( !miscIndex ) then return end
            end

            marauth.inventory:RequestEquip(ctx.rowID, item.equipSlot, miscIndex)
        end,
    },
    {
        name  = "Unequip",
        label = "@item.action.unequip",
        order = 10,
        OnCanRun = function(item, origin)
            return origin.kind == "equipment"
        end,
        OnRun = function(item, origin)
            marauth.inventory:RequestUnequip(origin.slot, origin.miscIndex)
        end,
    },
}

marauth.item:Register(baseEquipment)

local baseApparel = marauth.item:New("base_apparel", "@item.base.apparel.name", "@item.base.apparel.description")
baseApparel.isBase = true
baseApparel.base = "base_item"

baseApparel.actions = {
    {
        name  = "Wear",
        label = "@item.action.wear",
        order = 20,
        bAllowContainer = true,
        OnCanRun = function(item, origin, ctx)
            return (origin.kind == "backpack" or (origin.kind == "container" and canTransferStorage()))
                and isstring(item.apparelSlot) and !ctx.bBroken and !marauth.durability:IsBroken(ctx.rowID)
        end,
        OnRun = function(item, origin, ctx)
            if ( origin.kind == "container" ) then
                return marauth.storage:RequestTransfer("toBackpack", ctx.rowID, nil, nil, "Wear")
            end

            marauth.inventory:RequestWear(ctx.rowID, item.apparelSlot)
        end,
        OnReceived = function(item, client, rowID)
            local character = client:GetCharacter()
            local definition = marauth.item:Get(item.class)
            if ( !istable(character) or !istable(character.inventory) ) then return false, "NO_INVENTORY" end
            if ( !istable(definition) ) then return false, "UNKNOWN_ITEM" end

            local bAllowed, reason = hook.Run("CanPlayerWearItem", client, definition, rowID, definition.apparelSlot)
            if ( bAllowed == false ) then return false, "WEAR_BLOCKED", reason end

            local bSuccess, code = character.inventory:Wear(character, rowID, definition.apparelSlot)
            if ( !bSuccess ) then return false, code end

            marauth.character:Save(character)

            return true
        end,
    },
    {
        name  = "Take Off",
        label = "@item.action.take_off",
        order = 10,
        OnCanRun = function(item, origin)
            return origin.kind == "apparel"
        end,
        OnRun = function(item, origin)
            marauth.inventory:RequestUnwear(origin.slot)
        end,
    },
}

marauth.item:Register(baseApparel)

-- The framework's own item tree, holding the bases that are substantial enough to want a file each (`base_ammo`, `base_food`, `base_medical`). It loads from here rather than from the boot sequence so the four bases above are guaranteed to be registered first: each of the three names one of them as its parent, and `Register` snapshots the parent table at registration time. Schema and addon trees are mounted later, by `marauth.schema:Initialize` and `marauth.addon:Include`, so a schema can still derive from any of these.
marauth.item:Include("marauth/gamemode/src/items")
