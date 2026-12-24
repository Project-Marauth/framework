--- Label transfers and the command's switch from the server.
---@realm client

net.Receive("marauth.editorText.labels", function()
    marauth.editorText:ReadLabels()
end)

net.Receive("marauth.editorText.toggle", function()
    marauth.editorText:SetShown(!marauth.editorText.bShown)
end)
