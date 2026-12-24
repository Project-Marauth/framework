---@class marauth.flood
--- Flood guard for messages from clients. It sits in front of `net.Incoming`, so every receiver registered with `net.Receive` is covered without doing anything itself. Two limits apply to each player: a cooldown per message name (`MARAUTH_CONFIG_NET_COOLDOWN`), which a message sent in quick succession by design opts out of with `:Exempt`, and a budget per second across all names (`MARAUTH_CONFIG_NET_BUDGET`), which nothing opts out of. Only `marauth.` messages are counted; other addons keep their own rules.
---@realm server
---@field exempt table<string, boolean> Message names without a cooldown.
---@field budgets table<Player, table> Messages counted in the current second, per player.
---@field cooldowns table<Player, table<string, number>> Time each message name is accepted again, per player.
---@field incoming function The `net.Incoming` that was in place before the guard.
marauth.flood = marauth.flood or {}
marauth.flood.exempt = marauth.flood.exempt or {}
marauth.flood.budgets = marauth.flood.budgets or {}
marauth.flood.cooldowns = marauth.flood.cooldowns or {}
marauth.flood.incoming = marauth.flood.incoming or net.Incoming

local PREFIX = "marauth."

--- Lets a message arrive faster than the cooldown. Meant for input that fires on its own clock, such as held keys, typing state and upload chunks. It still counts against the budget.
---@realm server
---@param name string Network string.
function marauth.flood:Exempt(name)
    self.exempt[name] = true
end

--- Counts one message against a player's budget. The first one over the limit in a second is logged and reported through `OnNetFloodDetected(client, count, name)`.
---@realm server
---@param client Player
---@param name string Network string.
---@return boolean bWithin False when the message must be dropped.
function marauth.flood:ChargeBudget(client, name)
    local limit = tonumber(MARAUTH_CONFIG_NET_BUDGET) or 0
    if ( limit <= 0 ) then return true end

    local now = CurTime()
    local budget = self.budgets[client]

    if ( !budget ) then
        budget = { count = 0, resetAt = now + 1 }
        self.budgets[client] = budget
    elseif ( now >= budget.resetAt ) then
        budget.count = 0
        budget.resetAt = now + 1
    end

    budget.count = budget.count + 1
    if ( budget.count <= limit ) then return true end

    if ( budget.count == limit + 1 ) then
        marauth.util:PrintWarning("[NET] " .. tostring(client) .. " sent more than " .. limit .. " messages in a second (last '" .. name .. "'); dropping until the next second.")
        hook.Run("OnNetFloodDetected", client, budget.count, name)
    end

    return false
end

--- Checks and starts the cooldown of one message name for a player.
---@realm server
---@param client Player
---@param name string Network string.
---@return boolean bReady False when the message must be dropped.
function marauth.flood:ChargeCooldown(client, name)
    local cooldown = tonumber(MARAUTH_CONFIG_NET_COOLDOWN) or 0
    if ( cooldown <= 0 or self.exempt[name] ) then return true end

    local cooldowns = self.cooldowns[client]
    if ( !cooldowns ) then
        cooldowns = {}
        self.cooldowns[client] = cooldowns
    end

    local now = CurTime()
    local readyAt = cooldowns[name] or 0

    if ( readyAt > now ) then
        marauth.util:PrintWarning("[NET] '" .. name .. "' is on cooldown for " .. string.format("%.2f", readyAt - now) .. " seconds, ignoring request from " .. tostring(client))
        return false
    end

    cooldowns[name] = now + cooldown

    return true
end

--- Whether a message may reach its receiver.
---@realm server
---@param client Player
---@param name string Network string.
---@return boolean bAllowed
function marauth.flood:Allow(client, name)
    if ( string.sub(name, 1, #PREFIX) != PREFIX ) then return true end

    return self:ChargeBudget(client, name) and self:ChargeCooldown(client, name)
end

--- Drops a refused message, and otherwise hands it to the dispatcher that was in place before. That one reads the header itself, and a header can only be read once, so its next `net.ReadHeader` call is answered with the value read here.
---@realm server
---@param length number Message length in bits.
---@param client Player Sender.
function net.Incoming(length, client)
    local header = net.ReadHeader()
    local name = util.NetworkIDToString(header)
    if ( !name or !marauth.flood:Allow(client, name) ) then return end

    local readHeader = net.ReadHeader

    net.ReadHeader = function()
        net.ReadHeader = readHeader

        return header
    end

    marauth.flood.incoming(length, client)
end

hook.Add("PlayerDisconnected", "marauth.flood.PlayerDisconnected", function(client)
    marauth.flood.budgets[client] = nil
    marauth.flood.cooldowns[client] = nil
end)
