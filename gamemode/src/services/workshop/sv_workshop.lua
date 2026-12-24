---@class marauth.workshop
--- Server-side workshop gate: resolves the schema's required addons (from its collection and/or manual list) and kicks joiners who are missing the content, after their client opens the collection page.
marauth.workshop = marauth.workshop or {}
marauth.workshop.required = marauth.workshop.required or {}
marauth.workshop.bResolved = marauth.workshop.bResolved or false

-- Keyless Steam Web API endpoint that expands a collection into its child published files.
local COLLECTION_API = "https://api.steampowered.com/ISteamRemoteStorage/GetCollectionDetails/v1/"

--- Logs how many required addons were resolved.
---@realm server
function marauth.workshop:PrintResolved()
    local count = table.Count(self.required)
    if ( count > 0 ) then
        marauth.util:PrintSuccess("Workshop gate active: " .. count .. " required addon(s).")
    else
        marauth.util:PrintWarning("Workshop gate enabled but no required addons resolved; nothing to enforce.")
    end
end

--- Parses the GetCollectionDetails response and merges the collection's child addon ids into the required set.
---@realm server
---@param body string Raw JSON response body.
function marauth.workshop:OnCollectionResolved(body)
    local decoded = isstring(body) and util.JSONToTable(body) or nil
    local details = decoded and decoded.response and decoded.response.collectiondetails or nil
    local children = istable(details) and details[1] and details[1].children or nil

    if ( istable(children) ) then
        for _, child in ipairs(children) do
            local id = self:NormalizeID(child.publishedfileid)
            if ( id ) then
                self.required[id] = true
            end
        end
    else
        marauth.util:PrintWarning("Workshop collection returned no children; using manual addon list only.")
    end

    self.bResolved = true
    self:PrintResolved()
end

--- Rebuilds the required-addon set from the active schema: seeds it with any manually listed addons, then (when a collection is set) fetches the collection's children from Steam and merges them in. The manual list doubles as the fallback when the HTTP request fails or returns nothing.
---@realm server
function marauth.workshop:ResolveCollection()
    local settings = self:GetSettings()

    self.required = {}
    self.bResolved = false

    for _, id in ipairs(settings.addons) do
        self.required[id] = true
    end

    if ( !settings.collection ) then
        self.bResolved = true
        self:PrintResolved()
        return
    end

    http.Post(COLLECTION_API, {
        ["collectioncount"]     = "1",
        ["publishedfileids[0]"] = settings.collection,
    }, function(body)
        marauth.workshop:OnCollectionResolved(body)
    end, function(err)
        marauth.util:PrintWarning("Workshop collection lookup failed (" .. tostring(err) .. "); using manual addon list only.")
        marauth.workshop.bResolved = true
        marauth.workshop:PrintResolved()
    end)
end

--- Returns the required addon ids as a flat array for networking.
---@realm server
---@return string[] list
function marauth.workshop:GetRequiredList()
    local list = {}
    for id in pairs(self.required) do
        list[#list + 1] = id
    end

    return list
end

--- Whether a player is exempt from the gate: bots, the listen-server host, and admins (or above) always skip the check.
---@realm server
---@param client Player
---@return boolean bExempt
function marauth.workshop:IsExempt(client)
    if ( !IsValid(client) ) then return true end
    if ( client:IsBot() ) then return true end
    if ( client:IsListenServerHost() ) then return true end
    if ( client:HasPrivilege(MARAUTH_PRIV_WORKSHOP_EXEMPT) ) then return true end

    return false
end

--- Asks a joining client to verify its installed workshop content against the required set.
---@realm server
---@param client Player
function marauth.workshop:Check(client)
    if ( !IsValid(client) ) then return end
    if ( !self:IsConfigured() ) then return end
    if ( self:IsExempt(client) ) then return end

    if ( !self.bResolved ) then
        timer.Simple(1, function()
            marauth.workshop:Check(client)
        end)

        return
    end

    local required = self:GetRequiredList()
    if ( #required == 0 ) then return end

    local settings = self:GetSettings()

    local data = {
        required    = required,
        collection  = settings.collection,
        bRequireAll = settings.bRequireAll,
    }

    net.Start("marauth.workshop.check")
        net.WriteTable(data)
    net.Send(client)

    if ( settings.timeout > 0 ) then
        timer.Create("marauth.workshop.timeout." .. client:SteamID64(), settings.timeout, 1, function()
            if ( IsValid(client) ) then
                marauth.workshop:Kick(client, settings.message)
            end
        end)
    end
end

--- Kicks a player for missing required content. The client opens the collection page before reporting in, so the kick reason just tells them what to do next.
---@realm server
---@param client Player
---@param message string
function marauth.workshop:Kick(client, message)
    if ( !IsValid(client) ) then return end

    marauth.util:Print(client:Nick() .. " (" .. client:SteamID() .. ") kicked: missing required workshop content.")
    client:Kick(message or marauth.language:Translate(MARAUTH_CONFIG_WORKSHOP_KICK_MESSAGE), "workshop")
end

--- Client report of its content status. A failing client is kicked; a passing one clears the pending timeout.
---@realm server
net.Receive("marauth.workshop.report", function(len, client)
    local data = net.ReadTable()
    if ( !IsValid(client) ) then return end
    if ( !istable(data) ) then return end
    if ( marauth.workshop:IsExempt(client) ) then return end

    timer.Remove("marauth.workshop.timeout." .. client:SteamID64())

    if ( data.bFailed == true ) then
        marauth.workshop:Kick(client, marauth.workshop:GetSettings().message)
    end
end)

--- Resolve the collection once the schema (and thus its collection settings) is loaded.
---@realm server
hook.Add("OnSchemaLoaded", "marauth.workshop.Resolve", function()
    if ( !marauth.workshop:IsConfigured() ) then return end

    marauth.workshop:ResolveCollection()
end)

--- Verify each player a short delay after they join, so their client net receiver is ready.
---@realm server
hook.Add("PlayerInitialSpawn", "marauth.workshop.Check", function(client)
    if ( !marauth.workshop:IsConfigured() ) then return end

    timer.Simple(marauth.workshop:GetSettings().delay, function()
        marauth.workshop:Check(client)
    end)
end)

--- Drop a disconnecting player's pending timeout timer.
---@realm server
hook.Add("PlayerDisconnected", "marauth.workshop.Cleanup", function(client)
    if ( !IsValid(client) ) then return end

    timer.Remove("marauth.workshop.timeout." .. client:SteamID64())
end)
