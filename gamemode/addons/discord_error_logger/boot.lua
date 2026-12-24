local ADDON = ADDON

ADDON.name = "Discord Error Logger"
ADDON.description = "Discord Logger Bridge using Reqwest (https://github.com/williamvenner/gmsv_reqwest)"
ADDON.author = "bloodycop6385"

if ( !SERVER ) then return end

if ( !util.IsBinaryModuleInstalled("reqwest") ) then
    marauth.util:PrintWarning("[Discord Logger] Reqwest module not found, skipping addon load. Install gmsv_reqwest_*.dll.")
    return false
end

