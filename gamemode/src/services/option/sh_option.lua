---@class marauth.option
--- Registry and accessors for configurable options, ConVar-backed where possible with optional networking.
---@field stored table<string, table> Option definitions keyed by option ID.
---@field changed table Changed (non-default) values: client-side keyed by option ID, server-side keyed by SteamID64 then option ID.
marauth.option = marauth.option or {}
marauth.option.stored = marauth.option.stored or {}
marauth.option.changed = marauth.option.changed or {}

--- Translates an option ID into a legal ConVar name. ConVar names disallow periods, dashes, and whitespace - the engine parses `name.foo` as the `name` cvar followed by `.foo` syntax. Folds those characters to `_` and prefixes under a `marauth_option_` namespace.
---@realm shared
---@param optionID string The option identifier passed to :Add.
---@return string The legal ConVar name to back this option.
function marauth.option:GetCVarName(optionID)
    return "marauth_option_" .. string.gsub(optionID, "[%.%-%s]", "_")
end

local CVAR_TYPES = {
    boolean = true,
    number = true,
    string = true
}

local function coerceValue(typeName, raw, fallback)
    if ( typeName == "boolean" ) then
        return tobool(raw)
    elseif ( typeName == "number" ) then
        local num = tonumber(raw)
        if ( num != nil ) then return num end

        return tonumber(fallback) or 0
    end

    if ( raw == nil ) then return tostring(fallback or "") end

    return tostring(raw)
end

--- Registers an option. On the client, ConVar-typed options (boolean/number/string) are backed by a persisted client ConVar with a change callback; non-ConVar types fall back to an in-memory store. On the server only the definition is recorded.
---@realm shared
---@param optionID string The option identifier.
---@param type string Value type: "boolean", "number", "string", or any other table-like type.
---@param default any The default value when unset.
---@param data? table Extra config: `networked` (boolean), `OnChanged(oldValue, newValue)` callback, plus optional metadata the Settings tab (`cl_ui_tab.lua`) reads: `category` (string; every category is a page of the tab, options without one stay hidden, and both the pages and the rows on them sort alphabetically), `privilege` (the option is absent from the tab entirely for anyone who does not hold it; presentation only, since the value is a client ConVar either way, so never rely on it to protect anything), `name` (display label), `description` (a line under the name, shown whole in its tooltip), `choices` (list of values or `{ value, label }` tables, shown as a segmented strip, or as a dropdown when the strip does not fit), `min`/`max`/`decimals`/`step` (slider bounds, readout precision and snap increment; a whole-number step defaults the readout to whole numbers), `bKeybind` (number option shown as a key button).
function marauth.option:Add(optionID, type, default, data)
    if ( !istable(data) ) then data = {} end

    if ( data.networked == nil ) then
        data.networked = MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED
    end

    local stored = {
        type = type,
        default = default,
        data = data
    }
    self.stored[optionID] = stored

    if ( SERVER ) then return end
    if ( !CVAR_TYPES[type] ) then return end

    local cvarName = self:GetCVarName(optionID)
    local defaultStr

    if ( type == "boolean" ) then
        defaultStr = default and "1" or "0"
    else
        defaultStr = tostring(default)
    end

    local cvar = CreateClientConVar(cvarName, defaultStr, true, false)
    stored.cvar = cvar
    stored.cvarName = cvarName

    local seeded = coerceValue(type, cvar:GetString(), default)
    if ( seeded != default ) then
        self.changed[optionID] = seeded
    end

    cvars.AddChangeCallback(cvarName, function(_, oldRaw, newRaw)
        local newValue = coerceValue(type, newRaw, default)
        local oldValue = coerceValue(type, oldRaw, default)

        if ( newValue == default ) then
            self.changed[optionID] = nil
        else
            self.changed[optionID] = newValue
        end

        if ( isfunction(data.OnChanged) ) then
            data.OnChanged(oldValue, newValue)
        end

        if ( data.networked ) then
            net.Start("marauth.option.changed")
                net.WriteString(optionID)
                net.WriteType(newValue)
            net.SendToServer()
        end
    end, "marauth.option." .. cvarName)
end

if ( SERVER ) then
    -- Ceiling on a stored string option, so a client cannot park a payload-sized value in server memory under an option id that only ever holds a short token.
    local MAX_STRING_LENGTH = 256

    --- Coerces one client-supplied option value into the shape the option was registered with, or returns nil when it cannot be. Server-side option values arrive over the wire, and until now whatever the client sent was stored verbatim: a number option could be handed a table, a string option a megabyte of text, and a slider a value far outside its own `min`/`max`. Anything reading those back (`marauth.option:Get`) trusted them, so a crafted value became a wrong-typed argument somewhere well away from the network layer. Returning nil rather than a substitute keeps a crafted value a rejection rather than a silent clamp to something the player never chose - except for the numeric bounds, which are the option's own declared range and so are a clamp by definition.
    ---@realm server
    ---@param stored table The registered option definition.
    ---@param value any The client-supplied value.
    ---@return any|nil value The accepted value, or nil when the value does not fit the option.
    function marauth.option:Coerce(stored, value)
        local data = istable(stored.data) and stored.data or {}

        if ( stored.type == "boolean" ) then
            if ( !isbool(value) ) then return nil end

            return value
        end

        if ( stored.type == "number" ) then
            if ( !isnumber(value) or value != value or value == math.huge or value == -math.huge ) then return nil end

            local min = tonumber(data.min)
            local max = tonumber(data.max)
            if ( min and value < min ) then value = min end
            if ( max and value > max ) then value = max end

            return value
        end

        if ( stored.type == "string" ) then
            if ( !isstring(value) or #value > MAX_STRING_LENGTH ) then return nil end

            return value
        end

        return nil
    end

    --- Stores an option value for a specific client and broadcasts the change back to that client.
    ---@realm server
    ---@param client Player The player whose option is being set.
    ---@param optionID string The option identifier.
    ---@param value any The new value to store.
    function marauth.option:Set(client, optionID, value)
        local stored = self.stored[optionID]
        if ( !stored ) then return end

        local steamID = client:SteamID64()
        self.changed[steamID] = self.changed[steamID] or {}
        self.changed[steamID][optionID] = value

        net.Start("marauth.option.changed")
            net.WriteString(optionID)
            net.WriteType(value)
        net.Send(client)
    end

    --- Forgets every stored option value for one account. Called from `GM:PlayerDisconnected`, because nothing else ever removed a SteamID64 key and the table only grew.
    ---@realm server
    ---@param steamID64 string The departing account's SteamID64.
    function marauth.option:ClearPlayer(steamID64)
        if ( !isstring(steamID64) ) then return end

        self.changed[steamID64] = nil
    end

    --- Reads a client's stored option value, or returns the fallback when no non-default value is known.
    ---@realm server
    ---@param client Player The player whose option is being read.
    ---@param optionID string The option identifier.
    ---@param fallback? any Value returned when the client has no stored value.
    ---@return any value The stored value or the fallback.
    function marauth.option:Get(client, optionID, fallback)
        local steamID = client:SteamID64()
        local clientOptions = self.changed[steamID]
        if ( clientOptions and clientOptions[optionID] != nil ) then
            return clientOptions[optionID]
        end

        return fallback
    end
else
    --- Sets a local option value. ConVar-backed options write the ConVar (whose change-callback is the single source of truth for cache, OnChanged, and networking); other types use the in-memory fallback path.
    ---@realm client
    ---@param optionID string The option identifier.
    ---@param value any The new value to apply.
    function marauth.option:Set(optionID, value)
        local stored = self.stored[optionID]
        if ( !stored ) then return end

        if ( stored.cvar ) then
            if ( stored.type == "boolean" ) then
                stored.cvar:SetBool(value and true or false)
            elseif ( stored.type == "number" ) then
                stored.cvar:SetFloat(tonumber(value) or 0)
            else
                stored.cvar:SetString(tostring(value))
            end

            return
        end

        self.changed[optionID] = value

        if ( stored.data and isfunction(stored.data.OnChanged) ) then
            stored.data.OnChanged(nil, value)
        end

        if ( stored.data and stored.data.networked ) then
            net.Start("marauth.option.changed")
                net.WriteString(optionID)
                net.WriteType(value)
            net.SendToServer()
        end
    end

    --- Reads a local option value, preferring the in-memory cache, then the backing ConVar, then the fallback.
    ---@realm client
    ---@param optionID string The option identifier.
    ---@param fallback? any Value returned when neither cache nor ConVar yield a value.
    ---@return any value The resolved value or the fallback.
    function marauth.option:Get(optionID, fallback)
        local cached = self.changed[optionID]
        if ( cached != nil ) then return cached end

        local stored = self.stored[optionID]
        if ( stored and stored.cvar ) then
            if ( stored.type == "boolean" ) then return stored.cvar:GetBool() end
            if ( stored.type == "number" ) then return stored.cvar:GetFloat() end

            return stored.cvar:GetString()
        end

        return fallback
    end

    -- Replay all networked option values to the server once we've finished joining. ConVars resurrect locally on launch but the server only learns of non-default values via this push. Sent as one message rather than one per option: the outbound queue releases roughly one message per frame, so a player with a customised loadout of settings spent a frame on each of them at the exact moment the client is least responsive.
    hook.Add("InitPostEntity", "marauth.option.replay", function()
        local values = {}
        local count = 0

        for optionID, stored in pairs(marauth.option.stored) do
            if ( !stored.data or !stored.data.networked ) then continue end

            local value = marauth.option:Get(optionID)
            if ( value == nil or value == stored.default ) then continue end

            values[optionID] = value
            count = count + 1
        end

        if ( count < 1 ) then return end

        net.Start("marauth.option.replay")
            net.WriteTable(values)
        net.SendToServer()
    end)
end

-- Net handlers for `option.changed` live in `src/services/option/sh_net.lua`.
