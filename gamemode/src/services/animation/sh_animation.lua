---@class marauth.animation
--- Player animation registry, model-class resolver, and weapon raise/holdtype plumbing. Hook delegates live in `src/services/animation/sh_hook.lua`; the shipped activity tables live one-per-class under `src/services/animation/classes/`.
---@field stored table<string, table> Registered animation class tables keyed by lowercased class identifier.
---@field translations table<string, string> Lowercased model path -> animation class identifier bindings.
---@field holdTypeTranslator table<string, string> Maps raw weapon hold type strings to the canonical 8 buckets.
---@field holdTypes table<string, table> Hold types added through `RegisterHoldType`, keyed by lowercased name, each `{ fallback = string, activities = table<string, table> }`.
marauth.animation = marauth.animation or {}
marauth.animation.stored = marauth.animation.stored or {}
marauth.animation.translations = marauth.animation.translations or {}
marauth.animation.holdTypes = marauth.animation.holdTypes or {}

--- Maps raw weapon `:GetHoldType()` strings into the canonical 8 buckets the activity tables are keyed by. Mirrors Parallax's `HOLDTYPE_TRANSLATOR`. Addons can extend this table directly for custom hold types.
---@realm shared
marauth.animation.holdTypeTranslator = marauth.animation.holdTypeTranslator or {
    [""]         = "normal",
    ["physgun"]  = "smg",
    ["ar2"]      = "ar2",
    ["crossbow"] = "shotgun",
    ["rpg"]      = "rpg",
    ["slam"]     = "grenade",
    ["grenade"]  = "grenade",
    ["fist"]     = "melee",
    ["melee2"]   = "melee",
    ["passive"]  = "normal",
    ["knife"]    = "melee",
    ["duel"]     = "pistol",
    ["camera"]   = "smg",
    ["magic"]    = "normal",
    ["revolver"] = "pistol",
}

local DEFAULT_HOLDTYPE = "normal"
local DEFAULT_CLASS = "citizen_male"

--- Returns a registered hold type's activities for one class with every key it leaves out read from the class's fallback subtable. The result is cached per class and rebuilt only when the fallback subtable changes, so the active table keeps one identity between refreshes.
---@realm shared
---@param registered table Entry from `marauth.animation.holdTypes`.
---@param class string Animation class identifier.
---@param fallbackTable? table The class's subtable for the fallback hold type.
---@return table activities Activity subtable for the class.
local function getMergedActivities(registered, class, fallbackTable)
    local own = registered.activities[class]
    if ( !istable(fallbackTable) ) then return own end

    registered.merged = registered.merged or {}

    local cached = registered.merged[class]
    if ( cached and cached.source == fallbackTable ) then
        return cached.value
    end

    local value = setmetatable(table.Copy(own), { __index = fallbackTable })
    registered.merged[class] = { source = fallbackTable, value = value }

    return value
end

--- Registers (or replaces) an animation class table. The table should map holdtype strings (`"normal"`, `"pistol"`, `"smg"`, etc.) to subtables of `[ACT_MP_*] = {loweredActivity, raisedActivity}` plus optional scalar keys (`shoot`, `reload`, `land`, `flinch`, `vehicle`, and `turnLeft` / `turnRight`, the gesture sequences that time a standing player's feet turning to catch up with the view: a name, a list of names, or a map of turn angles to names; a model's `turncurves` keyvalues give each gesture's rotation curve).
---@realm shared
---@param class string Class identifier (e.g. `"metrocop"`).
---@param definition table Activity subtable.
---@return boolean bSuccess True when the class was registered.
function marauth.animation:Register(class, definition)
    if ( !isstring(class) or class == "" ) then
        marauth.util:PrintError("animation:Register: class must be a non-empty string")
        return false
    end

    if ( !istable(definition) ) then
        marauth.util:PrintError("animation:Register: definition must be a table")
        return false
    end

    self.stored[string.lower(class)] = definition

    timer.Simple(0, function()
        self:RefreshClassPlayers(string.lower(class))
    end)

    return true
end

--- Rebuilds the active table of every player whose model plays the given class, so a class registered again (a schema file saved in a running game) takes effect without a weapon switch or respawn. Both realms rebuild their own copy, since the server only sends a refresh when the class or hold type changed.
---@realm shared
---@param class string Lowercase class identifier.
function marauth.animation:RefreshClassPlayers(class)
    for _, client in player.Iterator() do
        if ( IsValid(client) and self:GetModelClass(client:GetModel()) == class ) then
            self:RefreshActiveTable(client)
        end
    end
end

--- Registers (or replaces) a hold type beyond the canonical 8. Weapons whose `:GetHoldType()` returns `holdType` keep it instead of being translated into a bucket. Each animation class plays its own `[holdType]` subtable when it has one, then the subtable given here in `activities`, then its `fallback` subtable, then `"normal"`. A subtable given in `activities` only needs the keys that differ: any activity or scalar key it leaves out (running, crouching, `land`, `shoot`) is read from the class's `fallback` subtable. Classes may be registered before or after this call.
---@realm shared
---@param holdType string Hold type name (e.g. `"flashlight"`).
---@param fallback? string Hold type played by classes with no activities for this one. Defaults to `"normal"`.
---@param activities? table<string, table> Animation class identifier -> activity subtable, laid out like the subtables passed to `Register`.
---@return boolean bSuccess True when the hold type was registered.
function marauth.animation:RegisterHoldType(holdType, fallback, activities)
    if ( !isstring(holdType) or holdType == "" ) then
        marauth.util:PrintError("animation:RegisterHoldType: hold type must be a non-empty string")
        return false
    end

    if ( fallback != nil and ( !isstring(fallback) or fallback == "" ) ) then
        marauth.util:PrintError("animation:RegisterHoldType: fallback must be a non-empty string when given")
        return false
    end

    if ( activities != nil and !istable(activities) ) then
        marauth.util:PrintError("animation:RegisterHoldType: activities must be a table when given")
        return false
    end

    holdType = string.lower(holdType)
    fallback = string.lower(fallback or DEFAULT_HOLDTYPE)

    if ( fallback == holdType ) then
        fallback = DEFAULT_HOLDTYPE
    end

    local byClass = {}
    for class, definition in pairs(activities or {}) do
        if ( isstring(class) and istable(definition) ) then
            byClass[string.lower(class)] = definition
        end
    end

    self.holdTypes[holdType] = {
        fallback = fallback,
        activities = byClass
    }

    self.holdTypeTranslator[holdType] = holdType

    return true
end

--- Binds a model path to an animation class. Class must already be registered.
---@realm shared
---@param model string Model path.
---@param class string Registered animation class.
---@return boolean bSuccess True when the binding was applied.
function marauth.animation:SetModelClass(model, class)
    if ( !isstring(model) or model == "" ) then return false end
    if ( !isstring(class) or class == "" ) then return false end

    class = string.lower(class)

    if ( !self.stored[class] ) then
        marauth.util:PrintError("animation:SetModelClass: class '" .. class .. "' is not registered")
        return false
    end

    self.translations[string.lower(model)] = class

    return true
end

--- Resolves a model path to an animation class via the three-tier lookup: 1. Explicit `translations[model]` binding. 2. Filename pattern (`female`/`alyx`/`mossman` -> citizen_female, `/player/`/`/pm/` -> player). 3. Fallback to `citizen_male`.
---@realm shared
---@param model string Model path.
---@return string class Animation class identifier.
function marauth.animation:GetModelClass(model)
    if ( !isstring(model) or model == "" ) then return DEFAULT_CLASS end

    model = string.lower(model)

    local explicit = self.translations[model]
    if ( explicit ) then return explicit end

    if ( string.find(model, "/player/", 1, true) or string.find(model, "/pm_", 1, true) or string.find(model, "/pm/", 1, true) ) then
        return "player"
    end

    if ( string.find(model, "female", 1, true) or string.find(model, "alyx", 1, true) or string.find(model, "mossman", 1, true) ) then
        return "citizen_female"
    end

    return DEFAULT_CLASS
end

--- Resolves the canonical hold type for the player's active weapon. Reads `weapon:GetHoldType()`, runs it through `holdTypeTranslator`, and falls back to `"normal"` when no weapon is held.
---@realm shared
---@param client Player Player whose active weapon to inspect.
---@return string holdType Canonical hold type.
function marauth.animation:GetHoldType(client)
    if ( !IsValid(client) ) then return DEFAULT_HOLDTYPE end

    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return DEFAULT_HOLDTYPE end

    local raw = isfunction(weapon.GetHoldType) and weapon:GetHoldType() or weapon.HoldType
    if ( !isstring(raw) ) then return DEFAULT_HOLDTYPE end

    raw = string.lower(raw)

    return self.holdTypeTranslator[raw] or raw
end

--- Plays a list of sequences one after another: the current one until it ends (a looping one until it wraps round), then another from the list, never the same twice running. The order is worked out from the player's entity index and how many have played, so every realm and every client picks the same one. A list of one plays that one.
---@realm shared
---@param client Player Player being animated.
---@param list string[] Sequence names.
---@return string sequence The sequence to play now.
function marauth.animation:CycleList(client, list)
    if ( #list < 2 ) then return list[1] end

    local clientTable = client:GetTable()
    local cycles = clientTable.marauthCycles

    if ( !cycles ) then
        cycles = setmetatable({}, {__mode = "k"})
        clientTable.marauthCycles = cycles
    end

    local state = cycles[list]
    if ( !state ) then
        state = {index = client:EntIndex() % #list + 1, last = 0, turns = 0}
        cycles[list] = state
    end

    if ( client:GetSequence() != self:LookupSequence(client, list[state.index]) ) then
        state.last = 0
        return list[state.index]
    end

    local cycle = client:GetCycle()

    if ( cycle < state.last - 0.5 or cycle >= 0.999 ) then
        state.turns = state.turns + 1
        state.index = ( state.index + ( client:EntIndex() + state.turns ) % ( #list - 1 ) ) % #list + 1
        cycle = 0
    end

    state.last = cycle

    return list[state.index]
end

--- Picks the lowered or raised activity for the player based on raise state. Accepts a two-element array `{lowered, raised}`, a nested array `{{l1, l2}, raised}` (the lowered set played in turn through `CycleList`, and the same for a raised set), or a scalar. Lets weapons override via `SWEP:GetWeaponRaisedActivity` and broadcasts a `GetWeaponRaisedActivity` hook for global overrides.
---@realm shared
---@param client Player Player whose raise state to read.
---@param act number The original `ACT_MP_*` activity (used by overrides).
---@param activityData number|string|table Activity entry from the class table.
---@return number|string activity Resolved activity (engine `ACT_*` or sequence name).
function marauth.animation:ResolveActivity(client, act, activityData)
    if ( !istable(activityData) ) then
        return activityData
    end

    local clientTable = client:GetTable()
    local bRaised = client:IsWeaponRaised()

    local cache = clientTable.marauth.resolveCache
    if ( cache and cache.act == act and cache.bRaised == bRaised and cache.data == activityData ) then
        return istable(cache.value) and self:CycleList(client, cache.value) or cache.value
    end

    local lowered = activityData[1]
    local raised = activityData[2] or lowered

    local resolved

    if ( !bRaised ) then
        resolved = lowered
    else
        local weapon = client:GetActiveWeapon()
        local holdType = self:GetHoldType(client)
        local override

        local loweredNow = istable(lowered) and self:CycleList(client, lowered) or lowered
        local raisedNow = istable(raised) and self:CycleList(client, raised) or raised

        if ( IsValid(weapon) and isfunction(weapon.GetWeaponRaisedActivity) ) then
            override = weapon:GetWeaponRaisedActivity(client, act, loweredNow, raisedNow, activityData, holdType)
        end

        if ( override == nil ) then
            override = hook.Run("GetWeaponRaisedActivity", client, weapon, act, loweredNow, raisedNow, activityData, holdType)
        end

        if ( override != nil ) then
            resolved = override
        else
            resolved = raised
        end
    end

    clientTable.marauth.resolveCache = {
        act = act,
        bRaised = bRaised,
        data = activityData,
        value = resolved,
    }

    return istable(resolved) and self:CycleList(client, resolved) or resolved
end

--- Returns the flinch gesture sequence for a model class + hitgroup.
---@realm shared
---@param modelClass string Animation class identifier.
---@param hitGroup number `HITGROUP_*` constant.
---@return string|nil gesture Sequence name, or nil when the class has no flinch entry.
function marauth.animation:GetFlinchGesture(modelClass, hitGroup)
    local classData = self.stored[modelClass]
    if ( !classData or !classData.flinch ) then return nil end

    local gesture = classData.flinch[hitGroup]
    if ( istable(gesture) ) then
        return gesture[math.random(#gesture)]
    end

    return gesture
end

--- Plays a gesture sequence in a gesture slot, by sequence id or name (e.g. "flinchheadgest1", "gesture_shoot_smg1"). `AddVCDSequenceToGestureSlot` takes the sequence itself, so sequences without an activity play as well.
---@realm shared
---@param client Player Player to play the gesture on.
---@param slot number `GESTURE_SLOT_*`.
---@param anim number|string|table Activity number, sequence name, or table of names.
---@param bAutoKill? boolean Pass false to keep the gesture playing (defaults to true).
function marauth.animation:PlayGesture(client, slot, anim, bAutoKill)
    if ( !IsValid(client) ) then return end
    if ( anim == nil ) then return end

    if ( bAutoKill == nil ) then bAutoKill = true end

    if ( istable(anim) ) then
        anim = anim[math.random(#anim)]
    end

    if ( isnumber(anim) ) then
        if ( anim == ACT_INVALID or anim == -1 ) then return end

        client:AddVCDSequenceToGestureSlot(slot, anim, 0, bAutoKill)
        return
    end

    if ( !isstring(anim) or anim == "" ) then return end

    local seq = client:LookupSequence(anim)
    if ( seq == -1 ) then return end

    client:AddVCDSequenceToGestureSlot(slot, seq, 0, bAutoKill)
end

--- Resolves the per-player active activity table (the `[holdtype]` subtable of the player's class). Cached on `client.marauth.animations`; recomputed by the server hooks whenever model or hold type changes.
---@realm shared
---@param client Player Player whose active table to resolve.
---@return table|nil animTable Active activity subtable, or nil when none is cached.
function marauth.animation:GetActiveTable(client)
    if ( !IsValid(client) ) then return nil end

    local clientTable = client:GetTable()
    local bucket = clientTable.marauth

    return bucket and bucket.animations or nil
end

--- Resolves a per-character animation override from the player's class or faction definition, class taking priority. Override tables mirror the registered class layout: a holdtype key (`"normal"`, `"pistol"`, ...) maps to the activity subtable. Returns the subtable for the active hold type, or nil if neither definition supplies one. Server-only: the server is authoritative and ships the resolved override to clients via `animation.refresh`, since the client's character record may lag behind a faction/class transition by a tick.
---@realm server
---@param client Player Player whose character class/faction to inspect.
---@param holdType string Canonical hold type.
---@return table|nil override Activity subtable override, or nil when no definition supplies one.
function marauth.animation:GetDefinitionOverride(client, holdType)
    if ( !IsValid(client) ) then return nil end
    if ( !isfunction(client.GetCharacter) ) then return nil end

    local character = client:GetCharacter()
    if ( !character ) then return nil end

    if ( !isstring(holdType) or holdType == "" ) then holdType = DEFAULT_HOLDTYPE end

    local classIndex = character:GetClass()
    if ( classIndex != 0 ) then
        local classDef = marauth.class:GetByIndex(classIndex)
        if ( istable(classDef) and istable(classDef.animations) and istable(classDef.animations[holdType]) ) then
            return classDef.animations[holdType]
        end
    end

    local factionIndex = character:GetFaction()
    if ( factionIndex != 0 ) then
        local factionDef = marauth.faction:GetByIndex(factionIndex)
        if ( istable(factionDef) and istable(factionDef.animations) and istable(factionDef.animations[holdType]) ) then
            return factionDef.animations[holdType]
        end
    end

    return nil
end

--- Writes the cached `(animations, animClass, holdType)` triple onto the player. Used by both `RefreshActiveTable` (server-side derivation) and the client-side network receiver in `src/services/animation/sh_net.lua`. When an `override` subtable is supplied (resolved server-side from `CLASS.animations[holdType]` / `FACTION.animations[holdType]`), it replaces the model class's holdtype subtable wholesale; the model's animation class still supplies any non-overridden hold types.
---@realm shared
---@param client Player Player to write the cache onto.
---@param class string Animation class identifier.
---@param holdType string Canonical hold type.
---@param override? table Resolved override subtable, or nil for no override.
function marauth.animation:ApplyActiveTable(client, class, holdType, override)
    if ( !IsValid(client) ) then return end
    if ( !isstring(class) or class == "" ) then return end

    if ( !isstring(holdType) or holdType == "" ) then holdType = DEFAULT_HOLDTYPE end

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    local bucket = clientTable.marauth

    if ( istable(override) ) then
        bucket.animations = override
    else
        local classTable = self.stored[class]
        local registered = self.holdTypes[holdType]

        if ( classTable and classTable[holdType] ) then
            bucket.animations = classTable[holdType]
        elseif ( registered and registered.activities[class] ) then
            bucket.animations = getMergedActivities(registered, class, classTable and classTable[registered.fallback])
        elseif ( registered and classTable and classTable[registered.fallback] ) then
            bucket.animations = classTable[registered.fallback]
        elseif ( classTable and classTable[DEFAULT_HOLDTYPE] ) then
            bucket.animations = classTable[DEFAULT_HOLDTYPE]
        else
            bucket.animations = nil
        end
    end

    bucket.animClass = class
    bucket.holdType = holdType
    bucket.animOverride = istable(override) and override or nil
end

--- Recomputes the player's animation class + hold type, applies the cache locally, and (server-side) broadcasts to all clients so they mirror the selection. Called by the loadout / weapon-switch / model-change hooks; safe to call manually after changing a player's model. The broadcast is skipped when nothing clients were last told has changed: a weapon switch reaches this twice and a noclip toggle changes none of it, and a client that missed the first telling asks for everyone's state itself when the player's entity appears.
---@realm shared
---@param client Player Player to refresh.
function marauth.animation:RefreshActiveTable(client)
    if ( !IsValid(client) ) then return end

    local class = self:GetModelClass(client:GetModel())
    local holdType = self:GetHoldType(client)
    local override = SERVER and self:GetDefinitionOverride(client, holdType) or nil

    local bucket = client:GetTable().marauth
    local bChanged = !bucket or bucket.animClass != class or bucket.holdType != holdType or bucket.animOverride != override

    self:ApplyActiveTable(client, class, holdType, override)

    if ( SERVER and bChanged ) then
        net.Start("marauth.animation.refresh")
            net.WritePlayer(client)
            net.WriteString(class)
            net.WriteString(holdType)
            net.WriteBool(override != nil)
            if ( override != nil ) then
                net.WriteTable(override)
            end
        net.Broadcast()
    end

    client:SetIK(false)
end
