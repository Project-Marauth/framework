--- Weapon idle stances: standing idle sequences that replace the hold type's own idle while a given weapon is held, raised or lowered. Each character keeps its own choice per weapon and raise state, or none, and each player can switch the whole system off. Choices replicate through character data and a player SyncVar so every realm resolves the same sequence.
---@realm shared

local WHEEL = marauth.actionwheel

MARAUTH_ACTIONWHEEL_KIND_STANCE = "stance"

--- Stored character variable holding the character's stance slots: `{ [slotKey] = stanceID | false }`. A slot set to `false` means no stance there; a missing slot falls back to the first `bDefault` stance.
MARAUTH_ACTIONWHEEL_STANCE_DATA = "actionwheel.stances"

--- Player SyncVar set while the player has switched stances off.
MARAUTH_ACTIONWHEEL_STANCE_DISABLED_SYNCVAR = "actionwheel.stances.disabled"

--- Most slots one player may store choices for.
MARAUTH_ACTIONWHEEL_STANCE_MAX_SLOTS = 64

--- Action id of the wheel entry that clears a slot back to the weapon's own idle.
MARAUTH_ACTIONWHEEL_STANCE_NONE = "stance.none"

---@type table<string, table>
WHEEL.stances = WHEEL.stances or {}

---@type string[]
WHEEL.stanceOrder = WHEEL.stanceOrder or {}

--- Turns a list of strings into a set, leaving sets and nil alone.
---@param value table|string|nil
---@return table|nil set
local function toSet(value)
    if ( value == nil ) then return end
    if ( isstring(value) ) then return { [value] = true } end
    if ( !istable(value) or value[1] == nil ) then return value end

    local set = {}

    for i = 1, #value do
        set[value[i]] = true
    end

    return set
end

--- Registers a weapon idle stance.
---
--- Fields: `name`, `sequences` (candidate sequence names, the first one the model has is played), `weapons` (weapon classes, list or set), optional `holdTypes` (hold types, list or set, matched when the weapon class is not listed), optional `raised` (true for raised only, false for lowered only, nil for both), optional `classes` (set of animation classes allowed to use it), optional `bDefault` (applied to players who have not chosen anything for that slot).
---@realm shared
---@param id string Unique stance id.
---@param data table
---@return table|nil stance
function WHEEL:RegisterStance(id, data)
    if ( !isstring(id) or id == "" or !istable(data) ) then
        marauth.util:PrintError("marauth.actionwheel:RegisterStance - Invalid stance \"" .. tostring(id) .. "\"")
        return
    end

    id = string.lower(id)

    data.id = id
    data.name = data.name or id
    data.kind = MARAUTH_ACTIONWHEEL_KIND_STANCE
    data.sequences = isstring(data.sequences) and { data.sequences } or data.sequences or {}
    data.weapons = toSet(data.weapons)
    data.holdTypes = toSet(data.holdTypes)
    data.classes = toSet(data.classes)

    if ( !self.stances[id] ) then
        self.stanceOrder[#self.stanceOrder + 1] = id
    end

    self.stances[id] = data

    return data
end

--- Returns the slot key a weapon and raise state file a stance choice under: `<weapon class>.raised` or `<weapon class>.lowered`.
---@realm shared
---@param weapon Weapon
---@param bRaised boolean
---@return string slotKey
function WHEEL:GetStanceSlotKey(weapon, bRaised)
    return weapon:GetClass() .. ( bRaised and ".raised" or ".lowered" )
end

--- Returns the slot key for what a player is holding right now, the weapon, and its raise state, or nil when they hold nothing.
---@realm shared
---@param client Player
---@return string|nil slotKey
---@return Weapon|nil weapon
---@return boolean|nil bRaised
function WHEEL:GetStanceSlot(client)
    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return end

    local bRaised = client:IsWeaponRaised()

    return self:GetStanceSlotKey(weapon, bRaised), weapon, bRaised
end

--- Whether a stance applies to a weapon in a raise state, before looking at the model.
---@realm shared
---@param stance table
---@param weapon Weapon
---@param bRaised boolean
---@return boolean
function WHEEL:DoesStanceFit(stance, weapon, bRaised)
    if ( stance.raised != nil and stance.raised != bRaised ) then return false end

    local class = weapon:GetClass()
    if ( stance.weapons and stance.weapons[class] ) then return true end
    if ( stance.holdTypes and stance.holdTypes[weapon:GetHoldType()] ) then return true end

    return false
end

--- Returns the first of a stance's sequences the entity's model has, or nil when it has none or its animation class is outside the stance's `classes`.
---@realm shared
---@param entity Entity
---@param stance table
---@return string|nil sequence
function WHEEL:ResolveStanceSequence(entity, stance)
    if ( stance.classes and !stance.classes[marauth.animation:GetModelClass(entity:GetModel())] ) then return end

    for i = 1, #stance.sequences do
        if ( marauth.animation:LookupSequence(entity, stance.sequences[i]) != -1 ) then
            return stance.sequences[i]
        end
    end
end

--- Returns the stances a player could stand in with a weapon and raise state, in registration order, that their model can play.
---@realm shared
---@param client Player
---@param weapon Weapon
---@param bRaised boolean
---@return table[] stances
function WHEEL:GetStancesFor(client, weapon, bRaised)
    local result = {}

    for i = 1, #self.stanceOrder do
        local stance = self.stances[self.stanceOrder[i]]
        if ( stance and self:DoesStanceFit(stance, weapon, bRaised) and self:ResolveStanceSequence(client, stance) and hook.Run("CanPlayerSeeAction", client, stance) != false ) then
            result[#result + 1] = stance
        end
    end

    return result
end

--- Returns the stance slots of a player's current character, or an empty table when they have no character or no choices yet. Never write to the result.
---@realm shared
---@param client Player
---@return table<string, string|boolean> slots
function WHEEL:GetStanceSlots(client)
    local character = client:GetCharacter()
    if ( !character ) then return {} end

    local slots = character:GetStoredSyncVar(MARAUTH_ACTIONWHEEL_STANCE_DATA)

    return istable(slots) and slots or {}
end

--- Whether a player has switched weapon stances off.
---@realm shared
---@param client Player
---@return boolean
function WHEEL:AreStancesDisabled(client)
    return client:GetSyncVar(MARAUTH_ACTIONWHEEL_STANCE_DISABLED_SYNCVAR, false) == true
end

--- Returns the stance a player stands in with a weapon and raise state: their character's choice for that slot, else the first fitting `bDefault` stance. Nil when they switched stances off, chose none for the slot, or nothing fits.
---@realm shared
---@param client Player
---@param weapon Weapon
---@param bRaised boolean
---@return table|nil stance
function WHEEL:GetActiveStance(client, weapon, bRaised)
    if ( self:AreStancesDisabled(client) ) then return end

    local choice = self:GetStanceSlots(client)[self:GetStanceSlotKey(weapon, bRaised)]
    if ( choice == false ) then return end

    if ( isstring(choice) ) then
        local stance = self.stances[choice]
        if ( stance and self:DoesStanceFit(stance, weapon, bRaised) ) then return stance end
    end

    for i = 1, #self.stanceOrder do
        local stance = self.stances[self.stanceOrder[i]]
        if ( stance and stance.bDefault and self:DoesStanceFit(stance, weapon, bRaised) and self:ResolveStanceSequence(client, stance) ) then
            return stance
        end
    end
end

--- Returns the idle sequence a player's stance plays right now, or nil to keep the hold type's own idle.
---@realm shared
---@param client Player
---@return string|nil sequence
function WHEEL:ResolveStance(client)
    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return end

    local stance = self:GetActiveStance(client, weapon, client:IsWeaponRaised())
    if ( !stance ) then return end

    return self:ResolveStanceSequence(client, stance)
end

--- Builds the wheel's Stance slice for what the entity holds right now: a "Weapon Default" entry that clears the slot, then every stance that fits. Each entry carries `bActive` when it is what the player stands in now. Nil when the entity holds no weapon or no stance fits it.
---@realm shared
---@param client Player
---@return table|nil segment `{ id, name, items }`.
function WHEEL:BuildStanceSegment(client)
    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return end

    local bRaised = client:IsWeaponRaised()
    local stances = self:GetStancesFor(client, weapon, bRaised)
    if ( #stances == 0 ) then return end

    local active = self:GetActiveStance(client, weapon, bRaised)
    local items = {
        {
            id = MARAUTH_ACTIONWHEEL_STANCE_NONE,
            name = "@actionwheel.stance.default",
            kind = MARAUTH_ACTIONWHEEL_KIND_STANCE,
            bActive = active == nil,
        },
    }

    for i = 1, #stances do
        items[#items + 1] = {
            id = "stance." .. stances[i].id,
            name = stances[i].name,
            kind = MARAUTH_ACTIONWHEEL_KIND_STANCE,
            stance = stances[i].id,
            bActive = active == stances[i],
        }
    end

    return {
        id = "stance",
        name = bRaised and "@actionwheel.segment.stance.raised" or "@actionwheel.segment.stance.lowered",
        items = items,
    }
end
