--- Vocabulary for the in-game logs: the categories every record is filed under, the registry of log types and how each one reads, the filter the panel sends and the server re-checks, and the packing used on the wire. Shared so the panel can label and file records without asking the server, and so a schema can register its own types from one shared file.
---@realm shared

---@class marauth.admin.logs
--- In-game logs: everything the framework records about what happened on this server, kept in the `logs` table and shown live on the F1 Admin tab's Logs page, laid out like the platform's Logs workspace.
---@field types table<string, table> Registered log types keyed by id.
---@field categories table Categories in display order, each `{ id, name, description }`.
---@field categoryByID table<string, table> The same categories keyed by id.
marauth.admin.logs = marauth.admin.logs or {}

local logs = marauth.admin.logs
logs.types = logs.types or {}

--- Privilege that opens the Logs section, and with it every record. It is the section's default privilege, spelled out so the server handlers and the commands can name it.
MARAUTH_PRIV_LOGS_VIEW = MARAUTH_PRIV_PREFIX_SECTION .. "logs"

--- Records in one page of history.
MARAUTH_LOGS_PAGE_SIZE = 50

--- Longest search text, player text or type id a filter keeps.
MARAUTH_LOGS_TEXT_MAX = 100

--- Width of one activity bar, in seconds.
MARAUTH_LOGS_BIN_SECONDS = 1800

--- Activity bars across the overview, which at half an hour each cover the last day.
MARAUTH_LOGS_BIN_COUNT = 48

--- Period choices in hours, matching the platform's period picker.
MARAUTH_LOGS_PERIODS = { 1, 24, 168, 720 }

logs.categories = {
    { id = "moderation",  name = "@admin.shared.logs.category.moderation.name",    description = "@admin.shared.logs.category.moderation.description" },
    { id = "members",     name = "@admin.shared.logs.category.members.name",       description = "@admin.shared.logs.category.members.description" },
    { id = "messages",    name = "@admin.shared.logs.category.messages.name",      description = "@admin.shared.logs.category.messages.description" },
    { id = "characters",  name = "@admin.shared.logs.category.characters.name",    description = "@admin.shared.logs.category.characters.description" },
    { id = "items",       name = "@admin.shared.logs.category.items.name",         description = "@admin.shared.logs.category.items.description" },
    { id = "economy",     name = "@admin.shared.logs.category.economy.name",       description = "@admin.shared.logs.category.economy.description" },
    { id = "combat",      name = "@admin.shared.logs.category.combat.name",        description = "@admin.shared.logs.category.combat.description" },
    { id = "world",       name = "@admin.shared.logs.category.world.name",         description = "@admin.shared.logs.category.world.description" },
    { id = "progression", name = "@admin.shared.logs.category.progression.name",   description = "@admin.shared.logs.category.progression.description" },
    { id = "server",      name = "@admin.shared.logs.category.server.name",        description = "@admin.shared.logs.category.server.description" },
    { id = "staff",       name = "@admin.shared.logs.category.staff.name", description = "@admin.shared.logs.category.staff.description" },
}

logs.categoryByID = {}

for i = 1, #logs.categories do
    logs.categoryByID[logs.categories[i].id] = logs.categories[i]
end

--- Registers a log type, replacing one already registered under the same id so a reload re-registers cleanly. Ids are `snake_case` with no dots, and a record that also exists on the platform uses the platform's id, so it reads the same in game and on the website.
---@realm shared
---@param id string
---@param def table `{ category: string, label: string, summary: fun(payload: table): string }`.
---@return boolean bSuccess
function logs:RegisterType(id, def)
    if ( !isstring(id) or id == "" or string.find(id, ".", 1, true) ) then
        marauth.util:PrintError("marauth.admin.logs:RegisterType - type ids are snake_case with no dots, got \"" .. tostring(id) .. "\"")
        return false
    end

    if ( !istable(def) or !self.categoryByID[def.category] ) then
        marauth.util:PrintError("marauth.admin.logs:RegisterType - \"" .. id .. "\" names no known category")
        return false
    end

    if ( !isfunction(def.summary) ) then
        marauth.util:PrintError("marauth.admin.logs:RegisterType - \"" .. id .. "\" has no summary")
        return false
    end

    def.id = id
    def.label = isstring(def.label) and def.label or self:Humanize(id)
    self.types[id] = def

    return true
end

--- Turns a type id into words, for a record whose type was never registered.
---@realm shared
---@param id string
---@return string label
function logs:Humanize(id)
    local text = string.gsub(tostring(id or ""), "[._]", " ")

    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

--- A registered type, or a stand-in that files an unknown record under Server and reads it from its own fields.
---@realm shared
---@param id string
---@return table def
function logs:GetType(id)
    local def = self.types[id]
    if ( def ) then return def end

    return {
        id = id,
        category = "server",
        label = self:Humanize(id),
        bUnknown = true,
        summary = function(payload)
            return logs:Humanize(id)
        end,
    }
end

--- Every registered type in one category, sorted by label, for the event type picker.
---@realm shared
---@param category string
---@return table types
function logs:GetTypesIn(category)
    local found = {}

    for _, def in pairs(self.types) do
        if ( def.category == category ) then
            found[#found + 1] = def
        end
    end

    table.sort(found, function(a, b)
        return marauth.language:Translate(a.label) < marauth.language:Translate(b.label)
    end)

    return found
end

--- The one-line sentence a record reads as. A summary that errors or says nothing falls back to the type's label and whoever it was aimed at, so a broken summary never hides a record.
---@realm shared
---@param id string
---@param payload table
---@return string summary
function logs:Summarise(id, payload)
    local def = self:GetType(id)
    local bOk, text = pcall(def.summary, istable(payload) and payload or {})

    if ( bOk and isstring(text) ) then
        text = string.Trim(string.gsub(text, "%s+", " "))

        if ( string.find(text, "[%w]") ) then
            return text
        end
    end

    local target = istable(payload) and ( payload.targetName or payload.targetSteamId ) or nil

    return marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, def.label) .. ( target and ( ": " .. tostring(target) ) or "" )
end

--- The person a record is about, by character name when they had one loaded and by Steam name otherwise.
---@realm shared
---@param payload table
---@return string name
function logs:Actor(payload)
    return tostring(payload.charName or payload.name or "A player")
end

--- The second person on a record, by name when one was known.
---@realm shared
---@param payload table
---@return string name
function logs:Target(payload)
    return tostring(payload.targetName or payload.targetSteamId or "someone")
end

--- The item on a record, by name when one was known.
---@realm shared
---@param payload table
---@return string name
function logs:Item(payload)
    return tostring(payload.itemName or payload.itemId or "an item")
end

--- A count of items, leaving a single one unnumbered.
---@realm shared
---@param payload table
---@return string text
function logs:Items(payload)
    local count = tonumber(payload.count) or 1
    if ( count > 1 ) then
        return count .. " x " .. self:Item(payload)
    end

    return self:Item(payload)
end

--- A number of times something happened, in the words a person would use.
---@realm shared
---@param count any
---@return string text
function logs:Times(count)
    if ( tonumber(count) == 1 ) then return "once" end

    return tostring(count) .. " times"
end

--- A count and a noun that agree with each other.
---@realm shared
---@param count any
---@param noun string
---@return string text
function logs:Count(count, noun)
    return tostring(count) .. " " .. noun .. ( tonumber(count) == 1 and "" or "s" )
end

--- A signed change to a number, so a loss never reads like a gain.
---@realm shared
---@param delta any
---@return string text
function logs:Delta(delta)
    if ( ( tonumber(delta) or 0 ) > 0 ) then
        return "+" .. tostring(delta)
    end

    return tostring(delta)
end

--- A staff reason appended to a sentence, or nothing when there is none.
---@realm shared
---@param payload table
---@return string text
function logs:Reason(payload)
    if ( !isstring(payload.reason) or payload.reason == "" ) then return "" end

    return ": " .. payload.reason
end

--- Reads typed player text as an account when it is one in any spelling, so a pasted SteamID matches by id rather than by name.
---@realm shared
---@param text any
---@return string|nil steamID64
function logs:ReadAccount(text)
    if ( !isstring(text) or text == "" ) then return nil end

    if ( isfunction(marauth.util.ParseSteamID) ) then
        return marauth.util:ParseSteamID(string.Trim(text))
    end

    return marauth.util:IsSteamID64(text) and text or nil
end

--- Bounds one piece of filter text.
---@realm shared
---@param text any
---@return string|nil text
local function boundText(text)
    if ( !isstring(text) ) then return nil end

    text = string.Trim(string.gsub(text, "[%z\1-\31\127]", " "))
    if ( text == "" ) then return nil end

    return string.sub(text, 1, MARAUTH_LOGS_TEXT_MAX)
end

--- Whether a period choice is one the picker offers.
---@realm shared
---@param hours any
---@return boolean bKnown
local function isPeriod(hours)
    for i = 1, #MARAUTH_LOGS_PERIODS do
        if ( MARAUTH_LOGS_PERIODS[i] == hours ) then return true end
    end

    return false
end

--- Reduces whatever arrived as a filter to the shape the query and the live feed understand, with every field bounded. The server runs every filter a client sends through this before any of it reaches SQL, and the panel runs its own through it, so both sides agree on what a filter means.
---@realm shared
---@param raw any
---@return table filter `{ q?, player?, person?, type?, categories?, hours?, from?, to? }`.
function logs:NormalizeFilter(raw)
    local filter = {}
    if ( !istable(raw) ) then return filter end

    filter.q = boundText(raw.q)
    filter.player = boundText(raw.player)

    if ( marauth.util:IsSteamID64(raw.person) ) then
        filter.person = raw.person
    end

    if ( isstring(raw.type) and self.types[raw.type] ) then
        filter.type = raw.type
    end

    if ( istable(raw.categories) ) then
        local categories = {}
        local count = 0

        for key, value in pairs(raw.categories) do
            local id = isstring(key) and value == true and key or value
            if ( isstring(id) and self.categoryByID[id] and !categories[id] ) then
                categories[id] = true
                count = count + 1
            end
        end

        if ( count > 0 and count < #self.categories ) then
            filter.categories = categories
        end
    end

    local hours = tonumber(raw.hours)
    if ( hours and isPeriod(hours) ) then
        filter.hours = hours
    end

    local from = tonumber(raw.from)
    local to = tonumber(raw.to)

    if ( from and from > 0 ) then filter.from = math.floor(from) end
    if ( to and to > 0 ) then filter.to = math.floor(to) end

    if ( filter.from and filter.to and filter.from > filter.to ) then
        filter.from, filter.to = filter.to, filter.from
    end

    if ( filter.from or filter.to ) then
        filter.hours = nil
    end

    return filter
end

--- Whether a filter asks a free-text question, which has no index to answer it and so is held to a recent window unless a period is picked.
---@realm shared
---@param filter table A normalized filter.
---@return boolean bText
function logs:IsTextSearch(filter)
    if ( filter.q ) then return true end

    return filter.player != nil and self:ReadAccount(filter.player) == nil
end

--- The time window a filter covers.
---@realm shared
---@param filter table A normalized filter.
---@param now number Unix time on the server.
---@return number|nil from Earliest time, or nil for no lower bound.
---@return number|nil to Latest time, or nil for up to now.
---@return boolean bLimited True when a text search was held to the recent window because no period was picked.
function logs:GetWindow(filter, now)
    if ( filter.from or filter.to ) then
        return filter.from, filter.to, false
    end

    if ( filter.hours ) then
        return now - filter.hours * 3600, nil, false
    end

    if ( self:IsTextSearch(filter) ) then
        return now - MARAUTH_CONFIG_LOGS_SEARCH_DAYS * 86400, nil, true
    end

    return nil, nil, false
end

--- Whether a filter narrows anything at all.
---@realm shared
---@param filter table A normalized filter.
---@return boolean bEmpty
function logs:IsFilterEmpty(filter)
    return next(filter) == nil
end

--- Whether a text appears in a haystack, without pattern characters meaning anything.
---@realm shared
---@param haystack string Already lowercased.
---@param needle string
---@return boolean bFound
local function contains(haystack, needle)
    return string.find(haystack, string.lower(needle), 1, true) != nil
end

--- Whether one record passes a filter. The live feed runs every new record through this for each viewer, and it answers the same question the history query asks in SQL.
---@realm shared
---@param entry table A record as it goes on the wire.
---@param filter table A normalized filter.
---@param now number Unix time on the server.
---@return boolean bMatches
function logs:Matches(entry, filter, now)
    if ( filter.categories and !filter.categories[entry.category] ) then return false end
    if ( filter.type and entry.type != filter.type ) then return false end

    if ( filter.person and entry.actorID != filter.person and entry.targetID != filter.person ) then
        return false
    end

    local from, to = self:GetWindow(filter, now)
    if ( from and entry.time < from ) then return false end
    if ( to and entry.time > to ) then return false end

    local names = string.lower(( entry.actorName or "" ) .. " " .. ( entry.targetName or "" ) .. " " .. ( entry.summary or "" ))

    if ( filter.player ) then
        local account = self:ReadAccount(filter.player)

        if ( account ) then
            if ( entry.actorID != account and entry.targetID != account ) then return false end
        elseif ( !contains(names, filter.player) ) then
            return false
        end
    end

    if ( filter.q ) then
        local haystack = names .. " " .. ( entry.actorID or "" ) .. " " .. ( entry.targetID or "" ) .. " " .. string.lower(entry.type or "")
        if ( !contains(haystack, filter.q) ) then return false end
    end

    return true
end

--- Packs a table for the wire. Records compress well, so a page or a burst of live records always travels compressed and stays far below the size of one network message.
---@realm shared
---@param data table
---@return string packed
function logs:Pack(data)
    return util.Compress(sfs.encode(data)) or ""
end

--- Unpacks what `Pack` produced, or nil for anything that does not decode.
---@realm shared
---@param packed any
---@return table|nil data
function logs:Unpack(packed)
    if ( !isstring(packed) or packed == "" ) then return nil end

    local raw = util.Decompress(packed)
    if ( !isstring(raw) ) then return nil end

    local bOk, data = pcall(sfs.decode, raw)
    if ( !bOk or !istable(data) ) then return nil end

    return data
end
