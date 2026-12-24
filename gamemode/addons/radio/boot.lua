local ADDON = ADDON

ADDON.name = "Radio"
ADDON.description = "Handheld radios: faction- and class-gated frequency presets, push-to-talk voice, and /radio text traffic."
ADDON.author = "riggs9162"

---@class marauth.radio
--- Handheld radio subsystem. A radio is any equipped item flagged `ITEM.bIsRadio`; while it is switched on and tuned to a frequency the holder can hold the transmit key to put their voice out to everyone else tuned to it, or type `/radio`. Frequencies come from the channel registry, where each preset may be gated to a set of factions and classes, and schemas register their own presets through `marauth.radio:AddChannel`.
---@field channels table<string, table> Registered channels keyed by id.
---@field order table Channel ids in registration order, so menus list presets the way schemas declared them.
marauth.radio = marauth.radio or {}
marauth.radio.channels = marauth.radio.channels or {}
marauth.radio.order = marauth.radio.order or {}

-- Tunable band, in MHz. Manual tuning is clamped into it and quantised to the step; anything outside is rejected outright.
MARAUTH_RADIO_FREQUENCY_MIN = 100
MARAUTH_RADIO_FREQUENCY_MAX = 199.9
MARAUTH_RADIO_FREQUENCY_STEP = 0.1

-- Frequency value meaning "not tuned to anything". Radios start here and nothing transmits or receives on it.
MARAUTH_RADIO_FREQUENCY_NONE = 0

-- Persisted character keys, written with `SetStoredSyncVar` so they survive a relog. The stored-var update itself is addressed to the owner, though note that `CHARACTER:Sync` broadcasts the whole `data` table alongside it, so these are not secret from other clients today.
MARAUTH_RADIO_KEY_ENABLED = "radio.enabled"
MARAUTH_RADIO_KEY_FREQUENCY = "radio.frequency"

-- Broadcast SyncVar naming the player as currently keyed up, which every client needs in order to swap their speaker icon to the radio set.
MARAUTH_RADIO_KEY_TRANSMITTING = "marauth.radio.transmitting"

-- Owner string this addon claims voice bridges under, so releasing a radio net can't tear down a phone call between the same pair.
MARAUTH_RADIO_BRIDGE_OWNER = "marauth.radio"

-- Cosmetic client prefs, never networked. All surface in the F1 settings tab under "Radio", except the two keys which belong with the rest of the binds.
local CATEGORY = "@radio.category.radio"

--- Builds the settings-tab option data for one radio pref, merging the shared category fields with per-option extras.
---@realm shared
---@param name string Display label shown in the settings row.
---@param extra? table Additional data fields (e.g. `min`/`max` slider bounds).
---@return table data The option data table.
local function radioOption(name, extra)
    local data = { networked = false, category = CATEGORY, name = name }
    if ( istable(extra) ) then
        for key, value in pairs(extra) do
            data[key] = value
        end
    end

    return data
end

-- Keybinds. Hold `radio.key` to click the persistent badge, hold `radio.talk` to key up. C also opens the context menu for everyone, so the badge lifts itself above that menu while it is open.
marauth.option:Add("radio.key", "number", KEY_C, { networked = false, bKeybind = true, category = "@radio.category.keybinds", name = "@radio.option.key" })
marauth.option:Add("radio.talk", "number", KEY_B, { networked = false, bKeybind = true, category = "@radio.category.keybinds", name = "@radio.option.talk" })

-- Behaviour
marauth.option:Add("radio.enabled", "boolean", true, radioOption("@radio.option.enabled"))
marauth.option:Add("radio.sounds", "boolean", true, radioOption("@radio.option.sounds"))

-- Placement
marauth.option:Add("radio.offsetX", "number", 12, radioOption("@radio.option.offsetx", { min = 0, max = 160, step = 1 }))
marauth.option:Add("radio.offsetY", "number", 12, radioOption("@radio.option.offsety", { min = 0, max = 160, step = 1 }))
marauth.option:Add("radio.scale", "number", 1, radioOption("@radio.option.scale", { min = 0.5, max = 2, step = 0.05, decimals = 2 }))
marauth.option:Add("radio.opacity", "number", 1, radioOption("@radio.option.opacity", { min = 0.1, max = 1, step = 0.05, decimals = 2 }))

-- Presentation
marauth.option:Add("radio.letterspacing", "boolean", true, radioOption("@radio.option.letterspacing"))
marauth.option:Add("radio.header", "boolean", true, radioOption("@radio.option.header"))
marauth.option:Add("radio.readout", "boolean", true, radioOption("@radio.option.readout"))
marauth.option:Add("radio.ghost", "boolean", true, radioOption("@radio.option.ghost"))
marauth.option:Add("radio.rules", "boolean", true, radioOption("@radio.option.rules"))
marauth.option:Add("radio.invert", "boolean", true, radioOption("@radio.option.invert"))
marauth.option:Add("radio.frequencies", "boolean", true, radioOption("@radio.option.frequencies"))

-- Animation
marauth.option:Add("radio.animations", "boolean", true, radioOption("@radio.option.animations"))
marauth.option:Add("radio.animationSpeed", "number", 1, radioOption("@radio.option.animationspeed", { min = 0.25, max = 3, step = 0.05, decimals = 2 }))
marauth.option:Add("radio.reveal", "boolean", true, radioOption("@radio.option.reveal"))
marauth.option:Add("radio.travel", "boolean", true, radioOption("@radio.option.travel"))
marauth.option:Add("radio.slide", "number", 1, radioOption("@radio.option.slide", { min = 0, max = 3, step = 0.05, decimals = 2 }))
