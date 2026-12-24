--- The privilege registry: what a group can be granted. Privileges are declared, not discovered - anything that wants to gate on one registers it here so the editor can list it, and so an unknown id fails closed instead of quietly resolving to the admin fallback.
---
--- Registration is idempotent and re-entrant: the framework's own catalog is declared at the bottom of this file, commands register one each as they load, and `CAMI.OnPrivilegeRegistered` folds in whatever third-party addons declare.
---@realm shared

marauth.usergroup.privileges = marauth.usergroup.privileges or {}

-- Category ids, used to group the editor's privilege grid. The five original ones stay because addons and schemas still declare them; `GetPrivilegeCategory` sorts most privileges into the finer set below by id, so a declared category is only the fallback.
MARAUTH_PRIV_CATEGORY_GENERAL = "@usergroup.category.general"
MARAUTH_PRIV_CATEGORY_COMMAND = "@usergroup.category.command"
MARAUTH_PRIV_CATEGORY_PANEL   = "@usergroup.category.panel"
MARAUTH_PRIV_CATEGORY_SANDBOX = "@usergroup.category.sandbox"
MARAUTH_PRIV_CATEGORY_ROLES   = "@usergroup.category.roles"

MARAUTH_PRIV_CATEGORY_PRESENCE    = "@usergroup.category.presence"
MARAUTH_PRIV_CATEGORY_CHAT        = "@usergroup.category.chat"
MARAUTH_PRIV_CATEGORY_MODERATION  = "@usergroup.category.moderation"
MARAUTH_PRIV_CATEGORY_CONTROL     = "@usergroup.category.control"
MARAUTH_PRIV_CATEGORY_BANS        = "@usergroup.category.bans"
MARAUTH_PRIV_CATEGORY_APPEARANCE  = "@usergroup.category.appearance"
MARAUTH_PRIV_CATEGORY_VITALS      = "@usergroup.category.vitals"
MARAUTH_PRIV_CATEGORY_INVENTORY   = "@usergroup.category.inventory"
MARAUTH_PRIV_CATEGORY_ECONOMY     = "@usergroup.category.economy"
MARAUTH_PRIV_CATEGORY_PROGRESSION = "@usergroup.category.progression"
MARAUTH_PRIV_CATEGORY_STAFF       = "@usergroup.category.staff"
MARAUTH_PRIV_CATEGORY_WORLD       = "@usergroup.category.world"
MARAUTH_PRIV_CATEGORY_SPAWNING    = "@usergroup.category.spawning"
MARAUTH_PRIV_CATEGORY_SERVER      = "@usergroup.category.server"
MARAUTH_PRIV_CATEGORY_SCHEMA      = "@usergroup.category.schema"
MARAUTH_PRIV_CATEGORY_EXTERNAL    = "@usergroup.category.external"

-- Display order of the categories. Anything not listed sorts after these, alphabetically.
MARAUTH_PRIV_CATEGORY_ORDER = {
    MARAUTH_PRIV_CATEGORY_PRESENCE,
    MARAUTH_PRIV_CATEGORY_CHAT,
    MARAUTH_PRIV_CATEGORY_MODERATION,
    MARAUTH_PRIV_CATEGORY_CONTROL,
    MARAUTH_PRIV_CATEGORY_BANS,
    MARAUTH_PRIV_CATEGORY_APPEARANCE,
    MARAUTH_PRIV_CATEGORY_VITALS,
    MARAUTH_PRIV_CATEGORY_INVENTORY,
    MARAUTH_PRIV_CATEGORY_ECONOMY,
    MARAUTH_PRIV_CATEGORY_PROGRESSION,
    MARAUTH_PRIV_CATEGORY_ROLES,
    MARAUTH_PRIV_CATEGORY_STAFF,
    MARAUTH_PRIV_CATEGORY_WORLD,
    MARAUTH_PRIV_CATEGORY_SPAWNING,
    MARAUTH_PRIV_CATEGORY_SANDBOX,
    MARAUTH_PRIV_CATEGORY_SERVER,
    MARAUTH_PRIV_CATEGORY_SCHEMA,
    MARAUTH_PRIV_CATEGORY_GENERAL,
    MARAUTH_PRIV_CATEGORY_PANEL,
    MARAUTH_PRIV_CATEGORY_COMMAND,
    MARAUTH_PRIV_CATEGORY_EXTERNAL,
}

-- Exact privilege ids and the category each one is shown under. Checked before the prefixes below; a schema may add its own ids to this table from its config.
MARAUTH_PRIV_CATEGORY_BY_ID = MARAUTH_PRIV_CATEGORY_BY_ID or {}

for privilegeID, category in pairs({
    ["general.noclip"]               = MARAUTH_PRIV_CATEGORY_PRESENCE,
    ["general.observer"]             = MARAUTH_PRIV_CATEGORY_PRESENCE,
    ["general.esp"]                  = MARAUTH_PRIV_CATEGORY_PRESENCE,
    ["general.workshopExempt"]       = MARAUTH_PRIV_CATEGORY_PRESENCE,
    ["general.scoreboardCharacters"] = MARAUTH_PRIV_CATEGORY_PRESENCE,
    ["admin.access.bypass"]          = MARAUTH_PRIV_CATEGORY_PRESENCE,
    ["general.management"]           = MARAUTH_PRIV_CATEGORY_ECONOMY,
    ["general.ignoreImmunity"]       = MARAUTH_PRIV_CATEGORY_STAFF,
    ["general.reloadLua"]            = MARAUTH_PRIV_CATEGORY_SERVER,
    ["admin.usergroups.manage"]      = MARAUTH_PRIV_CATEGORY_STAFF,
    ["admin.usergroups.assign"]      = MARAUTH_PRIV_CATEGORY_STAFF,
    ["admin.access.toggle"]          = MARAUTH_PRIV_CATEGORY_STAFF,
    ["admin.section.access"]         = MARAUTH_PRIV_CATEGORY_STAFF,
    ["admin.section.usergroups"]     = MARAUTH_PRIV_CATEGORY_STAFF,
    ["admin.section.tickets"]        = MARAUTH_PRIV_CATEGORY_MODERATION,
    ["admin.section.logs"]           = MARAUTH_PRIV_CATEGORY_MODERATION,
    ["admin.records.view"]           = MARAUTH_PRIV_CATEGORY_MODERATION,
    ["admin.tickets.open"]           = MARAUTH_PRIV_CATEGORY_MODERATION,
    ["storage.admin"]                = MARAUTH_PRIV_CATEGORY_INVENTORY,
    ["sandbox.spawn.item"]           = MARAUTH_PRIV_CATEGORY_INVENTORY,
    ["sandbox.spawn.swep"]           = MARAUTH_PRIV_CATEGORY_INVENTORY,
    ["barber.admin"]                 = MARAUTH_PRIV_CATEGORY_APPEARANCE,
}) do
    MARAUTH_PRIV_CATEGORY_BY_ID[privilegeID] = MARAUTH_PRIV_CATEGORY_BY_ID[privilegeID] or category
end

-- Id prefixes and their category, longest-first so `sandbox.spawn.` wins over `sandbox.`.
MARAUTH_PRIV_CATEGORY_BY_PREFIX = {
    { "admin.moderation.", MARAUTH_PRIV_CATEGORY_MODERATION },
    { "admin.anticheat.",  MARAUTH_PRIV_CATEGORY_SERVER },
    { "admin.physgun.",    MARAUTH_PRIV_CATEGORY_PRESENCE },
    { "sandbox.spawn.",    MARAUTH_PRIV_CATEGORY_SPAWNING },
    { "admin.section.",    MARAUTH_PRIV_CATEGORY_PANEL },
    { "admin.ban.",        MARAUTH_PRIV_CATEGORY_BANS },
    { "industrial.",       MARAUTH_PRIV_CATEGORY_SCHEMA },
    { "combine.",          MARAUTH_PRIV_CATEGORY_SCHEMA },
    { "housing.",          MARAUTH_PRIV_CATEGORY_SCHEMA },
    { "sandbox.",          MARAUTH_PRIV_CATEGORY_SANDBOX },
    { "chat.",             MARAUTH_PRIV_CATEGORY_CHAT },
    { "edit.",             MARAUTH_PRIV_CATEGORY_WORLD },
    { "role.",             MARAUTH_PRIV_CATEGORY_ROLES },
}

-- Command names and the category their `command.<name>` privilege is shown under. Commands that answer to a shared privilege, such as `warn` to `admin.moderation.warn`, are sorted by that privilege instead. A schema may add its own commands from its config.
MARAUTH_PRIV_COMMAND_CATEGORY = MARAUTH_PRIV_COMMAND_CATEGORY or {}

for category, names in pairs({
    [MARAUTH_PRIV_CATEGORY_CHAT]        = { "ac", "adminchat", "event", "ptc", "offduty", "onduty" },
    [MARAUTH_PRIV_CATEGORY_MODERATION]  = { "charkick", "charsetname", "blacklist", "unblacklist", "blacklists" },
    [MARAUTH_PRIV_CATEGORY_CONTROL]     = { "goto", "bring", "send", "tp", "return", "spectate", "freeze", "unfreeze", "slay", "respawn", "extinguish", "ignite", "god", "ungod", "setspeed", "resetbones" },
    [MARAUTH_PRIV_CATEGORY_APPEARANCE]  = { "setmodel", "setcharmodel", "setskin", "setcharskin", "setscale", "setcolor", "setalpha", "setplayercolor", "setbodygroup", "resetbodygroups", "setmaterial", "resetappearance", "setcharhair", "setcharbeard", "setcharhaircolor", "setchareyecolor", "charhairinfo", "setchargender" },
    [MARAUTH_PRIV_CATEGORY_VITALS]      = { "sethealth", "setmaxhealth", "setarmor", "setmaxarmor", "setneed", "sethunger", "setthirst", "setrest" },
    [MARAUTH_PRIV_CATEGORY_INVENTORY]   = { "clearinventory", "clearbackpack", "clearillegal", "giveitem", "takeitem", "invlist", "invcount", "giveequipped", "giveworn", "itemlist", "iteminfo", "giveweapon", "stripweapon", "stripweapons", "giveammo", "stripammo", "storageadmin", "lootablerefresh", "lootableregenerate", "lootablelist" },
    [MARAUTH_PRIV_CATEGORY_ECONOMY]     = { "setmoney", "givemoney", "takemoney" },
    [MARAUTH_PRIV_CATEGORY_PROGRESSION] = { "progression", "progressiontracks", "resetprogression", "givefactionxp", "setfactionxp", "setfactionlevel", "givefactionlevel", "takefactionlevel", "givepoints", "takepoints", "setpoints", "setpointtier", "giveskillxp", "setskillxp", "setskilllevel", "resetskill", "skillbooster", "clearskillbooster", "giveskillbonus", "skillinfo" },
    [MARAUTH_PRIV_CATEGORY_ROLES]       = { "setcharfaction", "setcharclass", "setchardata", "chargetdata", "charsave", "charinfo", "factions", "classes", "grantwhitelist", "revokewhitelist", "whitelists", "passclassrequirements" },
    [MARAUTH_PRIV_CATEGORY_STAFF]       = { "setgroup", "getgroup", "groupadd", "groupremove", "groupreset", "grouplist", "privilegelist", "privilegeaudit", "grouptier", "groupresetconfig", "groupallow", "groupdeny", "groupclear", "groupimmunity", "accessadd", "accessdeny", "accessremove", "accesslist", "accesscheck", "accesstoggle" },
    [MARAUTH_PRIV_CATEGORY_SERVER]      = { "actoggle", "acflags", "acexempt", "aclink", "acunlink", "accheck" },
}) do
    for i = 1, #names do
        MARAUTH_PRIV_COMMAND_CATEGORY[names[i]] = MARAUTH_PRIV_COMMAND_CATEGORY[names[i]] or category
    end
end

--- The category a privilege is shown under. Read at display time rather than stored, so it does not matter whether a command registered before or after the maps above were filled. Exact ids win, then command names, then id prefixes, then whatever the registration declared.
---@realm shared
---@param privilege table|string A privilege definition or its id.
---@return string category
function marauth.usergroup:GetPrivilegeCategory(privilege)
    if ( isstring(privilege) ) then
        privilege = self:GetPrivilege(privilege) or { id = privilege }
    end

    if ( !istable(privilege) or !isstring(privilege.id) ) then return MARAUTH_PRIV_CATEGORY_GENERAL end

    local privilegeID = privilege.id

    local exact = MARAUTH_PRIV_CATEGORY_BY_ID[privilegeID]
    if ( isstring(exact) ) then return exact end

    if ( string.StartsWith(privilegeID, MARAUTH_PRIV_PREFIX_COMMAND) ) then
        local command = MARAUTH_PRIV_COMMAND_CATEGORY[string.sub(privilegeID, #MARAUTH_PRIV_PREFIX_COMMAND + 1)]
        if ( isstring(command) ) then return command end
    end

    for i = 1, #MARAUTH_PRIV_CATEGORY_BY_PREFIX do
        local entry = MARAUTH_PRIV_CATEGORY_BY_PREFIX[i]
        if ( string.StartsWith(privilegeID, entry[1]) ) then return entry[2] end
    end

    return isstring(privilege.category) and privilege.category or MARAUTH_PRIV_CATEGORY_GENERAL
end

-- ---------------------------------------------------------------------------
-- Registry
-- ---------------------------------------------------------------------------

--- Registers a privilege. Re-registering an id updates the existing entry in place rather than stacking a duplicate, so a hot reload is harmless.
---@realm shared
---@param privilegeID string Stable id, dot-namespaced by family (e.g. `command.kick`).
---@param definition? table Fields: `name` (display), `description`, `category`, `minAccess` (`user`|`admin`|`superadmin`, default `admin`), `parent` (privilege id a group with no verdict on this one falls back to before `minAccess`), `bHidden` (keep out of the editor grid).
---@return table|nil privilege
function marauth.usergroup:RegisterPrivilege(privilegeID, definition)
    if ( !isstring(privilegeID) or privilegeID == "" ) then
        marauth.util:PrintError("marauth.usergroup:RegisterPrivilege - privilege id must be a non-empty string")
        return nil
    end

    definition = istable(definition) and definition or {}

    local minAccess = definition.minAccess
    if ( minAccess != MARAUTH_USERGROUP_ID_USER and minAccess != MARAUTH_USERGROUP_ID_ADMIN and minAccess != MARAUTH_USERGROUP_ID_SUPERADMIN ) then
        minAccess = MARAUTH_USERGROUP_ID_ADMIN
    end

    local privilege = self.privileges[privilegeID] or {}

    privilege.id          = privilegeID
    privilege.name        = isstring(definition.name) and definition.name or privilegeID
    privilege.description = isstring(definition.description) and definition.description or ""
    privilege.category    = isstring(definition.category) and definition.category or MARAUTH_PRIV_CATEGORY_GENERAL
    privilege.minAccess   = minAccess
    privilege.parent      = ( isstring(definition.parent) and definition.parent != "" and definition.parent != privilegeID ) and definition.parent or nil
    privilege.bHidden     = definition.bHidden == true

    self.privileges[privilegeID] = privilege
    self.packedPrivileges = nil

    if ( istable(CAMI) and isfunction(CAMI.RegisterPrivilege) ) then
        CAMI.RegisterPrivilege({
            Name        = privilegeID,
            MinAccess   = minAccess,
            Description = marauth.language:Translate(privilege.description),
        })
    end

    return privilege
end

--- Looks up a privilege definition.
---@realm shared
---@param privilegeID string
---@return table|nil privilege
function marauth.usergroup:GetPrivilege(privilegeID)
    if ( !isstring(privilegeID) ) then return nil end

    return self.privileges[privilegeID]
end

--- Every registered privilege as an array, ordered by category then display name, so the editor grid renders the same way every time.
---@realm shared
---@param bIncludeHidden? boolean Include privileges flagged `bHidden`.
---@return table privileges
function marauth.usergroup:GetPrivileges(bIncludeHidden)
    local order = {}
    for i = 1, #MARAUTH_PRIV_CATEGORY_ORDER do
        order[MARAUTH_PRIV_CATEGORY_ORDER[i]] = i
    end

    local privileges = {}
    for _, privilege in pairs(self.privileges) do
        if ( privilege.bHidden and !bIncludeHidden ) then continue end

        privileges[#privileges + 1] = privilege
    end

    local categories = {}
    for i = 1, #privileges do
        categories[privileges[i]] = self:GetPrivilegeCategory(privileges[i])
    end

    table.sort(privileges, function(a, b)
        local categoryA, categoryB = categories[a], categories[b]
        local rankA = order[categoryA] or ( #MARAUTH_PRIV_CATEGORY_ORDER + 1 )
        local rankB = order[categoryB] or ( #MARAUTH_PRIV_CATEGORY_ORDER + 1 )

        if ( rankA != rankB ) then return rankA < rankB end
        if ( categoryA != categoryB ) then return categoryA < categoryB end

        return marauth.language:Translate(a.name) < marauth.language:Translate(b.name)
    end)

    return privileges
end

--- Whether a string names a registered privilege. Wildcards are accepted too, because an allow/deny set may legitimately hold `command.*`.
---@realm shared
---@param privilegeID any
---@return boolean bValid
function marauth.usergroup:IsValidPrivilege(privilegeID)
    if ( !isstring(privilegeID) or privilegeID == "" ) then return false end
    if ( string.sub(privilegeID, -1) == "*" ) then return true end

    return self.privileges[privilegeID] != nil
end

-- ---------------------------------------------------------------------------
-- The framework's own catalog
-- ---------------------------------------------------------------------------

local FRAMEWORK_PRIVILEGES = {
    { id = MARAUTH_PRIV_MANAGE_USERGROUPS, name = "@usergroup.privilege.admin.usergroups.manage.name",   category = MARAUTH_PRIV_CATEGORY_PANEL, minAccess = "superadmin", description = "@usergroup.privilege.admin.usergroups.manage.description" },
    { id = MARAUTH_PRIV_ASSIGN_USERGROUPS, name = "@usergroup.privilege.admin.usergroups.assign.name",   category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.admin.usergroups.assign.description" },

    { id = MARAUTH_PRIV_MANAGEMENT,       name = "@usergroup.privilege.general.management.name",           category = MARAUTH_PRIV_CATEGORY_GENERAL, minAccess = "superadmin", description = "@usergroup.privilege.general.management.description" },
    { id = MARAUTH_PRIV_IGNORE_IMMUNITY,  name = "@usergroup.privilege.general.ignoreimmunity.name",      category = MARAUTH_PRIV_CATEGORY_GENERAL, minAccess = "superadmin", description = "@usergroup.privilege.general.ignoreimmunity.description" },
    { id = MARAUTH_PRIV_NOCLIP,           name = "@usergroup.privilege.general.noclip.name",               category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.general.noclip.description" },
    { id = MARAUTH_PRIV_OBSERVER,         name = "@usergroup.privilege.general.observer.name",        category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.general.observer.description" },
    { id = MARAUTH_PRIV_ESP,              name = "@usergroup.privilege.general.esp.name",         category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.general.esp.description" },
    { id = MARAUTH_PRIV_ESP_INCOGNITO,    name = "@usergroup.privilege.general.esp.incognito.name",        category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.general.esp.incognito.description" },
    { id = MARAUTH_PRIV_RELOAD_LUA,       name = "@usergroup.privilege.general.reloadlua.name",           category = MARAUTH_PRIV_CATEGORY_GENERAL, minAccess = "superadmin", description = "@usergroup.privilege.general.reloadlua.description" },
    { id = MARAUTH_PRIV_WORKSHOP_EXEMPT,  name = "@usergroup.privilege.general.workshopexempt.name",      category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.general.workshopexempt.description" },
    { id = MARAUTH_PRIV_CHAT_ADMIN,       name = "@usergroup.privilege.chat.adminchannel.name",           category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.chat.adminchannel.description" },
    { id = MARAUTH_PRIV_CHAT_EVENT,       name = "@usergroup.privilege.chat.event.name",      category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.chat.event.description" },
    { id = MARAUTH_PRIV_CHAT_BYPASS_OOC,  name = "@usergroup.privilege.chat.bypasscooldown.name",  category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.chat.bypasscooldown.description" },
    { id = MARAUTH_PRIV_CHAT_BYPASS_SPAM, name = "@usergroup.privilege.chat.bypassspam.name",   category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.chat.bypassspam.description" },
    { id = MARAUTH_PRIV_SCOREBOARD_CHARACTERS, name = "@usergroup.privilege.general.scoreboardcharacters.name", category = MARAUTH_PRIV_CATEGORY_GENERAL, description = "@usergroup.privilege.general.scoreboardcharacters.description" },
    { id = MARAUTH_PRIV_STORAGE_ADMIN,    name = "@usergroup.privilege.storage.admin.name",       category = MARAUTH_PRIV_CATEGORY_GENERAL, minAccess = "superadmin", parent = MARAUTH_PRIV_MANAGEMENT, description = "@usergroup.privilege.storage.admin.description" },

    { id = MARAUTH_PRIV_EDIT_ZONES,       name = "@usergroup.privilege.edit.zones.name",           category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.edit.zones.description" },
    { id = MARAUTH_PRIV_EDIT_DIRECTOR,    name = "@usergroup.privilege.edit.director.name",        category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.edit.director.description" },
    { id = MARAUTH_PRIV_EDIT_NPCS,        name = "@usergroup.privilege.edit.npcs.name",            category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.edit.npcs.description" },
    { id = MARAUTH_PRIV_EDIT_SPAWNS,      name = "@usergroup.privilege.edit.spawns.name",    category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.edit.spawns.description" },
    { id = MARAUTH_PRIV_EDIT_QUIZ,        name = "@usergroup.privilege.edit.quiz.name",        category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.edit.quiz.description" },
    { id = MARAUTH_PRIV_EDIT_BUILDER,     name = "@usergroup.privilege.edit.builder.name",           category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.edit.builder.description" },
    { id = MARAUTH_PRIV_EDIT_PUZZLE,      name = "@usergroup.privilege.edit.puzzle.name",         category = MARAUTH_PRIV_CATEGORY_PANEL, description = "@usergroup.privilege.edit.puzzle.description" },

    { id = MARAUTH_PRIV_SPAWNMENU,        name = "@usergroup.privilege.sandbox.spawnmenu.name",           category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.spawnmenu.description" },
    { id = MARAUTH_PRIV_CONTEXTMENU,      name = "@usergroup.privilege.sandbox.contextmenu.name",         category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.contextmenu.description" },
    { id = MARAUTH_PRIV_TOOLGUN,          name = "@usergroup.privilege.sandbox.toolgun.name",             category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.toolgun.description" },
    { id = MARAUTH_PRIV_PHYSGUN,          name = "@usergroup.privilege.sandbox.physgun.name",          category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.physgun.description" },
    { id = MARAUTH_PRIV_GRAVGUN,          name = "@usergroup.privilege.sandbox.gravgun.name",          category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.gravgun.description" },
    { id = MARAUTH_PRIV_PROPERTY,         name = "@usergroup.privilege.sandbox.property.name",    category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.property.description" },
    { id = MARAUTH_PRIV_DRIVE,            name = "@usergroup.privilege.sandbox.drive.name",       category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.drive.description" },
    { id = MARAUTH_PRIV_EDIT_VARIABLE,    name = "@usergroup.privilege.sandbox.editvariable.name", category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.editvariable.description" },
    { id = MARAUTH_PRIV_SPAWN_PROP,       name = "@usergroup.privilege.sandbox.spawn.prop.name",          category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.spawn.prop.description" },
    { id = MARAUTH_PRIV_SPAWN_RAGDOLL,    name = "@usergroup.privilege.sandbox.spawn.ragdoll.name",       category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.spawn.ragdoll.description" },
    { id = MARAUTH_PRIV_SPAWN_NPC,        name = "@usergroup.privilege.sandbox.spawn.npc.name",           category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.spawn.npc.description" },
    { id = MARAUTH_PRIV_SPAWN_SENT,       name = "@usergroup.privilege.sandbox.spawn.sent.name",       category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.spawn.sent.description" },
    { id = MARAUTH_PRIV_SPAWN_SWEP,       name = "@usergroup.privilege.sandbox.spawn.swep.name",        category = MARAUTH_PRIV_CATEGORY_SANDBOX, minAccess = "superadmin", parent = MARAUTH_PRIV_MANAGEMENT, description = "@usergroup.privilege.sandbox.spawn.swep.description" },
    { id = MARAUTH_PRIV_SPAWN_VEHICLE,    name = "@usergroup.privilege.sandbox.spawn.vehicle.name",       category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.spawn.vehicle.description" },
    { id = MARAUTH_PRIV_SPAWN_EFFECT,     name = "@usergroup.privilege.sandbox.spawn.effect.name",        category = MARAUTH_PRIV_CATEGORY_SANDBOX, description = "@usergroup.privilege.sandbox.spawn.effect.description" },
    { id = MARAUTH_PRIV_SPAWN_ITEM,       name = "@usergroup.privilege.sandbox.spawn.item.name",          category = MARAUTH_PRIV_CATEGORY_SANDBOX, minAccess = "superadmin", parent = MARAUTH_PRIV_MANAGEMENT, description = "@usergroup.privilege.sandbox.spawn.item.description" },
}

for i = 1, #FRAMEWORK_PRIVILEGES do
    local privilege = FRAMEWORK_PRIVILEGES[i]
    marauth.usergroup:RegisterPrivilege(privilege.id, privilege)
end
