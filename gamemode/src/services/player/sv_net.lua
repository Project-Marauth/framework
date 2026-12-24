--- Receives the client's reported two-letter country code and stores it as a synced var. Ignores malformed payloads.
---@realm server
---@param client Player The sending player.
---@param code string Two-letter ISO country code.
net.Receive("marauth.player.countryCode", function(len, client)
    local code
    if ( net.ReadBool() ) then
        code = net.ReadString()
    end

    if ( !isstring(code) or !string.match(code, "^%a%a$") ) then return end

    client:SetSyncVar("countryCode", string.lower(code))
end)
