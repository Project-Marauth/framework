--- The ESP draw loop: collect from every enabled provider once a frame, then render.
---
--- Screen-space rather than 3D2D, matching what Helix and NutScript settled on. It is cheaper, it reads at any distance without scaling tricks, and it does not need a depth pass to be visible through walls, which is the whole point of an overlay for staff.
---@realm client

local esp = marauth.admin.esp

--- Seconds a provider's entries are drawn before the provider is asked again. Collecting builds a table and strings per entry, so doing it every frame was the largest source of garbage on a staff client; positions of `bLivePositions` providers are still read every frame.
local COLLECT_INTERVAL = 0.25

-- Each provider's last collection and when it is due again, keyed by provider id.
local collections = {}

-- Mutated in place so drawing allocates no colour, following the nameplate's approach to per-frame colour.
local scratch = Color(255, 255, 255, 255)
local subScratch = Color(255, 255, 255, 255)

marauth.option:Add("esp.labelDistance", "number", MARAUTH_ESP_LABEL_DISTANCE, {
    networked = false,
    privilege = MARAUTH_PRIV_ESP,
    category = "@admin.shared.category.observer",
    name = "@admin.client.esp.option.labeldistance",
    min = 256,
    max = 8192,
    step = 64,
})

marauth.option:Add("esp.maxDistance", "number", MARAUTH_ESP_MAX_DISTANCE, {
    networked = false,
    privilege = MARAUTH_PRIV_ESP,
    category = "@admin.shared.category.observer",
    name = "@admin.client.esp.option.maxdistance",
    min = 512,
    max = 16384,
    step = 256,
})

marauth.option:Add("esp.opacity", "number", 1, {
    networked = false,
    privilege = MARAUTH_PRIV_ESP,
    category = "@admin.shared.category.observer",
    name = "@admin.client.esp.option.opacity",
    min = 0.1,
    max = 1,
    step = 0.05,
    decimals = 2,
})

--- Draws one entry as a marker with an optional label block. Providers only override this when they need something the shared shape cannot express, and an override is called with the same arguments so the two are interchangeable.
---@realm client
---@param provider table The provider that produced the entry.
---@param entry table Collected entry.
---@param screen table Projected `{ x, y }`.
---@param fade number `0..1` distance fade, already multiplied by the opacity setting.
---@param bLabel boolean Whether this entry is close enough to earn its text.
local function drawEntry(provider, entry, screen, fade, bLabel)
    local color = IsColor(entry.color) and entry.color or MARAUTH_COLOR_WHITE
    local alpha = 255 * fade

    scratch.r, scratch.g, scratch.b, scratch.a = color.r, color.g, color.b, alpha

    local size = ScreenScale(2)
    marauth.render.Draw(0, screen.x - size / 2, screen.y - size / 2, size, size, scratch)

    if ( !bLabel or !isstring(entry.label) ) then return end

    local y = screen.y + size

    draw.SimpleText(entry.label, "marauth.esp.label", screen.x, y, scratch, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

    if ( !isstring(entry.sublabel) or entry.sublabel == "" ) then return end

    subScratch.r, subScratch.g, subScratch.b, subScratch.a = MARAUTH_COLOR_WHITE_60.r, MARAUTH_COLOR_WHITE_60.g, MARAUTH_COLOR_WHITE_60.b, alpha * 0.8

    draw.SimpleText(entry.sublabel, "marauth.esp.meta", screen.x, y + ScreenScale(5), subScratch, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
end

--- Where an entry is drawn this frame. Entries of a `bLivePositions` provider follow their entity, through the provider's `GetPosition(entry, entity)` when it has one; every other entry stays where it was collected, and an entry whose entity is gone is skipped.
---@realm client
---@param provider table
---@param entry table
---@return Vector|nil position
function esp:GetEntryPosition(provider, entry)
    local entity = entry.entity
    if ( entity != nil and !IsValid(entity) ) then return nil end

    if ( provider.bLivePositions and entity != nil ) then
        if ( isfunction(provider.GetPosition) ) then
            return provider:GetPosition(entry, entity)
        end

        return entity:WorldSpaceCenter()
    end

    return isvector(entry.pos) and entry.pos or nil
end

--- The entries a provider last collected, asking it again once `COLLECT_INTERVAL` has passed. A provider that errors is reported and shows nothing until its next turn.
---@realm client
---@param provider table
---@param origin Vector
---@return table entries
function esp:GetCollected(provider, origin)
    local now = RealTime()
    local cache = collections[provider.id]

    if ( cache and now < cache.nextCollect ) then return cache.entries end

    cache = cache or {}
    cache.nextCollect = now + COLLECT_INTERVAL
    cache.entries = {}
    collections[provider.id] = cache

    local bOk, err = pcall(provider.Collect, provider, cache.entries, origin)
    if ( !bOk ) then
        marauth.util:PrintWarning("[esp] provider \"" .. provider.id .. "\" failed to collect: " .. tostring(err))
        cache.entries = {}
    end

    for i = 1, #cache.entries do
        local entry = cache.entries[i]
        entry.color = IsColor(entry.color) and entry.color or provider.color
        entry.label = marauth.language:Translate(entry.label)
        entry.sublabel = marauth.language:Translate(entry.sublabel)
    end

    return cache.entries
end

--- Runs every enabled provider and renders what they return.
---@realm client
function esp:Paint()
    if ( !self:IsActive() ) then return end

    local origin = EyePos()
    local forward = EyeVector()

    local maxDistance = tonumber(marauth.option:Get("esp.maxDistance", MARAUTH_ESP_MAX_DISTANCE)) or MARAUTH_ESP_MAX_DISTANCE
    local labelDistance = tonumber(marauth.option:Get("esp.labelDistance", MARAUTH_ESP_LABEL_DISTANCE)) or MARAUTH_ESP_LABEL_DISTANCE
    local opacity = math.Clamp(tonumber(marauth.option:Get("esp.opacity", 1)) or 1, 0.1, 1)

    local providers = self:GetProviders()

    for i = 1, #providers do
        local provider = providers[i]
        if ( marauth.option:Get(provider.option, true) == false ) then
            collections[provider.id] = nil
            continue
        end

        local entries = self:GetCollected(provider, origin)
        local drawFn = isfunction(provider.Draw) and provider.Draw or drawEntry

        for j = 1, #entries do
            local entry = entries[j]

            local position = self:GetEntryPosition(provider, entry)
            if ( !position ) then continue end

            local distance = origin:Distance(position)
            local fade = self:GetFade(distance, maxDistance)
            if ( !fade ) then continue end

            local screen = self:Project(position, origin, forward)
            if ( !screen ) then continue end

            drawFn(provider, entry, screen, fade * opacity, distance <= labelDistance)
        end
    end
end

hook.Add("HUDPaint", "marauth.admin.esp.paint", function()
    if ( marauth.client:IsUsingCamera() ) then return end

    esp:Paint()
end)
