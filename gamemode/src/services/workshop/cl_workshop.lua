---@class marauth.workshop
--- Client-side workshop gate: verifies the player's mounted workshop content against the server's required set, and on failure opens the collection page before reporting back so the server can kick.
marauth.workshop = marauth.workshop or {}

--- Builds a lookup of the workshop ids this client currently has mounted.
---@realm client
---@return table<string, boolean> mounted
function marauth.workshop:GetMountedSet()
    local mounted = {}

    for _, addon in ipairs(engine.GetAddons()) do
        if ( addon.mounted and isstring(addon.wsid) ) then
            mounted[addon.wsid] = true
        end
    end

    return mounted
end

--- Evaluates the required list against mounted content.
---@realm client
---@param required string[] Required addon ids from the server.
---@param bRequireAll boolean When true every id must be mounted; otherwise at least one must be.
---@return boolean bFailed Whether the player fails the gate.
---@return string[] missing Required ids the player does not have mounted.
function marauth.workshop:Evaluate(required, bRequireAll)
    local mounted = self:GetMountedSet()
    local missing = {}
    local present = 0

    for _, id in ipairs(required) do
        if ( mounted[id] ) then
            present = present + 1
        else
            missing[#missing + 1] = id
        end
    end

    local bFailed

    if ( bRequireAll ) then
        bFailed = #missing > 0
    else
        bFailed = present == 0
    end

    return bFailed, missing
end

--- Opens the workshop collection (or, lacking one, the first missing addon) so the player can subscribe.
---@realm client
---@param collection string? Collection id.
---@param fallbackID string? A required addon id to open when no collection is set.
function marauth.workshop:OpenPage(collection, fallbackID)
    local id = collection or fallbackID
    if ( !isstring(id) ) then return end

    gui.OpenURL(string.format(MARAUTH_WORKSHOP_URL, id))
end

--- Server handshake: check our content, open the collection page on failure, then report the verdict so the server can act.
---@realm client
net.Receive("marauth.workshop.check", function()
    local data = net.ReadTable()
    if ( !istable(data) ) then return end

    local required = istable(data.required) and data.required or {}
    local bFailed, missing = marauth.workshop:Evaluate(required, data.bRequireAll == true)

    if ( bFailed ) then
        marauth.workshop:OpenPage(data.collection, missing[1])
        marauth.util:PrintWarning("Missing required server content; opening the workshop collection.")
    end

    local dataValue = {
        bFailed = bFailed,
    }

    net.Start("marauth.workshop.report")
        net.WriteTable(dataValue)
    net.SendToServer()
end)
