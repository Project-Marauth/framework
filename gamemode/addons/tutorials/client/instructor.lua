local INSTRUCTOR = marauth.tutorial.instructor

--- Accepts the explicit set of convars referenced by this server's authored lesson scripts.
net.Receive("marauth.tutorial.instructor.convars", function()
    local names = {}
    for i = 1, net.ReadUInt(16) do
        names[i] = net.ReadString()
    end

    local characterID = net.ReadUInt(32)

    if ( !istable(names) or #names > 128 ) then
        return
    end

    INSTRUCTOR.clientConvarNames = names
    INSTRUCTOR.clientConvarCharacter = characterID
    INSTRUCTOR.lastConvarValues = nil
end)

--- Publishes changed presentation convars only for the currently embodied character.
function INSTRUCTOR:SyncClientConVars()
    local client = LocalPlayer()
    local character = IsValid(client) and client:GetCharacter()

    if ( !character or character:GetID() != self.clientConvarCharacter ) then
        return
    end

    local values = {}

    for _, name in ipairs(self.clientConvarNames or {}) do
        local convar = isstring(name) and GetConVar(name)

        if ( convar ) then
            values[name] = convar:GetString():sub(1, 256)
        end
    end

    local encoded = util.TableToJSON(values)

    if ( self.lastConvarValues == encoded ) then
        return
    end

    self.lastConvarValues = encoded

    net.Start("marauth.tutorial.instructor.convars")
        net.WriteTable(values)
        net.WriteUInt(character:GetID(), 32)
    net.SendToServer()
end

timer.Create("marauth.tutorial.instructor.convars", 1, 0, function()
    INSTRUCTOR:SyncClientConVars()
end)
