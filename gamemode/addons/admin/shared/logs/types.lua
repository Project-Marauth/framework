--- The log types the framework records, each with its category, its label and the sentence it reads as. Ids, labels and sentences follow the platform's catalogue (`packages/shared/src/gamelogs.ts` and the base summaries in `logfeed.ts`), so a record reads the same in game as it does on the website. A schema adds its own types with `marauth.admin.logs:RegisterType` from a shared file of its own.
---@realm shared

local logs = marauth.admin.logs

--- Shorthand for registering one type.
---@realm shared
---@param id string
---@param category string
---@param label string
---@param summary fun(payload: table): string
local function register(id, category, label, summary)
    logs:RegisterType(id, { category = category, label = label, summary = summary })
end

--- Where an item moved to or from, by the storage's title when it had one.
---@realm shared
---@param payload table
---@return string place
local function storagePlace(payload)
    return tostring(payload.title or payload.storageType or "storage")
end

--- What a ban was aimed at, which stays vague for address and device bans.
---@realm shared
---@param payload table
---@return string target
local function banTarget(payload)
    if ( payload.targetSteamId ) then return logs:Target(payload) end

    return "an address or device"
end

--- The models named on a spawn record, or nothing for a record that carries none.
---@realm shared
---@param payload table
---@return string models
local function spawnModels(payload)
    if ( !istable(payload.models) or #payload.models == 0 ) then return "" end

    return ": " .. table.concat(payload.models, ", ")
end

--- The loot container a noclip record names, by the name players see and its record id.
---@realm shared
---@param payload table
---@return string container
local function lootContainer(payload)
    local id = "loot container #" .. tostring(payload.lootableID or "?")
    if ( !isstring(payload.containerName) or payload.containerName == "" ) then return id end

    return payload.containerName .. " (" .. id .. ")"
end

--- When a noclip loot record happened relative to noclip: during it, or how many whole minutes after leaving it.
---@realm shared
---@param payload table
---@return string when
local function noclipWhen(payload)
    if ( payload.bNoclip ) then return " while noclipped" end

    local seconds = tonumber(payload.secondsSinceOffNoclip) or ( tonumber(payload.minutesSinceOffNoclip) or 0 ) * 60
    local minutes = math.floor(seconds / 60)
    if ( minutes < 1 ) then return " less than a minute after leaving noclip" end

    return " " .. minutes .. ( minutes == 1 and " minute" or " minutes" ) .. " after leaving noclip"
end

-- Members

register("player_connect", "members", "@admin.shared.logs.type.player_connect.label", function(p)
    return tostring(p.name or p.steamId or "A player") .. " connected"
end)

register("player_disconnect", "members", "@admin.shared.logs.type.player_disconnect.label", function(p)
    local seconds = tonumber(p.seconds) or 0
    local session = seconds > 0 and ( " after " .. marauth.util:FormatDuration(seconds) ) or ""

    return logs:Actor(p) .. " disconnected" .. session
end)

-- Messages

register("chat", "messages", "@admin.shared.logs.type.chat.label", function(p)
    if ( !isstring(p.text) or p.text == "" ) then return "" end

    local channel = isstring(p.channel) and p.channel != "" and ( " (" .. p.channel .. ")" ) or ""

    return logs:Actor(p) .. channel .. ": " .. p.text
end)

-- Combat

register("death", "combat", "@admin.shared.logs.type.death.label", function(p)
    if ( p.suicide ) then
        return logs:Actor(p) .. " killed themselves"
    end

    local killer = p.attackerName or p.attackerSteamId or p.attackerClass
    local by = killer and ( ", killed by " .. tostring(killer) ) or ""
    local with = p.weapon and ( " with " .. tostring(p.weapon) ) or ""

    return logs:Actor(p) .. " died" .. by .. with
end)

register("pvp_damage", "combat", "@admin.shared.logs.type.pvp_damage.label", function(p)
    return logs:Actor(p) .. " dealt " .. tostring(p.damage) .. " damage to " .. logs:Target(p) .. " in " .. logs:Count(p.hits, "hit")
end)

register("npc_killed", "combat", "@admin.shared.logs.type.npc_killed.label", function(p)
    return logs:Actor(p) .. " killed " .. logs:Count(p.count, "NPC") .. ", including " .. tostring(p.npcClass)
end)

register("player_downed", "combat", "@admin.shared.logs.type.player_downed.label", function(p)
    return logs:Actor(p) .. " went down" .. ( p.attackerName and ( " to " .. tostring(p.attackerName) ) or "" )
end)

register("near_death_ended", "combat", "@admin.shared.logs.type.near_death_ended.label", function(p)
    if ( p.executed ) then
        return logs:Actor(p) .. " was finished off" .. ( p.attackerName and ( " by " .. tostring(p.attackerName) ) or "" )
    end

    return logs:Actor(p) .. " bled out"
end)

register("player_stabilised", "combat", "@admin.shared.logs.type.player_stabilised.label", function(p)
    return logs:Actor(p) .. " stabilised " .. logs:Target(p)
end)

register("player_revived", "combat", "@admin.shared.logs.type.player_revived.label", function(p)
    return logs:Actor(p) .. " revived " .. logs:Target(p)
end)

register("player_ragdolled", "combat", "@admin.shared.logs.type.player_ragdolled.label", function(p)
    return logs:Actor(p) .. " was knocked down (" .. tostring(p.reason) .. ")"
end)

register("corpse_searched", "combat", "@admin.shared.logs.type.corpse_searched.label", function(p)
    return logs:Actor(p) .. " searched the body of " .. logs:Target(p)
end)

register("corpse_looted", "combat", "@admin.shared.logs.type.corpse_looted.label", function(p)
    return logs:Actor(p) .. " took " .. logs:Items(p) .. " from the body of " .. logs:Target(p)
end)

register("fall_damage", "combat", "@admin.shared.logs.type.fall_damage.label", function(p)
    return logs:Actor(p) .. " took " .. tostring(p.damage) .. " fall damage"
end)

register("player_dragged", "combat", "@admin.shared.logs.type.player_dragged.label", function(p)
    return logs:Actor(p) .. " took hold of " .. logs:Target(p) .. " to drag them"
end)

-- Characters

register("character_created", "characters", "@admin.shared.logs.type.character_created.label", function(p)
    return tostring(p.name or "A player") .. " created " .. tostring(p.charName or "a character")
end)

register("character_deleted", "characters", "@admin.shared.logs.type.character_deleted.label", function(p)
    return tostring(p.name or "A player") .. " deleted " .. tostring(p.charName or p.charId or "a character")
end)

register("character_change", "characters", "@admin.shared.logs.type.character_change.label", function(p)
    return tostring(p.name or "A player") .. " loaded " .. tostring(p.charName or p.charId or "a character")
end)

register("character_left", "characters", "@admin.shared.logs.type.character_left.label", function(p)
    return tostring(p.name or "A player") .. " left " .. tostring(p.charName or p.charId or "a character") .. " for the main menu"
end)

register("faction_change", "characters", "@admin.shared.logs.type.faction_change.label", function(p)
    return logs:Actor(p) .. " changed faction to " .. tostring(p.faction or p.factionId or "unknown")
end)

register("class_change", "characters", "@admin.shared.logs.type.class_change.label", function(p)
    return logs:Actor(p) .. " changed class to " .. tostring(p.class or "none")
end)

register("character_renamed", "characters", "@admin.shared.logs.type.character_renamed.label", function(p)
    return logs:Actor(p) .. " renamed " .. tostring(p.from or "a character") .. " to " .. tostring(p.to)
end)

register("character_appearance_changed", "characters", "@admin.shared.logs.type.character_appearance_changed.label", function(p)
    return logs:Actor(p) .. " changed appearance: " .. tostring(p.fields)
end)

register("character_restyled", "characters", "@admin.shared.logs.type.character_restyled.label", function(p)
    return logs:Actor(p) .. " restyled " .. logs:Target(p)
end)

register("character_introduced", "characters", "@admin.shared.logs.type.character_introduced.label", function(p)
    return logs:Actor(p) .. " introduced themselves to " .. logs:Target(p)
end)

register("group_created", "characters", "@admin.shared.logs.type.group_created.label", function(p)
    return logs:Actor(p) .. " founded the group " .. tostring(p.groupName)
end)

register("group_joined", "characters", "@admin.shared.logs.type.group_joined.label", function(p)
    return logs:Actor(p) .. " joined the group " .. tostring(p.groupName)
end)

register("group_left", "characters", "@admin.shared.logs.type.group_left.label", function(p)
    return logs:Actor(p) .. " left the group " .. tostring(p.groupName)
end)

register("group_rank_changed", "characters", "@admin.shared.logs.type.group_rank_changed.label", function(p)
    return logs:Actor(p) .. " became " .. tostring(p.rankId) .. " in the group " .. tostring(p.groupName)
end)

register("group_leader_changed", "characters", "@admin.shared.logs.type.group_leader_changed.label", function(p)
    return logs:Actor(p) .. " became leader of the group " .. tostring(p.groupName)
end)

register("group_disbanded", "characters", "@admin.shared.logs.type.group_disbanded.label", function(p)
    return "Group " .. tostring(p.groupName or p.groupId) .. " was disbanded"
end)

register("spawn_selected", "characters", "@admin.shared.logs.type.spawn_selected.label", function(p)
    return logs:Actor(p) .. " spawned in" .. ( p.spawn and ( " at " .. tostring(p.spawn) ) or "" )
end)

register("housing_assigned", "characters", "@admin.shared.logs.type.housing_assigned.label", function(p)
    return logs:Actor(p) .. " was assigned " .. tostring(p.zone)
end)

register("housing_vacated", "characters", "@admin.shared.logs.type.housing_vacated.label", function(p)
    return logs:Actor(p) .. " lost their place at " .. tostring(p.zone)
end)

-- Items

register("item_pickup", "items", "@admin.shared.logs.type.item_pickup.label", function(p)
    return logs:Actor(p) .. " picked up " .. logs:Items(p)
end)

register("item_drop", "items", "@admin.shared.logs.type.item_drop.label", function(p)
    return logs:Actor(p) .. " dropped " .. logs:Items(p)
end)

register("item_transfer", "items", "@admin.shared.logs.type.item_transfer.label", function(p)
    local owner = p.targetName and ( " belonging to " .. logs:Target(p) ) or ""

    if ( p.direction == "toContainer" ) then
        return logs:Actor(p) .. " put " .. logs:Items(p) .. " into " .. storagePlace(p) .. owner
    end

    return logs:Actor(p) .. " took " .. logs:Items(p) .. " out of " .. storagePlace(p) .. owner
end)

register("item_use", "items", "@admin.shared.logs.type.item_use.label", function(p)
    return logs:Actor(p) .. " used " .. logs:Items(p)
end)

register("item_equip", "items", "@admin.shared.logs.type.item_equip.label", function(p)
    return logs:Actor(p) .. " equipped " .. logs:Item(p)
end)

register("item_unequip", "items", "@admin.shared.logs.type.item_unequip.label", function(p)
    return logs:Actor(p) .. " unequipped " .. logs:Item(p)
end)

register("apparel_worn", "items", "@admin.shared.logs.type.apparel_worn.label", function(p)
    return logs:Actor(p) .. " put on " .. logs:Item(p)
end)

register("apparel_removed", "items", "@admin.shared.logs.type.apparel_removed.label", function(p)
    return logs:Actor(p) .. " took off " .. logs:Item(p)
end)

register("item_given_by_staff", "items", "@admin.shared.logs.type.item_given_by_staff.label", function(p)
    if ( p.steamId and p.steamId == p.targetSteamId ) then
        return logs:Actor(p) .. " spawned " .. logs:Items(p) .. " into their own backpack"
    end

    return logs:Actor(p) .. " gave " .. logs:Items(p) .. " to " .. logs:Target(p)
end)

register("item_taken_by_staff", "items", "@admin.shared.logs.type.item_taken_by_staff.label", function(p)
    return logs:Actor(p) .. " took " .. logs:Items(p) .. " from " .. logs:Target(p)
end)

register("inventory_cleared_by_staff", "items", "@admin.shared.logs.type.inventory_cleared_by_staff.label", function(p)
    return logs:Actor(p) .. " cleared " .. logs:Count(p.count, "item") .. " from " .. logs:Target(p) .. " (" .. tostring(p.scope) .. ")"
end)

register("item_spawned_by_staff", "items", "@admin.shared.logs.type.item_spawned_by_staff.label", function(p)
    return logs:Actor(p) .. " spawned " .. logs:Items(p) .. " into the world"
end)

register("item_crafted", "items", "@admin.shared.logs.type.item_crafted.label", function(p)
    return logs:Actor(p) .. " collected " .. logs:Count(p.count, "finished crafting job")
end)

register("blueprint_learned", "items", "@admin.shared.logs.type.blueprint_learned.label", function(p)
    return logs:Actor(p) .. " learned " .. tostring(p.blueprintName or p.blueprintId)
end)

register("item_broke", "items", "@admin.shared.logs.type.item_broke.label", function(p)
    return logs:Item(p) .. " broke for good on " .. logs:Actor(p)
end)

register("item_repaired", "items", "@admin.shared.logs.type.item_repaired.label", function(p)
    return logs:Actor(p) .. " repaired " .. logs:Item(p)
end)

register("item_dismantled", "items", "@admin.shared.logs.type.item_dismantled.label", function(p)
    return logs:Actor(p) .. " broke down " .. logs:Item(p) .. " for materials"
end)

register("player_searched", "items", "@admin.shared.logs.type.player_searched.label", function(p)
    return logs:Actor(p) .. " searched " .. logs:Target(p)
end)

register("frisk_item_taken", "items", "@admin.shared.logs.type.frisk_item_taken.label", function(p)
    return logs:Actor(p) .. " took " .. logs:Items(p) .. " from " .. logs:Target(p) .. " in a search"
end)

register("lootable_searched", "items", "@admin.shared.logs.type.lootable_searched.label", function(p)
    return logs:Actor(p) .. " searched " .. tostring(p.lootableClass)
end)

register("noclip_container_looted", "items", "@admin.shared.logs.type.noclip_container_looted.label", function(p)
    local container = lootContainer(p)
    local place = p.position and ( ", " .. ( p.bAtPlayer and "near " or "at " ) .. tostring(p.position) ) or ""
    local when = noclipWhen(p)

    local taken = {}
    if ( istable(p.items) ) then
        for name, count in SortedPairs(p.items) do
            taken[#taken + 1] = ( tonumber(count) or 1 ) > 1 and ( count .. " x " .. name ) or name
        end
    end

    if ( #taken > 0 ) then
        return logs:Actor(p) .. " took " .. table.concat(taken, ", ") .. " from " .. container .. when .. place
    end

    if ( ( tonumber(p.count) or 0 ) > 0 ) then
        return logs:Actor(p) .. " took " .. logs:Count(p.count, "item") .. " from " .. container .. when .. place
    end

    return logs:Actor(p) .. " searched " .. container .. when .. place
end)

register("item_log_note", "items", "@admin.shared.logs.type.item_log_note.label", function(p)
    return logs:Actor(p) .. " left an item log note: " .. tostring(p.note or "")
end)

register("lootable_forced", "items", "@admin.shared.logs.type.lootable_forced.label", function(p)
    return logs:Actor(p) .. " forced open " .. tostring(p.lootableClass)
end)

register("lootable_item_taken", "items", "@admin.shared.logs.type.lootable_item_taken.label", function(p)
    return logs:Actor(p) .. " looted " .. logs:Items(p)
end)

register("container_opened", "items", "@admin.shared.logs.type.container_opened.label", function(p)
    return logs:Actor(p) .. " opened " .. storagePlace(p)
end)

register("requisition_collected", "items", "@admin.shared.logs.type.requisition_collected.label", function(p)
    return logs:Actor(p) .. " collected " .. logs:Items(p) .. " from requisition"
end)

-- Economy

register("money_transaction", "economy", "@admin.shared.logs.type.money_transaction.label", function(p)
    local reason = isstring(p.reason) and p.reason != "" and ( " (" .. p.reason .. ")" ) or ""

    return logs:Actor(p) .. ": balance " .. tostring(p.from or "?") .. " to " .. tostring(p.to or "?") .. reason
end)

register("money_transfer", "economy", "@admin.shared.logs.type.money_transfer.label", function(p)
    return logs:Actor(p) .. " gave " .. tostring(p.amount) .. " to " .. logs:Target(p)
end)

register("requisition_ordered", "economy", "@admin.shared.logs.type.requisition_ordered.label", function(p)
    return logs:Actor(p) .. " ordered " .. logs:Items(p) .. " for " .. tostring(p.cost or 0) .. " resin"
end)

-- World

register("radio_transmission", "world", "@admin.shared.logs.type.radio_transmission.label", function(p)
    return logs:Actor(p) .. " keyed up " .. logs:Times(p.count) .. " on " .. tostring(p.frequency)
end)

register("radio_tuned", "world", "@admin.shared.logs.type.radio_tuned.label", function(p)
    local changes = ( tonumber(p.count) or 0 ) > 1 and ( " after " .. logs:Count(p.count, "change") ) or ""

    return logs:Actor(p) .. " tuned their radio to " .. tostring(p.frequency) .. changes
end)

register("restricted_zone_entered", "world", "@admin.shared.logs.type.restricted_zone_entered.label", function(p)
    return logs:Actor(p) .. " entered restricted zone " .. tostring(p.zone)
end)

register("builder_edit", "world", "@admin.shared.logs.type.builder_edit.label", function(p)
    return logs:Actor(p) .. " made " .. logs:Count(p.count, "Build Mode edit") .. ", the last being " .. tostring(p.label)
end)

-- Progression

register("skill_level_up", "progression", "@admin.shared.logs.type.skill_level_up.label", function(p)
    return logs:Actor(p) .. " reached level " .. tostring(p.level) .. " in " .. tostring(p.skillName or p.skillId)
end)

register("skill_milestone", "progression", "@admin.shared.logs.type.skill_milestone.label", function(p)
    return logs:Actor(p) .. " reached " .. tostring(p.milestone) .. " in " .. tostring(p.skillName or p.skillId)
end)

register("faction_level_up", "progression", "@admin.shared.logs.type.faction_level_up.label", function(p)
    return logs:Actor(p) .. " reached level " .. tostring(p.level) .. " in " .. tostring(p.faction)
end)

register("points_tier_changed", "progression", "@admin.shared.logs.type.points_tier_changed.label", function(p)
    return logs:Actor(p) .. " moved to tier " .. tostring(p.to) .. " of " .. tostring(p.poolId)
end)

register("whitelist_granted", "progression", "@admin.shared.logs.type.whitelist_granted.label", function(p)
    return logs:Actor(p) .. " granted " .. tostring(p.whitelistId) .. " to " .. logs:Target(p)
end)

register("whitelist_revoked", "progression", "@admin.shared.logs.type.whitelist_revoked.label", function(p)
    return logs:Actor(p) .. " revoked " .. tostring(p.whitelistId) .. " from " .. logs:Target(p)
end)

register("blacklist_added", "progression", "@admin.shared.logs.type.blacklist_added.label", function(p)
    return logs:Actor(p) .. " blacklisted " .. logs:Target(p) .. " from " .. tostring(p.scope) .. " " .. tostring(p.blacklisted) .. logs:Reason(p)
end)

register("blacklist_removed", "progression", "@admin.shared.logs.type.blacklist_removed.label", function(p)
    return logs:Actor(p) .. " lifted the blacklist on " .. logs:Target(p) .. " for " .. tostring(p.scope) .. " " .. tostring(p.blacklisted)
end)

register("tutorial_completed", "progression", "@admin.shared.logs.type.tutorial_completed.label", function(p)
    return logs:Actor(p) .. " finished the " .. tostring(p.tutorialId) .. " tutorial"
end)

register("quiz_completed", "progression", "@admin.shared.logs.type.quiz_completed.label", function(p)
    return logs:Actor(p) .. " " .. ( p.passed and "passed" or "failed" ) .. " the " .. tostring(p.quizId) .. " quiz"
end)

-- Staff actions

register("staff_action", "staff", "@admin.shared.logs.type.staff_action.label", function(p)
    local target = p.targetName and ( " on " .. logs:Target(p) ) or ""
    local outcome = ""

    if ( p.refused ) then
        outcome = ": refused"
    elseif ( isstring(p.result) and p.result != "" ) then
        outcome = ": " .. p.result
    end

    return logs:Actor(p) .. " ran /" .. tostring(p.command) .. target .. outcome
end)

register("observer_entered", "staff", "@admin.shared.logs.type.observer_entered.label", function(p)
    return logs:Actor(p) .. " entered observer mode"
end)

register("observer_exited", "staff", "@admin.shared.logs.type.observer_exited.label", function(p)
    return logs:Actor(p) .. " left observer mode"
end)

register("observer_spectated", "staff", "@admin.shared.logs.type.observer_spectated.label", function(p)
    return logs:Actor(p) .. " followed " .. logs:Target(p) .. " while observing"
end)

register("physgun_player_held", "staff", "@admin.shared.logs.type.physgun_player_held.label", function(p)
    return logs:Actor(p) .. " picked up " .. logs:Target(p) .. " with the physgun " .. logs:Times(p.count)
end)

register("player_frozen", "staff", "@admin.shared.logs.type.player_frozen.label", function(p)
    return logs:Actor(p) .. " " .. ( p.frozen and "froze" or "unfroze" ) .. " " .. logs:Target(p)
end)

register("player_teleported", "staff", "@admin.shared.logs.type.player_teleported.label", function(p)
    if ( p.method == "bring" ) then
        return logs:Actor(p) .. " brought " .. logs:Target(p) .. " to them"
    elseif ( p.method == "send" ) then
        return logs:Actor(p) .. " sent " .. logs:Target(p) .. " to " .. tostring(p.destinationName or p.destinationSteamId or "someone")
    elseif ( p.method == "tp" ) then
        return logs:Actor(p) .. " teleported " .. logs:Target(p)
    elseif ( p.method == "return" ) then
        return logs:Actor(p) .. " returned " .. logs:Target(p) .. " to their previous position"
    end

    return logs:Actor(p) .. " went to " .. logs:Target(p)
end)

register("usergroup_assigned", "staff", "@admin.shared.logs.type.usergroup_assigned.label", function(p)
    return logs:Actor(p) .. " moved " .. logs:Target(p) .. " to " .. tostring(p.to)
end)

register("usergroup_created", "staff", "@admin.shared.logs.type.usergroup_created.label", function(p)
    return logs:Actor(p) .. " created the usergroup " .. tostring(p.group)
end)

register("usergroup_edited", "staff", "@admin.shared.logs.type.usergroup_edited.label", function(p)
    return logs:Actor(p) .. " edited the usergroup " .. tostring(p.group) .. ": " .. tostring(p.changed)
end)

register("usergroup_privileges_changed", "staff", "@admin.shared.logs.type.usergroup_privileges_changed.label", function(p)
    return logs:Actor(p) .. " changed " .. logs:Count(p.count, "privilege") .. " on " .. tostring(p.group)
end)

register("usergroup_deleted", "staff", "@admin.shared.logs.type.usergroup_deleted.label", function(p)
    return logs:Actor(p) .. " deleted the usergroup " .. tostring(p.group)
end)

register("usergroups_reset", "staff", "@admin.shared.logs.type.usergroups_reset.label", function(p)
    return logs:Actor(p) .. " reset the usergroups to defaults, removing " .. logs:Count(p.count, "group")
end)

register("access_entry_added", "staff", "@admin.shared.logs.type.access_entry_added.label", function(p)
    local count = tonumber(p.count) or 1
    local others = count > 1 and " and others" or ""

    return logs:Actor(p) .. " added " .. count .. " " .. tostring(p.entryType) .. " " .. ( count == 1 and "entry" or "entries" ) .. " to the access list for " .. logs:Target(p) .. others
end)

register("access_entry_removed", "staff", "@admin.shared.logs.type.access_entry_removed.label", function(p)
    return logs:Actor(p) .. " removed " .. logs:Target(p) .. " from the access list"
end)

register("prop_spawned", "staff", "@admin.shared.logs.type.prop_spawned.label", function(p)
    return logs:Actor(p) .. " spawned " .. logs:Count(p.count, tostring(p.kind or "prop")) .. spawnModels(p)
end)

register("entity_spawned", "staff", "@admin.shared.logs.type.entity_spawned.label", function(p)
    return logs:Actor(p) .. " spawned " .. tostring(p.count) .. " x " .. tostring(p.class)
end)

register("tool_used", "staff", "@admin.shared.logs.type.tool_used.label", function(p)
    return logs:Actor(p) .. " used the " .. tostring(p.tool) .. " tool " .. logs:Times(p.count)
end)

register("property_used", "staff", "@admin.shared.logs.type.property_used.label", function(p)
    return logs:Actor(p) .. " used the " .. tostring(p.property) .. " property " .. logs:Times(p.count)
end)

register("cutscene_played", "staff", "@admin.shared.logs.type.cutscene_played.label", function(p)
    return tostring(p.cutsceneId) .. " played to " .. logs:Count(p.viewers, "player") .. ", started by " .. tostring(p.charName or p.name or "the server")
end)

register("cutscene_saved", "staff", "@admin.shared.logs.type.cutscene_saved.label", function(p)
    return logs:Actor(p) .. " saved the cutscene " .. tostring(p.cutsceneName or p.cutsceneId)
end)

register("cutscene_deleted", "staff", "@admin.shared.logs.type.cutscene_deleted.label", function(p)
    return logs:Actor(p) .. " deleted the cutscene " .. tostring(p.cutsceneId)
end)

-- Moderation

register("ban_issued", "moderation", "@admin.shared.logs.type.ban_issued.label", function(p)
    return logs:Actor(p) .. " " .. ( p.permanent and "permanently banned" or "banned" ) .. " " .. banTarget(p) .. logs:Reason(p)
end)

register("ban_lifted", "moderation", "@admin.shared.logs.type.ban_lifted.label", function(p)
    return logs:Actor(p) .. " lifted the ban on " .. banTarget(p)
end)

register("bans_lifted_in_bulk", "moderation", "@admin.shared.logs.type.bans_lifted_in_bulk.label", function(p)
    return logs:Actor(p) .. " lifted " .. logs:Count(p.count, "ban") .. " from " .. tostring(p.source)
end)

register("player_kicked", "moderation", "@admin.shared.logs.type.player_kicked.label", function(p)
    return logs:Target(p) .. " was kicked by " .. tostring(p.source) .. logs:Reason(p)
end)

register("anticheat_detection", "moderation", "@admin.shared.logs.type.anticheat_detection.label", function(p)
    return "Anti-cheat flagged " .. logs:Target(p) .. " for " .. tostring(p.kind) .. " (" .. tostring(p.action) .. ")" .. logs:Reason(p)
end)

register("anticheat_dismissed", "moderation", "@admin.shared.logs.type.anticheat_dismissed.label", function(p)
    local which = p.kind == "all" and "every flag" or ( "the " .. tostring(p.kind) .. " flag" )

    return logs:Actor(p) .. " dismissed " .. which .. " on " .. logs:Target(p)
end)

register("anticheat_exemption_changed", "moderation", "@admin.shared.logs.type.anticheat_exemption_changed.label", function(p)
    return logs:Actor(p) .. " " .. ( p.exempt and "exempted" or "removed the exemption on" ) .. " " .. logs:Target(p)
end)

register("anticheat_accounts_linked", "moderation", "@admin.shared.logs.type.anticheat_accounts_linked.label", function(p)
    return logs:Actor(p) .. " vouched for " .. tostring(p.targetSteamId) .. " and " .. tostring(p.linkedSteamId) .. " as one household"
end)

-- Server

register("map_loaded", "server", "@admin.shared.logs.type.map_loaded.label", function(p)
    return "The server loaded " .. tostring(p.map)
end)

register("schema_loaded", "server", "@admin.shared.logs.type.schema_loaded.label", function(p)
    return "The server loaded the " .. tostring(p.schema) .. " schema"
end)

register("config_changed", "server", "@admin.shared.logs.type.config_changed.label", function(p)
    return logs:Actor(p) .. " set " .. tostring(p.key) .. " to " .. tostring(p.to)
end)

register("database_failed", "server", "@admin.shared.logs.type.database_failed.label", function(p)
    return "The game server's database failed (" .. tostring(p.stage) .. ")"
end)

register("join_refused", "server", "@admin.shared.logs.type.join_refused.label", function(p)
    return logs:Target(p) .. " was refused entry by " .. tostring(p.source) .. logs:Reason(p)
end)

register("server_shutdown", "server", "@admin.shared.logs.type.server_shutdown.label", function(p)
    return "The server stopped or changed map, leaving " .. tostring(p.map)
end)
