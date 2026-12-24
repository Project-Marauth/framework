local ADDON = ADDON

ADDON.name = "Build Mode"
ADDON.description = "Live map layouts, creative groups, prefabs and event layers."
ADDON.author = "riggs9162"

ADDON.OnPhysgunFreeze = nil
ADDON.ShutDown = nil

---@class marauth.builder
--- Owns the authored map layout independently of transient gameplay entities.
marauth.builder = marauth.builder or {}
marauth.builder.editor = marauth.builder.editor or {}

MARAUTH_BUILDER_VERSION = 2
MARAUTH_BUILDER_SESSION_KEY = "build_layout"
MARAUTH_BUILDER_SYNC_PAGE = 24
MARAUTH_BUILDER_SELECTION_LIMIT = 128
MARAUTH_BUILDER_UNDO_LIMIT = 64
