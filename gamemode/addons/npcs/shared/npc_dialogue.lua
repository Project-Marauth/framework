--- Dialogue NPC type. Renders a flat list of choice buttons; picking one runs that choice's `onPick(client, entity)` server-side after re-checking its `canDo` gate. No branching: branching is composed by having `onPick` send bespoke net messages that open follow-up panels. Schemas register dialogue NPCs via `marauth.npc:Register(id, { type = "dialogue", data = { choices = { ... } } })`, where each choice carries `text`, optional `color`, optional `canDo(client)` gate, and `onPick(client, entity)`.
---@realm shared

local function validate(record)
    local data = istable(record.data) and record.data or nil
    if ( !data ) then return false, "missing data table" end

    local choices = data.choices
    if ( !istable(choices) or #choices == 0 ) then
        return false, "data.choices missing or empty"
    end

    for i = 1, #choices do
        local choice = choices[i]
        if ( !istable(choice) ) then return false, "choice " .. i .. " is not a table" end

        if ( !isstring(choice.text) or choice.text == "" ) then
            return false, "choice " .. i .. " missing text"
        end

        if ( !isfunction(choice.onPick) ) then
            return false, "choice " .. i .. " missing onPick"
        end
    end

    return true
end

local function buildPhrase(record)
    return marauth.language:Get("npcs.phrase.talk", marauth.npc:GetDisplayName(record))
end

local function onUse(client, entity, record)
    marauth.npc:OpenClient(client, entity)
end

local function onOpen(entity, record)
    if ( IsValid(marauth.ui.npcMenu) ) then
        marauth.ui.npcMenu:Remove()
    end

    local panel = vgui.Create("marauth.npc.dialogue.menu")
    if ( !IsValid(panel) ) then return end

    panel:SetNpc(entity)
    marauth.ui.npcMenu = panel
end

local function onAction(client, entity, record, actionId, choiceIndex)
    if ( actionId != "pick" ) then
        marauth.npc:SendResult(client, false, "@npcs.result.unknown")
        return
    end

    if ( !isnumber(choiceIndex) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.choice")
        return
    end

    local choices = record.data and record.data.choices or nil
    local choice = istable(choices) and choices[choiceIndex] or nil
    if ( !istable(choice) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.choice")
        return
    end

    if ( isfunction(choice.canDo) ) then
        local ok, allowed = pcall(choice.canDo, client, entity)
        if ( !ok or !allowed ) then
            marauth.npc:SendResult(client, false, "@npcs.result.choice.unavailable")
            return
        end
    end

    local ok, err = pcall(choice.onPick, client, entity)
    if ( !ok ) then
        marauth.util:PrintWarning("[npc.dialogue] choice " .. choiceIndex .. " errored: " .. tostring(err))
        marauth.npc:SendResult(client, false, "@npcs.result.error")
        return
    end

    marauth.npc:SendResult(client, true, nil)
end

marauth.npc:RegisterType("dialogue", {
    label       = "@npcs.type.dialogue",
    validate    = validate,
    buildPhrase = buildPhrase,
    onUse       = onUse,
    onOpen      = onOpen,
    onAction    = onAction,
})
