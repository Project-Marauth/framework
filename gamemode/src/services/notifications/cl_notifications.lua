--- Receives a notification from the server and queues it on the local popup stack.
---@realm client
---@param text string Body text shown next to the type title.
---@param typeId number Registered type id.
---@param duration number Seconds the popup stays visible.
net.Receive("marauth.notifications.add", function()
    local text = net.ReadString()
    local typeId = net.ReadDouble()
    local duration = net.ReadFloat()

    marauth.notifications:Add(text, duration, typeId)
end)
