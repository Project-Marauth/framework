local ADDON = ADDON

ADDON.name = "Editor Text"
ADDON.description = "Shows the editor_text labels mappers leave in Mallet and Hammer++ to staff in game."
ADDON.author = "riggs9162"

---@class marauth.editorText
--- Map labels. `editor_text` is an editor-only point entity that stays in the compiled map's entity data. The server registers the class, reads each label as the map spawns it, removes the entity and keeps the label in a list. Staff request that list with a command and see the labels where the mapper put them. The text is also in the BSP every client downloads, so it is never a safe place for a secret.
---@field labels table[] Server: every label on the map. Client: the labels last received, ready to draw.
---@field pending table[]|nil Client: labels of a transfer that has not finished.
---@field bShown boolean|nil Client: whether the labels are drawn.
marauth.editorText = marauth.editorText or {}
marauth.editorText.labels = marauth.editorText.labels or {}

--- Privilege needed to run the command, to receive the labels and to see them drawn.
MARAUTH_PRIV_EDITOR_TEXT = "admin.editorText"

--- Line height in units of a label that sets none.
MARAUTH_EDITOR_TEXT_DEFAULT_SIZE = 10

--- Largest line height accepted, the full width of a map. It also keeps the size inside what a network float can hold.
MARAUTH_EDITOR_TEXT_MAX_SIZE = 32768

--- Longest label text kept, in bytes, so one label can never outgrow a network message.
MARAUTH_EDITOR_TEXT_MAX_LENGTH = 4096

--- Seconds a player waits between two requests for the labels.
MARAUTH_EDITOR_TEXT_REQUEST_COOLDOWN = 2

--- Default distance in units at which labels stop being drawn.
MARAUTH_EDITOR_TEXT_DRAW_DISTANCE = 2048

marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_EDITOR_TEXT, {
    name = "@editortext.privilege.name",
    description = "@editortext.privilege.description",
    category = MARAUTH_PRIV_CATEGORY_GENERAL,
    minAccess = "admin",
})

marauth.option:Add("editorText.drawDistance", "number", MARAUTH_EDITOR_TEXT_DRAW_DISTANCE, {
    networked = false,
    privilege = MARAUTH_PRIV_EDITOR_TEXT,
    category = "@admin.shared.category.observer",
    name = "@editortext.option.distance",
    min = 256,
    max = 16384,
    step = 256,
})
