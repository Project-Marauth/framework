--- Nameplate provider for bound storage entities. Hooks `GetEntityNameplate` so a player looking at a footlocker / locker door sees the storage type's label (plus subtitle when the local character owns it) without the entity having to declare `ENT:GetNameplate` itself.
---@realm client

hook.Add("GetEntityNameplate", "marauth.storage.nameplate", function(entity)
    if ( !IsValid(entity) ) then return end

    local bindingKey = marauth.storage:GetEntityBindingKey(entity)
    if ( !bindingKey ) then return end

    local binding = marauth.storage:GetBinding(bindingKey)
    local typeID  = binding and binding.type or entity:GetNW2String("marauth.storage.type", "")
    local typeDef = marauth.storage:GetType(typeID)

    if ( !istable(typeDef) ) then
        return {
            name = marauth.language:Get("storage.nameplate"),
            subtitle = bindingKey,
            color = MARAUTH_COLOR_GRAY_LIGHT,
        }
    end

    if ( isfunction(typeDef.nameplate) ) then
        local custom = typeDef.nameplate(typeDef, entity, marauth.client)
        if ( istable(custom) ) then return custom end

        if ( isstring(custom) ) then
            return { name = marauth.language:Translate(custom), color = MARAUTH_COLOR_WHITE }
        end
    end

    local subtitle
    local session = marauth.storage:GetActiveSession()
    if ( istable(session) and session.invID > 0 and session.charID > 0 ) then
        local character = marauth.client and marauth.client:GetCharacter() or nil
        if ( istable(character) and ( tonumber(character.id) or 0 ) == session.charID ) then
            subtitle = marauth.language:Get("storage.nameplate.yours")
        end
    end

    local icon = typeDef.icon
    if ( isstring(icon) ) then
        typeDef._iconMaterial = typeDef._iconMaterial or Material(icon, "smooth mips")
        icon = typeDef._iconMaterial
    end

    return {
        name     = marauth.language:Translate(typeDef.name or typeID),
        subtitle = subtitle,
        icon     = icon,
        color    = MARAUTH_COLOR_WHITE,
    }
end)
