--- Attribution for the prior art this addon's methods came from.
---
--- Deferred to `OnSchemaLoaded` rather than registered at include time: directory addons load alphabetically, so `anticheat` runs before `credits` and `marauth.credits` does not exist yet at this point in the boot. That hook fires once `marauth.addon:Include` has finished with every addon.
---@realm shared

--- Registers the credit entry, if the credits addon is installed at all.
---@realm shared
local function registerCredits()
    if ( !istable(marauth.credits) or !isfunction(marauth.credits.Add) ) then return end

    marauth.credits:AddSection("references", "@anticheat.credits.section", 80)

    marauth.credits:Add("references", {
        name = "Nova Defender",
        role = "@anticheat.credits.role",
        url  = "https://github.com/Freilichtbuehne/nova-defender",
    })
end

hook.Add("OnSchemaLoaded", "marauth.anticheat.credits", registerCredits)
