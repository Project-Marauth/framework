---@class marauth.bot
--- Minimal bot lifecycle. Bots can't traverse the character-creation UI, so the framework hands them a temporary in-memory character, inventory, and random faction on join. Nothing is persisted: both the character and the inventory carry `bBot = true` so the Save paths early-return, and they are evicted from the in-memory registries on disconnect.
marauth.bot = marauth.bot or {}

-- Negative-monotonic id allocator. Real characters / inventories use positive AUTO_INCREMENT ids from MySQL; staying negative guarantees we never collide with a real row even if the in-memory registry is consulted by id while a bot is alive.
local nextCharacterID = -1
local nextInventoryID = -1

local function allocateCharacterID()
    local id = nextCharacterID
    nextCharacterID = nextCharacterID - 1

    return id
end

local function allocateInventoryID()
    local id = nextInventoryID
    nextInventoryID = nextInventoryID - 1

    return id
end

local function pickRandomFaction()
    local factions = marauth.faction:GetAll()
    if ( !istable(factions) or #factions < 1 ) then return nil end

    return factions[math.random(#factions)]
end

local function pickModel(faction)
    local models = istable(faction) and faction.models or nil
    if ( !istable(models) ) then return MARAUTH_CONFIG_BOT_DEFAULT_MODEL end

    if ( istable(models.male) and istable(models.female) ) then
        local list = ( math.random() < 0.5 ) and models.male or models.female
        if ( istable(list) and #list > 0 ) then
            return list[math.random(#list)]
        end
    end

    if ( models[1] ) then
        return models[math.random(#models)]
    end

    return MARAUTH_CONFIG_BOT_DEFAULT_MODEL
end

--- Provisions a temporary character + inventory for a bot.
---@realm server
---@param client Player Bot to set up.
function marauth.bot:Setup(client)
    if ( !IsValid(client) or !client:IsBot() ) then return end
    if ( client:GetCharacter() ) then return end

    local faction = pickRandomFaction()
    local factionIndex = istable(faction) and tonumber(faction.index) or 0

    local character = marauth.character:Create({
        steamID64 = client:SteamID64(),
        name = client:Nick(),
        model = pickModel(faction),
        skin = 0,
        faction = 0,
    })
    character.id = allocateCharacterID()
    character.bBot = true

    local inventory = marauth.inventory:Create()
    inventory.id = allocateInventoryID()
    inventory.bBot = true

    character.invID = inventory.id
    character.inventory = inventory

    marauth.character:Register(character)
    marauth.inventory:Register(inventory)

    client:SetCharacter(character)

    if ( factionIndex > 0 ) then
        character:JoinFaction(factionIndex)
    end

    character:JoinClass(MARAUTH_CONFIG_DEFAULT_CLASS or 0)

    hook.Run("PlayerReady", client)
end

--- Drops a bot's character + inventory from the in-memory registries.
---@realm server
---@param client Player Bot that disconnected.
function marauth.bot:Cleanup(client)
    if ( !IsValid(client) or !client:IsBot() ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local characterID = tonumber(character.id)
    if ( characterID ) then
        marauth.character.stored[characterID] = nil
    end

    for i = #marauth.character.indices, 1, -1 do
        if ( marauth.character.indices[i] == character ) then
            table.remove(marauth.character.indices, i)
        end
    end

    local inventory = character.inventory
    if ( istable(inventory) and isnumber(inventory.id) ) then
        marauth.inventory.stored[inventory.id] = nil
    end
end
