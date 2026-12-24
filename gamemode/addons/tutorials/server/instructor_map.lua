local INSTRUCTOR = marauth.tutorial.instructor

--- Builds Source map-hint variables, including activator-specific captions and all effect flags.
function INSTRUCTOR:GetMapHintFields(entity, client, activator)
    local keys = entity.instructorKeys or entity:GetKeyValues() or {}
    local function Number(key, default)
        return tonumber(keys[key]) or default or 0
    end

    local function Boolean(key, default)
        if ( keys[key] == nil ) then
            return default == true
        end

        return keys[key] == true or keys[key] == "1" or keys[key] == 1
    end

    local target = ents.FindByName(keys.hint_target or "")[1]
    local flags = 0

    for _, effect in ipairs({{"hint_pulseoption", 1}, {"hint_alphaoption", 8}, {"hint_shakeoption", 64}}) do
        local option = math.Clamp(Number(effect[1]), 0, effect[2] == 64 and 2 or 3)

        if ( option > 0 ) then
            flags = bit.bor(flags, bit.lshift(effect[2], option - 1))
        end
    end

    if ( Boolean("hint_static") ) then
        flags = bit.bor(flags, 256)
    end

    local caption = keys.hint_caption or ""

    if ( client == activator and keys.hint_activator_caption and keys.hint_activator_caption != "" ) then
        caption = keys.hint_activator_caption
    end

    return {
        string1 = entity:GetName(),
        replace_key = keys.hint_replace_key or "",
        icon_target = IsValid(target) and target or entity,
        no_icon_target = !IsValid(target),
        allow_nodraw_target = Boolean("hint_allow_nodraw_target", true),
        caption = caption,
        caption_color = keys.hint_color or "255,255,255",
        force_caption = Boolean("hint_forcecaption"),
        no_offscreen = Boolean("hint_nooffscreen"),
        onscreen_icon = keys.hint_icon_onscreen or "icon_tip",
        offscreen_icon = keys.hint_icon_offscreen or "icon_tip",
        binding = keys.hint_binding or "",
        timeout = Number("hint_timeout"),
        range = Number("hint_range"),
        icon_offset = Number("hint_icon_offset"),
        flags = flags,
    }, Boolean("hint_local_player_only")
end

--- Handles Source map I/O for native or scripted instructor hint entities.
function INSTRUCTOR:HandleMapInput(entity, inputName, activator, value)
    local input = string.lower(inputName)

    if ( input == "endhint" ) then
        for _, client in player.Iterator() do
            self:StopHint(client, "map:" .. entity:EntIndex())
        end

        return true
    end

    if ( input != "showhint" ) then
        return
    end

    local bNamedRecipient = isstring(value) and value != ""
    local recipient = bNamedRecipient and ents.FindByName(value)[1] or nil

    if ( bNamedRecipient and ( !IsValid(recipient) or !recipient:IsPlayer() ) ) then
        self:Diagnostic("map hint recipient is not a player: " .. value)

        return true
    end

    for _, client in player.Iterator() do
        local fields, bLocalOnly = self:GetMapHintFields(entity, client, activator)

        if ( IsValid(recipient) and client != recipient ) then
            continue
        end

        if ( bLocalOnly and client != activator ) then
            continue
        end

        self:ShowHint(client, "map:" .. entity:EntIndex(), fields)
    end

    return true
end

hook.Add("EntityKeyValue", "marauth.tutorial.instructor.mapkeys", function(entity, key, value)
    if ( entity:GetClass() != "env_instructor_hint" ) then
        return
    end

    entity.instructorKeys = entity.instructorKeys or {}
    entity.instructorKeys[string.lower(key)] = value
end)

hook.Add("AcceptInput", "marauth.tutorial.instructor.mapinput", function(entity, name, activator, caller, value)
    if ( entity:GetClass() == "env_instructor_hint" ) then
        return INSTRUCTOR:HandleMapInput(entity, name, activator, value)
    end
end)

--- Registers scripted compatibility entities only when the engine has no native implementation.
function INSTRUCTOR:RegisterMapEntities()
    local native = list.Get("EngineEntities") or {}

    for _, class in ipairs({"env_instructor_hint", "info_target_instructor_hint"}) do
        if ( native[class] or scripted_ents.GetStored(class) ) then
            continue
        end

        if ( IsValid(game.GetWorld()) ) then
            local probe = ents.Create(class)

            if ( IsValid(probe) ) then
                probe:Remove()
                continue
            end
        end

        local entity = {Type = "point", Base = "base_point", PrintName = class, Spawnable = false}

        function entity:UpdateTransmitState()
            return TRANSMIT_ALWAYS
        end

        scripted_ents.Register(entity, class)
    end
end

INSTRUCTOR:RegisterMapEntities()
