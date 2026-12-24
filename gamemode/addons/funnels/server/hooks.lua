--- The framework events funnels record on their own. Every handler returns nothing, so none of them can change the outcome of the event it watches, and each does nothing while funnels are off.
---@realm server

local ADDON = ADDON
local funnels = marauth.funnels

-- Seconds between play time checks and row saves for everyone online.
local TICK_INTERVAL = 60

-- Ticks between row saves.
local SAVE_EVERY = 5

--- The character a player is playing, when funnels are recording.
---@realm server
---@param client any
---@return table|nil character
local function activeCharacter(client)
    if ( !funnels:IsActive() or !IsValid(client) or !client:IsPlayer() ) then return nil end

    local character = client:GetCharacter()

    return istable(character) and character or nil
end

--- A loaded character by id.
---@realm server
---@param id any
---@return table|nil character
local function characterByID(id)
    local stored = marauth.character.stored

    return istable(stored) and stored[tonumber(id) or 0] or nil
end

--- Tracks the account as soon as the player is ready.
---@realm server
---@param client Player
function ADDON:PlayerReady(client)
    if ( !funnels:IsActive() ) then return end

    funnels:TrackAccount(client)
end

--- Tracks a character as it is played.
---@realm server
---@param client Player
---@param character table
function ADDON:OnCharacterLoaded(client, character)
    if ( !funnels:IsActive() ) then return end

    funnels:TrackAccount(client)
    funnels:TrackCharacter(character)
end

--- Tracks a new character from its first moment and counts it on its account.
---@realm server
---@param client Player
---@param character table
function ADDON:OnCharacterCreated(client, character)
    if ( !funnels:IsActive() ) then return end

    funnels:TrackCharacter(character, true)
    funnels:ReachAccount(client, "account:character")
end

--- Writes a character's row when the player puts it down.
---@realm server
---@param client Player
---@param character table
function ADDON:OnPlayerLeftCharacter(client, character)
    if ( !funnels:IsActive() or !istable(character) ) then return end

    funnels:SaveCharacter(character)
end

--- Writes and forgets everything of a player who left.
---@realm server
---@param client Player
function ADDON:PlayerDisconnected(client)
    if ( !funnels:IsActive() or client:IsBot() ) then return end

    funnels:ForgetAccount(client:SteamID64())
    funnels:Flush()
end

--- Marks a deleted character as gone, so the report can tell those who stopped from those who could not go on.
---@realm server
---@param client Player
---@param id number
function ADDON:OnCharacterDeleted(client, id)
    if ( !funnels:IsActive() ) then return end

    id = tonumber(id) or 0
    if ( id <= 0 ) then return end

    funnels:ForgetCharacter(id)
    funnels:Queue("UPDATE " .. funnels:Table("funnels_characters") .. " SET bGone = 1, lastSeen = ? WHERE id = ?", { os.time(), id })
end

--- Looks for newly held items shortly after any change to a character's belongings.
---@realm server
---@param inventory table
function ADDON:OnInventoryChanged(inventory)
    if ( !funnels:IsActive() or MARAUTH_CONFIG_FUNNELS_ITEMS != true ) then return end

    local character = activeCharacter(inventory:GetOwner())
    if ( character ) then
        funnels:QueueItemScan(character)
    end
end

--- Marks an item staff gave, so it is recorded without counting.
---@realm server
---@param caller Player|nil
---@param target Player|table A player or a character.
---@param definition table
function ADDON:OnStaffItemGiven(caller, target, definition)
    if ( !funnels:IsActive() or !istable(definition) ) then return end

    local character = istable(target) and target.GetPlayTime and target or activeCharacter(target)
    if ( character ) then
        funnels:MarkStaffItem(character, definition.id)
    end
end

--- Every skill level passed.
---@realm server
---@param character table
---@param skillID string
---@param level number
---@param previous number
function ADDON:OnSkillLevelUp(character, skillID, level, previous)
    if ( !funnels:IsActive() ) then return end

    funnels:ReachLevels(character, "skill:" .. tostring(skillID), level, previous)
end

--- Every faction standing level passed.
---@realm server
---@param character table
---@param faction table
---@param level number
---@param previous number
function ADDON:OnFactionLevelUp(character, faction, level, previous)
    if ( !funnels:IsActive() or !istable(faction) ) then return end

    funnels:ReachLevels(character, "standing:" .. tostring(faction.id), level, previous)
end

--- Each point pool tier reached.
---@realm server
---@param character table
---@param poolID string
---@param tier table|nil
function ADDON:OnPointTierChanged(character, poolID, tier)
    if ( !funnels:IsActive() or !istable(tier) or tier.id == nil ) then return end

    funnels:Reach(character, funnels:BuildID("points", poolID, tier.id), { bOnce = true })
end

--- Joining a faction.
---@realm server
---@param character table
---@param index number
function ADDON:OnCharacterFactionChanged(character, index)
    if ( !funnels:IsActive() ) then return end

    local faction = marauth.faction:GetByIndex(index)
    if ( istable(faction) and isstring(faction.id) ) then
        funnels:Reach(character, "faction:" .. faction.id, { bOnce = true })
    end
end

--- Taking a class, which is a rank in most schemas.
---@realm server
---@param character table
---@param index number
function ADDON:OnCharacterClassChanged(character, index)
    if ( !funnels:IsActive() ) then return end

    local class = marauth.class:GetByIndex(index)
    if ( istable(class) and isstring(class.id) ) then
        funnels:Reach(character, "class:" .. class.id, { bOnce = true })
    end
end

--- Being whitelisted.
---@realm server
---@param character table
---@param whitelistID string
function ADDON:OnCharacterWhitelistGranted(character, whitelistID)
    if ( !funnels:IsActive() ) then return end

    funnels:Reach(character, "whitelist:" .. tostring(whitelistID), { bOnce = true })
end

--- Joining a group.
---@realm server
---@param group table
---@param charID number
function ADDON:OnGroupMemberAdded(group, charID)
    if ( !funnels:IsActive() ) then return end

    local character = characterByID(charID)
    if ( character ) then
        funnels:Reach(character, "group:joined")
    end
end

--- Founding a group.
---@realm server
---@param group table
function ADDON:OnGroupCreated(group)
    if ( !funnels:IsActive() or !istable(group) or !isfunction(group.GetLeaderCharID) ) then return end

    local character = characterByID(group:GetLeaderCharID())
    if ( character ) then
        funnels:Reach(character, "group:founded")
    end
end

--- Each group rank held.
---@realm server
---@param group table
---@param charID number
---@param rankID any
function ADDON:OnGroupMemberRankChanged(group, charID, rankID)
    if ( !funnels:IsActive() or rankID == nil ) then return end

    local character = characterByID(charID)
    if ( character ) then
        funnels:Reach(character, "group:rank:" .. tostring(rankID), { bOnce = true })
    end
end

--- Learning a blueprint.
---@realm server
---@param client Player
---@param id string
function ADDON:OnBlueprintLearned(client, id)
    local character = activeCharacter(client)
    if ( character ) then
        funnels:Reach(character, "blueprint:" .. tostring(id), { bOnce = true })
    end
end

--- Claiming a finished craft. The first is a milestone; the count shows how much a character crafts.
---@realm server
---@param client Player
function ADDON:OnCraftingClaimed(client)
    local character = activeCharacter(client)
    if ( character ) then
        funnels:Reach(character, "character:crafted")
    end
end

--- Passing a quiz.
---@realm server
---@param client Player
---@param quizID string
---@param bPass boolean
function ADDON:OnQuizCompleted(client, quizID, bPass)
    if ( !bPass ) then return end

    local character = activeCharacter(client)
    if ( character ) then
        funnels:Reach(character, "quiz:" .. tostring(quizID), { bOnce = true })
    end
end

--- Finishing a tutorial, which belongs to the account.
---@realm server
---@param client Player
---@param tutorialID string
function ADDON:MarauthTutorialCompleted(client, tutorialID)
    if ( !funnels:IsActive() ) then return end

    funnels:ReachAccount(client, "tutorial:" .. tostring(tutorialID), { bOnce = true })
end

--- Each balance step reached.
---@realm server
---@param character table
---@param currency string
---@param value number
---@param previous number
function ADDON:OnCharacterCurrencyChanged(character, currency, value, previous)
    if ( !funnels:IsActive() ) then return end

    value = tonumber(value) or 0
    previous = tonumber(previous) or 0
    if ( value <= previous ) then return end

    local steps = MARAUTH_CONFIG_FUNNELS_CURRENCY_STEPS or {}

    for i = 1, #steps do
        local step = tonumber(steps[i])
        if ( step and previous < step and value >= step ) then
            funnels:Reach(character, funnels:BuildID("currency", currency, step), { bOnce = true })
        end
    end
end

--- Dying. The first death is a milestone; the count shows how often.
---@realm server
---@param victim Player
function ADDON:PlayerDeath(victim)
    local character = activeCharacter(victim)
    if ( character ) then
        funnels:Reach(character, "character:death")
    end
end

timer.Create("marauth.funnels.tick", TICK_INTERVAL, 0, function()
    if ( !funnels:IsActive() ) then return end

    funnels.ticks = ( funnels.ticks or 0 ) + 1

    for _, client in player.Iterator() do
        if ( client:IsBot() ) then continue end

        funnels:CheckAccountPlayTime(client)

        local character = client:GetCharacter()
        if ( istable(character) ) then
            funnels:CheckPlayTime(character)
        end
    end

    if ( funnels.ticks % SAVE_EVERY == 0 ) then
        funnels:SaveEveryone()
    end
end)
