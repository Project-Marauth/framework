local ADDON = ADDON

ADDON.name = "Auto Walk"
ADDON.description = "Keeps the movement keys held when the chatbox opens pressed while typing, and hands control back once the player steers on their own again."
ADDON.author = "riggs9162"

---@class marauth.autowalk
--- Chat auto-walk subsystem: snapshots the movement buttons held the moment the chatbox opens, keeps injecting them into every move command while typing, and releases once the chat is closed and the player presses a direction key themselves. Other systems can veto per frame via the `ShouldAutoWalk` hook and observe transitions via `OnAutoWalkStarted` / `OnAutoWalkStopped`.
---@field state table Running auto-walk state (captured buttons, last real buttons, activity flags); preserved across lua refresh.
marauth.autowalk = marauth.autowalk or {}
marauth.autowalk.state = marauth.autowalk.state or {
    buttons = 0,
    lastButtons = 0,
    bActive = false,
    bChatOpen = false
}

local CATEGORY = "@autowalk.category.gameplay"

marauth.option:Add("autowalk.enabled", "boolean", true, { networked = false, category = CATEGORY, name = "@autowalk.option.enabled" })
marauth.option:Add("autowalk.keep", "boolean", true, { networked = false, category = CATEGORY, name = "@autowalk.option.keep" })
marauth.option:Add("autowalk.modifiers", "boolean", true, { networked = false, category = CATEGORY, name = "@autowalk.option.modifiers" })
marauth.option:Add("autowalk.anykey", "boolean", false, { networked = false, category = CATEGORY, name = "@autowalk.option.anykey" })
