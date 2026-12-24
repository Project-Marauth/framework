--- Accepts only a bounded list of channel labels addressed to the receiving operator.
net.Receive("marauth.radio.incoming", function()
    local labels = {}
    for i = 1, net.ReadUInt(16) do
        labels[i] = net.ReadString()
    end

    if ( !istable(labels) or #labels > 8 ) then return end

    local incoming = {}
    for _, label in ipairs(labels) do
        if ( !isstring(label) or #label > 64 ) then return end

        incoming[#incoming + 1] = label
    end

    marauth.radio.incoming = incoming
end)
