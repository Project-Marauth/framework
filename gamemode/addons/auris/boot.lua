local ADDON = ADDON

ADDON.name = "Auris"
ADDON.description = "Voice transcription bridge for Auris (https://github.com/ds-kimi/Auris)."
ADDON.author = "riggs9162"

if ( !SERVER ) then return end

if ( !istable(Auris) or !isfunction(Auris.Subscribe) ) then
    marauth.util:PrintWarning("[AURIS] core not found, skipping addon load. Install gmsv_auris_*.dll and the Auris addon.")
    return false
end
