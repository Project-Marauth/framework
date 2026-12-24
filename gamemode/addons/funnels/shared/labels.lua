--- Turns a milestone id into the line the report shows and the chip it files under. Registered milestones use their own name; the framework's automatic ones are named from the registries they come from, so an item milestone reads as the item's current name. Anything else reads as its id, under Other.
---@realm shared

local funnels = marauth.funnels

-- The report's chips, in order. `id` is what a milestone's category is matched against.
funnels.categories = {
    { id = "items",    name = "@funnels.category.items" },
    { id = "skills",   name = "@funnels.category.skills" },
    { id = "roles",    name = "@funnels.category.roles" },
    { id = "economy",  name = "@funnels.category.economy" },
    { id = "playtime", name = "@funnels.category.playtime" },
    { id = "account",  name = "@funnels.category.account" },
    { id = "custom",   name = "@funnels.category.custom" },
}

--- A registry entry's display name, translated, or the id when the entry is gone.
---@realm shared
---@param registry table|nil Anything with a `Get(id)` method.
---@param id string
---@return string name
local function nameFrom(registry, id)
    local entry = istable(registry) and isfunction(registry.Get) and registry:Get(id) or nil
    local name = istable(entry) and ( entry.name or entry.label ) or nil

    if ( !isstring(name) or name == "" ) then return id end

    return marauth.language:Translate(name)
end

--- A point pool tier's name, or its id.
---@realm shared
---@param poolID string
---@param tierID string
---@return string name
local function tierName(poolID, tierID)
    local points = marauth.progression and marauth.progression.points
    local pool = istable(points) and points:Get(poolID) or nil
    if ( !istable(pool) or !istable(pool.tiers) ) then return tierID end

    for i = 1, #pool.tiers do
        local tier = pool.tiers[i]
        if ( tostring(tier.id) == tierID and isstring(tier.name) ) then
            return marauth.language:Translate(tier.name)
        end
    end

    return tierID
end

--- One phrase with its arguments, translated.
---@realm shared
---@param key string Phrase key under `funnels.milestone.`.
---@param ... any
---@return string text
local function phrase(key, ...)
    return marauth.language:Get("funnels.milestone." .. key, ...)
end

-- Namers for the framework's own milestones, keyed by the id's first part. Each gets the id's parts and returns the line and the category.
local NAMERS = {
    item = function(parts)
        return phrase("item", nameFrom(marauth.item, parts[2] or "")), "items"
    end,
    blueprint = function(parts)
        return phrase("blueprint", parts[2] or ""), "items"
    end,
    skill = function(parts)
        local skills = marauth.progression and marauth.progression.skill
        return phrase("skill", nameFrom(skills, parts[2] or ""), parts[3] or "?"), "skills"
    end,
    standing = function(parts)
        return phrase("standing", nameFrom(marauth.faction, parts[2] or ""), parts[3] or "?"), "skills"
    end,
    points = function(parts)
        local pools = marauth.progression and marauth.progression.points
        return phrase("points", nameFrom(pools, parts[2] or ""), tierName(parts[2] or "", parts[3] or "")), "skills"
    end,
    faction = function(parts)
        return phrase("faction", nameFrom(marauth.faction, parts[2] or "")), "roles"
    end,
    class = function(parts)
        return phrase("class", nameFrom(marauth.class, parts[2] or "")), "roles"
    end,
    whitelist = function(parts)
        return phrase("whitelist", parts[2] or ""), "roles"
    end,
    quiz = function(parts)
        return phrase("quiz", parts[2] or ""), "roles"
    end,
    group = function(parts)
        if ( parts[2] == "rank" ) then return phrase("group.rank", parts[3] or "?"), "roles" end
        if ( parts[2] == "founded" ) then return phrase("group.founded"), "roles" end

        return phrase("group.joined"), "roles"
    end,
    currency = function(parts)
        return phrase("currency", string.Comma(tonumber(parts[3]) or 0), parts[2] or ""), "economy"
    end,
    character = function(parts)
        if ( parts[2] == "played" ) then return phrase("played", parts[3] or "?"), "playtime" end
        if ( parts[2] == "death" ) then return phrase("death"), "custom" end
        if ( parts[2] == "crafted" ) then return phrase("crafted"), "items" end

        return table.concat(parts, ":"), "custom"
    end,
    account = function(parts)
        if ( parts[2] == "played" ) then return phrase("account.played", parts[3] or "?"), "playtime" end
        if ( parts[2] == "joined" ) then return phrase("account.joined"), "account" end
        if ( parts[2] == "character" ) then return phrase("account.character"), "account" end

        return table.concat(parts, ":"), "account"
    end,
    tutorial = function(parts)
        return phrase("tutorial", parts[2] or ""), "account"
    end,
}

--- The line a milestone is listed as and the chip it files under.
---@realm shared
---@param id string Milestone id.
---@return string name
---@return string category
function funnels:DescribeMilestone(id)
    if ( !isstring(id) ) then return "", "custom" end

    local registered = self.milestones[id]
    if ( registered ) then
        return marauth.language:Translate(registered.name), registered.category
    end

    local parts = string.Explode(":", id)
    local namer = NAMERS[parts[1]]
    if ( !namer ) then return id, "custom" end

    local ok, name, category = pcall(namer, parts)
    if ( !ok or !isstring(name) ) then return id, "custom" end

    return name, category or "custom"
end

--- The line a funnel step is shown as: its own name when the funnel gave it one, otherwise its milestone's.
---@realm shared
---@param step table A normalized funnel step.
---@return string name
function funnels:DescribeStep(step)
    if ( isstring(step.name) ) then
        return marauth.language:Translate(step.name)
    end

    return ( self:DescribeMilestone(step.milestone) )
end

--- Formats seconds of play as hours and minutes, never days: "a day" of play time reads as calendar time, and the report is about hours played.
---@realm shared
---@param seconds number|nil
---@return string text
function funnels:FormatPlayTime(seconds)
    seconds = tonumber(seconds)
    if ( !seconds ) then return marauth.language:Get("funnels.time.none") end

    seconds = math.max(0, math.floor(seconds))

    local hours = math.floor(seconds / 3600)
    local minutes = math.floor(( seconds % 3600 ) / 60)

    if ( hours >= 100 ) then return marauth.language:Get("funnels.time.hours", string.Comma(hours)) end
    if ( hours > 0 ) then return marauth.language:Get("funnels.time.hours_minutes", hours, minutes) end

    return marauth.language:Get("funnels.time.minutes", minutes)
end
