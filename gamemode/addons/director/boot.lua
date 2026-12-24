local ADDON = ADDON

ADDON.name = "Director"
ADDON.description = "Cutscene authoring and playback. Per-player or broadcast cinematics with a track-based timeline editor."
ADDON.author = "riggs9162"

---@class marauth.director
--- Cutscene authoring and playback library. Drives per-player or broadcast cinematics from a track-based timeline editor.
marauth.director = marauth.director or {}

--- Addon load callback. Loads all saved director cutscenes on the server.
---@realm shared
function ADDON:OnLoaded()
    if ( SERVER ) then
        marauth.director:LoadAll()
    end
end
