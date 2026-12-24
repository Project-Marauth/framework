--- Admin commands that change how a player or their character looks (model, skin, scale, colour). Registered shared; `OnRun` runs server-side.
---@realm shared

-- ---------------------------------------------------------------------------
-- /setmodel - temporary, session-only player model (reset on respawn / re-equip)
-- ---------------------------------------------------------------------------
marauth.command:Add("setmodel", {
    displayName = "@admin.commands.setmodel.name",
    description = "@admin.commands.setmodel.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.model",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, model)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( !util.IsValidModel(model) ) then return marauth.language:Pack("admin.commands.common.invalid_model", model) end

        target:SetModel(Model(model))
        target:RefreshHands()
        target:Notify(marauth.language:Pack("admin.commands.setmodel.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setmodel.set", target:Nick(), model), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setcharmodel - persistent, written to the character record
-- ---------------------------------------------------------------------------
marauth.command:Add("setcharmodel", {
    displayName = "@admin.commands.setcharmodel.name",
    description = "@admin.commands.setcharmodel.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.model",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, model)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( !util.IsValidModel(model) ) then return marauth.language:Pack("admin.commands.common.invalid_model", model) end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        character:SetModel(model)

        if ( marauth.character and isfunction(marauth.character.Save) ) then
            marauth.character:Save(character)
        end

        target:Notify(marauth.language:Pack("admin.commands.setcharmodel.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharmodel.set", target:Nick(), model), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setskin - temporary, session-only player skin (reset on respawn / re-equip)
-- ---------------------------------------------------------------------------
marauth.command:Add("setskin", {
    displayName = "@admin.commands.setskin.name",
    description = "@admin.commands.setskin.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skin",   type = MARAUTH_TYPE.number, min = 0, max = 255, decimals = 0 },
    },
    OnRun = function(def, caller, target, skin)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:SetSkin(skin)
        target:RefreshHands()

        return marauth.language:Pack("admin.commands.setskin.set", target:Nick(), skin), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setcharskin - persistent, written to the character record
-- ---------------------------------------------------------------------------
marauth.command:Add("setcharskin", {
    displayName = "@admin.commands.setcharskin.name",
    description = "@admin.commands.setcharskin.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skin",   type = MARAUTH_TYPE.number, min = 0, max = 255, decimals = 0 },
    },
    OnRun = function(def, caller, target, skin)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) or !isfunction(character.SetSkin) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        character:SetSkin(skin)

        if ( marauth.character and isfunction(marauth.character.Save) ) then
            marauth.character:Save(character)
        end

        target:Notify(marauth.language:Pack("admin.commands.setcharskin.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setcharskin.set", target:Nick(), skin), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setscale - model render/world scale
-- ---------------------------------------------------------------------------
marauth.command:Add("setscale", {
    displayName = "@admin.commands.setscale.name",
    description = "@admin.commands.setscale.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.scale",  type = MARAUTH_TYPE.number, min = 0.1, max = 10, decimals = 2 },
    },
    OnRun = function(def, caller, target, scale)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:SetModelScale(scale, 0)

        return marauth.language:Pack("admin.commands.setscale.set", target:Nick(), scale), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setcolor - render colour tint (r g b packed as one string, e.g. "255 0 0")
-- ---------------------------------------------------------------------------
marauth.command:Add("setcolor", {
    displayName = "@admin.commands.setcolor.name",
    description = "@admin.commands.setcolor.description",
    aliases     = { "setcolour" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.rgb",    type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, rgb)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local parts = string.Explode(" ", string.Trim(rgb))
        local r, g, b = tonumber(parts[1]), tonumber(parts[2]), tonumber(parts[3])
        if ( !r or !g or !b ) then return marauth.language:Pack("admin.commands.setcolor.invalid") end

        local color = Color(math.Clamp(r, 0, 255), math.Clamp(g, 0, 255), math.Clamp(b, 0, 255))
        target:SetColor(color)
        target:SetRenderMode(RENDERMODE_TRANSCOLOR)

        return marauth.language:Pack("admin.commands.setcolor.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setalpha - model opacity (0 = invisible, 255 = solid), preserving the tint
-- ---------------------------------------------------------------------------
marauth.command:Add("setalpha", {
    displayName = "@admin.commands.setalpha.name",
    description = "@admin.commands.setalpha.description",
    aliases     = { "setopacity" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.alpha",  type = MARAUTH_TYPE.number, min = 0, max = 255, decimals = 0 },
    },
    OnRun = function(def, caller, target, alpha)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local color = target:GetColor()
        color.a = alpha
        target:SetColor(color)
        target:SetRenderMode(RENDERMODE_TRANSALPHA)

        return marauth.language:Pack("admin.commands.setalpha.set", target:Nick(), alpha), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setplayercolor - the sandbox playermodel colour vector (skin tone hands etc.)
-- ---------------------------------------------------------------------------
marauth.command:Add("setplayercolor", {
    displayName = "@admin.commands.setplayercolor.name",
    description = "@admin.commands.setplayercolor.description",
    aliases     = { "setplayercolour" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.rgb",    type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, rgb)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local parts = string.Explode(" ", string.Trim(rgb))
        local r, g, b = tonumber(parts[1]), tonumber(parts[2]), tonumber(parts[3])
        if ( !r or !g or !b ) then return marauth.language:Pack("admin.commands.setplayercolor.invalid") end

        target:SetPlayerColor(Vector(math.Clamp(r, 0, 1), math.Clamp(g, 0, 1), math.Clamp(b, 0, 1)))

        return marauth.language:Pack("admin.commands.setplayercolor.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setbodygroup - set a single bodygroup value
-- ---------------------------------------------------------------------------
marauth.command:Add("setbodygroup", {
    displayName = "@admin.commands.setbodygroup.name",
    description = "@admin.commands.setbodygroup.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.id",     type = MARAUTH_TYPE.number, min = 0, max = 31,    decimals = 0 },
        { name = "@admin.commands.arg.value",  type = MARAUTH_TYPE.number, min = 0, max = 63,    decimals = 0 },
    },
    OnRun = function(def, caller, target, id, value)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( id >= target:GetNumBodyGroups() ) then return marauth.language:Pack("admin.commands.setbodygroup.missing", id) end

        local maxValue = target:GetBodygroupCount(id) - 1
        if ( value > maxValue ) then return marauth.language:Pack("admin.commands.setbodygroup.range", id, maxValue) end

        target:SetBodygroup(id, value)
        target:RefreshHands()

        return marauth.language:Pack("admin.commands.setbodygroup.set", target:Nick(), id, value), true
    end,
})

-- ---------------------------------------------------------------------------
-- /resetbodygroups - clear every bodygroup back to 0
-- ---------------------------------------------------------------------------
marauth.command:Add("resetbodygroups", {
    displayName = "@admin.commands.resetbodygroups.name",
    description = "@admin.commands.resetbodygroups.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        for id = 0, target:GetNumBodyGroups() - 1 do
            target:SetBodygroup(id, 0)
        end

        target:RefreshHands()

        return marauth.language:Pack("admin.commands.resetbodygroups.reset", target:Nick())
    end,
})

-- ---------------------------------------------------------------------------
-- /setmaterial - override the model material, e.g. /setmaterial bob models/wireframe
-- ---------------------------------------------------------------------------
marauth.command:Add("setmaterial", {
    displayName = "@admin.commands.setmaterial.name",
    description = "@admin.commands.setmaterial.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.material", type = MARAUTH_TYPE.text, optional = true, default = "" },
    },
    OnRun = function(def, caller, target, material)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        material = isstring(material) and string.Trim(material) or ""
        target:SetMaterial(material)
        if ( material == "" ) then return marauth.language:Pack("admin.commands.setmaterial.cleared", target:Nick()) end

        return marauth.language:Pack("admin.commands.setmaterial.set", target:Nick(), material), true
    end,
})

-- ---------------------------------------------------------------------------
-- /resetappearance - undo every cosmetic override (colour, material, scale, bodygroups)
-- ---------------------------------------------------------------------------
marauth.command:Add("resetappearance", {
    displayName = "@admin.commands.resetappearance.name",
    description = "@admin.commands.resetappearance.description",
    aliases     = { "resetcosmetics" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:SetColor(color_white)
        target:SetRenderMode(RENDERMODE_NORMAL)
        target:SetMaterial("")
        target:SetModelScale(1, 0)

        for id = 0, target:GetNumBodyGroups() - 1 do
            target:SetBodygroup(id, 0)
        end

        target:RefreshHands()

        return marauth.language:Pack("admin.commands.resetappearance.reset", target:Nick())
    end,
})
