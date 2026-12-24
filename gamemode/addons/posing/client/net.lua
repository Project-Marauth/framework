local POSING = marauth.posing

net.Receive("marauth.posing.preview", function()
    local categoryID = net.ReadString()
    local index = net.ReadUInt(16)

    if ( !isstring(categoryID) or !isnumber(index) ) then return end

    POSING:StartPreview(categoryID, index)
end)

net.Receive("marauth.posing.result", function()
    local bPlaced = net.ReadBool()

    local reason
    if ( net.ReadBool() ) then
        reason = net.ReadString()
    end

    POSING:OnConfirmResult(bPlaced == true, reason)
end)
