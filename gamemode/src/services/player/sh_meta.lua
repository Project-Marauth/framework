local PLAYER = marauth.player.meta

PLAYER.GetNameInternal = PLAYER.GetNameInternal or PLAYER.GetName
PLAYER.NameInternal = PLAYER.NameInternal or PLAYER.Name
PLAYER.NickInternal = PLAYER.NickInternal or PLAYER.Nick
PLAYER.SteamName = PLAYER.SteamName or PLAYER.GetName

--- Returns the player's active character name, falling back to the engine name when no character is loaded.
---@realm shared
---@return string
function PLAYER:GetName()
    local character = self:GetCharacter()
    if ( character and character.name ) then
        return character.name
    end

    return self:GetNameInternal()
end

PLAYER.Name = PLAYER.GetName
PLAYER.Nick = PLAYER.GetName

--- Sets the standing and ducked hull to `width` units across, keeping their current heights.
---@realm shared
---@param width number Full hull width in units.
function PLAYER:SetHullWidth(width)
    local half = width * 0.5
    local _, maxs = self:GetHull()
    local _, maxsDuck = self:GetHullDuck()

    self:SetHull(Vector(-half, -half, 0), Vector(half, half, maxs.z))
    self:SetHullDuck(Vector(-half, -half, 0), Vector(half, half, maxsDuck.z))
end

--- Returns the current hull width in units, read from the standing hull.
---@realm shared
---@return number
function PLAYER:GetHullWidth()
    local mins, maxs = self:GetHull()

    return maxs.x - mins.x
end

--- Resolves an `apparentName` field (declared on a `FACTION` or `CLASS` definition) into a perceived display name for `viewer`. Accepted forms: a plain string (shown to every viewer outside the owning faction/class), a viewer-keyed table with class indices, faction indices, and an optional `default` key, or a `function(record, target, viewer)` returning a string or nil. Returns nil to mean "fall through".
---@realm shared
---@param record table FACTION or CLASS definition table.
---@param target Player Player being described.
---@param viewer Player Player doing the viewing.
---@param bIsClass? boolean When true, the same-affiliation check compares the viewer's class index (not faction).
---@return string|nil
local function ResolveApparentName(record, target, viewer, bIsClass)
    local field = record.apparentName
    if ( field == nil ) then return nil end

    if ( isfunction(field) ) then
        local result = field(record, target, viewer)
        if ( isstring(result) and result != "" ) then return result end

        return nil
    end

    if ( !IsValid(viewer) ) then return isstring(field) and field != "" and field or nil end

    local viewerFaction = viewer:Team()
    local viewerCharacter = viewer:GetCharacter()
    local viewerClass = istable(viewerCharacter) and isfunction(viewerCharacter.GetClass) and viewerCharacter:GetClass() or 0

    if ( istable(field) ) then
        local hit = field[viewerClass]
        if ( hit == nil ) then hit = field[viewerFaction] end
        if ( hit == nil ) then hit = field.default end

        if ( hit == false ) then return nil end
        if ( isstring(hit) and hit != "" ) then return hit end

        return nil
    end

    if ( !isstring(field) or field == "" ) then return nil end

    local targetFaction = target:Team()
    local targetCharacter = target:GetCharacter()
    local targetClass = istable(targetCharacter) and isfunction(targetCharacter.GetClass) and targetCharacter:GetClass() or 0

    if ( bIsClass and targetClass == viewerClass ) then return nil end
    if ( !bIsClass and targetFaction == viewerFaction ) then return nil end

    return field
end

--- Resolves the apparent (perceived) name of this player as seen by `viewer`, consulting `CLASS.apparentName` first and `FACTION.apparentName` second. Returns nil when neither source yields a value, signalling that the caller should fall back to the real name.
---@realm shared
---@param viewer? Player The viewing player. Defaults to `marauth.client` (LocalPlayer) on the client realm.
---@param context? string Presentation context, such as "action" or "world".
---@return string|nil
function PLAYER:GetApparentName(viewer)
    viewer = viewer or (CLIENT and marauth.client) or nil

    if ( !IsValid(viewer) ) then return nil end

    local character = self:GetCharacter()
    local classIndex = istable(character) and isfunction(character.GetClass) and character:GetClass() or 0
    if ( classIndex > 0 ) then
        local class = marauth.class:GetByIndex(classIndex)
        if ( istable(class) ) then
            local apparent = ResolveApparentName(class, self, viewer, true)
            if ( apparent ) then return apparent end
        end
    end

    local factionIndex = self:Team()
    if ( isnumber(factionIndex) and factionIndex > 0 ) then
        local faction = marauth.faction:GetByIndex(factionIndex)
        if ( istable(faction) ) then
            local apparent = ResolveApparentName(faction, self, viewer, false)
            if ( apparent ) then return apparent end
        end
    end

    return nil
end

--- Resolves the display name shown for this player to `viewer`, honouring the `GetPlayerDisplayName` hook, then apparent name, then the real name.
---@realm shared
---@param viewer? Player The viewing player. Defaults to `marauth.client` (LocalPlayer) on the client realm.
---@return string
function PLAYER:GetDisplayName(viewer, context)
    viewer = viewer or (CLIENT and marauth.client) or nil

    local hookName = hook.Run("GetPlayerDisplayName", self, viewer, context)
    if ( isstring(hookName) and hookName != "" ) then
        return hookName
    end

    local apparent = self:GetApparentName(viewer)
    if ( apparent ) then return apparent end

    return self:GetName()
end

--- Returns the player's active character table, or nil when none is loaded.
---@realm shared
---@return table|nil
function PLAYER:GetCharacter()
    local selfTable = self:GetTable()
    return selfTable.marauth and selfTable.marauth.character or nil
end

PLAYER.GetChar = PLAYER.GetCharacter

--- Returns the player's list of loaded characters, or an empty table when none are loaded.
---@realm shared
---@return table
function PLAYER:GetCharacters()
    local selfTable = self:GetTable()
    return selfTable.marauth and selfTable.marauth.characters or {}
end

PLAYER.GetChars = PLAYER.GetCharacters

--- Returns how many character slots this player is entitled to. On the server the base `MARAUTH_CONFIG_CHARACTER_LIMIT` is passed through the `GetCharacterLimit` hook (so a schema can widen it for donators / staff) and clamped to `MARAUTH_CONFIG_CHARACTER_LIMIT_MAX`. On the client the hook cannot be evaluated (usergroup rules live server-side), so the value the server networked via `character.limit` is returned instead, falling back to the config default until it arrives. Every enforcement path is server-side; the client value only drives how many slots the selection screen draws.
---@realm shared
---@return number limit Number of character slots, at least 1.
function PLAYER:GetCharacterLimit()
    local base = tonumber(MARAUTH_CONFIG_CHARACTER_LIMIT) or 1
    local maximum = tonumber(MARAUTH_CONFIG_CHARACTER_LIMIT_MAX) or base

    if ( CLIENT ) then
        local selfTable = self:GetTable()
        local networked = selfTable.marauth and tonumber(selfTable.marauth.characterLimit)

        return math.Clamp(math.floor(networked or base), 1, maximum)
    end

    local resolved = tonumber(hook.Run("GetCharacterLimit", self, base))
    if ( !isnumber(resolved) or resolved != resolved ) then resolved = base end

    return math.Clamp(math.floor(resolved), 1, maximum)
end

--- Resolves the live inventory for the player's active character. Returns nil before the character loads or before the inventory has been networked from the server. UI code should treat nil as a "not ready" state, not an error.
---@realm shared
---@return table|nil inventory
function PLAYER:GetInventory()
    local character = self:GetCharacter()
    if ( !istable(character) ) then return nil end

    return character.inventory
end

PLAYER.GetInv = PLAYER.GetInventory

-- ---------------------------------------------------------------------------
-- Inventory shortcuts (shared reads)
-- ---------------------------------------------------------------------------
-- The mutators live in `sv_meta.lua`; these are the read-only helpers UI and gameplay code can call without first resolving the character and inventory by hand.

--- True when the player's active character holds at least one row of `class` in their backpack. Returns false when the inventory hasn't loaded yet.
---@realm shared
---@param class string Item registry id.
---@return boolean
function PLAYER:HasItem(class)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false end

    return inventory:ContainsItem(class)
end

--- Number of rows of `class` in the player's backpack. Returns 0 when the inventory hasn't loaded.
---@realm shared
---@param class string Item registry id.
---@return number
function PLAYER:CountItem(class)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return 0 end

    return inventory:CountItem(class)
end

--- True when the player's backpack has room for `count` items of `class`, accounting for stack-cap rules. Returns false when no inventory is loaded.
---@realm shared
---@param class string Item registry id.
---@param count number Defaults to 1.
---@return boolean
function PLAYER:HasSpaceFor(class, count)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false end

    return inventory:HasSpaceForItem(class, count)
end

-- ---------------------------------------------------------------------------
-- Equipment / apparel resolvers
-- ---------------------------------------------------------------------------
-- Pass-throughs to the character meta. Saves callers a `client:GetCharacter()` step and tolerates a missing character (returns nil/empty rather than erroring).

--- Full resolver for an equipment slot on the player's active character. See `CHARACTER:GetEquippedItem`.
---@realm shared
---@param slotKey string
---@param miscIndex number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return table|nil definition
---@return number|nil rowID
---@return table|nil data
function PLAYER:GetEquippedItem(slotKey, miscIndex)
    local character = self:GetCharacter()
    if ( !istable(character) ) then return nil end

    return character:GetEquippedItem(slotKey, miscIndex)
end

--- Full resolver for an apparel slot on the player's active character. See `CHARACTER:GetWornItem`.
---@realm shared
---@param slotKey string
---@return table|nil definition
---@return number|nil rowID
---@return table|nil data
function PLAYER:GetWornItem(slotKey)
    local character = self:GetCharacter()
    if ( !istable(character) ) then return nil end

    return character:GetWornItem(slotKey)
end

--- Class id currently in an equipment slot, or "" when empty / character missing.
---@realm shared
---@param slotKey string
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return string
function PLAYER:GetEquipmentClass(slotKey, miscIndex)
    local character = self:GetCharacter()
    if ( !istable(character) ) then return "" end

    return character:GetEquipmentClass(slotKey, miscIndex)
end

--- Class id currently in an apparel slot, or "" when empty / character missing.
---@realm shared
---@param slotKey string
---@return string
function PLAYER:GetApparelClass(slotKey)
    local character = self:GetCharacter()
    if ( !istable(character) ) then return "" end

    return character:GetApparelClass(slotKey)
end

--- Iterator over every populated equipment slot. See `CHARACTER:IterEquipment`.
---@realm shared
---@return function
function PLAYER:IterEquipment()
    local character = self:GetCharacter()
    if ( !istable(character) ) then return function() return nil end end

    return character:IterEquipment()
end

--- Iterator over every populated apparel slot. See `CHARACTER:IterApparel`.
---@realm shared
---@return function
function PLAYER:IterApparel()
    local character = self:GetCharacter()
    if ( !istable(character) ) then return function() return nil end end

    return character:IterApparel()
end

--- Returns the player's two-letter country code, or "" when unknown.
---@realm shared
---@return string
function PLAYER:GetCountryCode()
    return self:GetSyncVar("countryCode", "")
end

-- ---------------------------------------------------------------------------
-- Combat state. `combatUntil` is a `CurTime()` deadline replicated to the owning player only, stamped by the damage listeners in `src/hooks/sv_hooks.lua`. `MarkInCombat` only re-sends when the deadline moves by a meaningful amount, so a sustained firefight costs a handful of net messages rather than one per hit; both realms then derive "still in combat" by comparing the deadline they already hold against `CurTime()`.
-- ---------------------------------------------------------------------------

--- Returns whether the player dealt or received damage within the last `MARAUTH_COMBAT_TIMEOUT` seconds. Item definitions read this to stretch `actionLength` under fire, which is why it has to answer on both realms rather than server-side only.
---@realm shared
---@return boolean bInCombat
function PLAYER:InCombat()
    return self:GetCombatTimeRemaining() > 0
end

--- Returns the seconds left before the player drops out of combat, or 0 when they are not in combat.
---@realm shared
---@return number seconds
function PLAYER:GetCombatTimeRemaining()
    local deadline = tonumber(self:GetSyncVar("combatUntil", 0)) or 0
    return math.max(0, deadline - CurTime())
end

if ( SERVER ) then
    --- Puts the player into (or keeps them in) combat for another `MARAUTH_COMBAT_TIMEOUT` seconds. Idempotent and cheap to spam: the replicated deadline is only rewritten once it has drifted by more than a second, so per-bullet calls collapse into roughly one net message per second of sustained fire.
    ---@realm server
    function PLAYER:MarkInCombat()
        local deadline = CurTime() + ( tonumber(MARAUTH_COMBAT_TIMEOUT) or 10 )
        local current = tonumber(self:GetSyncVar("combatUntil", 0)) or 0
        if ( deadline - current < 1 ) then return end

        self:SetLocalSyncVar("combatUntil", deadline)
    end

    --- Clears the player's combat state outright. Called on spawn so a fresh life never inherits the deadline that the previous one died holding.
    ---@realm server
    function PLAYER:ClearCombat()
        if ( ( tonumber(self:GetSyncVar("combatUntil", 0)) or 0 ) <= 0 ) then return end

        self:SetLocalSyncVar("combatUntil", 0)
    end
end

-- ---------------------------------------------------------------------------
-- Animation: weapon raise and forced sequence state are server-authoritative and replicated through marauth.sync.
-- ---------------------------------------------------------------------------

--- Returns whether `weapon` (or the active weapon when omitted) is forced to stay raised: either listed in `MARAUTH_CONFIG_RAISE_ALWAYS` by class or flagged with `SWEP.AlwaysRaised`. Forced weapons draw raised and can't be lowered.
---@realm shared
---@param weapon? Weapon Weapon to test; defaults to the player's active weapon.
---@return boolean bForced
function PLAYER:IsWeaponRaiseForced(weapon)
    weapon = weapon or self:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return false end
    if ( weapon.AlwaysRaised ) then return true end

    return MARAUTH_CONFIG_RAISE_ALWAYS[weapon:GetClass()] == true
end

--- Returns whether the player's weapon is currently raised. Weapons forced raised (see `IsWeaponRaiseForced`) always read true; otherwise the stored syncvar decides, defaulting to false until `SetWeaponRaised` has been called.
---@realm shared
---@return boolean
function PLAYER:IsWeaponRaised()
    if ( self:IsWeaponRaiseForced() ) then return true end

    return self:GetSyncVar("weaponRaised", false) == true
end

--- Sets the player's weapon-raised state. Server only: broadcasts via the syncvar system so all clients animate the player consistently. Fires `OnWeaponRaisedChanged(client, bRaised)`.
---@realm server
---@param bRaised boolean
function PLAYER:SetWeaponRaised(bRaised)
    if ( CLIENT ) then return end

    bRaised = ( bRaised == true )
    if ( self:IsWeaponRaised() == bRaised ) then return end

    self:SetSyncVar("weaponRaised", bRaised)
    hook.Run("OnWeaponRaisedChanged", self, bRaised)
end

--- Toggles raise state. Server only.
---@realm server
function PLAYER:ToggleWeaponRaised()
    if ( CLIENT ) then return end

    self:SetWeaponRaised(!self:IsWeaponRaised())
end

--- Throttled, liveness-gated request to flip the weapon-raised state. Server only. Routed through by the hold-reload keybind, the `marauth_toggleraised` concommand, and the `/toggleraise` chat command so a key spammer (or the hold keybind ticking every frame) can't desync the syncvar. No-ops while dead, without a loaded character, holding a forced-raised weapon, while the schema reports the player as restrained, or inside the per-player cooldown window.
---@realm server
---@return boolean toggled True when the raise state was flipped, false when gated by liveness, a forced-raised weapon, a restraint, or cooldown.
function PLAYER:RequestRaiseToggle()
    if ( CLIENT ) then return false end
    if ( !self:Alive() or !self:GetCharacter() ) then return false end
    if ( self:IsWeaponRaiseForced() ) then return false end
    if ( hook.Run("IsPlayerRestrained", self) == true ) then return false end

    local clientTable = self:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    local now = CurTime()
    if ( now < ( clientTable.marauth.nextRaiseToggle or 0 ) ) then return false end

    clientTable.marauth.nextRaiseToggle = now + MARAUTH_CONFIG_RAISE_TOGGLE_COOLDOWN
    self:ToggleWeaponRaised()

    return true
end

--- Convenience accessor for the canonical hold type (post-translator).
---@realm shared
---@return string
function PLAYER:GetHoldType()
    return marauth.animation:GetHoldType(self)
end

--- Forces a replicated model sequence, cancelling the previous sequence first and optionally freezing movement until it ends.
---@realm server
---@param sequence string Sequence name on the player's current model.
---@param callback? function Invoked when the sequence ends or is cancelled.
---@param duration? number Seconds before auto-leave. Defaults to the sequence duration, with a 5s fallback for zero-length sequences.
---@param bNoFreeze? boolean When true the player keeps their current movetype.
---@return number duration Resolved duration in seconds, or 0 when rejected or superseded by a cancellation callback.
function PLAYER:ForceSequence(sequence, callback, duration, bNoFreeze)
    if ( CLIENT ) then return 0 end
    if ( !self:Alive() ) then return 0 end
    if ( self:GetMoveType() != MOVETYPE_WALK or !self:OnGround() ) then return 0 end
    if ( self:IsRagdolled() ) then return 0 end
    if ( !isstring(sequence) or sequence == "" ) then return 0 end

    local seqId = self:LookupSequence(sequence)
    if ( seqId == -1 ) then
        marauth.util:PrintDebug("ForceSequence: sequence '" .. sequence .. "' missing on " .. tostring(self:GetModel()))
        return 0
    end

    if ( !isnumber(duration) or duration != duration or duration == math.huge or duration <= 0 ) then
        local seqDuration = self:SequenceDuration(seqId)
        duration = ( seqDuration > 0 ) and seqDuration or 5
    end

    local clientTable = self:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    local model = self:GetModel()
    self:LeaveSequence()
    if ( !IsValid(self) or !self:Alive() or clientTable.marauth.forcedSequence ) then return 0 end
    if ( self:GetModel() != model ) then return 0 end

    local prevMoveType = self:GetMoveType()

    clientTable.marauth.forcedSequence = {
        name = sequence,
        id = seqId,
        model = self:GetModel(),
        startedAt = CurTime(),
        callback = callback,
        endsAt = CurTime() + duration,
        previousMoveType = prevMoveType,
        bFroze = !bNoFreeze,
    }

    self:SetLocalVelocity(vector_origin)
    self:ResetSequence(seqId)
    self:SetCycle(0)
    self:SetPlaybackRate(1)

    if ( !bNoFreeze ) then
        self:SetMoveType(MOVETYPE_NONE)
    end

    local state = clientTable.marauth.forcedSequence
    self:SetSyncVar("forcedSequence", {
        id = state.id,
        model = state.model,
        startedAt = state.startedAt,
        endsAt = state.endsAt,
    })

    self:CreateTimer("forcedSequence", duration, 1, function(client)
        client:LeaveSequence()
    end)

    hook.Run("PlayerEnterSequence", self, sequence, duration, !bNoFreeze)

    return duration
end

--- Cancels any active forced sequence, restores the previous movetype, and runs the original callback. Safe to call when no sequence is active. Server only.
---@realm server
function PLAYER:LeaveSequence()
    if ( CLIENT ) then return end

    local clientTable = self:GetTable()
    local bucket = clientTable.marauth
    local state = bucket and bucket.forcedSequence
    if ( !state ) then return end

    bucket.forcedSequence = nil
    self:RemoveTimer("forcedSequence")
    self:SetSyncVar("forcedSequence", nil)
    self:AnimRestartMainSequence()

    if ( state.bFroze and state.previousMoveType != nil and self:GetMoveType() == MOVETYPE_NONE ) then
        self:SetMoveType(state.previousMoveType)
    end

    hook.Run("PlayerLeaveSequence", self)

    if ( isfunction(state.callback) ) then
        local ok, err = pcall(state.callback, self)
        if ( !ok ) then
            marauth.util:PrintError("LeaveSequence callback errored: " .. tostring(err))
        end
    end
end

--- Returns the active forced sequence ID (or nil) for the animation hooks. Auto-leaves the sequence if it has expired.
---@realm shared
---@return number|nil
function PLAYER:ResolveForcedSequence()
    local clientTable = self:GetTable()
    local bucket = clientTable.marauth
    local state = SERVER and bucket and bucket.forcedSequence or CLIENT and self:GetSyncVar("forcedSequence")
    if ( !state ) then return nil end

    if ( CurTime() >= state.endsAt or self:GetModel() != state.model or !self:Alive() ) then
        if ( SERVER ) then
            self:LeaveSequence()
        end

        return nil
    end

    if ( CLIENT and clientTable.marauthForcedSequence != state ) then
        clientTable.marauthForcedSequence = state
        self:ResetSequence(state.id)
        local duration = self:SequenceDuration(state.id)
        self:SetCycle(duration > 0 and math.Clamp(( CurTime() - state.startedAt ) / duration, 0, 1) or 0)
    end

    return state.id
end

--- Runs `chat.AddText` on this player's client with the given arguments. String arguments may be phrase references (`"@key"` or `marauth.language:Pack(key, ...)`), which the client resolves in its own language.
---@realm shared
---@param ... any Arguments to pass to chat.AddText
function PLAYER:ChatAddText(...)
    if ( CLIENT ) then
        return chat.AddText(marauth.language:TranslateAll(...))
    end

    net.Start("marauth.player.chataddtext")
        net.WriteTable({ ... }, true)
    net.Send(self)
end

--- Checks if the player is currently using a camera weapon or viewing through a camera entity. Returns true if either condition is met, false otherwise.
---@realm shared
---@return boolean
function PLAYER:IsUsingCamera()
    local weapon = self:GetActiveWeapon()
    if ( IsValid(weapon) and MARAUTH_CAMERA_WEAPONS[weapon:GetClass()] ) then
        return true
    end

    local viewEntity = self:GetViewEntity()
    if ( IsValid(viewEntity) and viewEntity:GetClass():find("camera") ) then
        return true
    end

    return false
end

--- Returns whether the player is attached to a living ragdoll.
---@realm shared
---@return boolean
function PLAYER:IsRagdolled()
    return marauth.ragdoll:IsRagdolled(self)
end

--- Resolves the player's active living body, including on clients after entity replication.
---@realm shared
---@return Entity|nil
function PLAYER:GetRagdollBody()
    return marauth.ragdoll:GetBody(self)
end

function PLAYER:GetUseText()
    return "+use", "@player.interactionMenu"
end
