local WHEEL = marauth.actionwheel

--- Plays a wheel gesture the server sent and runs `OnPlayerGesture(client, sequence)` on this client too, so client code can add to it, such as a first-person hand clip for the local player.
net.Receive("marauth.actionwheel.gesture", function()
    local client = net.ReadPlayer()
    local sequence = net.ReadString()

    if ( !IsValid(client) or !isstring(sequence) ) then return end

    WHEEL:ApplyGesture(client, sequence)
    hook.Run("OnPlayerGesture", client, sequence)
end)
