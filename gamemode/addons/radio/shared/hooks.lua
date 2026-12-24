--- Releases the former radio proximity mute on reload so transmissions use the normal voice rules.
ADDON.GetPlayerVoiceRange = nil
hook.Remove("GetPlayerVoiceRange", "marauth_addon_hook_" .. ADDON.uniqueID .. "_GetPlayerVoiceRange")
