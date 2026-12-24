local ADDON = ADDON

ADDON.name = "Weapon Selection"
ADDON.description = "Replaces the default HL2 weapon selection with a numbered slot column down the left edge, presented in the framework's cinematic-mono treatment: letterspaced names, hairline rules, a ghost slot numeral, a staggered reveal and a travelling highlight."
ADDON.author = "riggs9162"

---@class marauth.weaponselect
--- Replacement weapon selection HUD. Owns the browse state (which slot and which weapon inside it are highlighted), the per-slot weapon buckets it is drawn from, the animation state, and the resolved settings/metrics the renderer reads. Input is routed in from the addon's `PlayerBindPress` hook rather than the engine's own selection, which is suppressed.
---@field bOpen boolean Whether the column is currently being browsed.
---@field slot number Slot row being browsed, 1-based.
---@field index number Position of the highlighted weapon inside that slot's bucket, 1-based.
---@field lastInput number `CurTime` of the last browse input; drives both the commit timeout and whether a reopen resumes the pending selection.
---@field alpha number Open/close fade in the 0-1 range.
---@field buckets table|nil Weapons grouped per slot row, rebuilt from the player's inventory while the column is open.
---@field settings table Resolved option values for the current frame, refreshed by `RefreshSettings`.
---@field metrics table Resolved layout metrics for the current frame, scaled by the `scale` option.
marauth.weaponselect = marauth.weaponselect or {}

-- Cosmetic client prefs, never networked. All surface in the F1 settings tab under "Weapon Selection".
local CATEGORY = "@weaponselect.category.selection"

--- Builds the settings-tab option data for one weapon-selection pref, merging the shared category fields with per-option extras.
---@realm shared
---@param name string Display label shown in the settings row.
---@param extra? table Additional data fields (e.g. `min`/`max` slider bounds, an `OnChanged` callback).
---@return table data The option data table.
local function wsOption(name, extra)
    local data = { networked = false, category = CATEGORY, name = name }
    if ( istable(extra) ) then
        for key, value in pairs(extra) do
            data[key] = value
        end
    end

    return data
end

--- Re-registers the column's fonts after a scale change so the type tracks the boxes instead of drifting out of proportion with them. Resolved at call time because `client/vgui/fonts.lua` loads after this file.
---@realm client
local function refreshFonts()
    if ( !isfunction(marauth.weaponselect.RegisterFonts) ) then return end

    marauth.weaponselect:RegisterFonts()
end

-- Behaviour
marauth.option:Add("weaponselect.enabled", "boolean", true, wsOption("@weaponselect.option.enabled"))
marauth.option:Add("weaponselect.timeout", "number", 1.5, wsOption("@weaponselect.option.timeout", { min = 0.25, max = 5, step = 0.25, decimals = 2 }))
marauth.option:Add("weaponselect.autoConfirm", "boolean", false, wsOption("@weaponselect.option.autoconfirm"))
marauth.option:Add("weaponselect.wrap", "boolean", true, wsOption("@weaponselect.option.wrap"))
marauth.option:Add("weaponselect.hideEmpty", "boolean", false, wsOption("@weaponselect.option.hideempty"))
marauth.option:Add("weaponselect.sounds", "boolean", true, wsOption("@weaponselect.option.sounds"))

-- Placement
marauth.option:Add("weaponselect.offsetX", "number", 20, wsOption("@weaponselect.option.offsetx", { min = 0, max = 160, step = 1 }))
marauth.option:Add("weaponselect.offsetY", "number", -48, wsOption("@weaponselect.option.offsety", { min = -160, max = 160, step = 1 }))
marauth.option:Add("weaponselect.scale", "number", 1, wsOption("@weaponselect.option.scale", { min = 0.5, max = 2, step = 0.05, decimals = 2, OnChanged = refreshFonts }))
marauth.option:Add("weaponselect.opacity", "number", 1, wsOption("@weaponselect.option.opacity", { min = 0.1, max = 1, step = 0.05, decimals = 2 }))

-- Presentation
marauth.option:Add("weaponselect.letterspacing", "boolean", true, wsOption("@weaponselect.option.letterspacing"))
marauth.option:Add("weaponselect.header", "boolean", true, wsOption("@weaponselect.option.header"))
marauth.option:Add("weaponselect.spine", "boolean", true, wsOption("@weaponselect.option.spine"))
marauth.option:Add("weaponselect.ghost", "boolean", true, wsOption("@weaponselect.option.ghost"))
marauth.option:Add("weaponselect.rail", "boolean", true, wsOption("@weaponselect.option.rail"))
marauth.option:Add("weaponselect.ammo", "boolean", true, wsOption("@weaponselect.option.ammo"))
marauth.option:Add("weaponselect.clipBar", "boolean", true, wsOption("@weaponselect.option.clipbar"))
marauth.option:Add("weaponselect.invert", "boolean", true, wsOption("@weaponselect.option.invert"))

-- Animation
marauth.option:Add("weaponselect.animations", "boolean", true, wsOption("@weaponselect.option.animations"))
marauth.option:Add("weaponselect.animationSpeed", "number", 1, wsOption("@weaponselect.option.animationspeed", { min = 0.25, max = 3, step = 0.05, decimals = 2 }))
marauth.option:Add("weaponselect.reveal", "boolean", true, wsOption("@weaponselect.option.reveal"))
marauth.option:Add("weaponselect.travel", "boolean", true, wsOption("@weaponselect.option.travel"))
marauth.option:Add("weaponselect.slide", "number", 1, wsOption("@weaponselect.option.slide", { min = 0, max = 3, step = 0.05, decimals = 2 }))
