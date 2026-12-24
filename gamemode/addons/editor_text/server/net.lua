--- Label requests from clients.
---@realm server

net.Receive("marauth.editorText.request", function(len, client)
    marauth.editorText:HandleRequest(client)
end)
