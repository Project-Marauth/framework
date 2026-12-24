-- Base font sizes at scale 1, in the `ScreenScaleH` units `marauth.fonts:Create` expects.
local FONT_SIZES = {
    ["marauth.weaponselect.header"] = { "DIN Pro Bold", 5 },
    ["marauth.weaponselect.slot"]   = { "DIN Pro Bold", 7 },
    ["marauth.weaponselect.name"]   = { "DIN Pro Bold", 7 },
    ["marauth.weaponselect.ammo"]   = { "DIN Pro Regular", 6 },
    ["marauth.weaponselect.ghost"]  = { "DIN Pro Bold", 20 }
}

--- Registers the column's fonts at the current `weaponselect.scale`. Re-run from the scale option's change callback so the type scales with the boxes; re-registering a font name replaces the previous definition.
---@realm client
function marauth.weaponselect:RegisterFonts()
    local scale = math.Clamp(tonumber(marauth.option:Get("weaponselect.scale", 1)) or 1, 0.5, 2)

    for name, definition in pairs(FONT_SIZES) do
        marauth.fonts:Create(name, definition[1], definition[2] * scale)
    end
end

marauth.weaponselect:RegisterFonts()
