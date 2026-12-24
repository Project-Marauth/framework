--- Management command that passes a character every requirement a class asks for (exams, points, whitelists, and whatever else the schema registers with a `grant`) without moving them into that class or its faction. Ships at the `superadmin` tier, so only management holds it by default. Registered shared; `OnRun` runs server-side.
---@realm shared

-- Resolves a class needle in order of certainty: a numeric index, an exact id, an exact name, then a case-insensitive substring of an id or name. A substring that fits more than one class is refused with the candidates, so "officer" never quietly picks one rank.
local function ResolveClass(needle)
    needle = string.Trim(tostring(needle or ""))
    if ( needle == "" ) then return nil, marauth.language:Pack("admin.commands.passclassrequirements.need_class") end

    local asNumber = tonumber(needle)
    if ( asNumber ) then
        local class = marauth.class:GetByIndex(asNumber)
        if ( istable(class) ) then return class end
    end

    local exact = marauth.class:Get(needle)
    if ( istable(exact) ) then return exact end

    local lower = string.lower(needle)
    local matches = {}

    for _, class in ipairs(marauth.class:GetAll()) do
        local id = isstring(class.id) and string.lower(class.id) or ""
        local name = isstring(class.name) and string.lower(class.name) or ""

        if ( name == lower ) then return class end

        if ( string.find(id, lower, 1, true) or string.find(name, lower, 1, true) ) then
            matches[#matches + 1] = class
        end
    end

    if ( #matches == 1 ) then return matches[1] end
    if ( #matches == 0 ) then return nil, marauth.language:Pack("admin.commands.passclassrequirements.nomatch", needle) end

    local names = {}
    for i = 1, #matches do
        names[i] = matches[i].name or matches[i].id
    end

    return nil, marauth.language:Pack("admin.commands.passclassrequirements.ambiguous", needle, table.concat(names, ", "))
end

-- Joins requirement labels into a readable list.
local function JoinLabels(definitions)
    local labels = {}
    for i = 1, #definitions do
        labels[i] = marauth.language:Translate(definitions[i].label) or definitions[i].id
    end

    return table.concat(labels, ", ")
end

-- ---------------------------------------------------------------------------
-- /passclassrequirements
-- ---------------------------------------------------------------------------
marauth.command:Add("passclassrequirements", {
    displayName     = "@admin.commands.passclassrequirements.name",
    description     = "@admin.commands.passclassrequirements.description",
    aliases         = { "passclass", "passrequirements" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.class",  type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, target, needle)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        local classPicker = marauth.npc and marauth.npc.classPicker
        if ( !istable(classPicker) or !isfunction(classPicker.GrantRequirements) ) then
            return marauth.language:Pack("admin.commands.passclassrequirements.unavailable")
        end

        local class, failure = ResolveClass(needle)
        if ( !class ) then return failure end

        local faction = marauth.faction:GetByIndex(class.faction or 0)
        local className = class.name or class.id
        local granted, outstanding = classPicker:GrantRequirements(target, character, faction, class, caller)

        if ( #granted == 0 and #outstanding == 0 ) then
            return marauth.language:Pack("admin.commands.passclassrequirements.met", character:GetName(), className), true
        end

        if ( #granted > 0 ) then
            marauth.character:Save(character)
            target:Notify(marauth.language:Pack("admin.commands.passclassrequirements.notify", className), MARAUTH_TYPE_NOTICE)
        end

        local key = "admin.commands.passclassrequirements.passed"
        local args = { character:GetName(), className, #granted > 0 and JoinLabels(granted) or "@admin.commands.common.none" }
        if ( #outstanding > 0 ) then
            key = "admin.commands.passclassrequirements.unmet"
            args[4] = JoinLabels(outstanding)
        end

        return marauth.language:Pack(key, unpack(args, 1, #args)), #granted > 0
    end,
})
