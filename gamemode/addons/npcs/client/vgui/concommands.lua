--- Shows a notification to the local player with an optional notify type.
---@realm client
---@param text string Message text to display.
---@param typeId? number Notify type enum (a `MARAUTH_TYPE_*`); defaults to `MARAUTH_TYPE_NOTICE`.
local function announce(text, typeId)
    marauth.client:Notify(text, typeId or MARAUTH_TYPE_NOTICE)
end

concommand.Add("marauth_npc_reload", function()
    net.Start("marauth.npc.editor.reload")
    net.SendToServer()

    announce(marauth.language:Get("npcs.debug.reload"), MARAUTH_TYPE_TIP)
end)

concommand.Add("marauth_npc_list", function()
    local records = marauth.npc:GetAll() or {}
    announce(marauth.language:Get("npcs.debug.count", #records))

    for i = 1, #records do
        local record = records[i]
        marauth.client:Notify("  " .. record.id .. " [" .. (record.type or "?") .. "]", MARAUTH_TYPE_NOTICE)
    end
end)
