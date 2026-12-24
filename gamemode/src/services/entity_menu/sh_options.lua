local CATEGORY = "@entitymenu.category"
local MAX_HOLD_TIME = 1

---@type table<string, boolean>
marauth.entityMenu.optionKeys = {}

--- Registers one interaction menu preference under the `entityMenu.` namespace and records its key so the menu can snapshot every preference when it opens.
---@realm shared
---@param key string Option key below the namespace.
---@param type string Option value type.
---@param default any Default value.
---@param data table Settings tab metadata; `category` and `networked` are filled in when absent.
local function addOption(key, type, default, data)
    data.category = data.category or CATEGORY
    if ( data.networked == nil ) then data.networked = false end

    marauth.entityMenu.optionKeys[key] = true
    marauth.option:Add("entityMenu." .. key, type, default, data)
end

--- Rebuilds the menu's scaled face and asks an open menu to measure itself again.
---@realm client
local function onScaleChanged()
    local menu = marauth.entityMenu
    menu:CreateFonts()

    if ( IsValid(menu.panel) ) then menu.panel.bLayoutDirty = true end
end

addOption("holdTime", "number", 0, {
    networked = true,
    name = "@entitymenu.option.holdtime",
    description = "@entitymenu.option.holdtime.description",
    min = 0,
    max = MAX_HOLD_TIME,
    step = 0.05,
    decimals = 2,
})

addOption("closeWithUse", "boolean", false, {
    name = "@entitymenu.option.closewithuse",
    description = "@entitymenu.option.closewithuse.description",
})

addOption("cameraFocus", "boolean", true, {
    name = "@entitymenu.option.camerafocus",
    description = "@entitymenu.option.camerafocus.description",
})

addOption("focusPoint", "string", "face", {
    name = "@entitymenu.option.focuspoint",
    description = "@entitymenu.option.focuspoint.description",
    choices = {
        {value = "face", label = "@entitymenu.focus.face"},
        {value = "chest", label = "@entitymenu.focus.chest"},
        {value = "body", label = "@entitymenu.focus.body"},
    },
})

addOption("cameraSpeed", "number", 1, {
    name = "@entitymenu.option.cameraspeed",
    description = "@entitymenu.option.cameraspeed.description",
    min = 0.5,
    max = 3,
    step = 0.05,
    decimals = 2,
})

addOption("zoomPeople", "number", 20, {
    name = "@entitymenu.option.zoompeople",
    description = "@entitymenu.option.zoompeople.description",
    min = 0,
    max = 40,
    step = 1,
})

addOption("zoomObjects", "number", 8, {
    name = "@entitymenu.option.zoomobjects",
    description = "@entitymenu.option.zoomobjects.description",
    min = 0,
    max = 40,
    step = 1,
})

addOption("freeLook", "boolean", true, {
    name = "@entitymenu.option.freelook",
    description = "@entitymenu.option.freelook.description",
})

addOption("freeLookSensitivity", "number", 1, {
    name = "@entitymenu.option.freelooksensitivity",
    description = "@entitymenu.option.freelooksensitivity.description",
    min = 0.25,
    max = 3,
    step = 0.05,
    decimals = 2,
})

addOption("freeLookRange", "number", 12, {
    name = "@entitymenu.option.freelookrange",
    description = "@entitymenu.option.freelookrange.description",
    min = 4,
    max = 45,
    step = 1,
})

addOption("freeLookInverted", "boolean", false, {
    name = "@entitymenu.option.freelookinverted",
    description = "@entitymenu.option.freelookinverted.description",
})

addOption("freeLookRecenter", "boolean", false, {
    name = "@entitymenu.option.freelookrecenter",
    description = "@entitymenu.option.freelookrecenter.description",
})

addOption("position", "string", "target", {
    name = "@entitymenu.option.position",
    description = "@entitymenu.option.position.description",
    choices = {
        {value = "target", label = "@entitymenu.placement.target"},
        {value = "crosshair", label = "@entitymenu.placement.crosshair"},
        {value = "right", label = "@entitymenu.placement.right"},
    },
})

addOption("scale", "number", 1, {
    name = "@entitymenu.option.scale",
    description = "@entitymenu.option.scale.description",
    min = 0.75,
    max = 1.5,
    step = 0.05,
    decimals = 2,
    OnChanged = onScaleChanged,
})

addOption("opacity", "number", 1, {
    name = "@entitymenu.option.opacity",
    description = "@entitymenu.option.opacity.description",
    min = 0.25,
    max = 1,
    step = 0.05,
    decimals = 2,
})

addOption("dim", "number", 11, {
    name = "@entitymenu.option.dim",
    description = "@entitymenu.option.dim.description",
    min = 0,
    max = 60,
    step = 1,
})

addOption("animations", "boolean", true, {
    name = "@entitymenu.option.animations",
    description = "@entitymenu.option.animations.description",
})

addOption("descriptions", "boolean", true, {
    name = "@entitymenu.option.descriptions",
    description = "@entitymenu.option.descriptions.description",
})

addOption("sounds", "boolean", false, {
    name = "@entitymenu.option.sounds",
    description = "@entitymenu.option.sounds.description",
})

addOption("cursorSnap", "boolean", false, {
    name = "@entitymenu.option.cursorsnap",
    description = "@entitymenu.option.cursorsnap.description",
})

if ( SERVER ) then
    --- Returns how long a player has asked to hold Use before their menu opens, clamped to the option's own range.
    ---@realm server
    ---@param client Player Acting player.
    ---@return number seconds
    function marauth.entityMenu:GetHoldTime(client)
        return math.Clamp(tonumber(marauth.option:Get(client, "entityMenu.holdTime", 0)) or 0, 0, MAX_HOLD_TIME)
    end
else
    --- Reads one of the local player's interaction menu preferences, falling back to its default and keeping numbers inside their registered range even when the backing ConVar was edited by hand.
    ---@realm client
    ---@param key string Option key below the `entityMenu.` namespace.
    ---@return any value
    function marauth.entityMenu:GetOption(key)
        local optionID = "entityMenu." .. key
        local stored = marauth.option.stored[optionID]
        if ( !stored ) then return nil end

        local value = marauth.option:Get(optionID, stored.default)
        if ( stored.type != "number" ) then return value end

        local data = stored.data

        return math.Clamp(tonumber(value) or stored.default, data.min or -math.huge, data.max or math.huge)
    end

    --- Snapshots every interaction menu preference into one table, read once when a menu opens so painting and camera work never touch ConVars per frame.
    ---@realm client
    ---@return table preferences Values keyed by option key.
    function marauth.entityMenu:GetPreferences()
        local preferences = {}
        for key in pairs(self.optionKeys) do
            preferences[key] = self:GetOption(key)
        end

        return preferences
    end
end
