--- Admin commands that act on a player's active character (faction, class, stored data, info). Registered shared; `OnRun` runs server-side. Character name lives in the framework `/setcharname`; these cover the rest of the character surface.
---@realm shared

-- Resolves a needle against a `DefineRegistry` table (factions, classes). Accepts a 1-based numeric index, an exact string id, or a case-insensitive substring of an entry's id or name. Returns the matched definition, or nil.
local function ResolveRegistryEntry(registry, needle)
    if ( !istable(registry) or !isstring(needle) or needle == "" ) then return nil end

    local asNumber = tonumber(needle)
    if ( asNumber ) then
        return registry:GetByIndex(asNumber)
    end

    local exact = registry:Get(needle)
    if ( istable(exact) ) then return exact end

    local lower = string.lower(needle)
    for _, entry in ipairs(registry:GetAll()) do
        local id   = isstring(entry.id) and string.lower(entry.id) or ""
        local name = isstring(entry.name) and string.lower(entry.name) or ""
        if ( string.find(id, lower, 1, true) or string.find(name, lower, 1, true) ) then
            return entry
        end
    end

    return nil
end

-- Resolves every packed line in a list, so a multi-line reply reads in the console's language.
local function TranslateLines(lines)
    local resolved = {}
    for i = 1, #lines do resolved[i] = marauth.language:Translate(lines[i]) end

    return resolved
end

-- Coerces a raw command token into a boolean, number, or string so `/setchardata` can store typed values instead of always-strings.
local function CoerceValue(raw)
    local lower = string.lower(raw)
    if ( lower == "true" ) then return true end
    if ( lower == "false" ) then return false end

    local asNumber = tonumber(raw)
    if ( asNumber != nil ) then return asNumber end

    return raw
end

-- ---------------------------------------------------------------------------
-- /setcharfaction
-- ---------------------------------------------------------------------------
marauth.command:Add("setcharfaction", {
    displayName     = "@admin.commands.setcharfaction.name",
    description     = "@admin.commands.setcharfaction.description",
    aliases         = { "setfaction" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",  type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.faction", type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, faction)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        local entry = ResolveRegistryEntry(marauth.faction, string.Trim(faction))
        if ( !istable(entry) ) then return marauth.language:Pack("admin.commands.setcharfaction.nomatch", faction) end

        if ( !character:JoinFaction(entry.index) ) then
            return marauth.language:Pack("admin.commands.setcharfaction.already", target:Nick())
        end

        target:Notify(marauth.language:Pack("admin.commands.setcharfaction.notify", entry.name or entry.id), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharfaction.set", target:Nick(), entry.name or entry.id), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setcharclass
-- ---------------------------------------------------------------------------
marauth.command:Add("setcharclass", {
    displayName     = "@admin.commands.setcharclass.name",
    description     = "@admin.commands.setcharclass.description",
    aliases         = { "setclass" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.class",  type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, class)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        class = string.Trim(class)

        local targetIndex

        if ( class == "0" ) then
            targetIndex = 0
        else
            local entry = ResolveRegistryEntry(marauth.class, class)
            if ( !istable(entry) ) then return marauth.language:Pack("admin.commands.setcharclass.nomatch", class) end

            targetIndex = entry.index
        end

        if ( targetIndex == nil ) then return marauth.language:Pack("admin.commands.setcharclass.failed") end

        local classTable = marauth.class.indices[targetIndex]
        if ( classTable == nil ) then return marauth.language:Pack("admin.commands.setcharclass.bounds") end
        if ( classTable.faction == nil ) then return marauth.language:Pack("admin.commands.setcharclass.bounds") end

        if ( classTable.faction != target:Team() ) then return marauth.language:Pack("admin.commands.setcharclass.faction") end

        if ( !character:JoinClass(targetIndex) ) then
            return marauth.language:Pack("admin.commands.setcharclass.already", target:Nick())
        end

        local label = ( targetIndex == 0 ) and "@admin.commands.common.none" or ( marauth.class:GetByIndex(targetIndex).name or targetIndex )
        target:Notify(marauth.language:Pack("admin.commands.setcharclass.notify", label), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharclass.set", target:Nick(), label), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setchardata - write a persisted stored sync var on the character
-- ---------------------------------------------------------------------------
marauth.command:Add("setchardata", {
    displayName     = "@admin.commands.setchardata.name",
    description     = "@admin.commands.setchardata.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.key",    type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.value",  type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, key, value)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        local coerced = CoerceValue(value)
        character:SetStoredSyncVar(key, coerced)

        if ( marauth.character and isfunction(marauth.character.Save) ) then
            marauth.character:Save(character)
        end

        return marauth.language:Pack("admin.commands.setchardata.set", target:Nick(), key, tostring(coerced)), true
    end,
})

-- ---------------------------------------------------------------------------
-- /chargetdata - read a stored sync var
-- ---------------------------------------------------------------------------
marauth.command:Add("chargetdata", {
    displayName     = "@admin.commands.chargetdata.name",
    description     = "@admin.commands.chargetdata.description",
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.key",    type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, key)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        local stored = character:GetStoredSyncVar(key, nil)

        return marauth.language:Pack("admin.commands.chargetdata.value", target:Nick(), key, tostring(stored))
    end,
})

-- ---------------------------------------------------------------------------
-- /charsave - force a write to the database
-- ---------------------------------------------------------------------------
marauth.command:Add("charsave", {
    displayName = "@admin.commands.charsave.name",
    description = "@admin.commands.charsave.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end
        if ( !marauth.character or !isfunction(marauth.character.Save) ) then return marauth.language:Pack("admin.commands.charsave.unavailable") end

        marauth.character:Save(character)

        return marauth.language:Pack("admin.commands.charsave.saved", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /charinfo - dump a player's character state
-- ---------------------------------------------------------------------------
marauth.command:Add("charinfo", {
    displayName     = "@admin.commands.charinfo.name",
    description     = "@admin.commands.charinfo.description",
    aliases         = { "charwho" },
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        local factionTable = character:GetFactionTable()
        local classTable   = character:GetClassTable()

        local lines = {
            marauth.language:Pack("admin.commands.charinfo.character", character:GetID(), character:GetName()),
            marauth.language:Pack("admin.commands.charinfo.player", target:Nick(), target:SteamID()),
            marauth.language:Pack("admin.commands.charinfo.faction", istable(factionTable) and factionTable.name or "?", character:GetFaction()),
            marauth.language:Pack("admin.commands.charinfo.class", istable(classTable) and classTable.name or "@admin.commands.common.none", character:GetClass()),
            marauth.language:Pack("admin.commands.charinfo.model", character:GetModel(), character:GetSkin()),
        }

        if ( IsValid(caller) ) then
            for i = 1, #lines do caller:ChatAddText(lines[i]) end
        end

        return table.concat(TranslateLines(lines), "\n")
    end,
})

-- ---------------------------------------------------------------------------
-- /factions - list every registered faction with its index and id
-- ---------------------------------------------------------------------------
marauth.command:Add("factions", {
    displayName = "@admin.commands.factions.name",
    description = "@admin.commands.factions.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    OnRun = function(def, caller)
        local lines = {}
        for _, faction in ipairs(marauth.faction:GetAll()) do
            lines[#lines + 1] = marauth.language:Pack("admin.commands.factions.line", faction.index, faction.name or "?", tostring(faction.id))
        end

        if ( #lines == 0 ) then return marauth.language:Pack("admin.commands.factions.none") end

        if ( IsValid(caller) ) then
            for i = 1, #lines do caller:ChatAddText(lines[i]) end
        end

        return table.concat(TranslateLines(lines), "\n")
    end,
})

-- ---------------------------------------------------------------------------
-- /classes - list every registered class with its index and id
-- ---------------------------------------------------------------------------
marauth.command:Add("classes", {
    displayName = "@admin.commands.classes.name",
    description = "@admin.commands.classes.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    OnRun = function(def, caller)
        local lines = {}
        for _, class in ipairs(marauth.class:GetAll()) do
            local faction = marauth.faction:GetByIndex(class.faction or 0)
            local owner   = istable(faction) and faction.name or "@admin.commands.common.any"
            lines[#lines + 1] = marauth.language:Pack("admin.commands.classes.line", class.index, class.name or "?", tostring(class.id), owner)
        end

        if ( #lines == 0 ) then return marauth.language:Pack("admin.commands.classes.none") end

        if ( IsValid(caller) ) then
            for i = 1, #lines do caller:ChatAddText(lines[i]) end
        end

        return table.concat(TranslateLines(lines), "\n")
    end,
})

marauth.command:Add("espincognito", {
    displayName = "@admin.commands.espincognito.name",
    description = "@admin.commands.espincognito.description",
    category    = "@admin.shared.category.esp",
    bSuperAdminOnly  = true,
    OnRun = function(def, caller)
        local client = marauth.client
        if ( !IsValid(client) ) then return marauth.language:Pack("admin.commands.espincognito.invalid") end

        local hasPrivilege = client:HasPrivilege(MARAUTH_PRIV_ESP_INCOGNITO)
        if ( !hasPrivilege ) then return end

        local bNew = !client:GetSyncVar("esp.incognito", false)

        caller:SetSyncVar("esp.incognito", bNew)

        if ( bNew ) then
            caller:ChatAddText(marauth.language:Pack("admin.commands.espincognito.on"))
        else
            caller:ChatAddText(marauth.language:Pack("admin.commands.espincognito.off"))
        end
    end,
})
