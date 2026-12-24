---@class CHARACTER
--- A player character: persisted identity plus its in-memory equipment, apparel and sync state.
local CHARACTER = marauth.character.meta

function CHARACTER:__tostring()
    return string.format("Character [%s][%s]", tostring(self.id or "unsaved"), self.name or "Unknown")
end

--- Returns the character's database ID, or 0 when unsaved.
---@realm shared
---@return number
function CHARACTER:GetID()
    return tonumber(self.id) or 0
end

--- Returns the character's display name.
---@realm shared
---@return string
function CHARACTER:GetName()
    return tostring(self.name)
end

--- Returns the character's persisted player model path.
---@realm shared
---@return string
function CHARACTER:GetModel()
    return tostring(self.model)
end

--- Returns the character's model skin index.
---@realm shared
---@return number
function CHARACTER:GetSkin()
    return tonumber(self.skin) or 0
end

--- Returns how many seconds this character has been played in total: the banked `playTime` plus the running session when it is embodied. Sessions run on `CurTime`, which the client keeps close to the server's, so the same call reads the same total on both realms.
---@realm shared
---@return number seconds Total seconds played, fractional while a session runs.
function CHARACTER:GetPlayTime()
    local banked = tonumber(self.playTime) or 0
    local start = tonumber(self.playStart)
    if ( !start ) then return banked end

    return banked + math.max(0, CurTime() - start)
end

--- Folds the running session into `playTime` and restarts the session from now, leaving the total unchanged. Does nothing when no session is running.
---@realm shared
function CHARACTER:BankPlayTime()
    local start = tonumber(self.playStart)
    if ( !start ) then return end

    local now = CurTime()
    self.playTime = ( tonumber(self.playTime) or 0 ) + math.max(0, now - start)
    self.playStart = now
end

--- Banks the running session and stops counting. Called when the character is put down, before it is saved.
---@realm shared
function CHARACTER:StopPlayTime()
    self:BankPlayTime()
    self.playStart = nil
end

--- Returns the character's faction index.
---@realm shared
---@return number
function CHARACTER:GetFaction()
    return tonumber(self.faction) or 0
end

--- Returns the character's faction table, or nil when the faction index is invalid. The faction table is the authoritative source of faction data (name, description, models, etc.) and is shared across all characters in that faction.
---@realm shared
---@return table|nil faction
function CHARACTER:GetFactionTable()
    return marauth.faction:GetByIndex(self:GetFaction())
end

--- Returns the registered faction id this character is pinned to by faction persistence, or nil when nothing is pinned (persistence disabled, or the character has never had a faction set). The id string rather than the numeric index is what gets stored: indices are handed out in registration order, so a schema that adds or removes a faction file would otherwise silently move every stored character into whoever now sits at that index.
---@realm shared
---@return string|nil
function CHARACTER:GetPersistedFactionID()
    local id = self:GetStoredSyncVar(MARAUTH_DATA_FACTION, nil)
    if ( !isstring(id) or id == "" ) then return nil end

    return id
end

--- Resolves the pinned faction to a live faction index, or 0 when nothing is pinned or the stored id is no longer registered. Read by the character restore to decide what a row comes back as; a stale id resolves to 0 so the caller falls back to the schema default rather than guessing.
---@realm shared
---@return number index Faction index, or 0 when unresolved.
function CHARACTER:GetPersistedFaction()
    local id = self:GetPersistedFactionID()
    if ( !id ) then return 0 end

    local faction = marauth.faction:Get(id)
    if ( !istable(faction) ) then return 0 end

    return tonumber(faction.index) or 0
end

--- Returns the character's class index, or 0 when classless.
---@realm shared
---@return number
function CHARACTER:GetClass()
    return tonumber(self.class) or 0
end

--- Returns the character's class table, or nil when the class index is invalid. The class table is the authoritative source of class data (name, description, models, etc.) and is shared across all characters in that class.
---@realm shared
---@return table|nil class
function CHARACTER:GetClassTable()
    return marauth.class:GetByIndex(self:GetClass())
end

--- True when the character's current role is marked to fall back to the schema default on death through `bResetOnDeath`, declared on the class or on the faction (where it covers every class under it). The class is consulted first and its value wins outright, so a faction that resets wholesale can still carry one class through death by declaring the opposite value, and vice versa.
---@realm shared
---@return boolean bReset True when death should return the character to the default faction / class.
function CHARACTER:ShouldResetOnDeath()
    local class = self:GetClassTable()
    if ( istable(class) and class.bResetOnDeath != nil ) then
        return class.bResetOnDeath == true
    end

    local faction = self:GetFactionTable()

    return istable(faction) and faction.bResetOnDeath == true
end

--- True when the character's role re-opens the spawn picker after a respawn, declared as `bSelectSpawnOnRespawn` on the class or on the faction (where it covers every class under it). The class is consulted first and its value wins outright, so a faction that re-picks wholesale can still pin one class to a fixed post, and vice versa. The character-load picker is deliberately not gated by this: any role with spawn data for the map offers it.
---@realm shared
---@return boolean bSelect True when a respawn should re-open the spawn picker.
function CHARACTER:ShouldSelectSpawnOnRespawn()
    local class = self:GetClassTable()
    if ( istable(class) and class.bSelectSpawnOnRespawn != nil ) then
        return class.bSelectSpawnOnRespawn == true
    end

    local faction = self:GetFactionTable()

    return istable(faction) and faction.bSelectSpawnOnRespawn == true
end

-- Fields carried by `character.set`. A deliberate whitelist rather than the whole character: the live `inventory` instance holds the entire items map (and grows with the backpack), and `character.set` is broadcast to every client and re-sent by the join backfill and the client repair sweep. Serialising the inventory into all of those pushed the re-send payloads toward the engine's per-message ceiling, where they were dropped outright and a late joiner never resolved. No client reads another player's inventory, equipment, or apparel off the networked character (every consumer resolves those against `marauth.client`'s own copy, fed separately by `inventory.sync`), so none of it belongs on the wire here.
local NETWORKED_FIELDS = {
    "id", "steamID64", "name", "model", "skin",
    "faction", "class", "createTime", "lastUse", "playTime", "playStart", "invID", "data",
}

-- Data keys that never travel in a snapshot: the server works with them, or their own addon sends them to whoever needs them.
local UNNETWORKED_DATA = {
    issuedApparel = true,
    tutorials = true,
    recognition = true,
    citizenID = true,
    lastZone = true,
}

--- Whether one `character.data` key may reach `recipient` in this character's `character.set` snapshot. A key registered through `marauth.character:RegisterPrivateData` reaches only the owner. A key last written through `SetStoredSyncVar` with a RECIPIENTS or RECIPIENTS_OMIT strategy reaches only the players that write reached, the same rule `marauth.sync:SendAll` applies to entity SyncVars. Everything else is public.
---@realm shared
---@param key string The data key.
---@param recipient? Player The client the snapshot is for; nil stands for any player who is neither the owner nor named by a restriction.
---@param owner? Player The character's player when the caller already has it, saving a lookup per key.
---@return boolean bVisible
function CHARACTER:IsDataVisibleTo(key, recipient, owner)
    local bRecipient = marauth.util:IsValidPlayer(recipient) and IsValid(recipient)

    if ( marauth.character:IsPrivateData(key) ) then
        return bRecipient and recipient == ( owner or self:GetPlayer() )
    end

    local rule = self.dataRestrictions and self.dataRestrictions[key]
    if ( !rule ) then return true end

    local bListed = bRecipient and rule.set[recipient:SteamID64()] == true

    if ( rule.bOmit ) then return !bListed end

    return bListed
end

--- Every player named by a RECIPIENTS or RECIPIENTS_OMIT restriction on this character's data. Those players may see a different snapshot from everyone else, so the broadcast sends them their own.
---@realm server
---@return table listed Map of SteamID64 to true.
function CHARACTER:GetDataRestrictedPlayers()
    local listed = {}
    if ( !istable(self.dataRestrictions) ) then return listed end

    for _, rule in pairs(self.dataRestrictions) do
        for steamID64 in pairs(rule.set) do
            listed[steamID64] = true
        end
    end

    return listed
end

--- Builds the slim character table sent over `character.set`. Copies only the whitelisted identity fields, leaving the live inventory and the equipment / apparel maps behind so the payload stays small and constant-sized regardless of how full the backpack is. Data keys `recipient` may not see (see `IsDataVisibleTo`) are left out, so other clients never receive the owner's balances or any other private value. The result shares nested tables with the live character and is meant to be written to a message at once, never kept or changed.
---@realm shared
---@param recipient? Player The client the snapshot is for; nil builds the public view.
---@return table networked The projection to serialise.
function CHARACTER:GetNetworked(recipient)
    local networked = {}

    for i = 1, #NETWORKED_FIELDS do
        local key = NETWORKED_FIELDS[i]
        networked[key] = self[key]
    end

    if ( istable(self.data) ) then
        local owner = recipient and self:GetPlayer() or nil
        local data = {}

        for key, value in pairs(self.data) do
            if ( !UNNETWORKED_DATA[key] and self:IsDataVisibleTo(key, recipient, owner) ) then
                data[key] = value
            end
        end

        networked.data = data
    end

    return networked
end

--- Reads a transient (non-persisted) sync variable, returning `default` when unset.
---@realm shared
---@param key string
---@param default any
---@return any
function CHARACTER:GetSyncVar(key, default)
    self.tempData = self.tempData or {}

    local val = self.tempData[key]
    if ( val != nil ) then return val end

    return default
end

--- Reads a persisted (stored) sync variable from `character.data`, returning `default` when unset.
---@realm shared
---@param key string
---@param default any
---@return any
function CHARACTER:GetStoredSyncVar(key, default)
    self.data = self.data or {}

    local val = self.data[key]
    if ( val != nil ) then return val end

    return default
end

--- True if this character has previously passed the named quiz. Persisted via `quiz.passed.<quizID>` in `character.data`. Used by `marauth.quiz:IsEligible` and by external gates (class picker, faction transitions) to read pass state without poking the data table directly.
---@realm shared
---@param quizID string
---@return boolean
function CHARACTER:HasPassedQuiz(quizID)
    if ( !isstring(quizID) or quizID == "" ) then return false end

    return self:GetStoredSyncVar("quiz.passed." .. quizID, false) == true
end

--- Returns the cooldown deadline (`os.time()` value) at which this character may retake the named quiz, or 0 when no cooldown is active. Cooldowns are only set after a fail: a pass never arms one.
---@realm shared
---@param quizID string
---@return number deadline Unix timestamp; 0 means no cooldown.
function CHARACTER:GetQuizCooldown(quizID)
    if ( !isstring(quizID) or quizID == "" ) then return 0 end

    return tonumber(self:GetSyncVar("quiz.cooldown." .. quizID, 0)) or 0
end

--- True if the cooldown for the named quiz is still in effect right now.
---@realm shared
---@param quizID string
---@return boolean
function CHARACTER:HasQuizCooldown(quizID)
    return self:GetQuizCooldown(quizID) > os.time()
end

--- Resolves the character's gender. The gender picked at creation is persisted in `character.data` and wins outright: it is the character's identity, so it has to survive a flag-on that moves them onto a faction whose model pool has no female variant (masked or uniformed rosters). Characters created before the field existed have nothing stored, so they fall back to matching their model against every registered faction's `models.female` list, and read as `"male"` when it appears in none.
---@realm shared
---@return string gender `"male"` or `"female"`.
function CHARACTER:GetGender()
    local stored = self:GetStoredSyncVar(MARAUTH_DATA_GENDER, nil)
    if ( stored == "male" or stored == "female" ) then return stored end

    local ownModel = self.model
    if ( !isstring(ownModel) ) then return "male" end

    return marauth.faction:IsFemaleModel(ownModel, self:GetFactionTable()) and "female" or "male"
end

--- Returns the marauth_items.id currently occupying an equipment slot on this character, or nil when the slot is empty. The misc branch (`slotKey == MARAUTH_EQUIPMENT_MISC`) requires a `miscIndex` (1..N).
---@realm shared
---@param slotKey string
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return number|nil rowID
function CHARACTER:GetEquipment(slotKey, miscIndex)
    if ( !istable(self.equipment) ) then return nil end

    if ( slotKey == MARAUTH_EQUIPMENT_MISC ) then
        local list = self.equipment[MARAUTH_EQUIPMENT_MISC]
        return istable(list) and tonumber(list[tonumber(miscIndex) or 0]) or nil
    end

    return tonumber(self.equipment[slotKey])
end

--- Writes the row id currently occupying an equipment slot. Pass nil (or 0) to clear. Lazily allocates the equipment table / misc array so callers don't have to seed defaults.
---@realm shared
---@param slotKey string
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@param rowID? number Pass nil or 0 to clear the slot.
function CHARACTER:SetEquipment(slotKey, miscIndex, rowID)
    self.equipment = self.equipment or {}
    local clean = (rowID and tonumber(rowID)) or nil
    if ( clean == 0 ) then clean = nil end

    if ( slotKey == MARAUTH_EQUIPMENT_MISC ) then
        self.equipment[MARAUTH_EQUIPMENT_MISC] = self.equipment[MARAUTH_EQUIPMENT_MISC] or {}
        self.equipment[MARAUTH_EQUIPMENT_MISC][tonumber(miscIndex) or 0] = clean
    else
        self.equipment[slotKey] = clean
    end
end

--- Returns the marauth_items.id currently occupying an apparel slot, or nil when empty.
---@realm shared
---@param slotKey string
---@return number|nil rowID
function CHARACTER:GetApparel(slotKey)
    if ( !istable(self.apparel) ) then return nil end

    return tonumber(self.apparel[slotKey])
end

--- Writes the row id currently occupying an apparel slot. Pass nil (or 0) to clear.
---@realm shared
---@param slotKey string
---@param rowID? number Pass nil or 0 to clear the slot.
function CHARACTER:SetApparel(slotKey, rowID)
    self.apparel = self.apparel or {}
    local clean = (rowID and tonumber(rowID)) or nil
    if ( clean == 0 ) then clean = nil end
    self.apparel[slotKey] = clean
end

-- ---------------------------------------------------------------------------
-- Equipment / apparel resolvers (rowID → class → definition → data)
-- ---------------------------------------------------------------------------
-- Equipment and apparel slots store bare rowIDs; getting from there to a class string, then to the registered item definition, then to per-instance data is a multi-step walk every caller used to repeat. These helpers collapse it.
--
-- Realm note: on the server, class resolution goes through `marauth.item.row` (the authoritative cache). On the client, that cache doesn't exist: the server ships a `character.itemClasses` bridge map alongside the inventory payload (see `inventory.sync` in `sv_meta.lua`'s `NetworkToClient`), keyed by rowID, and the lookup chases that.

-- Resolves a class string for a rowID on whatever realm we're in. Returns "" when the row isn't known (cache miss server-side, bridge map miss client-side) so callers can use a single `class == ""` check.
local function resolveClassForRow(character, rowID)
    rowID = tonumber(rowID)
    if ( !rowID or rowID <= 0 ) then return "" end

    if ( SERVER ) then
        if ( !marauth.item or !marauth.item.row ) then return "" end

        local class = marauth.item.row:GetClass(rowID)
        return isstring(class) and class or ""
    end

    local classes = character.itemClasses
    if ( !istable(classes) ) then return "" end

    local class = classes[rowID] or classes[tostring(rowID)]

    return isstring(class) and class or ""
end

--- Resolves the class id for whatever currently sits in an equipment slot. Returns "" when the slot is empty or the bridge map / item.row cache doesn't know the row.
---@realm shared
---@param slotKey string
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return string class Class id, or "" when empty / unknown.
function CHARACTER:GetEquipmentClass(slotKey, miscIndex)
    return resolveClassForRow(self, self:GetEquipment(slotKey, miscIndex))
end

--- Resolves the class id for whatever currently sits in an apparel slot.
---@realm shared
---@param slotKey string
---@return string class Class id, or "" when empty / unknown.
function CHARACTER:GetApparelClass(slotKey)
    return resolveClassForRow(self, self:GetApparel(slotKey))
end

--- Full resolver for an equipment slot: returns the registered item definition plus the rowID and per-instance data in one call. The per-instance `data` blob is server-authoritative: on the client this is always `nil` (the inventory payload doesn't ship row data, only the class bridge map).
---@realm shared
---@param slotKey string
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return table|nil definition Registered item definition, or nil when the slot is empty / row unknown.
---@return number|nil rowID The row id.
---@return table|nil data Per-instance extras (server only; nil on client).
function CHARACTER:GetEquippedItem(slotKey, miscIndex)
    local rowID = self:GetEquipment(slotKey, miscIndex)
    if ( !rowID or rowID <= 0 ) then return nil end

    local class = resolveClassForRow(self, rowID)
    if ( class == "" ) then return nil end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return nil end

    local data = SERVER and marauth.item.row:GetData(rowID) or nil

    return definition, rowID, data
end

--- Full resolver for an apparel slot. Same semantics as `GetEquippedItem`.
---@realm shared
---@param slotKey string
---@return table|nil definition
---@return number|nil rowID
---@return table|nil data
function CHARACTER:GetWornItem(slotKey)
    local rowID = self:GetApparel(slotKey)
    if ( !rowID or rowID <= 0 ) then return nil end

    local class = resolveClassForRow(self, rowID)
    if ( class == "" ) then return nil end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return nil end

    local data = SERVER and marauth.item.row:GetData(rowID) or nil

    return definition, rowID, data
end

--- Iterates every populated equipment slot, including each occupied misc index. Hides the `MARAUTH_EQUIPMENT_MISC` table-of-rowIDs branch that every walker used to handle by hand.
---
--- Yields `(slotKey, miscIndex, definition, rowID, data)`. `miscIndex` is nil for non-misc slots. `definition` may be nil when the row's class isn't registered: callers that need only registered items should `continue` on that.
---@realm shared
---@return function iterator Iterator suitable for generic `for`.
function CHARACTER:IterEquipment()
    local equipment = self.equipment
    if ( !istable(equipment) ) then return function() return nil end end

    local work = {}
    for slotKey, value in pairs(equipment) do
        if ( slotKey == MARAUTH_EQUIPMENT_MISC and istable(value) ) then
            for miscIndex = 1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE do
                local rowID = tonumber(value[miscIndex])
                if ( rowID and rowID > 0 ) then
                    work[#work + 1] = { slotKey = slotKey, miscIndex = miscIndex, rowID = rowID }
                end
            end
        elseif ( isnumber(value) and value > 0 ) then
            work[#work + 1] = { slotKey = slotKey, miscIndex = nil, rowID = value }
        end
    end

    local i = 0

    return function()
        i = i + 1
        local entry = work[i]
        if ( !entry ) then return nil end

        local class = resolveClassForRow(self, entry.rowID)
        local definition = ( class != "" ) and marauth.item:Get(class) or nil
        local data = SERVER and marauth.item.row:GetData(entry.rowID) or nil

        return entry.slotKey, entry.miscIndex, definition, entry.rowID, data
    end
end

--- Iterates every populated apparel slot. Yields `(slotKey, definition, rowID, data)`.
---@realm shared
---@return function iterator Iterator suitable for generic `for`.
function CHARACTER:IterApparel()
    local apparel = self.apparel
    if ( !istable(apparel) ) then return function() return nil end end

    local work = {}
    for slotKey, rowID in pairs(apparel) do
        local clean = tonumber(rowID)
        if ( clean and clean > 0 ) then
            work[#work + 1] = { slotKey = slotKey, rowID = clean }
        end
    end

    local i = 0

    return function()
        i = i + 1
        local entry = work[i]
        if ( !entry ) then return nil end

        local class = resolveClassForRow(self, entry.rowID)
        local definition = ( class != "" ) and marauth.item:Get(class) or nil
        local data = SERVER and marauth.item.row:GetData(entry.rowID) or nil

        return entry.slotKey, definition, entry.rowID, data
    end
end

--- First free misc slot index in `[1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE]`, or nil when every misc slot is occupied. Used by NPCs and the inspect-panel "Equip (misc)" action that need to hand an item to whatever slot's open.
---@realm shared
---@return number|nil
function CHARACTER:GetFreeMiscIndex()
    local list = self.equipment and self.equipment[MARAUTH_EQUIPMENT_MISC]
    for i = 1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE do
        if ( !istable(list) or !list[i] or list[i] <= 0 ) then
            return i
        end
    end

    return nil
end

--- Returns an array of misc indices currently holding rows. Order is ascending.
---@realm shared
---@return table indices Array of numeric indices.
function CHARACTER:GetUsedMiscIndices()
    local list = self.equipment and self.equipment[MARAUTH_EQUIPMENT_MISC]
    if ( !istable(list) ) then return {} end

    local used = {}
    for i = 1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE do
        local rowID = tonumber(list[i])
        if ( rowID and rowID > 0 ) then used[#used + 1] = i end
    end

    return used
end

-- The player each character was last found on, so `CHARACTER:GetPlayer` checks one player instead of walking all of them. Weak keys, so a dropped character takes its entry with it.
local owners = setmetatable({}, { __mode = "k" })

--- Resolves the player currently embodying this character, if any. Matches by `character.id`, so unsaved (id == 0) characters always return nil.
---@realm shared
---@return Player|nil
function CHARACTER:GetPlayer()
    local selfId = tonumber(self.id) or 0
    if ( selfId == 0 ) then return nil end

    local known = owners[self]
    if ( known and IsValid(known) ) then
        local char = known:GetCharacter()
        if ( istable(char) and ( tonumber(char.id) or 0 ) == selfId ) then
            return known
        end
    end

    for _, client in player.Iterator() do
        local char = client:GetCharacter()
        if ( istable(char) and ( tonumber(char.id) or 0 ) == selfId ) then
            owners[self] = client
            return client
        end
    end

    owners[self] = nil

    return nil
end

--- Returns the character's inventory, if it has one. Inventories are lazily loaded on demand, so this may return nil until the inventory is accessed for the first time, at which point it'll be cached on the character table for subsequent calls.
---@realm shared
---@return table|nil
function CHARACTER:GetInventory()
    if ( istable(self.inventory) ) then return self.inventory end

    local charId = tonumber(self.id) or 0
    if ( charId == 0 ) then return nil end

    local inventory = marauth.inventory:Load(charId)
    self.inventory = inventory

    return inventory
end

CHARACTER.GetInv = CHARACTER.GetInventory

-- ---------------------------------------------------------------------------
-- Inventory shortcuts (shared reads)
-- ---------------------------------------------------------------------------
-- Parallel to the helpers on `PLAYER`: for code paths (e.g. offline bookkeeping, schema cron jobs) that hold a Character handle without a live Player.

--- True when this character holds at least one row of `class` in their backpack.
---@realm shared
---@param class string
---@return boolean
function CHARACTER:HasItem(class)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false end

    return inventory:ContainsItem(class)
end

--- Number of rows of `class` in this character's backpack.
---@realm shared
---@param class string
---@return number
function CHARACTER:CountItem(class)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return 0 end

    return inventory:CountItem(class)
end

--- True when this character's backpack has room for `count` items of `class`.
---@realm shared
---@param class string
---@param count? number Defaults to 1.
---@return boolean
function CHARACTER:HasSpaceFor(class, count)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false end

    return inventory:HasSpaceForItem(class, count)
end

--- Sets a synchronization variable for the character.
---@realm server
---@param key string
---@param value any
---@param syncType? number One of `marauth.sync.enums.TYPE.*`; defaults to ALL.
---@param recipientArg? any Recipient list, position, or omit target depending on `syncType`.
function CHARACTER:SetSyncVar(key, value, syncType, recipientArg)
    self.tempData = self.tempData or {}
    self.tempData[key] = value

    if ( SERVER ) then
        if ( syncType == nil ) then syncType = marauth.sync.enums.TYPE.ALL end

        local charID = self:GetID()

        if ( syncType == marauth.sync.enums.TYPE.ALL or syncType == marauth.sync.enums.TYPE.RECIPIENTS ) then
            net.Start("marauth.character.syncvar")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)

            if ( syncType == marauth.sync.enums.TYPE.RECIPIENTS and recipientArg or nil ) then
                net.Send(syncType == marauth.sync.enums.TYPE.RECIPIENTS and recipientArg or nil)
            else
                net.Broadcast()
            end
        elseif ( syncType == marauth.sync.enums.TYPE.PAS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.character.syncvar")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.SendPAS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.PVS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.character.syncvar")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.SendPVS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.RECIPIENTS_OMIT ) then
            net.Start("marauth.character.syncvar")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.SendOmit(recipientArg)
        end
    end
end

--- Sets a persisted (stored) synchronization variable on `character.data`, networking the change to recipients per `syncType`. The whole character is only sent again when the value became visible to other players than before, or when a PAS or PVS update left distant players behind. Then fires `CharacterStoredSyncVarChanged(character, key, value, previous)`.
---@realm server
---@param key string
---@param value any
---@param syncType? number One of `marauth.sync.enums.TYPE.*`; defaults to ALL.
---@param recipientArg? any Recipient list, position, or omit target depending on `syncType`.
function CHARACTER:SetStoredSyncVar(key, value, syncType, recipientArg)
    self.data = self.data or {}
    local previous = self.data[key]
    self.data[key] = value

    if ( SERVER ) then
        if ( syncType == nil ) then syncType = marauth.sync.enums.TYPE.ALL end

        local bRestrictionChanged = self:SetDataRestriction(key, syncType, recipientArg)
        local charID = self:GetID()

        if ( syncType == marauth.sync.enums.TYPE.RECIPIENTS ) then
            local target = recipientArg
            if ( !marauth.util:IsValidPlayer(target) and !istable(target) ) then target = {} end

            net.Start("marauth.character.syncvar.stored")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.Send(target)
        elseif ( syncType == marauth.sync.enums.TYPE.ALL ) then
            net.Start("marauth.character.syncvar.stored")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.Broadcast()
        elseif ( syncType == marauth.sync.enums.TYPE.PAS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.character.syncvar.stored")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.SendPAS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.PVS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.character.syncvar.stored")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.SendPVS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.RECIPIENTS_OMIT ) then
            net.Start("marauth.character.syncvar.stored")
                net.WriteInt(charID, 32)
                net.WriteString(key)
                net.WriteType(value)
            net.SendOmit(recipientArg)
        end

        if ( bRestrictionChanged or syncType == marauth.sync.enums.TYPE.PAS or syncType == marauth.sync.enums.TYPE.PVS ) then
            self:Sync()
        end
    end

    hook.Run("CharacterStoredSyncVarChanged", self, key, value, previous)
end

--- Records who may see a stored data key in this character's `character.set` snapshots. RECIPIENTS keeps the key to its recipients and RECIPIENTS_OMIT hides it from them; every other strategy makes it public again. Held in memory only, so a key that must stay private across restarts belongs in `marauth.character:RegisterPrivateData` as well.
---@realm server
---@param key string
---@param syncType number One of `marauth.sync.enums.TYPE.*`.
---@param recipientArg any The recipient(s) the write was sent with.
---@return boolean bChanged Whether a different set of players may see the key now.
function CHARACTER:SetDataRestriction(key, syncType, recipientArg)
    local types = marauth.sync.enums.TYPE
    if ( syncType != types.RECIPIENTS and syncType != types.RECIPIENTS_OMIT ) then
        local bRestricted = self.dataRestrictions != nil and self.dataRestrictions[key] != nil
        if ( bRestricted ) then self.dataRestrictions[key] = nil end

        return bRestricted
    end

    local set = {}
    if ( marauth.util:IsValidPlayer(recipientArg) ) then
        set[recipientArg:SteamID64()] = true
    elseif ( istable(recipientArg) ) then
        for i = 1, #recipientArg do
            if ( marauth.util:IsValidPlayer(recipientArg[i]) ) then set[recipientArg[i]:SteamID64()] = true end
        end
    end

    local bOmit = syncType == types.RECIPIENTS_OMIT
    self.dataRestrictions = self.dataRestrictions or {}

    local previous = self.dataRestrictions[key]
    self.dataRestrictions[key] = { set = set, bOmit = bOmit }

    if ( !previous or previous.bOmit != bOmit or table.Count(previous.set) != table.Count(set) ) then return true end

    for steamID64 in pairs(set) do
        if ( !previous.set[steamID64] ) then return true end
    end

    return false
end

--- Sets a persisted data key that only the character's own player is told about, the stored counterpart of `SetLocalSyncVar`. Nobody else receives it, neither as an update nor in any later `character.set` snapshot. Works while the owner is offline: the value is stored and reaches them on their next load.
---@realm server
---@param key string
---@param value any
function CHARACTER:SetLocalStoredSyncVar(key, value)
    local client = self:GetPlayer()

    self:SetStoredSyncVar(key, value, marauth.sync.enums.TYPE.RECIPIENTS, IsValid(client) and client or {})
end

--- Sets a synchronization variable for the local player.
---@realm server
---@param key string
---@param value any
function CHARACTER:SetLocalSyncVar(key, value)
    self:SetSyncVar(key, value, marauth.sync.enums.TYPE.RECIPIENTS, self:GetPlayer())
end
