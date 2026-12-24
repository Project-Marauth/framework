---@class marauth.character
--- Character registry and factory: in-memory lookup tables plus the CHARACTER metatable.
---@field indices table Array of all registered characters.
---@field stored table Map of character id to character.
---@field meta table The CHARACTER metatable.
marauth.character = marauth.character or {}
marauth.character.indices = marauth.character.indices or {}
marauth.character.stored = marauth.character.stored or {}
marauth.character.meta = marauth.character.meta or {}
marauth.character.meta.__index = marauth.character.meta
marauth.character.privateData = marauth.character.privateData or { keys = {}, prefixes = {} }

--- Marks a `character.data` key as owner-only. It still reaches the character's own player through `character.set`, but it is stripped from every copy of that character sent to anyone else, including the join backfill and the repair sweep. Use it for anything other players must never read off the wire, such as balances. Pass `bPrefix` to cover every key that starts with `key`, e.g. `"currency_"`.
---@realm shared
---@param key string The data key, or the prefix when `bPrefix` is set.
---@param bPrefix? boolean Treat `key` as a prefix.
function marauth.character:RegisterPrivateData(key, bPrefix)
    if ( !isstring(key) or key == "" ) then return end

    if ( bPrefix ) then
        self.privateData.prefixes[key] = true
    else
        self.privateData.keys[key] = true
    end
end

--- Whether a `character.data` key was registered as owner-only through `RegisterPrivateData`, directly or by prefix.
---@realm shared
---@param key string
---@return boolean bPrivate
function marauth.character:IsPrivateData(key)
    if ( !isstring(key) ) then return false end
    if ( self.privateData.keys[key] ) then return true end

    for prefix in pairs(self.privateData.prefixes) do
        if ( string.sub(key, 1, #prefix) == prefix ) then return true end
    end

    return false
end

--- Registers a character in the in-memory lookup tables. Replaces any existing entry with the same ID in place, so restoring the same character twice does not produce duplicate index entries.
---@realm server
---@param character table The character to register.
function marauth.character:Register(character)
    if ( !istable(character) or !isnumber(character.id) ) then return end

    local existing = self.stored[character.id]
    self.stored[character.id] = setmetatable(character, {__index = self.meta})

    if ( existing ) then
        for i = 1, #self.indices do
            if ( self.indices[i] == existing ) then
                self.indices[i] = setmetatable(character, {__index = self.meta})
                return
            end
        end
    end

    self.indices[#self.indices + 1] = setmetatable(character, {__index = self.meta})
end

--- Removes a character from the in-memory lookup tables. The inverse of `Register`, used by `marauth.character:Delete` once the row is gone so a stale entry can't be resurrected by a later `Load`. Safe to call for an id that was never registered.
---@realm shared
---@param id number The character id to drop.
---@return table|nil character The character that was removed, or nil when the id was unknown.
function marauth.character:Unregister(id)
    id = tonumber(id)
    if ( !id ) then return nil end

    local existing = self.stored[id]
    if ( !existing ) then return nil end

    self.stored[id] = nil

    for i = #self.indices, 1, -1 do
        if ( self.indices[i] == existing or ( tonumber(self.indices[i].id) or 0 ) == id ) then
            table.remove(self.indices, i)
        end
    end

    return existing
end

--- Builds a fresh in-memory character from optional initial data. The returned character is NOT registered or persisted; call `Save` to write it to the database and register it.
---@realm server
---@param data? table Initial fields: steamID64, name, model, skin, faction, data.
---@return table character The new unsaved character object.
function marauth.character:Create(data)
    local character = setmetatable({}, self.meta)
    character.data = {}
    character.tempData = {}
    character.equipment = {}
    character.apparel = {}
    character.playTime = 0

    if ( istable(data) ) then
        character.steamID64 = data.steamID64
        character.name = data.name
        character.model = data.model
        character.skin = data.skin
        character.faction = data.faction
        character.invID = tonumber(data.invID) or tonumber(data.inventory)

        if ( istable(data.equipment) ) then
            for key, value in pairs(data.equipment) do
                character.equipment[key] = value
            end
        end

        if ( istable(data.apparel) ) then
            for key, value in pairs(data.apparel) do
                character.apparel[key] = value
            end
        end

        if ( istable(data.data) ) then
            for key, value in pairs(data.data) do
                character.data[key] = value
            end
        end
    end

    return character
end

-- Skin list used when `MARAUTH_CONFIG_FACE_SKINS` has no entry for a model. Mirrors the generic 0-7 face range every HL2 citizen model ships.
MARAUTH_CHARACTER_DEFAULT_SKINS = MARAUTH_CHARACTER_DEFAULT_SKINS or { 0, 1, 2, 3, 4, 5, 6, 7 }

--- Returns the ordered list of selectable skin ids for a model path, preferring the per-model `MARAUTH_CONFIG_FACE_SKINS` entry and falling back to `MARAUTH_CHARACTER_DEFAULT_SKINS`. Shared so the creator UI and the server-side creation validator agree on what a legal skin is.
---@realm shared
---@param model string Model path to look up.
---@return table skins Ordered array of skin ids.
function marauth.character:GetModelSkins(model)
    if ( istable(MARAUTH_CONFIG_FACE_SKINS) and isstring(model) ) then
        local list = MARAUTH_CONFIG_FACE_SKINS[model]
        if ( istable(list) and list[1] != nil ) then
            return list
        end
    end

    return MARAUTH_CHARACTER_DEFAULT_SKINS
end

--- True when `skin` is one of the skin ids `model` offers.
---@realm shared
---@param model string Model path.
---@param skin number Skin index to test.
---@return boolean
function marauth.character:HasModelSkin(model, skin)
    skin = tonumber(skin)
    if ( !skin ) then return false end

    local skins = self:GetModelSkins(model)
    for i = 1, #skins do
        if ( tonumber(skins[i]) == skin ) then return true end
    end

    return false
end

-- The apparel slots the creator offers a starting garment for, in the order they read down the body. Head and face are deliberately absent: a new arrival is issued working clothes, not a hat. Shared so the creator UI, the preset resolver and the server-side validator all offer and accept exactly the same set.
MARAUTH_CREATION_OUTFIT_SLOTS = {
    MARAUTH_APPAREL_TORSO,
    MARAUTH_APPAREL_LEGS,
    MARAUTH_APPAREL_FEET,
}

--- Returns the items offered as starting garments for one apparel slot, ordered by name so the creator's tiles are stable between sessions rather than following `pairs`. An item opts in with `ITEM.bCreationOutfit`; nothing else marks a garment as issuable, so a schema controls the whole offering from its item definitions. Shared, so the creator and the server-side validator read the same list.
---@realm shared
---@param slotKey string Apparel slot key, e.g. `MARAUTH_APPAREL_TORSO`.
---@return table items Ordered array of item definitions.
function marauth.character:GetCreationOutfits(slotKey)
    local results = {}
    if ( !isstring(slotKey) ) then return results end

    for _, definition in pairs(marauth.item.stored) do
        if ( definition.bCreationOutfit == true and definition.apparelSlot == slotKey ) then
            results[#results + 1] = definition
        end
    end

    table.sort(results, function(a, b)
        return tostring(a.name or a.id) < tostring(b.name or b.id)
    end)

    return results
end

--- True when `id` names an item offered as a starting garment for `slotKey`. The slot is part of the test so a crafted payload cannot put a jacket on the character's feet.
---@realm shared
---@param slotKey string Apparel slot the garment must belong to.
---@param id string Item id to test.
---@return boolean
function marauth.character:IsCreationOutfit(slotKey, id)
    if ( !isstring(id) or id == "" ) then return false end

    local definition = marauth.item:Get(id)

    return istable(definition) and definition.bCreationOutfit == true and definition.apparelSlot == slotKey
end

--- Returns the starting-outfit presets a schema declares in `MARAUTH_CONFIG_OUTFIT_PRESETS`, dropping any whose garments are not all currently offered. A preset naming an item that has since been removed or lost its `bCreationOutfit` flag therefore disappears from the picker rather than producing a server refusal the player cannot act on.
---@realm shared
---@return table presets Ordered array of `{ id, name, description, outfit }` definitions.
function marauth.character:GetOutfitPresets()
    local results = {}
    if ( !istable(MARAUTH_CONFIG_OUTFIT_PRESETS) ) then return results end

    for i = 1, #MARAUTH_CONFIG_OUTFIT_PRESETS do
        local preset = MARAUTH_CONFIG_OUTFIT_PRESETS[i]
        if ( !istable(preset) or !istable(preset.outfit) ) then continue end

        local bOffered = true
        for slotKey, id in pairs(preset.outfit) do
            if ( !self:IsCreationOutfit(slotKey, id) ) then
                bOffered = false
                break
            end
        end

        if ( bOffered ) then
            results[#results + 1] = preset
        end
    end

    return results
end

--- Returns the id of the preset an outfit exactly matches, or nil when it matches none. Compared slot by slot in both directions so a partial overlap is not mistaken for the whole set, which is what lets the picker re-light a preset the player happens to reassemble by hand.
---@realm shared
---@param outfit table Map of apparel slot key to item id.
---@return string|nil id The matching preset id, or nil.
function marauth.character:GetPresetFor(outfit)
    if ( !istable(outfit) ) then return nil end

    local presets = self:GetOutfitPresets()
    for i = 1, #presets do
        local preset = presets[i]
        local bMatch = true

        for j = 1, #MARAUTH_CREATION_OUTFIT_SLOTS do
            local slotKey = MARAUTH_CREATION_OUTFIT_SLOTS[j]
            if ( outfit[slotKey] != preset.outfit[slotKey] ) then
                bMatch = false
                break
            end
        end

        if ( bMatch ) then return preset.id end
    end

    return nil
end

--- Returns the array of all registered characters.
---@realm shared
---@return table characters Array of every registered character.
function marauth.character:GetAll()
    return self.indices
end

--- Re-applies the character metatable to a networked payload. Accepts either a single character table or an array of them and returns the same value with the metatable attached, so callers can chain.
---@realm shared
---@param data table A character table or list of character tables.
---@return table data The same `data` with metatables applied.
function marauth.character:Deserialize(data)
    if ( !istable(data) ) then return data end

    if ( data[1] == nil ) then
        return setmetatable(data, self.meta)
    end

    for i = 1, #data do
        if ( istable(data[i]) ) then
            setmetatable(data[i], self.meta)
        end
    end

    return data
end

-- Lua pattern matching any byte a character name may not hold: digits, everything outside printable ASCII, and the three quoting characters (double quote, backslash, backtick). Numbers, accented letters, emoji, other UTF-8 sequences and control characters are all caught, and a name can never close or escape a quoted string in anything that later embeds it. The apostrophe stays legal because real names need it.
MARAUTH_CHARACTER_NAME_INVALID = "[^ !#-/:-Z%[%]%^_a-~]"

-- Lua pattern matching the bytes no stored name may hold whatever path set it: control characters and the three quoting characters. Narrower than `MARAUTH_CHARACTER_NAME_INVALID` because staff and schemas legitimately set names with digits and designations.
MARAUTH_CHARACTER_NAME_UNSAFE = "[%c\"\\`]"

--- Removes control characters and quoting characters from a name, leaving everything else as it was. `CHARACTER:SetName` runs every name through this, so a rename that skips the creator's rules still cannot store them.
---@realm shared
---@param text string The text to clean.
---@return string cleaned The text without control characters, double quotes, backslashes or backticks.
function marauth.character:StripUnsafeNameCharacters(text)
    if ( !isstring(text) ) then return "" end

    local cleaned = string.gsub(text, MARAUTH_CHARACTER_NAME_UNSAFE, "")

    return cleaned
end

--- Removes every byte a character name may not hold, leaving printable ASCII without digits or quoting characters. The creator's name entry runs pasted text through this so it never holds what the server would refuse.
---@realm shared
---@param text string The text to clean.
---@return string cleaned The text with every digit, quoting character and non-printable-ASCII byte removed.
function marauth.character:StripNameCharacters(text)
    if ( !isstring(text) ) then return "" end

    local cleaned = string.gsub(text, MARAUTH_CHARACTER_NAME_INVALID, "")

    return cleaned
end

--- True when `text` holds printable ASCII without digits or quoting characters, which is all a character name may contain. Shared so the creator and the server's creation check refuse the same names.
---@realm shared
---@param text string The text to check.
---@return boolean bValid
function marauth.character:IsValidNameText(text)
    return isstring(text) and !string.find(text, MARAUTH_CHARACTER_NAME_INVALID)
end

--- The sentence, or `@key` phrase reference, a player reads when every character slot they have is taken. Runs the shared `GetCharacterSlotsFullMessage(client)` hook first, so an addon that limits slots can say how to earn more; returning nothing keeps the default.
---@realm shared
---@param client Player The player who ran out of slots.
---@return string message
function marauth.character:GetSlotsFullMessage(client)
    local message = hook.Run("GetCharacterSlotsFullMessage", client)
    if ( isstring(message) and message != "" ) then return message end

    return "@character.slots.full"
end

--- Whether a player may put their character down and return to the main menu right now. Refused for anyone dead, down on the floor or restrained, since each of those is a situation the character is meant to sit through, and for anything an addon vetoes through the shared `CanPlayerLeaveCharacter(client, character)` hook, which returns false and optionally the sentence, or `@key` phrase reference, to show. Shared so the menu can explain a refusal before asking the server, which checks again.
---@realm shared
---@param client Player The player who wants to leave their character.
---@return boolean bAllowed
---@return string|nil reason The sentence, or `@key` phrase reference, to show when refused.
function marauth.character:CanLeave(client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false, "@character.leave.none" end

    if ( !client:Alive() ) then return false, "@character.leave.dead" end
    if ( client:IsRagdolled() ) then return false, "@character.leave.down" end
    if ( hook.Run("IsPlayerRestrained", client) == true ) then return false, "@character.leave.restrained" end

    local bAllowed, reason = hook.Run("CanPlayerLeaveCharacter", client, character)
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason != "" and reason or "@character.leave.refused"
    end

    return true
end
