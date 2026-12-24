--- Staff commands for the appearance choices made in the character creator: hair, facial hair, hair colour, eye colour and bust size.
---@realm shared
--
-- These sit apart from the rest of the appearance commands because they write persisted character state rather than a temporary override, and because every one of them has to answer to what the target's own model offers. A style is refused with the legal range rather than clamped, so a mistyped value tells the caller what would have worked instead of silently applying something else.

-- Resolves the target's character, or the sentence to return when there isn't one.
local function resolveCharacter(target)
    if ( !marauth.util:IsValidPlayer(target) ) then return nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, marauth.language:Pack("admin.commands.common.no_character") end

    return character
end

-- Renders a style list as a readable range for a refusal message, so the caller learns the bounds from the failure.
local function describeRange(styles)
    if ( !istable(styles) or styles[1] == nil ) then return "@admin.commands.common.none" end
    if ( #styles == 1 ) then return tostring(styles[1]) end

    return styles[1] .. "-" .. styles[#styles]
end

marauth.command:Add("setcharhair", {
    displayName = "@admin.commands.setcharhair.name",
    description = "@admin.commands.setcharhair.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.style",  type = MARAUTH_TYPE.number, min = 0, max = 64, decimals = 0 },
    },
    OnRun = function(def, caller, target, style)
        local character, reason = resolveCharacter(target)
        if ( !character ) then return reason end

        local styles = marauth.appearance:GetHairStyles(character:GetModel())
        if ( styles[1] == nil ) then return marauth.language:Pack("admin.commands.setcharhair.none", target:Nick()) end

        if ( !character:SetHairStyle(style) ) then
            return marauth.language:Pack("admin.commands.setcharhair.refused", describeRange(styles))
        end

        target:Notify(marauth.language:Pack("admin.commands.setcharhair.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharhair.set", target:Nick(), style), true
    end,
})

marauth.command:Add("setcharbeard", {
    displayName = "@admin.commands.setcharbeard.name",
    description = "@admin.commands.setcharbeard.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.style",  type = MARAUTH_TYPE.number, min = 0, max = 64, decimals = 0 },
    },
    OnRun = function(def, caller, target, style)
        local character, reason = resolveCharacter(target)
        if ( !character ) then return reason end

        local styles = marauth.appearance:GetBeardStyles(character:GetModel())
        if ( styles[1] == nil ) then return marauth.language:Pack("admin.commands.setcharbeard.none", target:Nick()) end

        if ( !character:SetBeardStyle(style) ) then
            return marauth.language:Pack("admin.commands.setcharbeard.refused", describeRange(styles))
        end

        target:Notify(marauth.language:Pack("admin.commands.setcharbeard.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharbeard.set", target:Nick(), style), true
    end,
})

marauth.command:Add("setcharhaircolor", {
    displayName = "@admin.commands.setcharhaircolor.name",
    description = "@admin.commands.setcharhaircolor.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.index",  type = MARAUTH_TYPE.number, min = 1, max = 128, decimals = 0 },
    },
    OnRun = function(def, caller, target, index)
        local character, reason = resolveCharacter(target)
        if ( !character ) then return reason end

        local palette = {}
        local groups = marauth.appearance:GetHairColorGroups()
        for i = 1, #groups do
            local list = groups[i].colors
            if ( istable(list) ) then
                for j = 1, #list do palette[#palette + 1] = list[j] end
            end
        end

        if ( palette[1] == nil ) then return marauth.language:Pack("admin.commands.setcharhaircolor.none") end

        local color = palette[index]
        if ( !color ) then return marauth.language:Pack("admin.commands.setcharhaircolor.missing", index, #palette) end

        if ( !character:SetHairColor(color) ) then return marauth.language:Pack("admin.commands.setcharhaircolor.refused") end

        target:Notify(marauth.language:Pack("admin.commands.setcharhaircolor.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharhaircolor.set", target:Nick(), index, color.r, color.g, color.b), true
    end,
})

marauth.command:Add("setchareyecolor", {
    displayName = "@admin.commands.setchareyecolor.name",
    description = "@admin.commands.setchareyecolor.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.colour", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, colour)
        local character, reason = resolveCharacter(target)
        if ( !character ) then return reason end

        local colors = marauth.appearance:GetEyeColors()
        if ( colors[1] == nil ) then return marauth.language:Pack("admin.commands.setchareyecolor.none") end

        colour = string.lower(string.Trim(colour or ""))

        if ( !marauth.appearance:SetEyeColor(character, colour) ) then
            local names = {}
            for i = 1, #colors do names[#names + 1] = colors[i].id end

            return marauth.language:Pack("admin.commands.setchareyecolor.unknown", table.concat(names, ", "))
        end

        target:Notify(marauth.language:Pack("admin.commands.setchareyecolor.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setchareyecolor.set", target:Nick(), colour, character:GetSkin()), true
    end,
})

marauth.command:Add("setcharbust", {
    displayName = "@admin.commands.setcharbust.name",
    description = "@admin.commands.setcharbust.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.size",   type = MARAUTH_TYPE.number, min = MARAUTH_APPEARANCE_BUST_MIN, max = MARAUTH_APPEARANCE_BUST_MAX, decimals = 2 },
    },
    OnRun = function(def, caller, target, size)
        local character, reason = resolveCharacter(target)
        if ( !character ) then return reason end

        local appearance = marauth.appearance
        if ( !appearance:HasBustSize(target:GetModel()) and !appearance:HasBustSize(character:GetModel()) ) then
            return marauth.language:Pack("admin.commands.setcharbust.none", target:Nick())
        end

        if ( !character:SetBustSize(size) ) then
            return marauth.language:Pack("admin.commands.setcharbust.range", MARAUTH_APPEARANCE_BUST_MIN, MARAUTH_APPEARANCE_BUST_MAX)
        end

        target:Notify(marauth.language:Pack("admin.commands.setcharbust.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharbust.set", target:Nick(), character:GetBustSize()), true
    end,
})

marauth.command:Add("charhairinfo", {
    displayName     = "@admin.commands.charhairinfo.name",
    description     = "@admin.commands.charhairinfo.description",
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        local character, reason = resolveCharacter(target)
        if ( !character ) then return reason end

        local model = character:GetModel()
        local appearance = marauth.appearance

        local palette = 0
        local groups = appearance:GetHairColorGroups()
        for i = 1, #groups do
            if ( istable(groups[i].colors) ) then palette = palette + #groups[i].colors end
        end

        local eyes = {}
        local colors = appearance:GetEyeColors()
        for i = 1, #colors do eyes[#eyes + 1] = colors[i].id end

        return marauth.language:Pack(
            "admin.commands.charhairinfo.summary",
            target:Nick(), string.GetFileFromFilename(model or "?"),
            tostring(character:GetHairStyle()), describeRange(appearance:GetHairStyles(model)),
            tostring(character:GetBeardStyle()), describeRange(appearance:GetBeardStyles(model)),
            palette,
            tostring(character:GetEyeColor()), table.concat(eyes, ", "),
            tostring(character:GetSkin()),
            tostring(character:GetBustSize())
        )
    end,
})
