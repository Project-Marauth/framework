local ADDON = ADDON

ADDON.name = "Action Wheel"
ADDON.description = "Hold a key to open a radial wheel of gestures, emotes and poses; steer with the mouse, scroll through each slice, release to play."
ADDON.author = "riggs9162"

---@class marauth.actionwheel
--- Radial action wheel. Slices hold ordered lists of actions: gestures play as a layer over whatever the body is doing, emotes take over the whole body through `ForceSequence`, and poses hand off to `marauth.posing` placement. Every action is resolved against the player's model, so a slice only shows what that model can actually play.
---@field segments table[] Registered slices in wheel order.
---@field items table<string, table> Registered actions keyed by id.
marauth.actionwheel = marauth.actionwheel or {}
marauth.actionwheel.segments = {}
marauth.actionwheel.items = {}

marauth.option:Add("actionwheel.key", "number", KEY_G, { networked = false, bKeybind = true, category = "@actionwheel.category.keybinds", name = "@actionwheel.option.key" })
marauth.option:Add("actionwheel.sensitivity", "number", 0.35, { networked = false, category = "@actionwheel.category.gameplay", name = "@actionwheel.option.sensitivity", min = 0.05, max = 1.5, decimals = 2, step = 0.05 })

--- Gesture layer the wheel plays on. Kept off the attack, jump, flinch and custom slots the animation service drives.
MARAUTH_ACTIONWHEEL_GESTURE_SLOT = GESTURE_SLOT_VCD

--- Seconds held by a looping emote before it ends on its own.
MARAUTH_ACTIONWHEEL_LOOP_DURATION = 600

--- Shortest gap between two gestures from one player.
MARAUTH_ACTIONWHEEL_GESTURE_COOLDOWN = 0.5
