--- Management commands for character money. Each one ships at the `superadmin` tier, so only management holds it by default; a usergroup can still be granted the command privilege by name. Registered shared; `OnRun` runs server-side, and every write goes through the character currency meta with a reason, so `OnCharacterCurrencyChanged` and the economy log still see it.
---@realm shared

-- Resolves the target's character and the named currency together, since every command here needs both and refuses on the same grounds.
local function ResolveCurrency(target, currencyType)
    if ( !IsValid(target) ) then return nil, nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, nil, marauth.language:Pack("admin.commands.common.no_character") end

    currencyType = isstring(currencyType) and string.lower(string.Trim(currencyType)) or "default"
    if ( currencyType == "" ) then
        currencyType = "default"
    end

    if ( !marauth.currency.stored[currencyType] ) then
        local ids = table.GetKeys(marauth.currency.stored)
        table.sort(ids)

        return nil, nil, marauth.language:Pack("admin.commands.currency.unknown", currencyType, table.concat(ids, ", "))
    end

    return character, currencyType
end

-- Names who moved the balance, so the economy log records a staff action rather than a generic change.
local function StaffReason(caller, verb)
    local name = IsValid(caller) and caller:Nick() or "Console"

    return verb .. " by " .. name
end

-- ---------------------------------------------------------------------------
-- /setmoney
-- ---------------------------------------------------------------------------
marauth.command:Add("setmoney", {
    displayName     = "@admin.commands.setmoney.name",
    description     = "@admin.commands.setmoney.description",
    aliases         = { "setcurrency" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount",   type = MARAUTH_TYPE.number, min = 0, decimals = 0 },
        { name = "@admin.commands.arg.currency", type = MARAUTH_TYPE.string, optional = true, default = "default" },
    },
    OnRun = function(def, caller, target, amount, currency)
        local character, currencyType, failure = ResolveCurrency(target, currency)
        if ( !character ) then return failure end

        if ( !character:SetCurrency(amount, currencyType, StaffReason(caller, "Set")) ) then
            return marauth.language:Pack("admin.commands.setmoney.busy")
        end

        target:Notify(marauth.language:Pack("admin.commands.setmoney.notify", marauth.currency:Format(amount, true, currencyType)), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setmoney.set", target:Nick(), marauth.currency:Format(amount, true, currencyType)), true
    end,
})

-- ---------------------------------------------------------------------------
-- /givemoney
-- ---------------------------------------------------------------------------
marauth.command:Add("givemoney", {
    displayName     = "@admin.commands.givemoney.name",
    description     = "@admin.commands.givemoney.description",
    aliases         = { "givecurrency" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount",   type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
        { name = "@admin.commands.arg.currency", type = MARAUTH_TYPE.string, optional = true, default = "default" },
    },
    OnRun = function(def, caller, target, amount, currency)
        local character, currencyType, failure = ResolveCurrency(target, currency)
        if ( !character ) then return failure end

        if ( !character:GiveCurrency(amount, currencyType, StaffReason(caller, "Given")) ) then
            return marauth.language:Pack("admin.commands.currency.busy")
        end

        local balance = marauth.currency:Format(character:GetCurrency(currencyType), true, currencyType)
        target:Notify(marauth.language:Pack("admin.commands.givemoney.notify", marauth.currency:Format(amount, true, currencyType)), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.givemoney.set", marauth.currency:Format(amount, true, currencyType), target:Nick(), balance), true
    end,
})

-- ---------------------------------------------------------------------------
-- /takemoney
-- ---------------------------------------------------------------------------
marauth.command:Add("takemoney", {
    displayName     = "@admin.commands.takemoney.name",
    description     = "@admin.commands.takemoney.description",
    aliases         = { "takecurrency" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount",   type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
        { name = "@admin.commands.arg.currency", type = MARAUTH_TYPE.string, optional = true, default = "default" },
    },
    OnRun = function(def, caller, target, amount, currency)
        local character, currencyType, failure = ResolveCurrency(target, currency)
        if ( !character ) then return failure end

        if ( !character:TakeCurrency(amount, currencyType, StaffReason(caller, "Taken")) ) then
            return marauth.language:Pack("admin.commands.currency.busy")
        end

        local balance = marauth.currency:Format(character:GetCurrency(currencyType), true, currencyType)
        target:Notify(marauth.language:Pack("admin.commands.takemoney.notify", marauth.currency:Format(amount, true, currencyType)), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.takemoney.set", marauth.currency:Format(amount, true, currencyType), target:Nick(), balance), true
    end,
})
