local ADDON = ADDON

--- Chatbox opened (fired by the chat service's chatbox); snapshots the held movement buttons and starts the replay. Auto-bound by the addon loader.
---@realm client
function ADDON:StartChat()
    marauth.autowalk:HandleStartChat()
end

--- Chatbox closed; the replay keeps running until the player steers manually.
---@realm client
function ADDON:FinishChat()
    marauth.autowalk:HandleFinishChat()
end

--- Per-move-command tracking and button injection.
---@realm client
---@param cmd CUserCmd Active move command.
function ADDON:CreateMove(cmd)
    marauth.autowalk:HandleCreateMove(cmd)
end
