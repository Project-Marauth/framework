local ADDON = ADDON

ADDON.name = "View Motion"
ADDON.description = "What the body and the weapon do to the camera. A stride with weight on each foot, breath that can be held and spent, the lean of an acceleration, the drop of a landing, a camera driven by the viewmodel's own animation through its muzzle, and a weapon that tucks when a wall closes on it, composed additively into six scalars and clamped as a set."
ADDON.author = "riggs9162"

---@class marauth.view
--- First-person camera and viewmodel motion. Every layer adds into one six-scalar camera frame and one six-scalar weapon frame once per frame in `Think`; the camera frame is applied in `CalcView`, the weapon frame through the animation service's `MarauthAdjustViewModelView` extension point. Run `marauth_view` in the console for a live readout of every channel.
---@field camera table The composed camera frame: `forward`, `right`, `up` in units, `pitch`, `yaw`, `roll` in degrees.
---@field weapon table The composed viewmodel frame, in the weapon's own axes.
---@field style MarauthViewStyle How the viewer's body differs from a person's, empty for people. See `marauth.view:UpdateStyle`.
---@field springs table<string, table> Every impulse spring by name, each `{ value, velocity }`.
marauth.view = marauth.view or {}
