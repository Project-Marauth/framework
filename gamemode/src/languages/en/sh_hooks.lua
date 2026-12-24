if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["hooks.use.door.open"] = "Open Door",
    ["hooks.use.door.locked"] = "Open Door (Locked)",
    ["hooks.nameplate.unknown"] = "Unknown",
    ["hooks.marker.framework"] = "FRAMEWORK {1}",
    ["hooks.marker.versions"] = "FRAMEWORK {1}   SCHEMA {2}",
})
