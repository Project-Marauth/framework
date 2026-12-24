local ADDON = ADDON

--- Empties the label list before a cleanup respawns the map's entities, so no label is listed twice.
---@realm server
function ADDON:PreCleanupMap()
    marauth.editorText:ClearLabels()
end
