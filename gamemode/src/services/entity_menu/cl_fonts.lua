marauth.fonts:Create("marauth.entity_menu.action", "DIN Pro", 9, {size = 24})
marauth.fonts:Create("marauth.entity_menu.hint", "DIN Pro", 7)

--- Registers the action list's own face at the player's chosen menu scale, kept apart from `marauth.entity_menu.action` because other screens draw with that one at its fixed size.
---@realm client
function marauth.entityMenu:CreateFonts()
    local scale = self:GetOption("scale") or 1

    marauth.fonts:Create("marauth.entity_menu.command", "DIN Pro", 9, {size = math.Round(24 * scale)})
end

marauth.entityMenu:CreateFonts()
