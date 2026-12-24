local EXHAUSTION = marauth.exhaustion

net.Receive("marauth.exhaustion.yawn", function()
    local client = net.ReadPlayer()

    if ( IsValid(client) ) then EXHAUSTION:OnYawn(client) end
end)

net.Receive("marauth.exhaustion.collapse", function()
    EXHAUSTION:Play("collapse")
end)

net.Receive("marauth.exhaustion.recovered", function()
    EXHAUSTION:StopEpisode("collapse")
end)
