--- Chat commands for playing wheel actions by name, without opening the wheel.
---@realm shared

local WHEEL = marauth.actionwheel

--- Registers a command that plays one kind of action by id, or lists the ids the caller's model supports when run without one.
---@param name string
---@param kind string
---@param data table `displayName`, `description`, `unknown` (the phrase key for a name that is not a known action).
local function addKindCommand(name, kind, data)
    marauth.command:Add(name, {
        displayName = data.displayName,
        description = data.description,
        category = "@actionwheel.category.animations",
        bAllowConsole = false,
        arguments = {
            { name = "name", type = MARAUTH_TYPE.string, optional = true },
        },
        OnRun = function(def, caller, id)
            if ( !isstring(id) or id == "" ) then
                local ids = WHEEL:GetAvailableIDs(caller, kind)
                if ( #ids == 0 ) then return "@actionwheel.command.none" end

                return table.concat(ids, ", ")
            end

            local item = WHEEL.items[string.lower(id)]
            if ( !item or item.kind != kind ) then return marauth.language:Pack(data.unknown, id) end

            return WHEEL:Play(caller, item.id)
        end,
    })
end

addKindCommand("gesture", MARAUTH_ACTIONWHEEL_KIND_GESTURE, {
    displayName = "@actionwheel.command.gesture",
    description = "@actionwheel.command.gesture.description",
    unknown = "actionwheel.command.unknown.gesture",
})

addKindCommand("emote", MARAUTH_ACTIONWHEEL_KIND_EMOTE, {
    displayName = "@actionwheel.command.emote",
    description = "@actionwheel.command.emote.description",
    unknown = "actionwheel.command.unknown.emote",
})
