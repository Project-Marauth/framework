---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.).

-- Players already found by SteamID64. Several per-frame paths resolve the same few ids over and over, and walking every player for each one grew with the square of the player count. A remembered player is checked against the id again before being handed back, so a slot that changed hands is never trusted.
local playersByID = {}

--- Resolves an online `Player` by their SteamID64. Answers from the players it has found before when it can, and otherwise walks `player.Iterator()` once and returns the first match. Safe to call from any realm; on the client only the local-player and other valid `Player` entities are visible to the iterator. Returns `nil` when the id is missing, malformed, or no online player matches.
---@realm shared
---@param steamID64 string|number The SteamID64 to look up. Numbers are coerced via `tostring`.
---@return Player|nil # The online player, or `nil` when none matches.
function marauth.util:GetPlayerBySteamID64(steamID64)
    if ( steamID64 == nil ) then return nil end

    local target = isstring(steamID64) and steamID64 or tostring(steamID64)
    if ( target == "" ) then return nil end

    local known = playersByID[target]
    if ( known != nil ) then
        if ( IsValid(known) and known:SteamID64() == target ) then return known end

        playersByID[target] = nil
    end

    for _, client in player.Iterator() do
        if ( self:IsValidPlayer(client) and client:SteamID64() == target ) then
            playersByID[target] = client

            return client
        end
    end

    return nil
end

-- Resolves a bodygroups-table key into a numeric bodygroup index. Integers (and integer-coercible strings like `"3"`) pass through as the index directly; non-numeric strings are looked up by name via `Entity:FindBodygroupByName` against the player's current model.
local function resolveBodygroupIndex(client, key)
    local id = tonumber(key)
    if ( id ) then return id end
    if ( !isstring(key) or key == "" ) then return nil end

    local index = client:FindBodygroupByName(key)
    if ( isnumber(index) and index >= 0 ) then return index end

    return nil
end

-- Applies one flat layer of bodygroup entries. Sub-table values are skipped here; the outer cascade handles them as gender / per-model overlays. With `bClear` the entries name which bodygroups to reset rather than what to set them to, so every resolvable key goes to submodel 0.
local function applyBodygroupLayer(client, layer, bClear)
    for k, v in pairs(layer) do
        if ( istable(v) ) then continue end

        local index = resolveBodygroupIndex(client, k)
        local value = tonumber(v)
        if ( index and value ) then
            client:SetBodygroup(index, bClear and 0 or value)
        end
    end
end

-- Shared cascade walk behind `ApplyBodygroups` / `ClearBodygroups`: the flat layer first, then the `male` / `female` overlay when a character is given, then the `<modelpath>` overlay, each overriding the last.
local function walkBodygroupLayers(client, bodygroups, character, bClear)
    if ( !IsValid(client) ) then return end
    if ( !istable(bodygroups) ) then return end

    applyBodygroupLayer(client, bodygroups, bClear)

    if ( istable(character) and isfunction(character.GetGender) ) then
        local genderLayer = bodygroups[character:GetGender()]
        if ( istable(genderLayer) ) then
            applyBodygroupLayer(client, genderLayer, bClear)
        end
    end

    local model = client:GetModel()
    if ( isstring(model) and model != "" ) then
        local modelLayer = bodygroups[model]
        if ( istable(modelLayer) ) then
            applyBodygroupLayer(client, modelLayer, bClear)
        end
    end
end

--- Applies a bodygroup definition table to a player's model. The definition can carry three kinds of entries that cascade in order, with later layers overriding earlier ones: 1. Flat entries: `[index|name] = value`. Applied to every player. 2. `male` / `female` sub-tables: flat entries applied when the character's gender matches. Skipped when no character is given or the character isn't currently embodied. 3. `<modelpath>` sub-tables: flat entries applied when the player's current model equals the key exactly. Keys in any flat layer may be either an integer bodygroup index or the bodygroup's name; names are resolved via `Entity:FindBodygroupByName` against the player's current model. Values are numeric bodygroup values. The caller is responsible for resetting bodygroups beforehand when a clean slate is needed (`CHARACTER:ResetBodygroups`); this function only writes the entries it finds.
---@realm shared
---@param client Player The target player.
---@param bodygroups table A bodygroup definition table.
---@param character? table Character used to resolve the gender overlay; pass nil to skip it.
function marauth.util:ApplyBodygroups(client, bodygroups, character)
    walkBodygroupLayers(client, bodygroups, character, false)
end

--- Resets every bodygroup a definition table names back to submodel 0, walking the same flat / per-gender / per-model cascade as `ApplyBodygroups` so exactly the entries that would have been written are the ones cleared. The values in the table are ignored; only its keys matter. Use this to take one item's contribution back off a model without resetting the whole model, which is what preview panels need when a cosmetic is toggled off. The server-side recompute has no use for it: `CHARACTER:ApplyApparel` zeroes everything via `CHARACTER:ResetBodygroups` and relayers from scratch.
---@realm shared
---@param client Player The target player or preview entity.
---@param bodygroups table A bodygroup definition table whose keys name the bodygroups to reset.
---@param character? table Character used to resolve the gender overlay; pass nil to skip it.
function marauth.util:ClearBodygroups(client, bodygroups, character)
    walkBodygroupLayers(client, bodygroups, character, true)
end
