--- Shared namespace, constants, and label-resolution seam for the generic server-driven timed-action primitive. The timer manager lives in sv_interaction.lua and the radial dial in cl_interaction.lua; any system (item use / equip, world entities, future lockpicking / reviving) runs a "hold to progress" action by calling `marauth.interaction:Begin(client, config)`.
---@class marauth.interaction
marauth.interaction = marauth.interaction or {}

-- Movement-cancel radius (units) used when a Begin config omits `movementDistance`. Mirrors the legacy item-use threshold so the existing feel is preserved; smaller than a step (~36u) so a foot-shuffle while bandaging still aborts.
MARAUTH_INTERACTION_DEFAULT_MOVE_DIST = 32

-- Dial colour used when a config / item definition supplies none.
MARAUTH_INTERACTION_DEFAULT_COLOR = Color(150, 150, 150)

--- Resolves a label into the text the dial carries: a phrase reference (`"@key"` or a packed one) passes through for the client to translate when it draws the dial, a literal string passes through as typed, and dotted, space-free identifiers (e.g. "cfg.item.action.deployingCharge") resolve to nil so raw localization keys never reach players.
---@realm shared
---@param label any Raw label from a Begin config, or an item's `actionExtraTable.ActionTimeRemainingText`.
---@return string|nil text Display text or phrase reference, or nil to draw no label.
function marauth.interaction:ResolveLabel(label)
    if ( !isstring(label) or label == "" ) then return nil end
    if ( marauth.language:IsPhrase(label) ) then return label end
    if ( !string.find(label, "%s") and string.find(label, "%a%.%a") ) then return nil end

    return label
end
