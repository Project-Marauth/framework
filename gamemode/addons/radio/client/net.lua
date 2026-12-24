--- Client-side radio networking. The only inbound message is the server telling us to bring the menu up, which the item's Use verb sends.
---@realm client

net.Receive("marauth.radio.open", function()
    marauth.radio:OpenMenu(false)
end)
