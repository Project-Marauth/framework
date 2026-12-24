--- Admin commands that set a character's need meters (hunger, thirst and rest). Registered shared so the client knows them for autocomplete; the `OnRun` bodies execute server-side via `marauth.command:Run`. Levels are written with `CHARACTER:SetNeed`, which bypasses the faction opt-out that `ModifyNeed` respects, so a staff member can still seed a meter on a character whose faction ignores needs.
---@realm shared

-- Resolves the target's character and refuses with a sentence the caller can read, mirroring the helper the progression commands use. Immunity is not re-checked here: `marauth.command:Run` gates every `MARAUTH_TYPE.player` argument of an admin-tier command before the handler is reached.
local function ResolveTarget(caller, target)
    if ( !IsValid(target) ) then return nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, marauth.language:Pack("admin.commands.common.no_character") end

    return character
end

-- Lists the registered need ids so a mistyped id tells the caller what was actually available.
local function ListNeedIDs()
    local needs = marauth.needs:GetAll()
    local ids = {}

    for i = 1, #needs do
        ids[#ids + 1] = needs[i].id
    end

    if ( #ids == 0 ) then return marauth.language:Pack("admin.commands.needs.none") end

    return table.concat(ids, ", ")
end

-- Body shared by the generic command and the three per-need shortcuts, so every route validates the ceiling and reports the same way.
local function SetNeed(caller, target, needID, amount)
    local character, failure = ResolveTarget(caller, target)
    if ( !character ) then return failure end

    local need = marauth.needs:Get(needID)
    if ( !need ) then
        return marauth.language:Pack("admin.commands.needs.unknown", tostring(needID), ListNeedIDs())
    end

    if ( amount > need.max ) then
        return marauth.language:Pack("admin.commands.needs.max", need.name, need.max)
    end

    if ( !character:SetNeed(need.id, amount) ) then
        return marauth.language:Pack("admin.commands.needs.failed", need.name, target:Nick())
    end

    target:Notify(marauth.language:Pack("admin.commands.needs.notify", string.lower(need.name), amount), MARAUTH_TYPE_NOTICE)

    return marauth.language:Pack("admin.commands.needs.set", target:Nick(), string.lower(need.name), amount), true
end

-- ---------------------------------------------------------------------------
-- /setneed
-- ---------------------------------------------------------------------------
marauth.command:Add("setneed", {
    displayName = "@admin.commands.setneed.name",
    description = "@admin.commands.setneed.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.need",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 0, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, need, amount)
        return SetNeed(caller, target, string.lower(need), amount)
    end,
})

-- ---------------------------------------------------------------------------
-- /sethunger
-- ---------------------------------------------------------------------------
marauth.command:Add("sethunger", {
    displayName = "@admin.commands.sethunger.name",
    description = "@admin.commands.sethunger.description",
    aliases     = { "hunger" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 0, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, amount)
        return SetNeed(caller, target, MARAUTH_NEED_HUNGER, amount)
    end,
})

-- ---------------------------------------------------------------------------
-- /setthirst
-- ---------------------------------------------------------------------------
marauth.command:Add("setthirst", {
    displayName = "@admin.commands.setthirst.name",
    description = "@admin.commands.setthirst.description",
    aliases     = { "thirst" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 0, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, amount)
        return SetNeed(caller, target, MARAUTH_NEED_THIRST, amount)
    end,
})

-- ---------------------------------------------------------------------------
-- /setrest
-- ---------------------------------------------------------------------------
marauth.command:Add("setrest", {
    displayName = "@admin.commands.setrest.name",
    description = "@admin.commands.setrest.description",
    aliases     = { "rest", "setenergy" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 0, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, amount)
        return SetNeed(caller, target, MARAUTH_NEED_ENERGY, amount)
    end,
})
