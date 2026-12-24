--- Records who a character is and becomes: made, loaded and deleted, faction and class, name and look, introductions, groups and where they came into the world.
---@realm server

local logs = marauth.admin.logs

local APPEARANCE_WINDOW = 3

--- A faction's display name from its index.
---@realm server
---@param index number|nil
---@return string|nil name
local function factionName(index)
    local faction = isnumber(index) and marauth.faction:GetByIndex(index) or nil

    return istable(faction) and faction.name or nil
end

--- A class's display name from its index.
---@realm server
---@param index number|nil
---@return string|nil name
local function className(index)
    if ( !isnumber(index) or index <= 0 ) then return nil end

    local class = marauth.class:GetByIndex(index)

    return istable(class) and class.name or nil
end

--- Records a character made.
---@realm server
---@param client Player
---@param character table
function logs:OnCharacterCreatedLogged(client, character)
    if ( !self:IsHuman(client) ) then return end

    self:Add("character_created", self:Snapshot(client, character))
end

--- Records a character deleted.
---@realm server
---@param client Player
---@param id number
---@param character table|nil
function logs:OnCharacterDeletedLogged(client, id, character)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client, istable(character) and character or nil)
    payload.charId = tonumber(id) or payload.charId
    self:Add("character_deleted", payload)
end

--- Records a character loaded.
---@realm server
---@param client Player
---@param character table
function logs:OnCharacterLoadedLogged(client, character)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client, character)
    payload.faction = factionName(character:GetFaction())
    payload.class = className(character:GetClass())
    self:Add("character_change", payload)
end

--- Records a player putting their character down for the main menu of their own accord.
---@realm server
---@param client Player
---@param character table
function logs:OnPlayerLeftCharacterLogged(client, character)
    if ( !self:IsHuman(client) ) then return end

    self:Add("character_left", self:Snapshot(client, character))
end

--- Records a character moving between factions.
---@realm server
---@param character table
---@param index number
---@param previous number|nil
function logs:OnCharacterFactionLogged(character, index, previous)
    if ( index == previous or !self:IsTrackedCharacter(character) ) then return end

    local payload = self:CharacterRecord(character)
    payload.faction = factionName(index)
    payload.from = factionName(previous)
    self:Add("faction_change", payload)
end

--- Records a character moving between classes.
---@realm server
---@param character table
---@param index number
---@param previous number|nil
function logs:OnCharacterClassLogged(character, index, previous)
    if ( index == previous or !self:IsTrackedCharacter(character) ) then return end

    local payload = self:CharacterRecord(character)
    payload.class = className(index) or "None"
    payload.from = className(previous)
    self:Add("class_change", payload)
end

--- Records a character changing name, by whoever changed it.
---@realm server
---@param character table
---@param name string
---@param previous string
---@param actor Player|nil
function logs:OnCharacterRenamedLogged(character, name, previous, actor)
    if ( !self:IsTrackedCharacter(character) ) then return end

    local payload = self:StaffRecord(actor)
    self:AddCharacterTarget(payload, character)
    payload.from = previous
    payload.to = name
    self:Add("character_renamed", payload)
end

--- Opens the record gathering one character's appearance edits, since one change of look writes several keys.
---@realm server
---@param character table
---@return table payload
function logs:OpenAppearanceRecord(character)
    local payload = self:CharacterRecord(character)
    payload.fields = ""

    return payload
end

--- Notes which part of a character's look moved.
---@realm server
---@param character table
---@param key string
function logs:OnCharacterAppearanceLogged(character, key)
    if ( !self:IsTrackedCharacter(character) ) then return end

    local payload = self:Coalesce("character_appearance_changed", character:GetID(), APPEARANCE_WINDOW, function()
        return logs:OpenAppearanceRecord(character)
    end)

    payload.fields = payload.fields == "" and tostring(key) or ( payload.fields .. ", " .. tostring(key) )
end

--- Records a stylist's work and drops the separate edits it was made of.
---@realm server
---@param character table
---@param actor Player|nil
function logs:OnCharacterRestyledLogged(character, actor)
    if ( !istable(character) ) then return end

    self:DropCoalesced("character_appearance_changed", character:GetID())

    if ( !self:IsTrackedCharacter(character) ) then return end

    local payload = self:StaffRecord(actor)
    self:AddCharacterTarget(payload, character)
    self:Add("character_restyled", payload)
end

--- Records one character introducing themselves to another.
---@realm server
---@param client Player
---@param target Player
function logs:OnPlayerIntroducedLogged(client, target)
    if ( !self:IsHuman(client) or !self:IsHuman(target) ) then return end

    self:Add("character_introduced", self:AddTarget(self:Snapshot(client), target))
end

--- A group record for one member, online or not.
---@realm server
---@param group table
---@param charID number
---@return table payload
function logs:GroupMemberRecord(group, charID)
    local character = marauth.character.stored[tonumber(charID)]
    local member = group:GetMember(charID)
    local payload = istable(character) and self:CharacterRecord(character) or { charId = tonumber(charID) }

    payload.charName = payload.charName or ( istable(member) and member.name or nil )
    payload.groupId = group:GetID()
    payload.groupName = group:GetName()

    return payload
end

--- Records a group founded.
---@realm server
---@param group table
function logs:OnGroupCreatedLogged(group)
    self:Add("group_created", self:GroupMemberRecord(group, group:GetLeaderCharID()))
end

--- Records a character joining a group.
---@realm server
---@param group table
---@param charID number
function logs:OnGroupJoinedLogged(group, charID)
    self:Add("group_joined", self:GroupMemberRecord(group, charID))
end

--- Records a character leaving or being removed from a group.
---@realm server
---@param group table
---@param charID number
function logs:OnGroupLeftLogged(group, charID)
    self:Add("group_left", self:GroupMemberRecord(group, charID))
end

--- Records a member's rank changing.
---@realm server
---@param group table
---@param charID number
---@param rankID string
function logs:OnGroupRankLogged(group, charID, rankID)
    local payload = self:GroupMemberRecord(group, charID)
    payload.rankId = tostring(rankID)
    self:Add("group_rank_changed", payload)
end

--- Records leadership of a group passing to someone else.
---@realm server
---@param group table
---@param previousCharID number
---@param charID number
function logs:OnGroupLeaderLogged(group, previousCharID, charID)
    local payload = self:GroupMemberRecord(group, charID)
    payload.previousCharId = tonumber(previousCharID)
    self:Add("group_leader_changed", payload)
end

--- Records a group ending.
---@realm server
---@param id number
function logs:OnGroupDisbandedLogged(id)
    self:Add("group_disbanded", { groupId = tonumber(id) or 0 })
end

--- Records where a character came into the world. The label is the zone the spot belongs to, when it has one.
---@realm server
---@param client Player
---@param position Vector
---@param label string|nil
function logs:OnSpawnSelectedLogged(client, position, label)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client)
    payload.spawn = isstring(label) and label or nil
    self:Add("spawn_selected", payload)
end

logs:Listen("OnCharacterCreated", "characters.created", function(client, character)
    logs:OnCharacterCreatedLogged(client, character)
end)

logs:Listen("OnCharacterDeleted", "characters.deleted", function(client, id, character)
    logs:OnCharacterDeletedLogged(client, id, character)
end)

logs:Listen("OnCharacterLoaded", "characters.loaded", function(client, character)
    logs:OnCharacterLoadedLogged(client, character)
end)

logs:Listen("OnPlayerLeftCharacter", "characters.left", function(client, character)
    logs:OnPlayerLeftCharacterLogged(client, character)
end)

logs:Listen("OnCharacterFactionChanged", "characters.faction", function(character, index, previous)
    logs:OnCharacterFactionLogged(character, index, previous)
end)

logs:Listen("OnCharacterClassChanged", "characters.class", function(character, index, previous)
    logs:OnCharacterClassLogged(character, index, previous)
end)

logs:Listen("OnCharacterRenamed", "characters.renamed", function(character, name, previous, actor)
    logs:OnCharacterRenamedLogged(character, name, previous, actor)
end)

logs:Listen("OnCharacterAppearanceChanged", "characters.appearance", function(character, key)
    logs:OnCharacterAppearanceLogged(character, key)
end)

logs:Listen("OnCharacterRestyled", "characters.restyled", function(character, actor)
    logs:OnCharacterRestyledLogged(character, actor)
end)

logs:Listen("OnPlayerIntroduced", "characters.introduced", function(client, target)
    logs:OnPlayerIntroducedLogged(client, target)
end)

logs:Listen("OnGroupCreated", "characters.group.created", function(group)
    logs:OnGroupCreatedLogged(group)
end)

logs:Listen("OnGroupMemberAdded", "characters.group.joined", function(group, charID)
    logs:OnGroupJoinedLogged(group, charID)
end)

logs:Listen("OnGroupMemberRemoved", "characters.group.left", function(group, charID)
    logs:OnGroupLeftLogged(group, charID)
end)

logs:Listen("OnGroupMemberRankChanged", "characters.group.rank", function(group, charID, rankID)
    logs:OnGroupRankLogged(group, charID, rankID)
end)

logs:Listen("OnGroupLeadershipTransferred", "characters.group.leader", function(group, previousCharID, charID)
    logs:OnGroupLeaderLogged(group, previousCharID, charID)
end)

logs:Listen("OnGroupDisbanded", "characters.group.disbanded", function(id)
    logs:OnGroupDisbandedLogged(id)
end)

logs:Listen("OnPlayerSpawnSelected", "characters.spawn", function(client, position, label)
    logs:OnSpawnSelectedLogged(client, position, label)
end)
