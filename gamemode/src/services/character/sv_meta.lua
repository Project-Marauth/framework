local CHARACTER = marauth.character.meta

--- Invokes a schema-defined callback (e.g. `FACTION:OnSet`, `CLASS:OnLeave`) under `pcall` so a buggy schema definition cannot abort the surrounding transition. Errors are surfaced via `ErrorNoHalt` with the owning table's id so the broken callback is easy to pinpoint.
---@realm server
---@param definition table Owning table (faction or class).
---@param methodName string Method key to invoke.
---@param ... any Arguments to pass after the implicit `self`.
local function safeInvokeCallback(definition, methodName, ...)
    if ( !istable(definition) ) then return end

    local method = definition[methodName]
    if ( !isfunction(method) ) then return end

    local ok, err = pcall(method, definition, ...)
    if ( !ok ) then
        ErrorNoHalt("[marauth.character] " .. methodName .. " error in \"" .. tostring(definition.id or "?") .. "\": " .. tostring(err) .. "\n")
    end
end

--- Collects equipped, worn, and hidden attire row IDs without resolving their definitions, so inventory loading can hydrate them before use and character deletion can clean up every loose row.
---@realm server
---@return table ids Flat array of numeric row ids.
function CHARACTER:GetEquipmentRowIDs()
    local ids = {}

    if ( istable(self.equipment) ) then
        for _, value in pairs(self.equipment) do
            if ( isnumber(value) and value > 0 ) then
                ids[#ids + 1] = value
            elseif ( istable(value) ) then
                for _, miscRowID in pairs(value) do
                    if ( isnumber(miscRowID) and miscRowID > 0 ) then
                        ids[#ids + 1] = miscRowID
                    end
                end
            end
        end
    end

    if ( istable(self.apparel) ) then
        for _, value in pairs(self.apparel) do
            if ( isnumber(value) and value > 0 ) then
                ids[#ids + 1] = value
            end
        end
    end

    for _, rowID in ipairs(marauth.item.issued:GetStowedApparelRowIDs(self)) do
        ids[#ids + 1] = rowID
    end

    return ids
end

--- Clears every equipment / apparel slot whose row id has no `marauth.item.row` record. A slot outlives its row whenever the backing item is deleted while the loadout holding it is parked somewhere else (a schema swapping per-faction loadouts) or whenever a character save wrote the slot tables before a later delete landed. The reference is otherwise immortal: every walker that could clear it resolves the class first and bails on the miss, `marauth.item.issued:RemoveAll` can't see it as issued (the flag lives on the row), and `INVENTORY:Equip` refuses to overwrite it: so the slot stays occupied by nothing forever. Does nothing while `bSlotRowsPending` is set: until a restored character's rows are read from the database every slot looks dangling, so a class change, death or disconnect in that window would strip everything it wears. Returns the number of slots cleared so callers can decide whether a re-save / re-network is warranted.
---@realm server
---@return number cleared Number of slots dropped.
function CHARACTER:PruneDanglingSlots()
    if ( self.bSlotRowsPending ) then return 0 end

    local cleared = 0

    if ( istable(self.equipment) ) then
        for slotKey, value in pairs(self.equipment) do
            if ( istable(value) ) then
                for miscIndex, rowID in pairs(value) do
                    local clean = tonumber(rowID)
                    if ( clean and clean > 0 and !marauth.item.row:Get(clean) ) then
                        value[miscIndex] = nil
                        cleared = cleared + 1
                    end
                end
            else
                local clean = tonumber(value)
                if ( clean and clean > 0 and !marauth.item.row:Get(clean) ) then
                    self.equipment[slotKey] = nil
                    cleared = cleared + 1
                end
            end
        end
    end

    if ( istable(self.apparel) ) then
        for slotKey, rowID in pairs(self.apparel) do
            local clean = tonumber(rowID)
            if ( clean and clean > 0 and !marauth.item.row:Get(clean) ) then
                self.apparel[slotKey] = nil
                cleared = cleared + 1
            end
        end
    end

    if ( cleared > 0 ) then
        marauth.util:PrintWarning("[Character] Pruned " .. cleared .. " dangling equipment/apparel slot(s) from character " .. tostring(self.id))
    end

    return cleared
end

--- Drops every backpack grid entry naming a row that an equipment or apparel slot already holds. The grant-into-slot primitives (`INVENTORY:GrantEquipped` / `:GrantWorn`) used to mint their row with the inventory back-link still set even though the row never entered the grid, so the recovery sweep in `marauth.inventory:Restore` reclaimed it on the next load and the item rendered twice: once in its slot, once in the backpack. The primitives now mint loose rows, but characters outfitted before that fix still carry the ghost, so reconcile at load time. Detaching also clears the back-link, so the sweep won't reclaim it again. Returns the number of grid entries dropped.
---@realm server
---@return number dropped Number of duplicate grid entries removed.
function CHARACTER:PruneSlotDuplicates()
    local inventory = self.inventory
    if ( !istable(inventory) or !istable(inventory.items) ) then return 0 end

    local dropped = 0
    local ids = self:GetEquipmentRowIDs()
    for i = 1, #ids do
        local rowID = ids[i]
        if ( !inventory.items[rowID] ) then continue end

        inventory:_DetachItem(rowID)
        dropped = dropped + 1
    end

    if ( dropped > 0 ) then
        marauth.util:PrintWarning("[Character] Dropped " .. dropped .. " duplicate backpack entry/entries for equipped or worn item(s) on character " .. tostring(self.id))
    end

    return dropped
end

--- Sets the character's database id.
---@realm server
---@param id number
function CHARACTER:SetID(id)
    self.id = id
end

--- Sets the character's display name, then fires `OnCharacterRenamed(character, name, previous, actor)` when a saved character's name actually changed. Control characters and quoting characters are stripped first (see `marauth.character:StripUnsafeNameCharacters`), so no rename path can store them.
---@realm server
---@param name string
---@param actor? Player Whoever renamed them.
function CHARACTER:SetName(name, actor)
    local previous = self.name
    self.name = marauth.character:StripUnsafeNameCharacters(tostring(name))

    if ( self.name != previous and ( tonumber(self.id) or 0 ) > 0 ) then
        hook.Run("OnCharacterRenamed", self, self.name, previous, actor)
    end
end

--- Sets the character's player model and applies it to the embodying player, if any.
---@realm server
---@param model string Model path.
function CHARACTER:SetModel(model)
    self.model = Model(tostring(model))

    local client = self:GetPlayer()
    if ( IsValid(client) ) then
        client:SetModel(self.model)
        client:RefreshHands()
    end
end

--- Sets the character's declared gender. Persisted through the stored sync var so the owning client's menu previews agree with the world without a second message. On a faction whose pool has a female variant the caller is expected to swap the model too (see `/setchargender`); on a flat pool the gender is recorded but the body does not change.
---@realm server
---@param gender string `"male"` or `"female"`; any other value is rejected.
---@return boolean bSet True when the gender was accepted.
function CHARACTER:SetGender(gender)
    if ( gender != "male" and gender != "female" ) then return false end

    self:SetStoredSyncVar(MARAUTH_DATA_GENDER, gender)

    return true
end

--- Sets the character's model skin index and applies it to the embodying player, if any.
---@realm server
---@param skin number
function CHARACTER:SetSkin(skin)
    self.skin = tonumber(skin) or 0

    local client = self:GetPlayer()
    if ( IsValid(client) ) then
        client:SetSkin(self.skin)
        client:RefreshHands()
    end
end

-- Stamps the character's faction into `character.data` so a later session restores into it instead of falling back to `MARAUTH_CONFIG_DEFAULT_FACTION`. Writes the registered id rather than the numeric index (see `CHARACTER:GetPersistedFactionID`), and only touches the row when the pin actually moves, so the `SetFaction(GetFaction())` round-trip every character load performs costs no query. An index with no registered faction behind it (0, the framework default) clears the pin rather than writing junk.
local function persistFaction(character, index)
    if ( MARAUTH_CONFIG_PERSIST_FACTION == false ) then return end

    local faction = marauth.faction:GetByIndex(index)
    local id = istable(faction) and faction.id or nil
    if ( !isstring(id) ) then id = nil end

    if ( character:GetPersistedFactionID() == id ) then return end

    character.data = character.data or {}
    character.data[MARAUTH_DATA_FACTION] = id

    if ( ( tonumber(character.id) or 0 ) > 0 ) then
        marauth.character:Save(character)
    end
end

--- Sets the character's faction index and updates the embodying player's team, if any. Also pins the faction for the next session when `MARAUTH_CONFIG_PERSIST_FACTION` is on. Prefer `JoinFaction` when you need the faction-change hooks to fire.
---@realm server
---@param faction number
function CHARACTER:SetFaction(faction)
    self.faction = tonumber(faction) or 0

    persistFaction(self, self.faction)

    local client = self:GetPlayer()
    if ( IsValid(client) ) then
        client:SetTeam(self.faction)
    end
end

--- Sets the character's class index. Prefer `JoinClass` when you need the class-change hooks to fire.
---@realm server
---@param class number
function CHARACTER:SetClass(class)
    self.class = tonumber(class) or 0
end

--- Marks this character as having passed (or no longer passing) the named quiz, and persists the change. Cooldown state is left untouched: a pass implicitly retires any retake gate via `marauth.quiz:IsEligible`'s ordering (passed wins before cooldown is checked).
---@realm server
---@param quizID string
---@param bPassed boolean
function CHARACTER:SetQuizPassed(quizID, bPassed)
    if ( !isstring(quizID) or quizID == "" ) then return end

    self:SetStoredSyncVar("quiz.passed." .. quizID, bPassed == true)

    if ( isnumber(self.id) and self.id > 0 ) then
        marauth.character:Save(self)
    end
end

--- Arms a cooldown for the named quiz, expressed as seconds-from-now. Stored as an absolute unix timestamp so it survives server restarts. Pass `0` (or a negative number) to clear an active cooldown.
---@realm server
---@param quizID string
---@param secondsFromNow number
function CHARACTER:SetQuizCooldown(quizID, secondsFromNow)
    if ( !isstring(quizID) or quizID == "" ) then return end

    local seconds = tonumber(secondsFromNow) or 0
    local deadline = ( seconds > 0 ) and ( os.time() + seconds ) or 0

    self:SetSyncVar("quiz.cooldown." .. quizID, deadline)

    if ( isnumber(self.id) and self.id > 0 ) then
        marauth.character:Save(self)
    end
end

--- Broadcasts this character's current state to all clients via `character.set`, with owner-only and restricted data kept to the players allowed to see it (see `marauth.character:BroadcastNetworked`). No-ops when the character isn't currently embodied.
---@realm server
function CHARACTER:Sync()
    local client = self:GetPlayer()
    if ( !IsValid(client) ) then return end

    marauth.character:BroadcastNetworked(client, self)
end

-- Fires the `CharacterFactionTransition` interception hook for a validated faction change and runs `perform` (the actual transition body) unless a listener takes ownership. A listener that returns `true` claims the transition and MUST call `perform()` exactly once when its (possibly asynchronous) preparation completes: e.g. a schema swapping per-faction inventories before the change hooks read `character.inventory`. Returns true either way: the change is committed once validation has passed, deferred or not.
local function runFactionTransition(character, targetIndex, prevIndex, perform)
    if ( hook.Run("CharacterFactionTransition", character, targetIndex, prevIndex, perform) == true ) then
        return true
    end

    return perform()
end

--- Transitions this character into the given faction, firing the full set of faction-change hooks. Accepts either a numeric faction index or a string id. The faction's own table may expose `OnLeave(character, newIndex, prevIndex)` (called on the previous faction) and `OnSet(character, newIndex, prevIndex)` (called on the new one) for schema-level bookkeeping. Once the change is validated, the `CharacterFactionTransition` hook may take ownership of the transition (see the hook contract above `runFactionTransition`).
---@realm server
---@param value number|string Faction index or registered id.
---@return boolean bChanged True on transition, false on no-op or invalid target.
function CHARACTER:JoinFaction(value)
    local targetIndex

    if ( isnumber(value) ) then
        targetIndex = value
    elseif ( isstring(value) ) then
        local faction = marauth.faction:Get(value)
        if ( istable(faction) ) then
            targetIndex = faction.index
        end
    end

    if ( !isnumber(targetIndex) ) then return false end

    local newFaction = marauth.faction:GetByIndex(targetIndex)
    if ( !istable(newFaction) ) then return false end

    local prevIndex = self:GetFaction()
    if ( prevIndex == targetIndex ) then return false end

    local function perform()
        local prevFaction = marauth.faction:GetByIndex(prevIndex)
        safeInvokeCallback(prevFaction, "OnLeave", self, targetIndex, prevIndex)

        self:SetFaction(targetIndex)

        safeInvokeCallback(newFaction, "OnSet", self, targetIndex, prevIndex)

        hook.Run("OnCharacterFactionChanged", self, targetIndex, prevIndex)

        self:ApplyApparel()

        self:Sync()

        return true
    end

    return runFactionTransition(self, targetIndex, prevIndex, perform)
end

--- Transitions this character into the given class, firing the full set of class-change hooks. Accepts either a numeric class index or a string id. The class table may expose `OnLeave(character, newIndex, prevIndex)` and `OnSet(character, newIndex, prevIndex)` for schema-level bookkeeping.
---@realm server
---@param value number|string Class index or registered id.
---@return boolean bChanged True on transition, false on no-op or invalid target.
function CHARACTER:JoinClass(value)
    local targetIndex

    if ( isnumber(value) ) then
        targetIndex = value
    elseif ( isstring(value) ) then
        local class = marauth.class:Get(value)
        if ( istable(class) ) then
            targetIndex = class.index
        end
    end

    if ( !isnumber(targetIndex) ) then return false end

    local newClass = ( targetIndex != 0 ) and marauth.class:GetByIndex(targetIndex) or nil
    if ( targetIndex != 0 and !istable(newClass) ) then return false end

    local prevIndex = self:GetClass()
    if ( prevIndex == targetIndex ) then return false end

    local prevClass = marauth.class:GetByIndex(prevIndex)
    safeInvokeCallback(prevClass, "OnLeave", self, targetIndex, prevIndex)

    self:SetClass(targetIndex)

    safeInvokeCallback(newClass, "OnSet", self, targetIndex, prevIndex)

    hook.Run("OnCharacterClassChanged", self, targetIndex, prevIndex)

    self:ApplyApparel()

    self:Sync()

    return true
end

--- Transitions this character into the given faction and class in one pass. Compared to calling `JoinFaction` and `JoinClass` separately, this method ensures that the `OnLeave` hooks see the character in its pre-transition state and the `OnSet` hooks see the character in its post-transition state, with the full transition occurring between the two. This is important for cases where a class's `OnSet` needs to check the character's faction or vice versa. Accepts either numeric indices or string ids for both parameters, with class being optional (0 or nil for no class). When the faction dimension changes, the `CharacterFactionTransition` hook may take ownership of the (combined) transition: see the hook contract above `runFactionTransition`; class-only changes never fire it.
---@realm server
---@param factionValue number|string Faction index or registered id.
---@param classValue number|string Class index, registered id, or 0 for no class.
---@return boolean bChanged True if at least one dimension changed, false otherwise.
function CHARACTER:JoinFactionAndClass(factionValue, classValue)
    local factionIndex

    if ( isnumber(factionValue) ) then
        factionIndex = factionValue
    elseif ( isstring(factionValue) ) then
        local faction = marauth.faction:Get(factionValue)
        if ( istable(faction) ) then
            factionIndex = faction.index
        end
    end

    if ( !isnumber(factionIndex) ) then return false end

    local newFaction = marauth.faction:GetByIndex(factionIndex)
    if ( !istable(newFaction) ) then return false end

    local classIndex

    if ( isnumber(classValue) ) then
        classIndex = classValue
    elseif ( isstring(classValue) ) then
        local class = marauth.class:Get(classValue)
        if ( istable(class) ) then
            classIndex = class.index
        end
    end

    if ( !isnumber(classIndex) ) then return false end

    local newClass = ( classIndex != 0 ) and marauth.class:GetByIndex(classIndex) or nil
    if ( classIndex != 0 and !istable(newClass) ) then return false end

    local prevFactionIndex = self:GetFaction()
    local prevClassIndex = self:GetClass()
    local bFactionChanging = prevFactionIndex != factionIndex
    local bClassChanging = prevClassIndex != classIndex

    if ( !bFactionChanging and !bClassChanging ) then return false end

    local function perform()
        if ( bFactionChanging ) then
            local prevFaction = marauth.faction:GetByIndex(prevFactionIndex)
            safeInvokeCallback(prevFaction, "OnLeave", self, factionIndex, prevFactionIndex)
        end

        if ( bClassChanging ) then
            local prevClass = marauth.class:GetByIndex(prevClassIndex)
            safeInvokeCallback(prevClass, "OnLeave", self, classIndex, prevClassIndex)
        end

        if ( bFactionChanging ) then self:SetFaction(factionIndex) end
        if ( bClassChanging ) then self:SetClass(classIndex) end

        if ( bFactionChanging ) then
            safeInvokeCallback(newFaction, "OnSet", self, factionIndex, prevFactionIndex)
        end

        if ( bClassChanging ) then
            safeInvokeCallback(newClass, "OnSet", self, classIndex, prevClassIndex)
        end

        if ( bFactionChanging ) then
            hook.Run("OnCharacterFactionChanged", self, factionIndex, prevFactionIndex)
        end

        if ( bClassChanging ) then
            hook.Run("OnCharacterClassChanged", self, classIndex, prevClassIndex)
        end


        self:ApplyApparel()

        self:Sync()

        return true
    end

    if ( !bFactionChanging ) then
        return perform()
    end

    return runFactionTransition(self, factionIndex, prevFactionIndex, perform)
end

-- ---------------------------------------------------------------------------
-- Bodygroup / appearance recompute
-- ---------------------------------------------------------------------------
-- Driven from `src/hooks/sv_hooks.lua` on wear / unwear / equip / unequip / spawn.

-- Resolver shortcut so the appearance/loadout helpers below stay terse. Forwards to the marauth.item.row primitive added alongside the normalized API; kept as a tiny local for readability at call sites.
local function definitionForRow(rowID)
    return marauth.item.row:GetDefinition(rowID)
end

-- Fixed precedence order used by `resolveEquipmentPlayerModel`. Walking the equipment table via `pairs` would expose Lua's undefined hash order, so an explicit list pins the winner when (rare) multi-item overrides collide. Armor first matches the "body suit dominates" intuition.
local PLAYER_MODEL_SLOT_ORDER = {
    MARAUTH_EQUIPMENT_ARMOR,
    MARAUTH_EQUIPMENT_PRIMARY,
    MARAUTH_EQUIPMENT_SECONDARY,
    MARAUTH_EQUIPMENT_TERTIARY,
    MARAUTH_EQUIPMENT_MISC,
}

-- Walks equipment in `PLAYER_MODEL_SLOT_ORDER` and returns the first equipped item whose definition declares a non-empty `playerModel`. Schemas should normally declare the field on at most one item per loadout; this priority just keeps the outcome deterministic when more than one tries.
local function resolveEquipmentPlayerModel(character)
    local equipment = character.equipment
    if ( !istable(equipment) ) then return nil end

    for i = 1, #PLAYER_MODEL_SLOT_ORDER do
        local slotKey = PLAYER_MODEL_SLOT_ORDER[i]
        local value = equipment[slotKey]

        if ( slotKey == MARAUTH_EQUIPMENT_MISC and istable(value) ) then
            for j = 1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE do
                local definition = definitionForRow(value[j])
                if ( istable(definition) and isstring(definition.playerModel) and definition.playerModel != "" ) then
                    return definition.playerModel
                end
            end
        elseif ( isnumber(value) and value > 0 ) then
            local definition = definitionForRow(value)
            if ( istable(definition) and isstring(definition.playerModel) and definition.playerModel != "" ) then
                return definition.playerModel
            end
        end
    end

    return nil
end

--- Resets every bodygroup on the embodying player's model to 0 so a stale value from a previously-worn item never leaks into the recompute. Iterates by count instead of `SetBodyGroups("")` since the latter no-ops on an empty string. Used by flag-on / flag-off and other identity transitions to clear the slate before the new faction / class baseline is laid down.
---@realm server
function CHARACTER:ResetBodygroups()
    local client = self:GetPlayer()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local count = client:GetNumBodyGroups() or 0
    for i = 0, count - 1 do
        client:SetBodygroup(i, 0)
    end
end

--- Recomputes the embodying player's model + bodygroup state. Equipment items may override the wearer's model via `ITEM.playerModel`; precedence when multiple equipment slots try to override it is fixed (armor, primary, secondary, tertiary, misc), and with no override the character's persisted `model` field is restored. Bodygroups are then re-applied in layers (faction baseline, class overlay, worn apparel, equipment overlay) so the visible state is fully reconstructed from current data. Every layer is a `bodygroups` / `playerBodygroups` table keyed by bodygroup name and resolved against the live model, so an entry naming a bodygroup the model doesn't have is skipped and an item authored for one model is inert on every other. Idempotent and safe to call on every wear / unwear / equip / unequip, and on every faction / class transition; the reset to zero plus deterministic layering guarantees no stale value leaks across transitions. Fires `OnCharacterApparelApplied(character, client)` once the model and bodygroups are in place, for anything a model derives from its bodygroups. No-ops when the character isn't currently embodied.
---@realm server
function CHARACTER:ApplyApparel()
    local client = self:GetPlayer()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local overrideModel = resolveEquipmentPlayerModel(self)
    local targetModel = overrideModel or self.activeModel or self:GetModel()
    if ( isstring(targetModel) and targetModel != "" and client:GetModel() != targetModel ) then
        client:SetModel(targetModel)
    end

    self:ResetBodygroups()

    local faction = marauth.faction:GetByIndex(self:GetFaction())
    if ( istable(faction) ) then
        marauth.util:ApplyBodygroups(client, faction.bodygroups, self)
    end

    local class = marauth.class:GetByIndex(self:GetClass())
    if ( istable(class) ) then
        marauth.util:ApplyBodygroups(client, class.bodygroups, self)
    end

    for _, definition in self:IterApparel() do
        if ( istable(definition) and istable(definition.playerBodygroups) ) then
            marauth.util:ApplyBodygroups(client, definition.playerBodygroups, self)
        end
    end

    for _, _, definition in self:IterEquipment() do
        if ( istable(definition) and istable(definition.playerBodygroups) ) then
            marauth.util:ApplyBodygroups(client, definition.playerBodygroups, self)
        end
    end

    marauth.appearance:ApplyHair(client, self)
    marauth.appearance:ApplyBust(client, self)

    marauth.appearance:PublishProxyColors(self)
    client:RefreshHands()

    hook.Run("OnCharacterApparelApplied", self, client)
end

-- ---------------------------------------------------------------------------
-- Loadout / damage protection
-- ---------------------------------------------------------------------------
-- Driven from `src/hooks/sv_hooks.lua` on spawn / equip / unequip / damage. Items declare their backing SWEP via `ITEM.class`; per-hitgroup damage protection lives under `ITEM.damageReduction` (apparel) or `ITEM.hitGroupReduction` (armor) as additive reductions, or under `ITEM.hitGroupMultiplier` as a multiplicative damage-taken scale.

-- Resolves the SWEP class for an item definition, or nil when the item shouldn't produce a weapon entity. Filters on `weapons.GetStored` so definitions whose SWEP class isn't installed on this server (mod mismatch) silently skip rather than error.
local function weaponClassFor(definition)
    if ( !istable(definition) ) then return nil end

    local class = definition.class
    if ( !isstring(class) or class == "" ) then return nil end
    if ( !weapons.GetStored(class) ) then return nil end

    return class
end

-- Sums the reduction an item contributes for a hitgroup. Both schema field names are accepted; an item providing only one of them stays working without renames in the schema. The value is the fraction of damage removed, so `0.15` is a 15% reduction; see `multiplierFor` for the inverted phrasing.
local function reductionFor(definition, hitgroup)
    if ( !istable(definition) ) then return 0 end

    local total = 0

    local apparel = definition.damageReduction
    if ( istable(apparel) ) then
        local v = tonumber(apparel[hitgroup])
        if ( v ) then total = total + v end
    end

    local armor = definition.hitGroupReduction
    if ( istable(armor) ) then
        local v = tonumber(armor[hitgroup])
        if ( v ) then total = total + v end
    end

    return total
end

-- Asks for protection one particular row adds on top of its definition, through `GetItemRowDamageReduction(definition, rowID, hitgroup)`. A schema uses it for anything stored on the row rather than the item type, such as a lining sewn into one jacket. Counts towards the same additive total and cap as `damageReduction`.
local function rowReductionFor(definition, rowID, hitgroup)
    if ( !istable(definition) or !rowID ) then return 0 end

    return math.max(0, tonumber(hook.Run("GetItemRowDamageReduction", definition, rowID, hitgroup)) or 0)
end

-- Reads the damage-taken multiplier an item declares for a hitgroup under `ITEM.hitGroupMultiplier`. This is the inverse phrasing of `reductionFor`: the value is the fraction of damage that still lands, so `0.15` means the wearer takes 15% damage (an 85% reduction) and `1` means none at all. Multipliers stack multiplicatively rather than additively, so two items can never sum their way to accidental immunity. Returns 1 when the item declares nothing, letting callers multiply unconditionally.
local function multiplierFor(definition, hitgroup)
    if ( !istable(definition) ) then return 1 end

    local scales = definition.hitGroupMultiplier
    if ( !istable(scales) ) then return 1 end

    local value = tonumber(scales[hitgroup])
    if ( !value ) then return 1 end

    return math.Clamp(value, 0, 1)
end

-- Builds the set of SWEP classes backed by a registered item. Item ids and SWEP classes don't coincide (item id is the filename-derived `weapon_tfa_ins2_glock17`, SWEP class is the `ITEM.class` field e.g. `tfa_ins2_glock17`), so the registry has to be inverted rather than indexed by the player's weapon class.
local function buildManagedClasses()
    local managedClasses = {}

    for _, definition in pairs(marauth.item:GetAll() or {}) do
        local class = weaponClassFor(definition)
        if ( class ) then managedClasses[class] = true end
    end

    return managedClasses
end

--- Strips managed weapons that are no longer equipped, preserving live weapons and unmanaged tools.
local function stripManagedWeapons(client, equippedClasses)
    local managedClasses = marauth.item:GetLookup("managedWeaponClasses", buildManagedClasses)

    local owned = client:GetWeapons()
    for i = 1, #owned do
        local weapon = owned[i]
        if ( !IsValid(weapon) ) then continue end

        local class = weapon:GetClass()
        if ( managedClasses[class] and !equippedClasses[class] ) then
            client:StripWeapon(class)
        end
    end
end

-- Reads the magazine a row remembers, as `(clip1, clip2)`, or nil when it has never carried one. A freshly minted row (a purchase, an issued loadout, a world drop) remembers nothing, which is what tells `ApplyLoadout` to hand the weapon out with the engine's default ammo instead of an empty gun.
local function storedClipFor(rowID)
    local data = marauth.item.row:GetData(rowID)

    local clip1 = tonumber(data.clip1)
    if ( !clip1 or clip1 < 0 ) then return nil end

    local clip2 = tonumber(data.clip2)
    if ( clip2 and clip2 < 0 ) then clip2 = nil end

    return clip1, clip2
end

--- Snapshots the live magazine of the weapon backing an equipped row into that row's data blob, so the count survives the SWEP being taken off the player and handed back. No-op for rows whose item declares no SWEP, whose weapon the player isn't carrying, or whose weapon has no magazine at all (melee, tools, anything firing straight from reserve). Reserve ammo is deliberately not captured: it lives in the player's ammo pool and is shared by every weapon of that ammo type, so it is not the row's to own. Skips the write when nothing moved, since the strip / re-give behind every equip would otherwise queue an UPDATE per weapon per action.
---@realm server
---@param rowID number The equipped row to snapshot.
function CHARACTER:CaptureWeaponClip(rowID)
    local client = self:GetPlayer()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local class = weaponClassFor(marauth.item.row:GetDefinition(rowID))
    if ( !class ) then return end

    local weapon = client:GetWeapon(class)
    if ( !IsValid(weapon) ) then return end

    local clip1 = weapon:Clip1()
    if ( !isnumber(clip1) or clip1 < 0 ) then return end

    local clip2 = weapon:Clip2()
    if ( !isnumber(clip2) or clip2 < 0 ) then clip2 = nil end

    local data = marauth.item.row:GetData(rowID)
    if ( data.clip1 == clip1 and data.clip2 == clip2 ) then return end

    data.clip1 = clip1
    data.clip2 = clip2

    marauth.item.row:UpdateData(rowID, data)
end

--- Snapshots the magazine of every weapon this character currently has equipped. Call it at any point where the weapons are about to leave the player (the loadout strip, death, disconnect) so what the rows remember is what was actually in the guns.
---@realm server
function CHARACTER:CaptureWeaponClips()
    for _, _, _, rowID in self:IterEquipment() do
        self:CaptureWeaponClip(rowID)
    end
end

-- Writes a remembered magazine onto a freshly given weapon. The count is applied twice: once now, and once on the next tick, because a SWEP base is free to fill its own magazine from `Primary.DefaultClip` during its `Initialize` / first `Deploy`, which lands after the `Give` call returns. Nothing can have been fired in between (deploy time outlives a tick), so the second write can only ever overwrite the base's default, never the player's shooting.
local function restoreWeaponClip(weapon, clip1, clip2)
    if ( !IsValid(weapon) ) then return end

    weapon:SetClip1(clip1)
    if ( clip2 ) then weapon:SetClip2(clip2) end

    timer.Simple(0, function()
        if ( !IsValid(weapon) ) then return end

        weapon:SetClip1(clip1)
        if ( clip2 ) then weapon:SetClip2(clip2) end
    end)
end

--- Reconciles equipped weapons without recreating retained SWEPs, preserving selection and live weapon state. Broken rows are excluded and newly granted weapons recover their stored magazines.
---@realm server
function CHARACTER:ApplyLoadout()
    local client = self:GetPlayer()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    self:CaptureWeaponClips()

    local equippedClasses = {}
    for _, _, definition, rowID in self:IterEquipment() do
        local class = weaponClassFor(definition)
        if ( class and !marauth.durability:IsBroken(rowID) ) then
            equippedClasses[class] = true
        end
    end

    stripManagedWeapons(client, equippedClasses)

    for _, _, definition, rowID in self:IterEquipment() do
        if ( marauth.durability:IsBroken(rowID) ) then continue end

        local class = weaponClassFor(definition)
        if ( !class or client:HasWeapon(class) ) then continue end

        local clip1, clip2 = storedClipFor(rowID)

        local weapon = client:Give(class, clip1 != nil)
        if ( !IsValid(weapon) ) then return end

        if ( isfunction(weapon.OnInventoryLoadout) ) then
            weapon:OnInventoryLoadout(rowID)
        end

        if ( !clip1 ) then continue end

        restoreWeaponClip(weapon, clip1, clip2)
    end
end

--- Returns the damage multiplier for `hitgroup` after folding in every protection this character's worn apparel and equipped armor contribute. 1.0 means no reduction; 0.0 means immune. `damageReduction` / `hitGroupReduction` values, plus whatever `GetItemRowDamageReduction` adds for a particular row, are summed, capped at `MARAUTH_CONFIG_DAMAGE_REDUCTION_CAP`, and subtracted from 1; `hitGroupMultiplier` values multiply into the result afterwards, so an item can express its protection either way and the two mix without one clobbering the other. Broken pieces contribute nothing at all, which is what makes wearing a plate down actually matter rather than being cosmetic. Computed on demand: the iteration covers at most six apparel slots and one armor slot, so the per-hit cost is negligible and we don't cache.
---@realm server
---@param hitgroup number HITGROUP_* enum.
---@return number scale Multiplier in `[0, 1]`.
function CHARACTER:GetDamageScale(hitgroup)
    local total = 0
    local scale = 1

    for _, definition, rowID in self:IterApparel() do
        if ( marauth.durability:IsBroken(rowID) ) then continue end

        total = total + reductionFor(definition, hitgroup) + rowReductionFor(definition, rowID, hitgroup)
        scale = scale * multiplierFor(definition, hitgroup)
    end

    local armorDefinition, armorRowID = self:GetEquippedItem(MARAUTH_EQUIPMENT_ARMOR)
    if ( istable(armorDefinition) and !marauth.durability:IsBroken(armorRowID) ) then
        total = total + reductionFor(armorDefinition, hitgroup) + rowReductionFor(armorDefinition, armorRowID, hitgroup)
        scale = scale * multiplierFor(armorDefinition, hitgroup)
    end

    local cap = math.Clamp(tonumber(MARAUTH_CONFIG_DAMAGE_REDUCTION_CAP) or 1, 0, 1)

    return math.max(0, 1 - math.min(total, cap)) * scale
end

-- ---------------------------------------------------------------------------
-- Inventory attachment
-- ---------------------------------------------------------------------------
-- Driven from `src/hooks/sv_hooks.lua` on `OnCharacterLoaded` and
-- from `src/services/character/sv_net.lua` during character creation.
-- The static `marauth.inventory:Save` / `:Restore` helpers in
-- `src/services/inventory/sv_inventory.lua` remain the persistence primitives;
-- these methods own the per-character wiring on top of them.

--- Creates a fresh inventory, persists it, and links it to this character. Writes the new id into `character.invID` (FK number) and parks the live instance under `character.inventory`.
---@realm server
---@param callback? function Invoked with `(success, inventoryOrError)`.
function CHARACTER:CreateInventory(callback)
    local inventory = marauth.inventory:Create()

    marauth.inventory:Save(inventory, function(success, result)
        if ( !success ) then
            marauth.util:PrintError("[INVENTORY] CreateInventory: save failed: " .. tostring(result))
            if ( isfunction(callback) ) then callback(false, result) end
            return
        end

        self.invID     = inventory:GetID()
        self.inventory = inventory

        if ( isnumber(self.id) and self.id > 0 ) then
            marauth.character:Save(self)
        end

        if ( isfunction(callback) ) then callback(true, inventory) end
    end)
end

--- Resolves the inventory for this character, creating one if `invID` isn't set. Restores via `marauth.inventory:Restore` when the FK is present, falling back to `CreateInventory` if the row is missing or restore failed. Equipped and worn rows are read in the same pass; if that read fails, the slots are kept as they are rather than cleared.
---@realm server
---@param callback? function Invoked with `(success, inventoryOrError)`.
function CHARACTER:LoadInventory(callback)
    if ( istable(self.inventory) ) then
        if ( isfunction(callback) ) then callback(true, self.inventory) end
        return
    end

    local invID = tonumber(self.invID)
    if ( !invID or invID <= 0 ) then
        return self:CreateInventory(callback)
    end

    marauth.inventory:Restore(invID, function(success, inventory)
        if ( !success ) then
            marauth.util:PrintWarning("[INVENTORY] LoadInventory: restore of inventory " .. tostring(invID) .. " failed; creating fresh")
            return self:CreateInventory(callback)
        end

        self.inventory = inventory

        marauth.item.row:HydrateMany(self:GetEquipmentRowIDs(), function(bHydrated)
            if ( bHydrated ) then
                self.bSlotRowsPending = nil
                self:PruneDanglingSlots()
            else
                marauth.util:PrintWarning("[Character] Could not read the equipped and worn items of character " .. tostring(self.id) .. "; keeping its slots as saved")
            end

            if ( self:PruneSlotDuplicates() > 0 ) then
                marauth.inventory:Save(inventory)
            end

            if ( isfunction(callback) ) then callback(true, inventory) end
        end)
    end)
end

-- ---------------------------------------------------------------------------
-- Inventory shortcuts (server mutations)
-- ---------------------------------------------------------------------------
-- Parallel to `PLAYER:GiveItem` / `TakeItem` / etc. for code paths that hold a Character without a live Player (offline mutations, schema cron, admin tools).

--- Adds `count` items of `class` to this character's backpack.
---@realm server
---@param class string
---@param count? number Defaults to 1.
---@param data? table
---@return boolean bSuccess
---@return table rowIDs
---@return string|nil code Failure code: `NO_INVENTORY`, `UNKNOWN_CLASS`, or `NO_SPACE`.
function CHARACTER:GiveItem(class, count, data)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, {}, "NO_INVENTORY" end

    return inventory:AddItem(class, count, data)
end

--- Removes up to `count` items of `class` from this character's backpack.
---@realm server
---@param class string
---@param count? number Defaults to 1.
---@return boolean bSuccess
---@return table rowIDs
---@return string|nil code Failure code: `NO_INVENTORY`, `UNKNOWN_CLASS`, or `NOT_ENOUGH`.
function CHARACTER:TakeItem(class, count)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, {}, "NO_INVENTORY" end

    return inventory:RemoveItem(class, count)
end

--- Grants and equips an item in one call, skipping the backpack.
---@realm server
---@param class string
---@param slotKey string
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@param data? table
---@return boolean bSuccess
---@return number|nil rowID
---@return string|nil code
function CHARACTER:GiveItemEquipped(class, slotKey, miscIndex, data)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, nil, "NO_INVENTORY" end

    return inventory:GrantEquipped(self, class, slotKey, miscIndex, data)
end

--- Grants and wears an item in one call, skipping the backpack.
---@realm server
---@param class string
---@param slotKey string
---@param data? table
---@return boolean bSuccess
---@return number|nil rowID
---@return string|nil code
function CHARACTER:GiveItemWorn(class, slotKey, data)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, nil, "NO_INVENTORY" end

    return inventory:GrantWorn(self, class, slotKey, data)
end
