--- User configuration for the inventory interface's foley, surfaced in the F1 settings tab under "Audio" alongside the sound service's own options. Every sound here is played locally in response to the client's own interface interactions, so all three options are client-only (networked = false). Orders continue on from the sound spot options, which own 10 through 70 in this category.
---@realm client

local CATEGORY       = "@inventory.category.audio"

marauth.option:Add("inventory.transferKey", "number", MOUSE_RIGHT, {
    networked = false,
    category = "@inventory.category.keybinds",
    name = "@inventory.option.transfer_key.name",
    description = "@inventory.option.transfer_key.description",
    bKeybind = true,
    min = BUTTON_CODE_NONE,
    max = BUTTON_CODE_LAST,
})

-- Pouch foley played when the inventory tab is opened and closed.
marauth.option:Add("inventory.pouchSounds", "boolean", true, { networked = false, category = CATEGORY, name = "@inventory.option.pouch_sounds.name" })

-- Grab foley played when an item is picked up and set down by a drag.
marauth.option:Add("inventory.grabSounds", "boolean", true, { networked = false, category = CATEGORY, name = "@inventory.option.grab_sounds.name" })

-- Shared attenuation for both of the above. Capped at 1 so it can only quieten.
marauth.option:Add("inventory.soundVolume", "number", 0.5, { networked = false, min = 0, max = 1, step = 0.05, decimals = 2, category = CATEGORY, name = "@inventory.option.sound_volume.name" })

--- Resolves the shared volume slider, or nil when the sound should be dropped entirely because the slider is at zero or the local player isn't available (panels tear down on disconnect and level change, where the cached client has already gone NULL).
---@realm client
---@return number|nil volume Volume multiplier in (0, 1], or nil when nothing should play.
local function resolveVolume()
    if ( !IsValid(marauth.client) ) then return nil end

    local volume = math.Clamp(tonumber(marauth.option:Get("inventory.soundVolume", 1)) or 1, 0, 1)
    if ( volume <= 0 ) then return nil end

    return volume
end

--- Plays one of the pouch foley sounds, honouring the pouch toggle and the shared volume slider. Callers never have to check either.
---@realm client
---@param sound string Sound path, normally MARAUTH_SOUNDS_INVENTORY_OPEN or MARAUTH_SOUNDS_INVENTORY_CLOSE.
function marauth.inventory:EmitPouchSound(sound)
    if ( !isstring(sound) or sound == "" ) then return end
    if ( !marauth.option:Get("inventory.pouchSounds", true) ) then return end

    local volume = resolveVolume()
    if ( !volume ) then return end

    marauth.client:EmitSound(sound, 75, 100, volume, CHAN_STATIC)
end

--- Plays a random grab foley variant, honouring the drag toggle and the shared volume slider. The variant is picked here so the pickup and release call sites stay symmetrical.
---@realm client
function marauth.inventory:EmitGrabSound()
    if ( !marauth.option:Get("inventory.grabSounds", true) ) then return end

    local volume = resolveVolume()
    if ( !volume ) then return end

    marauth.client:EmitSound(MARAUTH_SOUNDS_INVENTORY_GRAB[math.random(#MARAUTH_SOUNDS_INVENTORY_GRAB)], 75, 100, volume, CHAN_STATIC)
end
