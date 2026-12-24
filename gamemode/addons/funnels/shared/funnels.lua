--- The funnel and milestone registries, shared so the report can name what the server measured. Milestone ids are colon-separated parts, `kind:detail`, such as `item:crowbar`, `skill:crafting:70` or `account:played:5`; a schema's own milestones may use any id of the same shape, ideally under its own prefix (`omerta:vault`).
---@realm shared

local funnels = marauth.funnels

MARAUTH_FUNNELS_SUBJECT_CHARACTER = "character"
MARAUTH_FUNNELS_SUBJECT_ACCOUNT = "account"

-- Longest milestone id the tables hold.
MARAUTH_FUNNELS_ID_LIMIT = 128

-- Longest balance version the tables hold.
MARAUTH_FUNNELS_VERSION_LIMIT = 32

local SUBJECTS = {
    [MARAUTH_FUNNELS_SUBJECT_CHARACTER] = true,
    [MARAUTH_FUNNELS_SUBJECT_ACCOUNT] = true,
}

--- Whether the schema has turned funnels on.
---@realm shared
---@return boolean
function funnels:IsEnabled()
    return MARAUTH_CONFIG_FUNNELS_ENABLED == true
end

--- The balance version new records are stamped with.
---@realm shared
---@return string version
function funnels:GetVersion()
    local version = tostring(MARAUTH_CONFIG_FUNNELS_VERSION or "1")
    if ( version == "" ) then version = "1" end

    return string.sub(version, 1, MARAUTH_FUNNELS_VERSION_LIMIT)
end

--- Whether a balance version holds made-up numbers. Versions whose names start with `demo` are for showing the report off; the report says so wherever they are counted, and nothing real should ever be recorded under one.
---@realm shared
---@param version any
---@return boolean
function funnels:IsSimulatedVersion(version)
    return isstring(version) and string.sub(string.lower(version), 1, 4) == "demo"
end

--- Whether a subject name is one the addon tracks.
---@realm shared
---@param subject any
---@return boolean
function funnels:IsSubject(subject)
    return SUBJECTS[subject] == true
end

--- Whether a value can be stored as a milestone id: letters, digits and `_ - . : /`, no longer than `MARAUTH_FUNNELS_ID_LIMIT`.
---@realm shared
---@param id any
---@return boolean
function funnels:IsValidID(id)
    if ( !isstring(id) or id == "" or #id > MARAUTH_FUNNELS_ID_LIMIT ) then return false end

    return string.match(id, "^[%w_%-%.:/]+$") != nil
end

--- Joins parts into a milestone id, so callers never hand-build the separator.
---@realm shared
---@param ... any Parts, turned to text.
---@return string id
function funnels:BuildID(...)
    local parts = {...}

    for i = 1, select("#", ...) do
        parts[i] = tostring(parts[i])
    end

    return table.concat(parts, ":")
end

--- Reads a filter sent by a client into the shape the queries use, dropping anything malformed.
---@realm shared
---@param raw any
---@return table filter `{ version?, faction?, bStaff, bEarlier }`
function funnels:NormalizeFilter(raw)
    raw = istable(raw) and raw or {}

    local filter = {
        bStaff = raw.bStaff == true,
        bEarlier = raw.bEarlier == true,
    }

    if ( isstring(raw.version) and raw.version != "" and #raw.version <= MARAUTH_FUNNELS_VERSION_LIMIT ) then
        filter.version = raw.version
    end

    if ( isstring(raw.faction) and raw.faction != "" and #raw.faction <= 64 ) then
        filter.faction = raw.faction
    end

    return filter
end

--- A stable key for a filter, for the cache and for matching a detail to the report it belongs to.
---@realm shared
---@param filter table A normalized filter.
---@return string key
function funnels:GetFilterKey(filter)
    return table.concat({ filter.version or "", filter.faction or "", filter.bStaff and "1" or "0", filter.bEarlier and "1" or "0" }, "|")
end

--- Gives a milestone a name and a category for the report. Optional: anything reached without being registered is still recorded and listed, under its id. Registering the same id again replaces it.
---@realm shared
---@param id string Milestone id.
---@param def? table `{ name?, description?, category?, subject? }`; `name` and `description` may be phrase references, `category` is one of the report's chips (`items`, `skills`, `roles`, `economy`, `playtime`, `account`, `custom`) and defaults to `custom`, `subject` defaults to character.
---@return boolean bSuccess
function funnels:RegisterMilestone(id, def)
    if ( !self:IsValidID(id) ) then
        marauth.util:PrintError("marauth.funnels:RegisterMilestone - \"" .. tostring(id) .. "\" is not a valid milestone id")
        return false
    end

    def = istable(def) and def or {}

    self.milestones[id] = {
        id = id,
        name = isstring(def.name) and def.name or id,
        description = isstring(def.description) and def.description or "",
        category = isstring(def.category) and def.category or "custom",
        subject = self:IsSubject(def.subject) and def.subject or MARAUTH_FUNNELS_SUBJECT_CHARACTER,
    }

    return true
end

--- Looks up a registered milestone label.
---@realm shared
---@param id string
---@return table|nil milestone
function funnels:GetMilestone(id)
    return isstring(id) and self.milestones[id] or nil
end

--- Normalizes one funnel step: a bare milestone id, or `{ milestone, name?, target? }` where `target` is the play time, in hours, the schema means the step to take.
---@realm shared
---@param step any
---@return table|nil step
local function normalizeStep(step)
    if ( isstring(step) ) then
        step = { milestone = step }
    end

    if ( !istable(step) ) then return nil end

    local milestone = step.milestone or step[1]
    if ( !funnels:IsValidID(milestone) ) then return nil end

    local target = tonumber(step.target)

    return {
        milestone = milestone,
        name = isstring(step.name) and step.name or nil,
        target = ( target and target > 0 ) and target or nil,
    }
end

--- Registers a funnel: an ordered list of milestones the report follows a cohort through. Each step counts the characters (or accounts) that reached it and every step before it, in any order. Register in a shared file so the report can name it. Registering the same id again replaces it.
---@realm shared
---@param id string Funnel id.
---@param def table `{ name, description?, subject?, steps, order? }`. `steps` is an array of milestone ids or `{ milestone, name?, target? }` tables; `subject` is `"character"` (default) or `"account"`.
---@return boolean bSuccess
function funnels:RegisterFunnel(id, def)
    if ( !self:IsValidID(id) ) then
        marauth.util:PrintError("marauth.funnels:RegisterFunnel - \"" .. tostring(id) .. "\" is not a valid funnel id")
        return false
    end

    if ( !istable(def) or !istable(def.steps) ) then
        marauth.util:PrintError("marauth.funnels:RegisterFunnel - funnel \"" .. id .. "\" declares no steps")
        return false
    end

    local steps = {}

    for i = 1, #def.steps do
        local step = normalizeStep(def.steps[i])

        if ( !step ) then
            marauth.util:PrintError("marauth.funnels:RegisterFunnel - step " .. i .. " of funnel \"" .. id .. "\" is not a valid milestone")
            continue
        end

        steps[#steps + 1] = step
    end

    if ( #steps == 0 ) then return false end

    self.funnels[id] = {
        id = id,
        name = isstring(def.name) and def.name or id,
        description = isstring(def.description) and def.description or "",
        subject = self:IsSubject(def.subject) and def.subject or MARAUTH_FUNNELS_SUBJECT_CHARACTER,
        steps = steps,
        order = tonumber(def.order) or 100,
        bDefault = def.bDefault == true,
    }

    return true
end

--- Removes a registered funnel, for a schema that wants to drop one of the framework's own.
---@realm shared
---@param id string
function funnels:RemoveFunnel(id)
    if ( isstring(id) ) then
        self.funnels[id] = nil
    end
end

--- Looks up a registered funnel.
---@realm shared
---@param id string
---@return table|nil funnel
function funnels:GetFunnel(id)
    return isstring(id) and self.funnels[id] or nil
end

--- Every registered funnel, sorted by `order`, then id.
---@realm shared
---@return table funnels
function funnels:GetFunnels()
    local list = {}

    for _, def in pairs(self.funnels) do
        list[#list + 1] = def
    end

    table.sort(list, function(a, b)
        if ( a.order != b.order ) then return a.order < b.order end

        return a.id < b.id
    end)

    return list
end

--- Every milestone id the registered funnels follow, by subject, so the report reads only the rows it needs.
---@realm shared
---@return table ids `{ character = { [id] = true }, account = { [id] = true } }`
function funnels:GetFunnelMilestones()
    local ids = {
        [MARAUTH_FUNNELS_SUBJECT_CHARACTER] = {},
        [MARAUTH_FUNNELS_SUBJECT_ACCOUNT] = {},
    }

    for _, def in pairs(self.funnels) do
        for i = 1, #def.steps do
            ids[def.subject][def.steps[i].milestone] = true
        end
    end

    return ids
end

--- Registers the framework's own funnels, or removes them when the schema turned them off. Run once the schema's configuration is in, since the play time steps come from it.
---@realm shared
function funnels:RegisterDefaults()
    if ( MARAUTH_CONFIG_FUNNELS_DEFAULTS != true ) then
        self:RemoveFunnel("onboarding")
        self:RemoveFunnel("playtime")
        return
    end

    local hours = MARAUTH_CONFIG_FUNNELS_PLAYTIME_HOURS or {}
    local onboarding = { "account:joined", "account:character" }
    local playtime = {}

    for i = 1, #hours do
        if ( i <= 3 ) then
            onboarding[#onboarding + 1] = self:BuildID("account", "played", hours[i])
        end

        playtime[#playtime + 1] = self:BuildID("character", "played", hours[i])
    end

    self:RegisterFunnel("onboarding", {
        name = "@funnels.default.onboarding.name",
        description = "@funnels.default.onboarding.description",
        subject = MARAUTH_FUNNELS_SUBJECT_ACCOUNT,
        steps = onboarding,
        order = 1000,
        bDefault = true,
    })

    if ( #playtime > 0 ) then
        self:RegisterFunnel("playtime", {
            name = "@funnels.default.playtime.name",
            description = "@funnels.default.playtime.description",
            steps = playtime,
            order = 1001,
            bDefault = true,
        })
    end
end
