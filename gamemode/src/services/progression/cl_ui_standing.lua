--- The Standing view of the Progression tab: every point pool the schema registered, such as a civil status or a rank currency. A tiered pool shows the band it sits in and fills toward the next; its detail lists every band with the one held marked.
---@realm client

local ui = marauth.progression.ui

local VIEW = {
    id = "standing",
    title = "@progression.standing.title",
    order = 10,
    emptyTitle = "@progression.standing.empty.title",
    emptyBody = "@progression.standing.empty.body",
    pickTitle = "@progression.standing.pick.title",
    pickBody = "@progression.standing.pick.body",
}

--- Whether the schema registered any point pool.
---@realm client
---@return boolean
function VIEW:IsAvailable()
    return marauth.progression.points:GetAll()[1] != nil
end

--- The fraction a pool's bar draws: toward the next tier when tiered, toward the cap when capped, nothing when the balance is open-ended.
---@realm client
---@param character table
---@param pool table
---@return number|nil fraction
function VIEW:GetFraction(character, pool)
    if ( #pool.tiers > 0 ) then
        return marauth.progression.points:GetTierFraction(character, pool.id)
    end

    if ( pool.max > 0 ) then
        return marauth.progression.points:GetValue(character, pool.id) / pool.max
    end

    return nil
end

--- One section listing every pool.
---@realm client
---@param character table
---@return table groups
function VIEW:GetGroups(character)
    local pools = marauth.progression.points:GetAll()
    local entries = {}

    for i = 1, #pools do
        local pool = pools[i]
        local tier = marauth.progression.points:GetTier(character, pool.id)

        entries[#entries + 1] = {
            id = pool.id,
            primary = marauth.language:Translate(pool.name),
            secondary = istable(tier) and marauth.language:Translate(tier.name) or ( pool.label != pool.name and marauth.language:Translate(pool.label) or nil ),
            meta = ui.Number(marauth.progression.points:GetValue(character, pool.id)),
            fraction = self:GetFraction(character, pool),
            lineColor = istable(tier) and IsColor(tier.color) and tier.color or pool.color,
            icon = pool.icon,
        }
    end

    return { { title = marauth.language:Get("progression.records.title"), trailing = tostring(#entries), entries = entries } }
end

--- Builds a pool's detail: its heading and balance, the bar toward what comes next, and the tier ladder.
---@realm client
---@param detail Panel
---@param character table
---@param poolID string
function VIEW:BuildDetail(detail, character, poolID)
    local pool = marauth.progression.points:Get(poolID)
    if ( !istable(pool) ) then
        detail:Empty(marauth.language:Get("progression.record.unavailable.title"), marauth.language:Get("progression.record.unavailable.body"))
        return
    end

    local value = marauth.progression.points:GetValue(character, pool.id)
    local tier = marauth.progression.points:GetTier(character, pool.id)
    local nextTier = marauth.progression.points:GetNextTier(character, pool.id)
    local tierColor = istable(tier) and IsColor(tier.color) and tier.color or nil

    ui.Heading(detail, marauth.language:Translate(pool.name), istable(tier) and marauth.language:Translate(tier.name) or nil, ui.Number(value), marauth.language:Translate(pool.label), tierColor)

    if ( isstring(pool.description) and pool.description != "" ) then
        detail:Body(marauth.language:Translate(pool.description))
    end

    self:AddRail(detail, character, pool, value, nextTier)
    self:AddTiers(detail, pool, value, tier)
end

--- Adds the bar toward the next tier or the cap.
---@realm client
---@param detail Panel
---@param character table
---@param pool table
---@param value number
---@param nextTier table|nil
function VIEW:AddRail(detail, character, pool, value, nextTier)
    local key = "standing.rail." .. pool.id
    local fraction = self:GetFraction(character, pool)

    if ( istable(nextTier) ) then
        ui.Rail(detail, key, fraction, marauth.language:Get("progression.next", marauth.language:Translate(nextTier.name)), marauth.language:Get("progression.fraction", ui.Number(value), ui.Number(nextTier.threshold)), nextTier.color)
        detail:Body(marauth.language:Get("progression.standing.more", ui.Number(nextTier.threshold - value), marauth.language:Translate(pool.label), marauth.language:Translate(nextTier.name)), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
        return
    end

    if ( #pool.tiers > 0 ) then
        ui.Rail(detail, key, 1, marauth.language:Get("progression.rail.highest"), marauth.language:Get("progression.standing.value", ui.Number(value), marauth.language:Translate(pool.label)))
        return
    end

    if ( pool.max > 0 ) then
        ui.Rail(detail, key, fraction, marauth.language:Get("progression.rail.balance"), marauth.language:Get("progression.fraction", ui.Number(value), ui.Number(pool.max)))
    end
end

--- Adds the tier ladder: every band with its threshold, the held one tagged, those above it dimmed.
---@realm client
---@param detail Panel
---@param pool table
---@param value number
---@param tier table|nil
function VIEW:AddTiers(detail, pool, value, tier)
    if ( #pool.tiers == 0 ) then return end

    detail:Section(marauth.language:Get("progression.section.tiers"), { trailing = tostring(#pool.tiers) })

    for i = 1, #pool.tiers do
        local band = pool.tiers[i]
        local bHeld = istable(tier) and band.id == tier.id
        local bReached = value >= band.threshold

        local row = detail:Row(marauth.language:Translate(band.name), nil, {
            accent = bReached and MARAUTH_COLOR_WHITE or ui.DIM,
            meta = marauth.language:Get("progression.from", ui.Number(band.threshold)),
        })

        if ( bHeld ) then
            ui.Tag(row, marauth.language:Get("progression.tag.held"), IsColor(band.color) and band.color or MARAUTH_COLOR_WHITE)
        end
    end
end

ui.views[VIEW.id] = VIEW
