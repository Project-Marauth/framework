--- The usergroup registry and the resolution rules behind it: inheritance chains, allow/deny sets, numeric immunity, and the sandbox limits a group carries. Everything here is shared, because the client holds a full mirror and answers the same questions locally - which is what lets `marauth.command:HasAccess` stay synchronous on both realms.
---@realm shared

local USERGROUP = marauth.usergroup.meta

-- The three engine tiers, ranked so a group's inheritance root can be compared against a privilege's `minAccess`.
local TIER_ORDER = {
    ["user"]       = 1,
    ["admin"]      = 2,
    ["superadmin"] = 3,
}

-- How many levels a chain walk visits before it stops. Privilege checks run hundreds of times a second, so they walk the chain in place instead of building it with `GetChain`; a looped chain only repeats groups that already gave no answer, so stopping at this depth answers exactly what stopping at the first repeat would.
local MAX_CHAIN_DEPTH = 64

-- Spawn-limit keys a group may carry. Anything not listed here is rejected by the editor and the net handlers.
MARAUTH_USERGROUP_LIMITS = {
    { id = "props",     name = "@usergroup.limit.props" },
    { id = "ragdolls",  name = "@usergroup.limit.ragdolls" },
    { id = "npcs",      name = "@usergroup.limit.npcs" },
    { id = "vehicles",  name = "@usergroup.limit.vehicles" },
    { id = "effects",   name = "@usergroup.limit.effects" },
    { id = "sents",     name = "@usergroup.limit.sents" },
    { id = "balloons",  name = "@usergroup.limit.balloons" },
    { id = "lamps",     name = "@usergroup.limit.lamps" },
    { id = "lights",    name = "@usergroup.limit.lights" },
    { id = "thrusters", name = "@usergroup.limit.thrusters" },
    { id = "wheels",    name = "@usergroup.limit.wheels" },
}

MARAUTH_USERGROUP_LIMIT_SET = {}
for i = 1, #MARAUTH_USERGROUP_LIMITS do
    MARAUTH_USERGROUP_LIMIT_SET[MARAUTH_USERGROUP_LIMITS[i].id] = true
end

-- ---------------------------------------------------------------------------
-- Registry
-- ---------------------------------------------------------------------------

--- Normalises a raw definition and stores it under its unique id. Re-registering an existing id replaces it in place, so a hot reload or a fresh sync never stacks duplicates.
---@realm shared
---@param definition table Raw group definition. Requires `uniqueID`; every other field is defaulted.
---@return table|nil group The stored group, or nil when the definition was unusable.
function marauth.usergroup:Register(definition)
    if ( !istable(definition) ) then
        marauth.util:PrintError("marauth.usergroup:Register - definition must be a table")
        return nil
    end

    local uniqueID = self:SanitizeID(definition.uniqueID)
    if ( !uniqueID ) then
        marauth.util:PrintError("marauth.usergroup:Register - invalid unique id \"" .. tostring(definition.uniqueID) .. "\"")
        return nil
    end

    definition.uniqueID   = uniqueID
    definition.id         = tonumber(definition.id) or 0
    definition.name       = isstring(definition.name) and definition.name or uniqueID
    definition.inherits   = isstring(definition.inherits) and definition.inherits or ""
    definition.immunity   = math.Clamp(math.floor(tonumber(definition.immunity) or 0), 0, 100)
    definition.createdAt  = tonumber(definition.createdAt) or 0
    definition.tag        = isstring(definition.tag) and definition.tag or ""
    definition.allow      = istable(definition.allow) and definition.allow or {}
    definition.deny       = istable(definition.deny) and definition.deny or {}
    definition.limits     = istable(definition.limits) and definition.limits or {}
    definition.tools      = istable(definition.tools) and definition.tools or {}
    definition.bProtected = definition.bProtected == true

    if ( TIER_ORDER[uniqueID] ) then
        definition.tier = uniqueID
    elseif ( !TIER_ORDER[definition.tier] ) then
        definition.tier = nil
    end

    if ( !IsColor(definition.color) ) then
        local raw = definition.color
        definition.color = istable(raw) and Color(tonumber(raw[1]) or 255, tonumber(raw[2]) or 255, tonumber(raw[3]) or 255) or MARAUTH_COLOR_WHITE
    end

    setmetatable(definition, self.meta)
    self.stored[uniqueID] = definition

    return definition
end

--- Drops a group from the registry. Does not touch the database; the server-side `Delete` does both.
---@realm shared
---@param uniqueID string
function marauth.usergroup:Remove(uniqueID)
    if ( !isstring(uniqueID) ) then return end

    self.stored[uniqueID] = nil
end

--- Looks up a group by its unique id.
---@realm shared
---@param uniqueID string
---@return table|nil group
function marauth.usergroup:Get(uniqueID)
    if ( !isstring(uniqueID) ) then return nil end

    return self.stored[uniqueID]
end

--- Whether a group id is registered.
---@realm shared
---@param uniqueID string
---@return boolean bExists
function marauth.usergroup:Exists(uniqueID)
    return istable(self:Get(uniqueID))
end

--- The whole registry as a map keyed by unique id. Note this returns the map, not an array - use `GetSorted` when order matters.
---@realm shared
---@return table<string, table> stored
function marauth.usergroup:GetAll()
    return self.stored
end

--- Every group as an array, highest immunity first, then alphabetical. Ties break on name so panel order stays stable between sessions.
---@realm shared
---@return table groups
function marauth.usergroup:GetSorted()
    local groups = {}

    for _, group in pairs(self.stored) do
        groups[#groups + 1] = group
    end

    table.sort(groups, function(a, b)
        if ( a.immunity != b.immunity ) then return a.immunity > b.immunity end

        return a.name < b.name
    end)

    return groups
end

--- Trims and validates a proposed group id. Ids double as engine usergroup names, so they are restricted to lowercase alphanumerics, underscores and hyphens.
---@realm shared
---@param uniqueID any
---@return string|nil sanitized
function marauth.usergroup:SanitizeID(uniqueID)
    if ( !isstring(uniqueID) ) then return nil end

    uniqueID = string.lower(string.Trim(uniqueID))
    if ( uniqueID == "" or #uniqueID > MARAUTH_USERGROUP_ID_MAX ) then return nil end
    if ( !string.match(uniqueID, "^[%a][%w_%-]*$") ) then return nil end

    return uniqueID
end

--- Trims and validates a proposed display name.
---@realm shared
---@param name any
---@return string|nil sanitized
function marauth.usergroup:SanitizeName(name)
    if ( !isstring(name) ) then return nil end

    name = string.Trim(name)
    local length = utf8.len(name) or #name
    if ( length < 1 or length > MARAUTH_USERGROUP_NAME_MAX ) then return nil end

    return name
end

-- ---------------------------------------------------------------------------
-- Resolution
-- ---------------------------------------------------------------------------

--- Reads one allow/deny set for a verdict on a privilege. An exact key wins outright; otherwise the longest matching trailing-`*` wildcard decides, so `command.*` can grant a whole category while `command.ban` still overrides it. Only a literal `true` counts as a verdict - any other value reads as "no opinion", which is why a grant is removed by deleting the key rather than by storing false.
---@realm shared
---@param set? table Allow or deny set.
---@param privilegeID string
---@return boolean|nil bMatched True when the set speaks to this privilege.
local function lookup(set, privilegeID)
    if ( !istable(set) ) then return nil end
    if ( set[privilegeID] != nil ) then return set[privilegeID] == true end

    local best, bestLength = nil, -1

    for key, value in pairs(set) do
        if ( !isstring(key) or string.sub(key, -1) != "*" ) then continue end

        local prefix = string.sub(key, 1, -2)
        if ( prefix != "" and !string.StartsWith(privilegeID, prefix) ) then continue end

        if ( #prefix > bestLength ) then
            best = value == true
            bestLength = #prefix
        end
    end

    return best
end

--- The inheritance chain from this group up to its root, self first. Cycle-guarded: a group that somehow inherits from itself terminates the walk instead of hanging the server.
---@realm shared
---@return table chain Array of groups.
function USERGROUP:GetChain()
    local chain = {}
    local seen = {}
    local current = self

    while ( istable(current) and !seen[current.uniqueID] ) do
        seen[current.uniqueID] = true
        chain[#chain + 1] = current
        current = marauth.usergroup:Get(current.inherits)
    end

    return chain
end

--- The engine tier this group stands at: what `IsAdmin` and `IsSuperAdmin` answer, what CAMI is told the group inherits, and outside strict mode what an unstated privilege's `minAccess` is compared against. It is separate from `inherits`, which is only the privilege ladder, so Junior Administrator can inherit `user` and still read as an admin to the engine. The three base groups are always their own tier. A group stored before tiers existed takes the tier of the first group up its chain that states one, which is what the old root walk answered, and a broken chain lands on `user` rather than granting anything.
---@realm shared
---@return string tier One of `user`, `admin`, `superadmin`.
function USERGROUP:GetTier()
    local current = self

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) ) then break end
        if ( TIER_ORDER[current.uniqueID] ) then return current.uniqueID end
        if ( TIER_ORDER[current.tier] ) then return current.tier end

        current = marauth.usergroup:Get(current.inherits)
    end

    return MARAUTH_USERGROUP_ID_USER
end

--- Older name for `GetTier`, kept because the duty addon, the net guards and third-party code still call it.
---@realm shared
---@return string tier One of `user`, `admin`, `superadmin`.
function USERGROUP:GetInheritanceRoot()
    return self:GetTier()
end

--- Whether this group stands at the top tier. A `superadmin`-tier group holds every privilege outright: no deny, parent or default is consulted, and the editor and net guards let it edit and assign anything. Only the Director should stand here.
---@realm shared
---@return boolean bOwner
function USERGROUP:IsOwner()
    return self:GetTier() == MARAUTH_USERGROUP_ID_SUPERADMIN
end

--- Whether this group is, or descends from, another group. A group is considered to inherit from itself, matching CAMI's own semantics.
---@realm shared
---@param uniqueID string Potential ancestor.
---@return boolean bInherits
function USERGROUP:InheritsFrom(uniqueID)
    if ( !isstring(uniqueID) ) then return false end

    local current = self

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) ) then break end
        if ( current.uniqueID == uniqueID ) then return true end

        current = marauth.usergroup:Get(current.inherits)
    end

    return false
end

--- Resolves a privilege against the inheritance chain, nearest level first, checking deny before allow at each level. The first level with an opinion decides, which is what makes "Moderator is Admin minus ban" expressible: Moderator's own deny is nearer than Admin's inherited allow.
---@realm shared
---@param privilegeID string
---@return boolean|nil verdict Nil when no level in the chain mentions the privilege.
function USERGROUP:Resolve(privilegeID)
    if ( !isstring(privilegeID) ) then return nil end

    local current = self

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) ) then break end
        if ( lookup(current.deny, privilegeID) == true ) then return false end
        if ( lookup(current.allow, privilegeID) == true ) then return true end

        current = marauth.usergroup:Get(current.inherits)
    end

    return nil
end

--- Whether this group holds a privilege. A `superadmin`-tier group holds everything; any other group asks its chain, then `ResolveUnstated` when no level of the chain speaks to it.
---@realm shared
---@param privilegeID string
---@return boolean bHas
function USERGROUP:HasPrivilege(privilegeID)
    if ( self:IsOwner() ) then return true end

    local resolved = self:Resolve(privilegeID)
    if ( resolved != nil ) then return resolved end

    return self:ResolveUnstated(privilegeID)
end

--- What this group answers for a privilege when neither its chain nor any parent privilege decides it. In strict mode only privileges meant for every player pass; otherwise the privilege's `minAccess` is compared against the group's tier.
---@realm shared
---@param privilegeID string
---@return boolean bHas
function USERGROUP:ResolveDefault(privilegeID)
    if ( MARAUTH_CONFIG_USERGROUP_STRICT == true ) then
        local privilege = marauth.usergroup:GetPrivilege(privilegeID)

        return istable(privilege) and privilege.minAccess == MARAUTH_USERGROUP_ID_USER
    end

    return marauth.usergroup:MeetsMinAccess(self:GetTier(), privilegeID)
end

--- What this group answers for a privilege no level of its chain has a verdict on. A privilege with a `parent` asks the group about the parent in full, so granting Management grants every privilege filed under it. At the end of the parent walk `ResolveDefault` decides: in strict mode that means only privileges meant for every player, so an admin-level privilege nobody granted belongs to the Director alone.
---@realm shared
---@param privilegeID string
---@return boolean bHas
function USERGROUP:ResolveUnstated(privilegeID)
    local current = marauth.usergroup:GetPrivilege(privilegeID)

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) or !isstring(current.parent) ) then break end

        local resolved = self:Resolve(current.parent)
        if ( resolved != nil ) then return resolved end

        current = marauth.usergroup:GetPrivilege(current.parent)
    end

    return self:ResolveDefault(privilegeID)
end

--- The group in this group's chain whose own set decides a privilege, and that verdict. Nil when no level speaks to it.
---@realm shared
---@param privilegeID string
---@return table|nil group
---@return boolean|nil verdict
function USERGROUP:FindDecider(privilegeID)
    local current = self

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) ) then break end
        if ( lookup(current.deny, privilegeID) == true ) then return current, false end
        if ( lookup(current.allow, privilegeID) == true ) then return current, true end

        current = marauth.usergroup:Get(current.inherits)
    end

    return nil, nil
end

--- Answers a privilege the way `HasPrivilege` does and says why, for the editor's rows, the ladder matrix and the access checker. Kept apart from `HasPrivilege` so the hot path stays a plain walk.
---@realm shared
---@param privilegeID string
---@return boolean bHas
---@return string reason One sentence fragment, such as "Inherited from Administrator".
---@return string source One of `owner`, `self`, `inherited`, `parent`, `default`.
---@return table|nil decider The group whose set decided it, for `self`, `inherited` and `parent`.
function USERGROUP:Explain(privilegeID)
    if ( self:IsOwner() ) then
        return true, "@usergroup.explain.owner", "owner", self
    end

    local decider, verdict = self:FindDecider(privilegeID)
    if ( istable(decider) ) then
        if ( decider == self ) then
            return verdict, verdict and "@usergroup.explain.self.allowed" or "@usergroup.explain.self.denied", "self", decider
        end

        return verdict, marauth.language:Pack(verdict and "usergroup.explain.inherited.allowed" or "usergroup.explain.inherited.denied", decider.name), "inherited", decider
    end

    local current = marauth.usergroup:GetPrivilege(privilegeID)

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) or !isstring(current.parent) ) then break end

        local parentDecider, parentVerdict = self:FindDecider(current.parent)
        if ( istable(parentDecider) ) then
            local parent = marauth.usergroup:GetPrivilege(current.parent)
            local parentName = istable(parent) and parent.name or current.parent

            return parentVerdict, marauth.language:Pack(parentVerdict and "usergroup.explain.parent.allowed" or "usergroup.explain.parent.denied", parentName, parentDecider.name), "parent", parentDecider
        end

        current = marauth.usergroup:GetPrivilege(current.parent)
    end

    local bDefault = self:ResolveDefault(privilegeID)

    if ( MARAUTH_CONFIG_USERGROUP_STRICT == true ) then
        return bDefault, bDefault and "@usergroup.explain.open" or "@usergroup.explain.closed", "default"
    end

    local privilege = marauth.usergroup:GetPrivilege(privilegeID)
    local required = istable(privilege) and privilege.minAccess or MARAUTH_USERGROUP_ID_ADMIN

    return bDefault, marauth.language:Pack(bDefault and "usergroup.explain.tier.default" or "usergroup.explain.tier.needed", "@usergroup.tier." .. required), "default"
end

--- Whether a tier satisfies a privilege's minimum access level. An unregistered privilege is treated as admin-level, matching CAMI's own fallback behaviour, so a typo in a privilege id fails closed rather than open.
---@realm shared
---@param root string One of `user`, `admin`, `superadmin`.
---@param privilegeID string
---@return boolean bMeets
function marauth.usergroup:MeetsMinAccess(root, privilegeID)
    local privilege = self:GetPrivilege(privilegeID)
    local required = ( istable(privilege) and isstring(privilege.minAccess) ) and privilege.minAccess or MARAUTH_USERGROUP_ID_ADMIN

    return ( TIER_ORDER[root] or 1 ) >= ( TIER_ORDER[required] or 2 )
end

--- This group's immunity. Immunity is deliberately not inherited: a group states its own standing outright, so reading the editor tells you the whole answer.
---@realm shared
---@return number immunity
function USERGROUP:GetImmunity()
    return tonumber(self.immunity) or 0
end

--- Whether this group counts as staff for coarse checks such as the access gate's connect-time bypass.
---@realm shared
---@return boolean bStaff
function USERGROUP:IsStaff()
    return self:GetImmunity() >= ( tonumber(MARAUTH_CONFIG_USERGROUP_STAFF_IMMUNITY) or 50 )
end

--- The effective spawn limit for a category, walking the chain so a group only has to state the limits it changes.
---@realm shared
---@param key string One of the `MARAUTH_USERGROUP_LIMITS` ids.
---@return number|nil limit Nil when no level in the chain sets one, meaning the stock `sbox_max*` convar applies. -1 means unlimited.
function USERGROUP:GetLimit(key)
    if ( !isstring(key) ) then return nil end

    local current = self

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) ) then break end

        local limits = current.limits
        if ( istable(limits) and isnumber(limits[key]) ) then return limits[key] end

        current = marauth.usergroup:Get(current.inherits)
    end

    return nil
end

--- Whether this group may use a toolgun mode. Walks the chain: a deny at any level refuses outright, and an allow list that exists but omits the mode is itself a restriction, so declaring an allow list is how you narrow a group to a fixed set of tools.
---@realm shared
---@param mode string Toolgun mode name.
---@return boolean bAllowed
function USERGROUP:CanUseTool(mode)
    if ( !isstring(mode) ) then return false end

    local current = self

    for _ = 1, MAX_CHAIN_DEPTH do
        if ( !istable(current) ) then break end

        local tools = current.tools
        if ( istable(tools) ) then
            if ( istable(tools.deny) and ( tools.deny[mode] == true or tools.deny["*"] == true ) ) then return false end

            if ( istable(tools.allow) and next(tools.allow) != nil ) then
                return tools.allow[mode] == true or tools.allow["*"] == true
            end
        end

        current = marauth.usergroup:Get(current.inherits)
    end

    return true
end

--- The color clients should paint this group in.
---@realm shared
---@return Color
function USERGROUP:GetColor()
    return IsColor(self.color) and self.color or MARAUTH_COLOR_WHITE
end

--- Flattens this group for the network. Colors go over the wire as a {r,g,b} array because SFS does not carry Color's metatable.
---@realm shared
---@return table payload
function USERGROUP:Serialize()
    local color = self:GetColor()

    return {
        id         = self.id,
        uniqueID   = self.uniqueID,
        name       = self.name,
        inherits   = self.inherits,
        tier       = self.tier,
        immunity   = self.immunity,
        createdAt  = self.createdAt,
        tag        = self.tag,
        color      = { color.r, color.g, color.b },
        allow      = self.allow,
        deny       = self.deny,
        limits     = self.limits,
        tools      = self.tools,
        bProtected = self.bProtected,
    }
end

-- ---------------------------------------------------------------------------
-- Cross-group questions
-- ---------------------------------------------------------------------------

--- Whether one group may act on another. Equal immunity blocks, so a Moderator can never touch another Moderator; only strictly greater standing wins. An unregistered group reads as immunity 0.
---@realm shared
---@param actorGroupID string
---@param targetGroupID string
---@param bIgnoreImmunity? boolean Set by CAMI's `IgnoreImmunity` extra-info flag.
---@return boolean bAllowed
function marauth.usergroup:CanTarget(actorGroupID, targetGroupID, bIgnoreImmunity)
    if ( bIgnoreImmunity ) then return true end
    if ( actorGroupID == targetGroupID and isstring(actorGroupID) ) then return true end

    local actor = self:Get(actorGroupID)
    local target = self:Get(targetGroupID)

    local actorImmunity = istable(actor) and actor:GetImmunity() or 0
    local targetImmunity = istable(target) and target:GetImmunity() or 0

    return actorImmunity > targetImmunity
end

--- Resolves a group id to a usable group, falling back to `user` so callers never have to nil-check a stale or unknown id. Named apart from `USERGROUP:Resolve`, which answers a privilege question rather than a lookup.
---@realm shared
---@param uniqueID? string
---@return table|nil group
function marauth.usergroup:GetOrDefault(uniqueID)
    return self:Get(uniqueID) or self:Get(MARAUTH_USERGROUP_ID_USER)
end

--- Whether a group id would create an inheritance cycle if it were re-parented onto `parentID`. Called before any write, because a cycle would make `GetChain` terminate early and quietly change what every descendant resolves to.
---@realm shared
---@param uniqueID string Group being re-parented.
---@param parentID string Proposed parent.
---@return boolean bCycle
function marauth.usergroup:WouldCycle(uniqueID, parentID)
    if ( !isstring(uniqueID) or !isstring(parentID) or parentID == "" ) then return false end
    if ( uniqueID == parentID ) then return true end

    local parent = self:Get(parentID)
    if ( !istable(parent) ) then return false end

    return parent:InheritsFrom(uniqueID)
end

--- Every group below the top tier that holds a privilege, lowest immunity first, so the first entry is the rank a privilege starts at.
---@realm shared
---@param privilegeID string
---@return table holders Array of groups.
function marauth.usergroup:GetHolders(privilegeID)
    local holders = {}

    for _, group in pairs(self.stored) do
        if ( group:IsOwner() or !group:HasPrivilege(privilegeID) ) then continue end

        holders[#holders + 1] = group
    end

    table.sort(holders, function(a, b)
        if ( a.immunity != b.immunity ) then return a.immunity < b.immunity end

        return a.name < b.name
    end)

    return holders
end

--- Every staff-level privilege that no group below the top tier holds, in editor order. Privileges meant for every player are left out, since those are open by design.
---@realm shared
---@return table privileges Array of privilege definitions.
function marauth.usergroup:GetOwnerOnlyPrivileges()
    local out = {}
    local privileges = self:GetPrivileges(true)

    for i = 1, #privileges do
        local privilege = privileges[i]
        if ( privilege.minAccess == MARAUTH_USERGROUP_ID_USER ) then continue end
        if ( #self:GetHolders(privilege.id) > 0 ) then continue end

        out[#out + 1] = privilege
    end

    return out
end

--- Whether a string names one of the three engine tiers.
---@realm shared
---@param tier any
---@return boolean bValid
function marauth.usergroup:IsValidTier(tier)
    return isstring(tier) and TIER_ORDER[tier] != nil
end

--- How two tiers compare, as -1, 0 or 1, with anything unknown ranked as `user`.
---@realm shared
---@param a string
---@param b string
---@return number order
function marauth.usergroup:CompareTiers(a, b)
    local rankA = TIER_ORDER[a] or 1
    local rankB = TIER_ORDER[b] or 1
    if ( rankA == rankB ) then return 0 end

    return rankA > rankB and 1 or -1
end

-- ---------------------------------------------------------------------------
-- The configured ladder
-- ---------------------------------------------------------------------------

--- The schema's configured definition of a group, or nil when the config does not describe it. The config is shared, so both realms can compare a live group against it.
---@realm shared
---@param uniqueID string
---@return table|nil seed
function marauth.usergroup:GetConfigSeed(uniqueID)
    local seeds = MARAUTH_CONFIG_USERGROUPS_DEFAULT
    if ( !istable(seeds) or !isstring(uniqueID) ) then return nil end

    return istable(seeds[uniqueID]) and seeds[uniqueID] or nil
end

--- The tier a seed describes, or nil when it leaves the tier to the legacy chain walk.
---@realm shared
---@param uniqueID string
---@param seed table
---@return string|nil tier
function marauth.usergroup:GetSeedTier(uniqueID, seed)
    if ( TIER_ORDER[uniqueID] ) then return uniqueID end
    if ( istable(seed) and TIER_ORDER[seed.tier] ) then return seed.tier end

    return nil
end

--- Counts the privileges two allow or deny sets disagree on.
---@realm shared
---@param a? table
---@param b? table
---@return number count
local function countSetDifference(a, b)
    a = istable(a) and a or {}
    b = istable(b) and b or {}

    local count = 0

    for key, value in pairs(a) do
        if ( value == true and b[key] != true ) then count = count + 1 end
    end

    for key, value in pairs(b) do
        if ( value == true and a[key] != true ) then count = count + 1 end
    end

    return count
end

--- Whether two numeric limit maps say the same thing.
---@realm shared
---@param a? table
---@param b? table
---@return boolean bSame
local function limitsMatch(a, b)
    a = istable(a) and a or {}
    b = istable(b) and b or {}

    for key, value in pairs(a) do
        if ( tonumber(b[key]) != tonumber(value) ) then return false end
    end

    for key, value in pairs(b) do
        if ( tonumber(a[key]) != tonumber(value) ) then return false end
    end

    return true
end

--- How a live group differs from the configured ladder. Nil when the config does not describe the group at all; otherwise a list of the parts that moved and how many privilege verdicts disagree, both empty when the group matches.
---@realm shared
---@param group table
---@return table|nil differences Array of phrase references naming the parts, such as `"@usergroup.diff.immunity"`.
---@return number privilegeDelta Verdicts that differ from the config across allow and deny.
function marauth.usergroup:DiffFromConfig(group)
    if ( !istable(group) ) then return nil, 0 end

    local seed = self:GetConfigSeed(group.uniqueID)
    if ( !seed ) then return nil, 0 end

    local differences = {}

    if ( isstring(seed.name) and seed.name != group.name ) then differences[#differences + 1] = "@usergroup.diff.name" end
    if ( ( seed.inherits or "" ) != ( group.inherits or "" ) ) then differences[#differences + 1] = "@usergroup.diff.inherits" end
    if ( math.floor(tonumber(seed.immunity) or 0) != group:GetImmunity() ) then differences[#differences + 1] = "@usergroup.diff.immunity" end

    local seedTier = self:GetSeedTier(group.uniqueID, seed)
    if ( seedTier and seedTier != group:GetTier() ) then differences[#differences + 1] = "@usergroup.diff.tier" end

    if ( ( seed.tag or "" ) != ( group.tag or "" ) ) then differences[#differences + 1] = "@usergroup.diff.chattag" end

    if ( IsColor(seed.color) ) then
        local color = group:GetColor()
        if ( color.r != seed.color.r or color.g != seed.color.g or color.b != seed.color.b ) then differences[#differences + 1] = "@usergroup.diff.colour" end
    end

    local privilegeDelta = countSetDifference(seed.allow, group.allow) + countSetDifference(seed.deny, group.deny)
    if ( privilegeDelta > 0 ) then differences[#differences + 1] = "@usergroup.diff.privileges" end

    if ( !limitsMatch(seed.limits, group.limits) ) then differences[#differences + 1] = "@usergroup.diff.limits" end

    local seedTools = istable(seed.tools) and seed.tools or {}
    local tools = istable(group.tools) and group.tools or {}
    if ( countSetDifference(seedTools.allow, tools.allow) + countSetDifference(seedTools.deny, tools.deny) > 0 ) then differences[#differences + 1] = "@usergroup.diff.tools" end

    return differences, privilegeDelta
end

--- The full set of changes that would put a group back to its configured definition, in the shape `usergroup:Edit` and the `usergroup.edit` net message take. Nil when the config does not describe the group.
---@realm shared
---@param uniqueID string
---@return table|nil changes
function marauth.usergroup:BuildConfigChanges(uniqueID)
    local seed = self:GetConfigSeed(uniqueID)
    if ( !seed ) then return nil end

    local color = IsColor(seed.color) and seed.color or MARAUTH_COLOR_WHITE
    local tools = istable(seed.tools) and seed.tools or {}

    local changes = {
        name     = seed.name or uniqueID,
        immunity = math.floor(tonumber(seed.immunity) or 0),
        tag      = seed.tag or "",
        color    = { color.r, color.g, color.b },
        allow    = table.Copy(seed.allow or {}),
        deny     = table.Copy(seed.deny or {}),
        limits   = table.Copy(seed.limits or {}),
        tools    = { allow = table.Copy(tools.allow or {}), deny = table.Copy(tools.deny or {}) },
    }

    if ( uniqueID != MARAUTH_USERGROUP_ID_USER ) then
        changes.inherits = seed.inherits or ""
    end

    local tier = self:GetSeedTier(uniqueID, seed)
    if ( tier and !TIER_ORDER[uniqueID] ) then
        changes.tier = tier
    end

    return changes
end

-- ---------------------------------------------------------------------------
-- Legacy presentation view
-- ---------------------------------------------------------------------------

--- Rebuilds `MARAUTH_CONFIG_USERGROUPS` from the live registry, preserving its historical `[id] = { name, color, rank }` shape. The scoreboard indexes that global unguarded inside a `Paint` and a `table.sort`, and four schemas read it in console commands, so it is kept truthful rather than chased down and replaced everywhere at once.
---@realm shared
function marauth.usergroup:RebuildLegacyTable()
    local view = {}

    for uniqueID, group in pairs(self.stored) do
        view[uniqueID] = {
            name  = group.name,
            color = group:GetColor(),
            rank  = group:GetImmunity(),
        }
    end

    for uniqueID, seed in pairs(MARAUTH_CONFIG_USERGROUPS_DEFAULT) do
        if ( view[uniqueID] ) then continue end

        view[uniqueID] = {
            name  = seed.name,
            color = seed.color,
            rank  = seed.immunity,
        }
    end

    MARAUTH_CONFIG_USERGROUPS = view
end
