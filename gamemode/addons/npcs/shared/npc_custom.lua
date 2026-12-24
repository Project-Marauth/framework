--- Custom NPC type: escape hatch. The record's own `data` callbacks drive behavior: `data.onUse(client, entity, record)` runs server-side on +use, `data.onOpen(entity, record)` runs client-side on +use, and `data.onAction(client, entity, record, actionId, ...)` handles `marauth.npc:RequestAction` calls from the client (optional). Use this for one-off interactables that don't fit `class_picker`, `dialogue`, or `vendor`. Both `onUse` and `onOpen` are optional: if only `onOpen` is set, the NPC just opens its UI without any server hop; if only `onUse` is set, the NPC fires a server-side effect with no UI.
---@realm shared

local function validate(record)
    local data = istable(record.data) and record.data or nil
    if ( !data ) then return false, "missing data table" end

    if ( data.onUse != nil and !isfunction(data.onUse) ) then
        return false, "data.onUse must be a function when set"
    end

    if ( data.onOpen != nil and !isfunction(data.onOpen) ) then
        return false, "data.onOpen must be a function when set"
    end

    if ( data.onAction != nil and !isfunction(data.onAction) ) then
        return false, "data.onAction must be a function when set"
    end

    return true
end

local function onUse(client, entity, record)
    local fn = record.data and record.data.onUse or nil
    if ( isfunction(fn) ) then
        local ok, err = pcall(fn, client, entity, record)
        if ( !ok ) then
            marauth.util:PrintWarning("[npc.custom] onUse for " .. record.id .. " errored: " .. tostring(err))
        end
    end

    if ( record.data and isfunction(record.data.onOpen) ) then
        marauth.npc:OpenClient(client, entity)
    end
end

local function onOpen(entity, record)
    local fn = record.data and record.data.onOpen or nil
    if ( !isfunction(fn) ) then return end

    local ok, err = pcall(fn, entity, record)
    if ( !ok ) then
        marauth.util:PrintWarning("[npc.custom] onOpen for " .. tostring(record.id) .. " errored: " .. tostring(err))
    end
end

local function onAction(client, entity, record, actionId, ...)
    local fn = record.data and record.data.onAction or nil
    if ( !isfunction(fn) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.unhandled")
        return
    end

    local ok, err = pcall(fn, client, entity, record, actionId, ...)
    if ( !ok ) then
        marauth.util:PrintWarning("[npc.custom] onAction for " .. record.id .. " errored: " .. tostring(err))
        marauth.npc:SendResult(client, false, "@npcs.result.error")
    end
end

marauth.npc:RegisterType("custom", {
    label    = "@npcs.type.custom",
    validate = validate,
    onUse    = onUse,
    onOpen   = onOpen,
    onAction = onAction,
})
