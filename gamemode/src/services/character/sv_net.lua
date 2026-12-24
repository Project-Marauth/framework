-- Server-side receivers for the character menu. Every one of these is reachable from an arbitrary client, so each validates ownership and payload shape before it touches persistence: `character.load` is the only path that binds a row to a player, and `character.create` is the only path that mints one.

-- Rejects a client request with a human-readable reason: a sentence, or an `@key` phrase reference the client resolves. The selection / creation UI shows it as a notification.
local function refuse(client, reason)
    net.Start("marauth.character.refused")
        net.WriteString(reason)
    net.Send(client)

    marauth.util:PrintDebug("[Character] Refused request from " .. client:SteamName() .. ": " .. reason)
end

-- Normalises a submitted character name: trims the ends and collapses internal whitespace runs so " John   Doe " and "John Doe" can't coexist as visually identical characters, then refuses digits, quoting characters and anything outside printable ASCII so no name carries numbers, quotation marks, accents, emoji, lookalike letters or control characters. Returns nil plus a reason when the result isn't a legal name.
local function sanitizeName(value)
    if ( !isstring(value) ) then return nil, "@character.name.text" end

    local collapsed = string.gsub(value, "%s+", " ")
    local name = string.Trim(collapsed)

    if ( !marauth.character:IsValidNameText(name) ) then
        return nil, "@character.name.invalid"
    end

    local length = string.len(name)
    if ( length < MARAUTH_CONFIG_CHARACTER_NAME_MIN ) then
        return nil, marauth.language:Pack("character.name.min", MARAUTH_CONFIG_CHARACTER_NAME_MIN)
    end

    if ( length > MARAUTH_CONFIG_CHARACTER_NAME_MAX ) then
        return nil, marauth.language:Pack("character.name.max", MARAUTH_CONFIG_CHARACTER_NAME_MAX)
    end

    return name
end

-- Resolves the faction a creation payload is allowed to use. Defaults closed: only `MARAUTH_CONFIG_DEFAULT_FACTION` is creatable, because that is the only faction the creator UI offers. A schema that wants a pick-your-faction creator claims `CanCreateCharacterInFaction` and returns true for the indices it permits.
local function resolveCreationFaction(client, requested)
    local index = tonumber(requested) or tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0

    local faction = marauth.faction:GetByIndex(index)
    if ( !istable(faction) ) then return nil, "@character.faction.missing" end

    if ( index != ( tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0 ) and hook.Run("CanCreateCharacterInFaction", client, index) != true ) then
        return nil, "@character.faction.cannotcreate"
    end

    local whitelistID = marauth.whitelist:GetRequired(faction)
    if ( whitelistID and marauth.whitelist:IsEnabled() and !client:HasPrivilege(marauth.usergroup:RolePrivilege("faction", whitelistID)) ) then
        return nil, "@character.faction.notwhitelisted"
    end

    return index, faction
end

-- Validates the appearance half of a creation payload against what the chosen model actually offers, writing accepted values into `data`. Every field is gated on the model rather than on the faction or the declared gender, because the model is what carries the bodygroups: a model with no `hair` offers no styles, so the field is dropped rather than refused and the same creator works unchanged on a schema whose models have none of this. A model that does offer a choice refuses anything outside it instead of clamping, so a crafted value is a rejection rather than a silent substitution.
local function resolveAppearanceData(selection, model, data)
    local appearance = marauth.appearance

    if ( appearance:GetHairStyles(model)[1] != nil ) then
        if ( !appearance:HasHairStyle(model, selection.hair) ) then
            return false, "@character.appearance.hairstyle"
        end

        data[MARAUTH_DATA_HAIR] = tonumber(selection.hair)

        if ( appearance:GetHairColorGroups()[1] != nil ) then
            if ( !appearance:HasHairColor(selection.hairColor) ) then
                return false, "@character.appearance.haircolor"
            end

            data[MARAUTH_DATA_HAIR_COLOR] = appearance:ToColor(selection.hairColor)
        end
    end

    if ( appearance:GetBeardStyles(model)[1] != nil ) then
        if ( !appearance:HasBeardStyle(model, selection.beard) ) then
            return false, "@character.appearance.beardstyle"
        end

        data[MARAUTH_DATA_BEARD] = tonumber(selection.beard)
    end

    if ( appearance:HasBustSize(model) and selection.bust != nil ) then
        if ( !appearance:IsValidBustSize(selection.bust) ) then
            return false, "@character.appearance.bust"
        end

        local size = appearance:SnapBustSize(selection.bust)
        if ( size != 0 ) then
            data[MARAUTH_DATA_BUST] = size
        end
    end

    return true
end

-- The apparel slots the creator offers a starting garment for, taken from the shared list in `sh_character.lua` so the validator can never drift from what the creator UI offers.
local CREATION_OUTFIT_SLOTS = MARAUTH_CREATION_OUTFIT_SLOTS

-- Validates the starting-outfit half of a creation payload into a `{ [slotKey] = itemID }` table. A slot the player left unset is simply absent rather than an error, so a schema that offers nothing for a slot needs no special case; a slot set to something not on offer for that exact slot is a refusal, because it is a crafted value rather than an empty one. A faction declaring `bNoOutfit` never shows the Clothing step, so any garment sent for it is refused.
local function resolveCreationOutfit(selection, faction)
    local chosen = istable(selection.outfit) and selection.outfit or {}
    local outfit = {}

    if ( faction.bNoOutfit ) then
        if ( next(chosen) != nil ) then return nil, "@character.outfit.notallowed" end

        return outfit
    end

    for i = 1, #CREATION_OUTFIT_SLOTS do
        local slotKey = CREATION_OUTFIT_SLOTS[i]
        local id = chosen[slotKey]

        if ( id != nil ) then
            if ( !marauth.character:IsCreationOutfit(slotKey, id) ) then
                return nil, "@character.outfit.unavailable"
            end

            outfit[slotKey] = id
        end
    end

    return outfit
end

-- Hands a freshly created character the starting garments they picked, already worn. Runs inside the create flow's post-inventory callback, so the inventory exists. A garment that fails to grant is logged and skipped rather than aborting the rest: a new character with two of their three chosen items is a far better outcome than one stuck mid-creation, and the validator has already established every id was legitimate.
local function grantCreationOutfit(character, outfit)
    if ( !istable(outfit) or !next(outfit) ) then return end

    local inventory = character:GetInventory()
    if ( !istable(inventory) ) then
        marauth.util:PrintWarning("[Character] Cannot grant starting outfit: character " .. tostring(character:GetID()) .. " has no inventory")
        return
    end

    for slotKey, id in pairs(outfit) do
        local bSuccess, _, code = inventory:GrantWorn(character, id, slotKey)
        if ( !bSuccess ) then
            marauth.util:PrintWarning("[Character] Failed to grant starting " .. slotKey .. " (" .. tostring(id) .. ") to character " .. tostring(character:GetID()) .. ": " .. tostring(code))
        end
    end
end

-- Full validation of a creation payload. Returns the sanitised create-data table, or nil plus a refusal reason. Everything the client sends is treated as a suggestion: the name is rewritten and checked against the name filter lists, the faction is gated, and the model / skin / appearance must appear in the faction's own pool so a crafted payload can't mint a Combine soldier from the citizen creator.
local function buildCreateData(client, selection)
    if ( !istable(selection) ) then return nil, "@character.create.malformed" end

    local characters = client:GetCharacters()
    if ( #characters >= client:GetCharacterLimit() ) then
        return nil, marauth.character:GetSlotsFullMessage(client)
    end

    local name, nameError = sanitizeName(selection.name)
    if ( !name ) then return nil, nameError end

    local bNameAllowed, nameRefusal = marauth.character:CanUseName(name, client)
    if ( !bNameAllowed ) then return nil, nameRefusal end

    local factionIndex, faction = resolveCreationFaction(client, selection.faction)
    if ( !factionIndex ) then return nil, faction end

    local model = selection.model
    if ( !marauth.faction:HasModel(faction, model) ) then
        return nil, "@character.model.unavailable"
    end

    local data = {}

    local skin = tonumber(selection.skin) or 0

    if ( marauth.appearance:GetEyeColors()[1] != nil ) then
        local eyeColor = selection.eyeColor
        if ( !marauth.appearance:GetEyeColor(eyeColor) ) then
            return nil, "@character.appearance.eyecolormissing"
        end

        if ( !marauth.appearance:HasSkinForEyeColor(model, eyeColor, skin) ) then
            return nil, "@character.appearance.eyecolor"
        end

        data[MARAUTH_DATA_EYE_COLOR] = eyeColor
    elseif ( !marauth.character:HasModelSkin(model, skin) ) then
        return nil, "@character.appearance.skin"
    end

    local appearanceOK, appearanceError = resolveAppearanceData(selection, model, data)
    if ( !appearanceOK ) then return nil, appearanceError end

    local outfit, outfitError = resolveCreationOutfit(selection, faction)
    if ( !outfit ) then return nil, outfitError end

    local createData = {
        steamID64 = client:SteamID64(),
        name = name,
        model = model,
        skin = skin,
        faction = factionIndex,
        creationOutfit = outfit,
    }

    if ( selection.bWearsGlasses == true ) then
        data[MARAUTH_DATA_GLASSES_REQUIRED] = true
    end

    if ( selection.gender == "male" or selection.gender == "female" ) then
        data[MARAUTH_DATA_GENDER] = selection.gender
    end

    if ( MARAUTH_CONFIG_PERSIST_FACTION != false and isstring(faction.id) ) then
        data[MARAUTH_DATA_FACTION] = faction.id
    end

    if ( next(data) ) then
        createData.data = data
    end

    return createData
end

-- Accounts with a create in flight. The slot ceiling in `buildCreateData` counts `client:GetCharacters()`, but a new character only joins that list in the innermost callback, two database round trips later. Against an async back-end that leaves a window in which a client can send several creates that each pass the same count and each mint a row, walking straight past its own character limit; the dispatcher's 0.1s cooldown narrows the window rather than closing it. One create at a time per account closes it.
local creating = {}

-- A create that was still in flight when its player left would otherwise hold the flag forever, locking that account out of creation for the rest of the map.
hook.Add("PlayerDisconnected", "marauth.character.createFlag", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    creating[client:SteamID64()] = nil
end)

--- Creates, persists, and loads a new character from a client's creation selection, then networks the result back. Fires `CanPlayerCreateCharacter(client, createData)` after validation and before anything is saved, return false (and a reason) to refuse.
---@realm server
---@param client Player The requesting player.
---@param selection table Creation payload with `name`, `model`, `skin`, and `faction` fields.
net.Receive("marauth.character.create", function(len, client)
    local selection = net.ReadTable()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local steamID64 = client:SteamID64()
    if ( creating[steamID64] ) then
        refuse(client, "@character.create.inflight")
        return
    end

    local createData, reason = buildCreateData(client, selection)
    if ( !createData ) then
        refuse(client, reason)
        return
    end

    local bAllowed, hookReason = hook.Run("CanPlayerCreateCharacter", client, createData)
    if ( bAllowed == false ) then
        refuse(client, isstring(hookReason) and hookReason or "@character.create.refused")
        return
    end

    creating[steamID64] = true

    local character = marauth.character:Create(createData)

    marauth.character:Save(character, function(charSuccess)
        if ( !charSuccess ) then
            creating[steamID64] = nil
            marauth.util:PrintError("Failed to save character")

            if ( marauth.util:IsValidPlayer(client) ) then
                refuse(client, "@character.create.savefailed")
            end

            return
        end

        character:CreateInventory(function(invSuccess)
            creating[steamID64] = nil

            if ( !invSuccess ) then
                marauth.util:PrintError("Failed to create inventory for character " .. tostring(character:GetID()))

                if ( marauth.util:IsValidPlayer(client) ) then
                    refuse(client, "@character.create.inventoryfailed")
                end

                marauth.character:Delete(character, function(bDeleted, result)
                    if ( bDeleted ) then return end

                    marauth.util:PrintWarning("[Character] Could not remove orphaned character " .. tostring(character:GetID()) .. ": " .. tostring(result))
                end)

                return
            end

            if ( !marauth.util:IsValidPlayer(client) ) then return end

            grantCreationOutfit(character, createData.creationOutfit)

            local characters = client:GetCharacters()
            characters[#characters + 1] = character

            local bLoaded = false
            if ( !client:GetCharacter() ) then
                bLoaded = marauth.character:Load(client, character:GetID())
            end

            local packed = sfs.encode(character)
            local bCompressed = #packed > 60000

            if ( bCompressed ) then
                packed = util.Compress(packed)
            end

            net.Start("marauth.character.created")
                net.WriteBool(bCompressed)
                net.WriteUInt(#packed, 16)
                net.WriteData(packed, #packed)
                net.WriteBool(bLoaded)
            net.Send(client)

            hook.Run("OnCharacterCreated", client, character)
        end)
    end)
end)

--- Loads an existing character by ID for a validated player. The id is only honoured when the row belongs to the requester: `marauth.character.stored` is a process-global registry holding every connected player's characters, so an unchecked id would let any client embody someone else's character.
---@realm server
---@param client Player The requesting player.
---@param id number The character ID to load.
net.Receive("marauth.character.load", function(len, client)
    local id = net.ReadUInt(32)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    id = tonumber(id)
    if ( !id ) then
        refuse(client, "@character.missing")
        return
    end

    local character = marauth.character.stored[id]
    if ( !istable(character) or character.steamID64 != client:SteamID64() ) then
        refuse(client, "@character.notyours")
        return
    end

    if ( character.bDeleting ) then
        refuse(client, "@character.missing")
        return
    end

    local active = client:GetCharacter()
    if ( istable(active) ) then
        if ( active:GetID() != id ) then
            refuse(client, "@character.load.leavefirst")
        end

        return
    end

    if ( hook.Run("CanPlayerUseCharacter", client, character) == false ) then
        refuse(client, "@character.load.refused")
        return
    end

    marauth.character:Load(client, id)
end)

-- Ceiling on how many players one `character.request` may ask about. A full server is the honest upper bound; anything past it is a crafted payload trying to turn a single message into an unbounded fan-out.
local REQUEST_LIMIT = 64

--- Re-sends the active characters of the named players to the requester. Repair path for `character.set`, which is fire-and-forget: a broadcast that landed before the recipient had created the owner's entity leaves that client permanently unable to describe the player, and nothing else would ever re-send it. Answering discloses nothing the requester couldn't already have, since `character.set` is broadcast to everyone, so the only validation needed is that each target really is a player.
---@realm server
---@param client Player The requesting player.
---@param targets table Array of Player entities to describe.
net.Receive("marauth.character.request", function(len, client)
    local targets = {}
    for i = 1, net.ReadUInt(16) do
        targets[i] = net.ReadPlayer()
    end

    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !istable(targets) ) then return end

    local accepted = {}
    for i = 1, #targets do
        if ( #accepted >= REQUEST_LIMIT ) then break end

        local target = targets[i]
        if ( !marauth.util:IsValidPlayer(target) or !IsValid(target) ) then continue end

        accepted[#accepted + 1] = target
    end

    marauth.character:NetworkCharactersTo(client, accepted)
end)

--- Permanently deletes one of the requester's own characters. Refused for a character they are currently playing as: the menu only offers deletion before a character is loaded, and tearing down a live character is a separate concern. Fires `CanPlayerDeleteCharacter(client, character)` before the delete starts, return false (and a reason) to refuse.
---@realm server
---@param client Player The requesting player.
---@param id number The character ID to delete.
net.Receive("marauth.character.delete", function(len, client)
    local id = net.ReadUInt(32)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    id = tonumber(id)
    if ( !id ) then
        refuse(client, "@character.missing")
        return
    end

    local character = marauth.character.stored[id]
    if ( !istable(character) or character.steamID64 != client:SteamID64() ) then
        refuse(client, "@character.notyours")
        return
    end

    local active = client:GetCharacter()
    if ( istable(active) and active:GetID() == id ) then
        refuse(client, "@character.delete.active")
        return
    end

    if ( character.bDeleting ) then
        refuse(client, "@character.delete.inprogress")
        return
    end

    local bAllowed, hookReason = hook.Run("CanPlayerDeleteCharacter", client, character)
    if ( bAllowed == false ) then
        refuse(client, isstring(hookReason) and hookReason or "@character.delete.refused")
        return
    end

    marauth.character:Delete(character, function(bSuccess, result)
        if ( bSuccess or !marauth.util:IsValidPlayer(client) ) then return end

        refuse(client, "@character.delete.failed")
        marauth.util:PrintWarning("[Character] Delete of " .. tostring(id) .. " failed: " .. tostring(result))
    end)
end)

-- Seconds a player waits between two returns to the main menu. Every return writes the inventory and the character row and respawns the player, so an unthrottled client could turn the button into a save storm.
local LEAVE_COOLDOWN = 10

-- When each player may next leave their character, by player. Weak keys, so a disconnect needs no cleanup.
local nextLeave = setmetatable({}, { __mode = "k" })

--- Returns the requester to the main menu by unloading the character they are playing, once `marauth.character:CanLeave` agrees. Fires `OnPlayerLeftCharacter(client, character)` after a voluntary return, which is what tells it apart from `/charkick` for listeners such as the logger.
---@realm server
---@param client Player The requesting player.
net.Receive("marauth.character.leave", function(len, client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local now = CurTime()
    if ( ( nextLeave[client] or 0 ) > now ) then
        refuse(client, "@character.leave.cooldown")
        return
    end

    local bAllowed, reason = marauth.character:CanLeave(client)
    if ( !bAllowed ) then
        refuse(client, reason or "@character.leave.refused")
        return
    end

    if ( !marauth.character:Unload(client) ) then
        refuse(client, "@character.leave.failed")
        return
    end

    nextLeave[client] = now + LEAVE_COOLDOWN

    hook.Run("OnPlayerLeftCharacter", client, character)
end)
