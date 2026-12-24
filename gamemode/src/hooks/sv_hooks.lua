MARAUTH_CLIENT_QUEUE = MARAUTH_CLIENT_QUEUE or {}

--- Drains a queued client on their first non-forced command, sending the initial spawn and restoring their character (or setting up the bot).
---@realm server
---@param client Player The commanding player.
---@param userCmd CUserCmd The user command for this tick.
function GM:StartCommand(client, userCmd)
    local steamID64 = client:SteamID64()
    if ( MARAUTH_CLIENT_QUEUE[steamID64] and !userCmd:IsForced() ) then
        MARAUTH_CLIENT_QUEUE[steamID64] = nil

        local clientTable = client:GetTable()
        clientTable.marauth = clientTable.marauth or {}

        net.Start("marauth.player.spawn.initial")
            net.WriteBool(false)
        net.Send(client)

        if ( client:IsBot() ) then
            timer.Simple(0, function()
                marauth.bot:Setup(client)
            end)

            return
        end

        marauth.character:Restore(steamID64, function(restored)
            hook.Run("PlayerReady", client)
        end)
    end
end

--- Queues the player, then inserts or updates their persisted players row and fires PlayerQueued.
---@realm server
---@param client Player The spawning player.
function GM:PlayerInitialSpawn(client)
    local id = client:SteamID64()
    MARAUTH_CLIENT_QUEUE[id] = true

    if ( client:IsBot() ) then return end

    local playersTable = marauth.database:Table("players")
    local insert = marauth.mysql:InsertIgnore(playersTable)
    insert:Insert("steamID64", id)
    insert:Insert("steamID", client:SteamID())
    insert:Insert("name", client:SteamName())
    insert:Insert("userGroup", "user")
    insert:Insert("firstJoin", os.time())
    insert:Insert("lastJoin", os.time())
    insert:Insert("totalPlaytime", 0)
    insert:Insert("data", MARAUTH_CONFIG_PLAYER_DATA_DEFAULT)
    insert:Execute()

    local query = marauth.mysql:Update(playersTable)
    query:Update("lastJoin", os.time())
    query:Update("name", client:SteamName())
    query:Update("userGroup", client:GetUserGroup())
    query:Where("steamID64", id)
    query:Execute()

    hook.Run("PlayerQueued", client)
end

--- Fired once the player has been queued for load. Overridable extension point.
---@realm server
---@param client Player The queued player.
function GM:PlayerQueued(client)
end

--- Fired once the player's character has been restored and they are fully ready. Overridable extension point.
---@realm server
---@param client Player The ready player.
function GM:PlayerReady(client)
end

--- Resolves how many character slots a player gets. Return a number to override the configured base; returning nothing keeps it. Schemas hook this to widen the limit for a usergroup: the result is clamped to `MARAUTH_CONFIG_CHARACTER_LIMIT_MAX` by `PLAYER:GetCharacterLimit`, and re-networking after a change is handled by the `OnPlayerUsergroupChanged` listener below.
---@realm server
---@param client Player The player being queried.
---@param base number The configured base limit.
---@return number limit Slot count for this player.
function GM:GetCharacterLimit(client, base)
    return base
end

--- Resolves how long a failed quiz keeps a player from retaking it. Return a number of seconds to replace the quiz's own `cooldown`; returning nothing keeps it. Only asked for quizzes that declare a cooldown, and only on a fail, since a pass is permanent.
---@realm server
---@param client Player The player who failed.
---@param quizID string The quiz identifier.
---@param base number The cooldown the quiz declares, in seconds.
---@return number seconds Cooldown to arm.
function GM:GetQuizCooldown(client, quizID, base)
    return base
end

--- Places a spawning player at their role's declared spawn points for this map, honouring a position they just committed through the picker before falling back to a random zone point. Delegated to the spawn service so the `FACTION.spawns` reader lives in one place (see `src/services/spawn/sh_spawn.lua`). Returns nothing for a map transition, per the engine's own guidance, and for any player with no character or no data for the map, so a schema that declares no spawns keeps the engine's `info_player_start` behaviour untouched.
---@realm server
---@param client Player The player who needs a spawn point.
---@param bTransition boolean True when the player arrived through a `trigger_changelevel`.
---@return Entity|nil marker The repositioned spawn marker, or nil to let the engine choose.
function GM:PlayerSelectSpawn(client, bTransition)
    if ( bTransition ) then return end

    local position, label = marauth.spawn:ResolveSpawnPosition(client)
    if ( !position ) then return end

    return marauth.spawn:PlaceMarker(client, position, label)
end

--- Clears surface decals, configures movement speeds, grants base weapons (and admin tools), and runs character spawn/loadout hooks.
---@realm server
---@param client Player The spawning player.
function GM:PlayerSpawn(client)
    client:RemoveAllDecals()
    client:ApplyMovementSpeeds()
    client:ApplyHull()

    client:RemoveAllItems()

    if ( client:HasPrivilege(MARAUTH_PRIV_TOOLGUN) ) then
        client:Give("gmod_tool")
        client:Give("gmod_camera")
    end

    if ( client:HasPrivilege(MARAUTH_PRIV_PHYSGUN) ) then
        client:Give("weapon_physgun")
    end

    client:Give("marauth_hands")

    local character = client:GetCharacter()
    if ( character ) then
        hook.Run("OnCharacterSpawn", client, character)
    end

    hook.Run("PlayerLoadout", client)
end

--- Runs the character loadout hook and refreshes the player's hands on the next tick.
---@realm server
---@param client Player The player receiving their loadout.
function GM:PlayerLoadout(client)
    local character = client:GetCharacter()
    if ( character ) then
        hook.Run("OnCharacterLoadout", client, character)
    end

    timer.Simple(0, function()
        if ( !IsValid(client) ) then return end

        client:SetupHands()
        client:SelectWeapon("marauth_hands")
    end)
end

--- Applies CLASS.hands, then FACTION.hands, then the live model's registered hands. Model-based hands copy supported player skins and same-name bodygroup values; role overrides opt in with matchBodySkin and matchBodygroups.
---@realm server
---@param client Player The player whose hands are being configured.
---@param hands Entity The player's gmod_hands entity.
function GM:PlayerSetHandsModel(client, hands)
    if ( !IsValid(client) or !IsValid(hands) ) then return end

    local character = client:GetCharacter()
    local info
    local bModelHands = false

    if ( character ) then
        local factionIndex = character:GetFaction()
        local class = marauth.class:GetByIndex(character:GetClass())
        local faction = marauth.faction:GetByIndex(factionIndex)

        if ( istable(class) and class.faction == factionIndex ) then
            info = class.hands
        end

        if ( !info and istable(faction) ) then
            info = faction.hands
        end
    end

    if ( isstring(info) ) then
        info = { model = info }
    end

    if ( !istable(info) or !isstring(info.model) or info.model == "" ) then
        local modelName = player_manager.TranslateToPlayerModelName(client:GetModel())
        info = player_manager.TranslatePlayerHands(modelName)
        bModelHands = true
    end

    hands:SetModel(info.model)
    local skin = tonumber(info.skin) or 0
    if ( bModelHands or info.matchBodySkin ) then
        local playerSkin = client:GetSkin()
        if ( playerSkin >= 0 and playerSkin < hands:SkinCount() ) then
            skin = playerSkin
        end
    end

    hands:SetSkin(skin)

    for i = 0, hands:GetNumBodyGroups() - 1 do
        hands:SetBodygroup(i, 0)
    end

    hands:SetBodyGroups(info.body or "0")

    if ( bModelHands or info.matchBodygroups ) then
        for _, bodygroup in ipairs(hands:GetBodyGroups()) do
            local playerGroup = client:FindBodygroupByName(bodygroup.name)
            if ( playerGroup >= 0 ) then
                local value = client:GetBodygroup(playerGroup)
                if ( value >= 0 and value < bodygroup.num ) then
                    hands:SetBodygroup(bodygroup.id, value)
                end
            end
        end
    end
end

--- Overridable death extension point; the core ragdoll service creates or converts the body through the same event.
---@realm server
---@param client Player The player that died.
---@param attacker Entity The entity credited with the kill.
---@param dmginfo CTakeDamageInfo The damage that killed them.
function GM:DoPlayerDeath(client, attacker, dmginfo)
    client:ShouldDropWeapon(false)
end

--- Fired after the death has been processed. Overridable extension point.
---@realm server
---@param client Player The player that died.
---@param inflictor Entity The weapon or entity that dealt the damage.
---@param attacker Entity The entity credited with the kill.
function GM:PlayerDeath(client, inflictor, attacker)
end

--- Permits flashlight toggling for all players.
---@realm server
---@param client Player The player toggling their flashlight.
---@param enabled boolean Whether the flashlight is being turned on.
---@return boolean bAllow Always true to allow the toggle.
function GM:PlayerSwitchFlashlight(client, enabled)
    return true
end

--- Cleans up bot state and per-account server tables, then flushes the disconnecting player's issued items, inventory, and character to the database. The automatic issue list is stripped, since the next load mints it again; issued rows a `CanKeepIssuedItem` listener allows are saved with the rest of the inventory. The SteamID64-keyed option table is released before the character check, not after: a player who disconnects from the character menu never reaches the flush, and those are exactly the sessions that would otherwise leave an entry behind forever.
---@realm server
---@param client Player The disconnecting player.
function GM:PlayerDisconnected(client)
    marauth.bot:Cleanup(client)

    local steamID64 = client:SteamID64()
    marauth.option:ClearPlayer(steamID64)

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    character:CaptureWeaponClips()
    character:StopPlayTime()

    marauth.item.issued:RemoveAll(character, true)

    if ( istable(character.inventory) and isfunction(character.inventory.GetID) ) then
        marauth.inventory:Save(character.inventory)
    end

    marauth.character:Save(character)
end

--- Voice chat audibility: delegated to the voice service so range and occlusion rules live in one place (see `src/services/voice/sh_voice.lua`).
---@realm server
function GM:PlayerCanHearPlayersVoice(listener, talker)
    return marauth.voice:CanHear(listener, talker)
end

--- Switches the engine's own fall damage off. Every landing is judged by `marauth.falldamage` instead (see `src/services/falldamage/`), which decides when and where a fall hurts.
---@realm server
---@param client Player The player who landed.
---@param speed number The speed at which the player hit the ground.
---@return number damage Always 0.
function GM:GetFallDamage(client, speed)
    return 0
end

--- Runs PlayerDisconnected for every player on non-dedicated shutdown, where the engine skips it.
---@realm server
-- PlayerDisconnected isn't called on p2p/singleplayer
function GM:ShutDown()
    if ( !game.IsDedicated() ) then
        for _, client in player.Iterator() do
            hook.Run("PlayerDisconnected", client)
        end
    end
end

function GM:ShowHelp()
    return false
end

function GM:ShowSpare1()
    return false
end

function GM:ShowSpare2()
    return false
end

function GM:ShowTeam()
    return false
end

--- Returns whether a model path appears in a flat list of models.
---@realm server
---@param list table|nil The list of model paths.
---@param model string The model path to search for.
---@return boolean bContains True if the model is present.
local function modelListContains(list, model)
    if ( !istable(list) ) then return false end

    for i = 1, #list do
        if ( list[i] == model ) then return true end
    end

    return false
end

--- Returns a random element from a non-empty list, or nil if the list is empty or invalid.
---@realm server
---@param list table|nil The list to pick from.
---@return any|nil picked A random element, or nil.
local function pickRandom(list)
    if ( !istable(list) or #list < 1 ) then return nil end

    return list[math.random(#list)]
end

--- Applies the skin from a definition. Called after SetModel because the model may default to skin 0. Bodygroups are deliberately NOT applied here: `SetModel` leaves the packed body value alone, and a combined faction + class move applies two definitions back to back, so painting per-definition bodygroups at this point would layer the faction baseline onto a model the class is about to replace. The whole cascade (reset, faction, class, apparel, equipment) is recomputed once by `CHARACTER:ApplyApparel` when the transition completes. The saved skin travels with the saved model: when `appliedModel` is the character's persisted model, their created skin governs over the definition's default, since the skin index is model-specific and only meaningful while the player embodies the model it was chosen for.
---@realm server
---@param client Player The player to apply the skin to.
---@param definition table|nil The faction/class definition supplying the skin.
---@param character table The owning character.
---@param appliedModel? string The model just applied; when it equals the saved model, the saved skin is used.
local function applyDefinitionSkin(client, definition, character, appliedModel)
    if ( !istable(definition) ) then return end

    local skin = marauth.class:ResolveSkin(definition, client)
    if ( isstring(appliedModel) and appliedModel == character:GetModel() ) then
        skin = character:GetSkin()
    end

    client:SetSkin(skin)
end

--- Stamps a transient `character.activeModel` so `CHARACTER:ApplyApparel` can prefer the faction / class pick over `character.model` (which is permanent: set at creation and never overwritten by flag-on). Field is runtime-only; `marauth.character:Save` never reads it.
---@realm server
---@param client Player The player whose model is being set.
---@param character table The owning character.
---@param model string The model path to apply.
local function setActiveModel(client, character, model)
    if ( !isstring(model) or model == "" ) then return end

    character.activeModel = model
    client:SetModel(model)
end

--- Selects and applies the model + visuals for a character from a faction/class definition, handling flat, per-gender, and explicit-model shapes.
---@realm server
---@param character table The character to apply the model to.
---@param definition table|nil The faction/class definition.
local function applyDefinitionModel(character, definition)
    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return end

    local baseline = character.activeModel or character:GetModel()

    if ( istable(definition) and isstring(definition.model) and definition.model != "" ) then
        setActiveModel(client, character, definition.model)
        applyDefinitionSkin(client, definition, character, definition.model)
        return
    end

    local models = istable(definition) and definition.models or nil

    if ( !istable(models) ) then
        applyDefinitionSkin(client, definition, character, baseline)
        return
    end

    local saved = character:GetModel()

    if ( models.male and models.female ) then
        if ( modelListContains(models.male, saved) or modelListContains(models.female, saved) ) then
            setActiveModel(client, character, saved)
            applyDefinitionSkin(client, definition, character, saved)
            return
        end

        if ( modelListContains(models.male, baseline) or modelListContains(models.female, baseline) ) then
            setActiveModel(client, character, baseline)
            applyDefinitionSkin(client, definition, character, baseline)
            return
        end

        local picked = pickRandom(models[character:GetGender()])
        if ( picked ) then
            setActiveModel(client, character, picked)
            applyDefinitionSkin(client, definition, character, picked)
        else
            setActiveModel(client, character, baseline)
        end

        return
    end

    if ( models[1] ) then
        if ( modelListContains(models, saved) ) then
            setActiveModel(client, character, saved)
            applyDefinitionSkin(client, definition, character, saved)
            return
        end

        if ( modelListContains(models, baseline) ) then
            setActiveModel(client, character, baseline)
            applyDefinitionSkin(client, definition, character, baseline)
            return
        end

        local picked = pickRandom(models)
        if ( picked ) then
            setActiveModel(client, character, picked)
            applyDefinitionSkin(client, definition, character, picked)
        else
            setActiveModel(client, character, baseline)
        end

        return
    end
end

--- Reapplies the character's model, skin, and movement settings when their faction changes. Bodygroups are not touched here: every `CHARACTER:JoinFaction` / `JoinClass` / `JoinFactionAndClass` ends in a single `CHARACTER:ApplyApparel`, which resets and relayers them once the model this hook picks has landed.
---@realm server
---@param character table The affected character.
---@param factionIndex number The new faction index.
---@param prevFactionIndex number The previous faction index.
function GM:OnCharacterFactionChanged(character, factionIndex, prevFactionIndex)
    local client = character:GetPlayer()
    if ( IsValid(client) ) then client:ApplyMovementSpeeds() end

    applyDefinitionModel(character, marauth.faction:GetByIndex(factionIndex))
end

--- Reapplies the character's model, skin, and movement settings when their class changes. Same division of labour as `OnCharacterFactionChanged`: the appearance recompute runs once at the end of the transition.
---@realm server
---@param character table The affected character.
---@param classIndex number The new class index.
---@param prevClassIndex number The previous class index.
function GM:OnCharacterClassChanged(character, classIndex, prevClassIndex)
    local client = character:GetPlayer()
    if ( IsValid(client) ) then client:ApplyMovementSpeeds() end

    applyDefinitionModel(character, marauth.class:GetByIndex(classIndex))
end

-- ---------------------------------------------------------------------------
-- Engine-event forwarders. Each delegates to a named method on the owning namespace so the bodies live with the subsystem they belong to.
-- ---------------------------------------------------------------------------

-- Database lifecycle.
hook.Add("DatabaseConnected", "marauth.database.OnConnected", function()
    marauth.database:OnConnected()
end)

hook.Add("DatabaseConnectionFailed", "marauth.database.OnConnectionFailed", function(err)
    marauth.database:OnConnectionFailed(err)
end)

hook.Add("Think", "marauth.database.Tick", function()
    marauth.database:Tick()
end)

-- Inventory change-debounce + exploit logging.
hook.Add("OnInventoryChanged", "marauth.inventory.syncOnChange", function(inventory)
    marauth.inventory:OnChangedSync(inventory)
end)

hook.Add("OnInventoryChanged", "marauth.inventory.saveOnChange", function(inventory)
    marauth.inventory:OnChangedSave(inventory)
end)

hook.Add("OnInventoryExploit", "marauth.inventory.exploit", function(inventory, code, details)
    marauth.inventory:OnExploit(inventory, code, details)
end)

-- SyncVar lifecycle.
gameevent.Listen("player_disconnect")

hook.Add("player_disconnect", "marauth.sync.invalidate", function(data)
    if ( game.SinglePlayer() or data.networkid == "BOT" ) then return end

    marauth.sync:OnPlayerDisconnect(util.SteamIDTo64(data.networkid))
end)

hook.Add("EntityRemoved", "marauth.sync.invalidate", function(entity)
    marauth.sync:OnEntityRemoved(entity)
end)

hook.Add("PlayerReady", "marauth.sync.playerready", function(client)
    marauth.sync:OnPlayerReady(client)
end)

-- Backfill: send every currently-active character down to the newly ready client. `client:SetCharacter` only broadcasts to clients already connected at load-time, so a late joiner would otherwise have `otherPlayer:GetCharacter()` return nil for everyone who loaded their character before this player connected.
hook.Add("PlayerReady", "marauth.character.backfill", function(client)
    marauth.character:NetworkActiveTo(client)
end)

-- The selection screen draws one slot per entitled character, so the client needs the server-resolved limit before it builds. Sent on ready and re-sent whenever the usergroup changes, since a `GetCharacterLimit` listener keying off usergroup would otherwise leave the menu showing a stale slot count until reconnect.
hook.Add("PlayerReady", "marauth.character.limit", function(client)
    marauth.character:NetworkLimitTo(client)
end)

hook.Add("OnPlayerUsergroupChanged", "marauth.character.limit", function(client)
    marauth.character:NetworkLimitTo(client)
end)

-- Apparel-driven bodygroup recompute. The actual logic lives on `CHARACTER:ApplyApparel` (`src/services/character/sv_meta.lua`); these listeners just call it when the inputs change.
hook.Add("OnCharacterLoadout", "marauth.item.apparel.apply", function(client, character)
    if ( !istable(character) ) then return end

    character:ApplyApparel()
end)

hook.Add("OnApparelWorn", "marauth.item.apparel.apply", function(inventory)
    local owner = inventory:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    local character = owner:GetCharacter()
    if ( !istable(character) ) then return end

    character:ApplyApparel()
end)

hook.Add("OnApparelRemoved", "marauth.item.apparel.apply", function(inventory)
    local owner = inventory:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    local character = owner:GetCharacter()
    if ( !istable(character) ) then return end

    character:ApplyApparel()
end)

-- Equipment-slot weapon loadout. `CHARACTER:ApplyLoadout` strips any stale managed weapons and re-grants the SWEPs declared by every equipped item, so per-equip / per-unequip events can route through the same recompute the spawn path uses.
hook.Add("OnCharacterLoadout", "marauth.item.loadout.apply", function(client, character)
    if ( !istable(character) ) then return end

    character:ApplyLoadout()
end)

hook.Add("OnItemEquipped", "marauth.item.loadout.apply", function(inventory)
    local owner = inventory:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    local character = owner:GetCharacter()
    if ( !istable(character) ) then return end

    character:ApplyLoadout()
end)

hook.Add("OnItemUnequipped", "marauth.item.loadout.apply", function(inventory)
    local owner = inventory:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    local character = owner:GetCharacter()
    if ( !istable(character) ) then return end

    character:ApplyLoadout()
end)

-- Equipment items may override the wearer's model (`ITEM.playerModel`) and pin bodygroups (`ITEM.playerBodygroups`); recompute appearance on equip / unequip so those layers track equipment changes the same way apparel transitions do.
hook.Add("OnItemEquipped", "marauth.item.apparel.apply", function(inventory)
    local owner = inventory:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    local character = owner:GetCharacter()
    if ( !istable(character) ) then return end

    character:ApplyApparel()
end)

hook.Add("OnItemUnequipped", "marauth.item.apparel.apply", function(inventory)
    local owner = inventory:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    local character = owner:GetCharacter()
    if ( !istable(character) ) then return end

    character:ApplyApparel()
end)

-- Per-character inventory attachment. `CHARACTER:LoadInventory` either restores the linked row or creates a fresh one, then we push it down to the owning client so the UI has the items map ready before any equip / use traffic. Fires `OnCharacterInventoryLoaded` once the inventory + equipment/apparel row cache is fully hydrated: schema code that needs to inspect or reconcile against the actual inventory state should listen there rather than racing the async restore from `OnCharacterLoaded`.
hook.Add("OnCharacterLoaded", "marauth.inventory.loadForCharacter", function(client, character)
    if ( !marauth.util:IsValidPlayer(client) or !istable(character) ) then return end

    character:LoadInventory(function(success, inventory)
        if ( !success or !istable(inventory) ) then return end

        inventory:NetworkToClient(client)

        character:ApplyLoadout()
        character:ApplyApparel()

        hook.Run("OnCharacterInventoryLoaded", client, character, inventory)
    end)
end)

-- Apparel + armor damage protection, and the condition the protecting gear spends stopping it. `CHARACTER:GetDamageScale` returns the per-hitgroup multiplier in [0, 1]; we only call ScaleDamage when it diverges from 1.0 so unprotected hits stay a no-op. The durability charge is driven from inside this listener rather than from one of its own so the ordering is stated rather than left to however the hook table iterates: the gear is charged against the damage as it arrived, which is what it actually stopped, and only then is the reduction applied. Broken pieces are skipped on both counts: `GetDamageScale` no longer counts them, and `HandleProtectionWear` refuses to charge them.
hook.Add("ScalePlayerDamage", "marauth.item.protection.scale", function(client, hitgroup, dmginfo)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    marauth.durability:HandleProtectionWear(client, hitgroup, dmginfo)

    local scale = character:GetDamageScale(hitgroup)
    if ( scale != 1 ) then
        dmginfo:ScaleDamage(scale)
        marauth.util:PrintDebug("Scaled damage for %s (hitgroup %d) by %.2f", client:SteamName(), hitgroup, scale)
    end
end)

-- Combat state feeds `PLAYER:InCombat`, which item definitions read to stretch `actionLength` under fire. Both sides of an exchange are stamped, so shooting at someone counts every bit as much as being shot at. Damage with no living attacker (falls, drowning, world triggers) is deliberately excluded: there is nobody to be in combat with, and letting a bad landing double the time it takes to apply a bandage would just be noise.
local function isCombatant(entity)
    return IsValid(entity) and ( entity:IsPlayer() or entity:IsNPC() or entity:IsNextBot() )
end

hook.Add("EntityTakeDamage", "marauth.player.combat.mark", function(target, dmginfo)
    local attacker = dmginfo:GetAttacker()
    if ( !isCombatant(attacker) ) then return end

    if ( attacker:IsPlayer() ) then
        attacker:MarkInCombat()
    end

    if ( marauth.util:IsValidPlayer(target) and target != attacker ) then
        target:MarkInCombat()
    end
end)

-- The engine pushes a damaged player by `damage * 5 * (32 * 32 * 72) / hullVolume` between these two hooks, so the narrow hull multiplies every knockback by the square of the width it lost. The velocity is noted before the damage and the push is rescaled after it to what a hull of `MARAUTH_PLAYER_HULL_KNOCKBACK_WIDTH` would get.
hook.Add("EntityTakeDamage", "marauth.player.knockback.note", function(target, dmginfo)
    if ( !target:IsPlayer() ) then return end

    target.marauthKnockbackVelocity = target:GetVelocity()
end)

hook.Add("PostEntityTakeDamage", "marauth.player.knockback.rescale", function(target, dmginfo, bTook)
    if ( !target:IsPlayer() ) then return end

    local before = target.marauthKnockbackVelocity
    target.marauthKnockbackVelocity = nil

    if ( !before or !bTook or !target:Alive() ) then return end

    local push = target:GetVelocity() - before
    if ( push:LengthSqr() < 1 ) then return end

    local size = target:OBBMaxs() - target:OBBMins()
    local width = MARAUTH_PLAYER_HULL_KNOCKBACK_WIDTH
    local force = dmginfo:GetDamage() * 5 * ( 32 * 32 * 72 ) / ( width * width * math.max(size.z, 1) )

    push:Normalize()
    target:SetLocalVelocity(before + push * math.min(force, MARAUTH_PLAYER_HULL_KNOCKBACK_MAX))
end)

-- A fresh life starts out of combat. Without this the deadline a player died holding would follow them through the respawn and gate the first thing they try to do.
hook.Add("PlayerSpawn", "marauth.player.combat.clear", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    client:ClearCombat()
end)

-- Faction / class transitions through the NPC class picker call `INVENTORY:Wipe` asynchronously AFTER `JoinFactionAndClass`, so responding only to the change hooks would issue items into a backpack the wipe immediately empties. We listen for both the change and the wipe: `Issue` is idempotent against duplicates, and `Refresh` handles the transition path that doesn't wipe.
hook.Add("OnCharacterFactionChanged", "marauth.item.issued.refresh", function(character)
    if ( !istable(character) ) then return end

    marauth.item.issued:Refresh(character)
end)

hook.Add("OnCharacterClassChanged", "marauth.item.issued.refresh", function(character)
    if ( !istable(character) ) then return end

    marauth.item.issued:Refresh(character)
end)

hook.Add("OnInventoryWiped", "marauth.item.issued.issue", function(_, character)
    if ( !istable(character) ) then return end

    marauth.item.issued:Issue(character)
end)

-- New characters: faction is set directly via `marauth.character:Create` and class defaults to 0, so neither change hook fires on first creation. OnCharacterCreated runs synchronously after the inventory is allocated.
hook.Add("OnCharacterCreated", "marauth.item.issued.issue", function(_, character)
    if ( !istable(character) ) then return end

    marauth.item.issued:Issue(character)
end)

-- Existing characters reconnecting: persisted bIssued rows survive
-- via the marauth_items DB column, so a faction/class that drifted
-- while offline can leave stale rows attached. Reconcile keeps rows
-- still on the target list, deletes the rest, and tops up missing.
hook.Add("OnCharacterInventoryLoaded", "marauth.item.issued.reconcile", function(_, character)
    if ( !istable(character) ) then return end

    marauth.item.issued:Reconcile(character)
end)

-- Death empties the player's hands without any equip path running, so lift the magazines off the weapons while the body still carries them. The respawn re-give reads them back; without this a player who died mid-firefight would come back holding whatever the guns had at their last equip.
hook.Add("PlayerDeath", "marauth.item.loadout.captureClips", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    character:CaptureWeaponClips()
end)

-- Death: strip issued rows. The set the character comes back with is minted fresh by the respawn listener below, so what the strip really buys is that role gear never outlives the life it was issued for: a player who dies and disconnects, or who is flagged off while dead, leaves none of it behind, and nothing they carried into the grave follows them out of it.
hook.Add("PlayerDeath", "marauth.item.issued.death", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    marauth.item.issued:RemoveAll(character)
end)

-- Respawn: re-issue whatever the current faction / class is owed. `Issue` is an idempotent top-up, so it only mints the rows that are actually missing: a player who kept part of their loadout (a death that never stripped it, an admin reissue) gets the remainder rather than a second set. Listening on `OnCharacterSpawn` puts this before `PlayerLoadout`, so anything the mint auto-equips is sitting in its slot by the time `ApplyLoadout` / `ApplyApparel` read them. On the very first spawn of a session the inventory isn't bound yet and this no-ops; the load-time `Reconcile` above covers that one.
hook.Add("OnCharacterSpawn", "marauth.item.issued.spawn", function(client, character)
    if ( !istable(character) ) then return end

    marauth.item.issued:Issue(character)
end)

-- Ends the shift for a role a schema marked with `bResetOnDeath` (on the class, or on the faction to cover every class under it): the character drops back to `MARAUTH_CONFIG_DEFAULT_FACTION` / `MARAUTH_CONFIG_DEFAULT_CLASS`. The move goes through `JoinFactionAndClass` so the model pick, the issued-gear reconcile, and any schema-level `CharacterFactionTransition` listener see an ordinary role change rather than a special death case.
local function resetRoleOnDeath(client)
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) or !character:ShouldResetOnDeath() ) then return end

    character:JoinFactionAndClass(tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0, tonumber(MARAUTH_CONFIG_DEFAULT_CLASS) or 0)
end

-- Deferred a tick because `hook.Call` walks its listener table in an undefined order: run inline, the reset could land either side of the issued-gear strip above and the default role's freshly minted loadout would be deleted again by it. A tick later every PlayerDeath listener has had its say, the corpse (built back in `DoPlayerDeath`) is already wearing the role the player died in, and the character is still embodied, so the transition's appearance recompute lands on the body they respawn with.
hook.Add("PlayerDeath", "marauth.character.roleResetOnDeath", function(client)
    timer.Simple(0, function()
        resetRoleOnDeath(client)
    end)
end)

-- Player vocals. The engine derives a player's pain / death sounds from the sound prefix baked into their model, so every character wearing a citizen body grunts with the same citizen voice and a masked soldier has no say in it. `marauth.sound` resolves the list per character (class, then faction, then the framework defaults in `MARAUTH_CONFIG_VOCAL_*`) and emits it here; the last two listeners drop the engine's own vocals so the two never double up. A role that declares its sounds as `false` is silent, and the engine sound stays suppressed for it: muteness is a choice a faction gets to make.
hook.Add("PlayerHurt", "marauth.sound.vocals.pain", function(client, attacker, healthRemaining)
    if ( ( tonumber(healthRemaining) or 0 ) <= 0 ) then return end

    marauth.sound:PlayPainVocal(client)
end)

-- The cry is emitted from `PlayerDeath` rather than from `PlayerDeathSound`, because `DoPlayerDeath` has run by then and the corpse `marauth.sound:PlayDeathVocal` wants to play it out of already exists. `PlayerDeathSound` is left doing nothing but muting the engine's own cry, which it has to do unconditionally: a role that resolved to silence still doesn't want the default one.
hook.Add("PlayerDeath", "marauth.sound.vocals.death", function(client)
    marauth.sound:PlayDeathVocal(client)
end)

hook.Add("PlayerDeathSound", "marauth.sound.vocals.mute", function(client)
    return true
end)

hook.Add("EntityEmitSound", "marauth.sound.vocals.suppress", function(data)
    if ( marauth.sound:IsEngineVocal(data) ) then return false end
end)

hook.Add("CanPlayerSuicide", "marauth.suicide.prevention", function(client)
    return false
end)

hook.Add("PlayerSpray", "marauth.spray.prevention", function(client)
    return true
end)
