local ADDON = ADDON

--- Addon manifest for the anti-cheat: VPN and proxy detection, signed device cookies, machine fingerprinting, Steam family-share checks and a Steam profile risk score.
---
--- An addon of its own rather than a folder under `admin`, because it is large enough to stand alone, a server may want it without the rest of the admin tooling, and only an addon root gets the standard framework subdirectories - nested under `admin` the names `libraries/`, `core/`, `hooks/`, `networking/` and `interface/` are all in the autoload sweep's reserved set and would have been skipped in silence.
---
--- It links outward rather than nesting: it writes through `marauth.ban`, which is a framework service and always present, and registers a panel into the admin tab when the admin addon happens to be loaded.
---@realm shared
ADDON.name = "Anti-Cheat"
ADDON.description = "Connection screening: proxies and VPNs, alt accounts, ban evasion, and the signed device identity all three are judged against."
ADDON.author = "riggs9162"
