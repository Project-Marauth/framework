MARAUTH_ZONE_STAY_INTERVAL = 0.25
MARAUTH_ZONE_HISTORY_SIZE  = 6
MARAUTH_ZONE_SYNC_DEBOUNCE = 0.5

-- ---------------------------------------------------------------------------
-- Zone threat levels (string enums; survive saves and grep cleanly).
-- ---------------------------------------------------------------------------
MARAUTH_ZONE_TYPE_SAFE       = MARAUTH_ZONE_TYPE_SAFE       or "safe"
MARAUTH_ZONE_TYPE_NEUTRAL    = MARAUTH_ZONE_TYPE_NEUTRAL    or "neutral"
MARAUTH_ZONE_TYPE_HOSTILE    = MARAUTH_ZONE_TYPE_HOSTILE    or "hostile"
MARAUTH_ZONE_TYPE_RESTRICTED = MARAUTH_ZONE_TYPE_RESTRICTED or "restricted"

MARAUTH_ZONE_SAFE_WEAPON_WHITELIST = {
    ["weapon_physgun"]   = true,
    ["weapon_physcannon"] = true,
    ["gmod_tool"]        = true,
    ["gmod_camera"]      = true,
    ["marauth_fists"]    = true,
}
