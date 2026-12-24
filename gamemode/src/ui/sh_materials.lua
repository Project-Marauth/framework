--- Shared `MARAUTH_MATERIAL_*` global `IMaterial` constants used by the UI.
---
--- Only art drawn on or near the first frame is created up front. Art that appears once a particular panel opens is referenced by path and resolved through `marauth.ui:GetMaterial`, so clients do not decode and upload textures at boot for panels they may never open.
---
--- Full-screen backdrops live in `marauth.ui.backdrops` and load without mipmaps (`SCREEN_FLAGS`). A 3840x2160 PNG is padded to a 4096x4096 texture, and building its mip chain costs about a second per image, yet these are only drawn at or near screen size where mips are never sampled.
---@realm shared

marauth.ui = marauth.ui or {}

---@type table<string, IMaterial> Memo behind `marauth.ui:GetMaterial`, keyed by material path.
marauth.ui.materialCache = marauth.ui.materialCache or {}

-- Material flags for art drawn across the whole screen. See the note at the top of the file for why mipmaps are off.
local SCREEN_FLAGS = "smooth"

-- Material flags `GetMaterial` uses when the caller names none.
local DEFAULT_FLAGS = "smooth mips"

-- Full-screen backdrops by name, for `marauth.ui.backdrops`. Each is up to 3840x2160 and becomes a 64 MB texture once padded to 4096x4096, and none is drawn on the first frame, so they are created when a panel first draws them rather than at boot.
local BACKDROP_PATHS = {
    background = "marauth/ui/background.png",
    backgroundDetailed = "marauth/ui/background_detailed.png",
    cinematic = "marauth/ui/vignette_cinematic2.png",
}

--- Resolves a material path to an `IMaterial`, creating it on first use and memoizing it thereafter. Pass-through for a value that is already an `IMaterial`, so a caller can accept either form. Use this for any art behind a panel rather than adding another eager global.
---@realm shared
---@param material string|IMaterial Material path (e.g. `"marauth/icons/groups/shield.png"`) or an already-resolved material.
---@param flags? string PNG flags for `Material`; defaults to `"smooth mips"`. The same path with other flags is a separate material.
---@return IMaterial|nil material The resolved material, or nil when the argument is neither a path nor a material.
function marauth.ui:GetMaterial(material, flags)
    if ( type(material) == "IMaterial" ) then return material end
    if ( !isstring(material) or material == "" ) then return nil end

    flags = isstring(flags) and flags or DEFAULT_FLAGS

    local key = flags == DEFAULT_FLAGS and material or material .. "|" .. flags
    local cached = self.materialCache[key]
    if ( cached ) then return cached end

    cached = Material(material, flags)
    self.materialCache[key] = cached

    return cached
end

--- Builds a table of materials that are only created when first read, for a family of art such as a card deck or a glyph set, so a client decodes and uploads only what it actually draws. `resolve(key)` returns the material path for a key, or nil for a key that names no art, which then reads as nil.
---@realm shared
---@param resolve fun(key: any): string|nil Maps a key to its material path.
---@param flags? string PNG flags for `Material`, as `GetMaterial` takes them.
---@return table<any, IMaterial> materials
function marauth.ui:LazyMaterials(resolve, flags)
    return setmetatable({}, {
        __index = function(materials, key)
            local path = resolve(key)
            if ( !isstring(path) ) then return nil end

            local material = marauth.ui:GetMaterial(path, flags)
            rawset(materials, key, material)

            return material
        end,
    })
end

---@type table<string, IMaterial> Full-screen backdrops by name (`background`, `backgroundDetailed`, `cinematic`), each created the first time it is read.
marauth.ui.backdrops = marauth.ui:LazyMaterials(function(name)
    return BACKDROP_PATHS[name]
end, SCREEN_FLAGS)

MARAUTH_MATERIAL_LOGO = Material("marauth/ui/logo.png", "smooth mips")

-- The same logo loaded without mipmaps, for the small stage marker where the mip chain blurs it at its drawn size.
MARAUTH_MATERIAL_LOGO_FLAT = Material("marauth/ui/logo.png", "smooth")

-- The title is drawn only at large sizes, where the mip chain is never sampled, and building it for a 2167x726 image padded to 4096x1024 costs a quarter of a second on every join.
MARAUTH_MATERIAL_TITLE = Material("marauth/ui/title.png", "smooth")

MARAUTH_MATERIAL_VIGNETTE = Material("marauth/ui/vignette.png", "smooth mips")

MARAUTH_MATERIAL_GRADIENT_LEFT = Material("marauth/ui/gradient_left.png", "smooth mips")
MARAUTH_MATERIAL_GRADIENT_UP = Material("marauth/ui/gradient_up.png", "smooth mips")
MARAUTH_MATERIAL_GRADIENT_RIGHT = Material("marauth/ui/gradient_right.png", "smooth mips")
MARAUTH_MATERIAL_GRADIENT_DOWN = Material("marauth/ui/gradient_down.png", "smooth mips")
MARAUTH_MATERIAL_GRADIENT_RADIAL = Material("marauth/ui/gradient_radial.png", "smooth mips")
MARAUTH_MATERIAL_GRADIENT_HORIZONTAL = Material("marauth/ui/gradient_horizontal.png", "smooth mips")
MARAUTH_MATERIAL_GRADIENT_VERTICAL = Material("marauth/ui/gradient_vertical.png", "smooth mips")

-- Interface icons are material paths, not materials. Each is drawn only once a menu, a nameplate or a panel shows it, so it is created then through `marauth.ui:GetMaterial`, and a client that never opens the admin panel never decodes its icons.
MARAUTH_MATERIAL_ICON_BACKPACK = "marauth/icons/backpack.png"
MARAUTH_MATERIAL_ICON_BAR_CHART = "marauth/icons/bar-chart.png"
MARAUTH_MATERIAL_ICON_BOOT = "marauth/icons/boot.png"
MARAUTH_MATERIAL_ICON_BOX = "marauth/icons/box.png"
MARAUTH_MATERIAL_ICON_BRIEFCASE = "marauth/icons/briefcase.png"
MARAUTH_MATERIAL_ICON_BUCKET = "marauth/icons/bucket.png"
MARAUTH_MATERIAL_ICON_COMPASS = "marauth/icons/compass.png"
MARAUTH_MATERIAL_ICON_DISCORD = "marauth/icons/discord.png"
MARAUTH_MATERIAL_ICON_GRADUATE_HAT = "marauth/icons/graduate-hat.png"
MARAUTH_MATERIAL_ICON_KEY = "marauth/icons/key.png"
MARAUTH_MATERIAL_ICON_KNIFE = "marauth/icons/knife.png"
MARAUTH_MATERIAL_ICON_MICROSCOPE = "marauth/icons/microscope.png"
MARAUTH_MATERIAL_ICON_POLICE_HELMET = "marauth/icons/police-helmet.png"
MARAUTH_MATERIAL_ICON_SAFETY_GLOVES = "marauth/icons/safety-gloves.png"
MARAUTH_MATERIAL_ICON_SCHOOL_LOCKER = "marauth/icons/school-locker.png"
MARAUTH_MATERIAL_ICON_SETTINGS = "marauth/icons/settings.png"
MARAUTH_MATERIAL_ICON_SHIELD = "marauth/icons/shield.png"
MARAUTH_MATERIAL_ICON_SUNGLASSES = "marauth/icons/sunglasses.png"
MARAUTH_MATERIAL_ICON_WALKIE_TALKIE = "marauth/icons/walkie-talkie.png"

