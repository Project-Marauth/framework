--- Server-side part attachment. The authoritative set of parts a player wears lives here, keyed by the source that put each one on, and is published to every client as one broadcast SyncVar.
---@realm server

-- Which source attached each part, keyed by SteamID64 then part id. Server-only and deliberately not part of what replicates: a client needs to know a part is worn, never why. It is what lets the inventory recompute rewrite every part it owns without touching one an addon attached by hand.
marauth.pac.sources = marauth.pac.sources or {}

local function sourcesFor(client)
    local steamID = client:SteamID64()
    marauth.pac.sources[steamID] = marauth.pac.sources[steamID] or {}

    return marauth.pac.sources[steamID]
end

-- Failure code for an attach a `CanAttachPacPart` hook refused.
local PAC_FAIL_REFUSED = "REFUSED"

--- Asks `CanAttachPacPart` whether a part may go on. Only an explicit `false` refuses.
---@realm server
---@param client Player
---@param partID string
---@param sourceTag string
---@return boolean bAllowed
local function partAllowed(client, partID, sourceTag)
    return hook.Run("CanAttachPacPart", client, partID, sourceTag) != false
end

--- Publishes the player's current part set. Called once per mutation batch rather than once per part, so a loadout that puts four parts on at spawn is one message instead of four.
---@realm server
---@param client Player
function marauth.pac:Publish(client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    local set = {}
    for id in pairs(sourcesFor(client)) do
        set[id] = true
    end

    client:SetSyncVar(MARAUTH_PAC_SYNCVAR_PARTS, set)
end

--- Returns the ids of every part `client` currently wears, as a `{ partID = true }` map. A copy, so a caller iterating it while attaching or detaching is not iterating the live table.
---@realm server
---@param client Player
---@return table set
function marauth.pac:GetParts(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return {} end

    local set = {}
    for id in pairs(sourcesFor(client)) do
        set[id] = true
    end

    return set
end

--- Whether `client` currently wears `partID`.
---@realm server
---@param client Player
---@param partID string
---@return boolean
function marauth.pac:Has(client, partID)
    if ( !marauth.util:IsValidPlayer(client) or !isstring(partID) ) then return false end

    return sourcesFor(client)[partID] != nil
end

--- Attaches a registered part to `client`. Idempotent: attaching a part the player already wears succeeds and only rewrites its source, which is what lets the inventory recompute claim a part an addon attached first without a detach / attach flicker on every client. Fires `CanAttachPacPart(client, partID, sourceTag)` before a part is put on, return false to refuse; an item-driven part the hook refuses is also left off by `Refresh`.
---@realm server
---@param client Player
---@param partID string Registered part id.
---@param sourceTag? string A `MARAUTH_PAC_SOURCE_*` tag. Defaults to MANUAL, which the inventory recompute never disturbs.
---@return boolean ok
---@return string|nil failureCode One of `INVALID_PLAYER`, `UNKNOWN_PART`, `DISABLED`, `REFUSED`.
function marauth.pac:Attach(client, partID, sourceTag)
    if ( !marauth.util:IsValidPlayer(client) ) then return false, MARAUTH_PAC_FAIL_INVALID_PLAYER end
    if ( !self:IsEnabled() ) then return false, MARAUTH_PAC_FAIL_DISABLED end
    if ( !self:Get(partID) ) then return false, MARAUTH_PAC_FAIL_UNKNOWN_PART end

    sourceTag = isstring(sourceTag) and sourceTag or MARAUTH_PAC_SOURCE_MANUAL
    if ( !partAllowed(client, partID, sourceTag) ) then return false, PAC_FAIL_REFUSED end

    local sources = sourcesFor(client)
    local previous = sources[partID]

    sources[partID] = sourceTag

    if ( previous == nil ) then
        self:Publish(client)
        hook.Run("OnPacPartAttached", client, partID, sources[partID])
    end

    return true
end

--- Detaches a part from `client`.
---@realm server
---@param client Player
---@param partID string Registered part id.
---@return boolean ok
---@return string|nil failureCode One of `INVALID_PLAYER`, `NOT_ATTACHED`.
function marauth.pac:Detach(client, partID)
    if ( !marauth.util:IsValidPlayer(client) ) then return false, MARAUTH_PAC_FAIL_INVALID_PLAYER end
    if ( !isstring(partID) ) then return false, MARAUTH_PAC_FAIL_NOT_ATTACHED end

    local sources = sourcesFor(client)
    if ( sources[partID] == nil ) then return false, MARAUTH_PAC_FAIL_NOT_ATTACHED end

    sources[partID] = nil

    self:Publish(client)
    hook.Run("OnPacPartDetached", client, partID)

    return true
end

--- Detaches every part `client` wears, or only those a given source put on. Publishes once regardless of how many came off.
---@realm server
---@param client Player
---@param sourceTag? string Limit the clear to parts attached under this tag. Omit to clear all.
function marauth.pac:Clear(client, sourceTag)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local sources = sourcesFor(client)
    local bChanged = false

    for id, source in pairs(sources) do
        if ( sourceTag != nil and source != sourceTag ) then continue end

        sources[id] = nil
        bChanged = true

        hook.Run("OnPacPartDetached", client, id)
    end

    if ( bChanged ) then
        self:Publish(client)
    end
end

--- Recomputes the parts the player's equipped and worn items declare, leaving every other source alone. Idempotent and cheap enough to call on any equip, wear, spawn or inventory change; the diff is computed before anything is published, so an equip that swaps one part for another is a single message and a wear that changes nothing publishes nothing at all.
---@realm server
---@param client Player
function marauth.pac:Refresh(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local sources = sourcesFor(client)
    local desired = {}

    local character = client:GetCharacter()
    if ( istable(character) and self:IsEnabled() ) then
        for _, _, definition in character:IterEquipment() do
            local partID = self:GetItemPart(definition)
            if ( partID and self:Get(partID) and partAllowed(client, partID, MARAUTH_PAC_SOURCE_ITEM) ) then
                desired[partID] = true
            end
        end

        for _, definition in character:IterApparel() do
            local partID = self:GetItemPart(definition)
            if ( partID and self:Get(partID) and partAllowed(client, partID, MARAUTH_PAC_SOURCE_ITEM) ) then
                desired[partID] = true
            end
        end
    end

    local bChanged = false

    for id, source in pairs(sources) do
        if ( source == MARAUTH_PAC_SOURCE_ITEM and !desired[id] ) then
            sources[id] = nil
            bChanged = true

            hook.Run("OnPacPartDetached", client, id)
        end
    end

    for id in pairs(desired) do
        if ( sources[id] == nil ) then
            sources[id] = MARAUTH_PAC_SOURCE_ITEM
            bChanged = true

            hook.Run("OnPacPartAttached", client, id, MARAUTH_PAC_SOURCE_ITEM)
        end
    end

    if ( bChanged ) then
        self:Publish(client)
    end
end

--- Drops a leaver's source table. The SyncVar itself is cleared by `marauth.sync:OnPlayerDisconnect`, which broadcasts an invalidate; without this the source map would outlive the session and a reconnect on the same SteamID64 would inherit the parts they left wearing.
---@realm server
---@param client Player
function marauth.pac:HandleDisconnect(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    self.sources[client:SteamID64()] = nil
end

-- ---------------------------------------------------------------------------
-- Engine / framework listeners
-- ---------------------------------------------------------------------------
-- Item-driven parts track the same events the bodygroup and weapon-loadout recomputes do, for the same reason: `Refresh` reads the current slots rather than the transition, so pointing every event that can change a slot at it is enough to keep the set correct without any of them knowing what changed.

local function refreshFromInventory(inventory)
    local owner = inventory:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    marauth.pac:Refresh(owner)
end

hook.Add("OnItemEquipped", "marauth.pac.refresh", refreshFromInventory)
hook.Add("OnItemUnequipped", "marauth.pac.refresh", refreshFromInventory)
hook.Add("OnApparelWorn", "marauth.pac.refresh", refreshFromInventory)
hook.Add("OnApparelRemoved", "marauth.pac.refresh", refreshFromInventory)
hook.Add("OnInventoryWiped", "marauth.pac.refresh", refreshFromInventory)

hook.Add("OnCharacterLoadout", "marauth.pac.refresh", function(client)
    marauth.pac:Refresh(client)
end)

hook.Add("OnCharacterInventoryLoaded", "marauth.pac.refresh", function(client)
    marauth.pac:Refresh(client)
end)

-- A new character starts with nothing on. Clearing every source rather than only the item ones is deliberate: a part some addon attached belongs to the character that was wearing it, and `Refresh` on the way back in rebuilds whatever the new one's slots declare.
hook.Add("OnCharacterLoaded", "marauth.pac.clear", function(client)
    marauth.pac:Clear(client)
end)

-- Death takes everything off. The body is a ragdoll the moment this fires and the parts were attached to a player entity, so leaving them on would leave cosmetics floating where the player stood; `OnCharacterLoadout` puts the item-driven ones back on the next spawn.
hook.Add("PlayerDeath", "marauth.pac.clear", function(client)
    marauth.pac:Clear(client)
end)

hook.Add("PlayerDisconnected", "marauth.pac.cleanup", function(client)
    marauth.pac:HandleDisconnect(client)
end)

hook.Add("OnSchemaLoaded", "marauth.pac.itemParts", function()
    marauth.pac:RegisterItemParts()
end)
