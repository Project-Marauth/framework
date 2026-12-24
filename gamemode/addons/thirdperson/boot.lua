local ADDON = ADDON

ADDON.name = "Third Person"
ADDON.description = "Polished third-person camera with offsets, smoothing, and orbit free-look."
ADDON.author = "riggs9162"

CreateConVar("marauth_thirdperson_allowed", "1", FCVAR_ARCHIVE + FCVAR_REPLICATED + FCVAR_NOTIFY, "Whether the server permits third-person camera. 0 to hard-disable.")

--- Third-person camera subsystem: holds runtime state and client-side camera options.
---@class marauth.thirdperson
---@field state table Per-frame runtime camera state (positions, angles, lerp targets).
marauth.thirdperson = marauth.thirdperson or {}
marauth.thirdperson.state = marauth.thirdperson.state or {}

-- Cosmetic client prefs - never networked. All surface in the F1 settings tab under "Third Person" (the toggle key under "Keybinds").
local CATEGORY = "@thirdperson.category.thirdperson"

--- Builds the settings-tab option data for one third-person pref, merging the shared category fields with per-option extras.
---@param name string Display label shown in the settings row.
---@param extra? table Additional data fields (e.g. `min`/`max` slider bounds).
---@return table data The option data table.
local function tpOption(name, extra)
    local data = { networked = false, category = CATEGORY, name = name }
    if ( istable(extra) ) then
        for key, value in pairs(extra) do
            data[key] = value
        end
    end

    return data
end

-- Keybind
marauth.option:Add("thirdperson.key", "number", KEY_F4, { networked = false, bKeybind = true, category = "@thirdperson.category.keybinds", name = "@thirdperson.option.key" })

-- Toggle + offsets
marauth.option:Add("thirdperson.enabled", "boolean", false, tpOption("@thirdperson.option.enabled"))
marauth.option:Add("thirdperson.mode", "string", "classic", tpOption("@thirdperson.option.mode", {
    description = "@thirdperson.option.mode.description",
    choices = {
        { value = "orbit", label = "@thirdperson.choice.mode.orbit" },
        { value = "free", label = "@thirdperson.choice.mode.free" },
        { value = "classic", label = "@thirdperson.choice.mode.classic" },
        { value = "head", label = "@thirdperson.choice.mode.head" },
    },
}))

-- Free roam: how the body swings round to the direction of travel.
marauth.option:Add("thirdperson.free.turnSpeed", "number", 360, tpOption("@thirdperson.option.freeturnspeed", {
    description = "@thirdperson.option.freeturnspeed.description",
    min = 90, max = 1080, step = 10,
}))
marauth.option:Add("thirdperson.free.turnSmoothing", "number", 8, tpOption("@thirdperson.option.freeturnsmoothing", {
    description = "@thirdperson.option.freeturnsmoothing.description",
    min = 0, max = 20, step = 1,
}))
marauth.option:Add("thirdperson.free.runThroughTurns", "boolean", true, tpOption("@thirdperson.option.freerunthrough", {
    description = "@thirdperson.option.freerunthrough.description",
}))

marauth.option:Add("thirdperson.x", "number",  30, tpOption("@thirdperson.option.sideoffset", { min = -100, max = 100, step = 1 }))
marauth.option:Add("thirdperson.y", "number",   0, tpOption("@thirdperson.option.heightoffset", { min = -100, max = 100, step = 1 }))
marauth.option:Add("thirdperson.z", "number", -50, tpOption("@thirdperson.option.distance", { min = -100, max = 100, step = 1 }))

-- Behaviour toggles
marauth.option:Add("thirdperson.follow.head",   "boolean", false, tpOption("@thirdperson.option.followhead"))
marauth.option:Add("thirdperson.follow.angles", "boolean", false, tpOption("@thirdperson.option.followangles"))
marauth.option:Add("thirdperson.follow.fov",    "boolean", false, tpOption("@thirdperson.option.followfov"))

-- Lerp speeds (0 = instant)
marauth.option:Add("thirdperson.lerp.pos",   "number", 0, tpOption("@thirdperson.option.smoothpos", { min = 0, max = 20, step = 1 }))
marauth.option:Add("thirdperson.lerp.angle", "number", 0, tpOption("@thirdperson.option.smoothangle", { min = 0, max = 20, step = 1 }))
marauth.option:Add("thirdperson.lerp.fov",   "number", 5, tpOption("@thirdperson.option.smoothfov", { min = 0, max = 20, step = 1 }))

-- Combat extras
marauth.option:Add("thirdperson.snapWhenRaised", "boolean", true, tpOption("@thirdperson.option.snapraised"))
marauth.option:Add("thirdperson.viewPunch",      "boolean", true, tpOption("@thirdperson.option.viewpunch"))
marauth.option:Add("thirdperson.sprintZoom",     "boolean", true, tpOption("@thirdperson.option.sprintzoom"))
marauth.option:Add("thirdperson.crouchSmooth",   "boolean", true, tpOption("@thirdperson.option.crouchsmooth"))
