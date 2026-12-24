GM.Name = "Marauth"
GM.Author = "riggs9162"
GM.Email = "N/A"
GM.Website = "N/A"

GM.Stage = "Public Alpha"
GM.StageColor = Color(250, 70, 70)

---@class marauth.ui
--- UI namespace holding references to active panels (main menu, scoreboard, tab, etc.).
marauth.ui = marauth.ui or {}

---@class marauth.boot
--- Boot-gate coordinator: queues on-spawn UI until the join freeze ends so nothing is constructed mid-freeze. The gate is fulfilled by the boot curtain (`marauth.boot.curtain`, see `ui/cl_curtain.lua`).
marauth.boot = marauth.boot or {}

if ( CLIENT ) then
    --- Runs `callback` after the startup curtain has rendered stable frames, or immediately once the boot gate is ready; restores a missing curtain while startup is pending.
    ---@realm client
    ---@param callback fun() Builder that creates the UI to reveal (e.g. `vgui.Create("marauth.main")`).
    function marauth.boot:WhenReady(callback)
        if ( !isfunction(callback) ) then return end

        if ( self.bReady ) then
            callback()
            return
        end

        local curtain = self:EnsureCurtain()
        curtain:Queue(callback)
    end
end

-- Service load tiers, in execution order. Each service opts into a tier via its own `services/<name>/boot.lua` manifest (`SYSTEM.tier = "<tier>"`). Services without a manifest default to `DEFAULT_TIER`, so most feature services need no manifest at all.
local TIERS = { "highest", "high", "low", "lowest" }
local DEFAULT_TIER = "low"
local SKIP_MANIFEST = { ["boot.lua"] = true }

-- Timeline labels for each tier, precomposed because the profiler's entry points take string literals only: building the label at the call site is the cost the profiler exists to measure.
local TIER_MARKS = {
    highest = "src.services.highest",
    high    = "src.services.high",
    low     = "src.services.low",
    lowest  = "src.services.lowest",
}

marauth.util:BeginBootPrecache()
marauth.util:BeginListingCache()

marauth.util:IncludeDirectory("languages")
marauth.util:MarkPhase("src.languages")

marauth.util:IncludeDirectory("external")
marauth.util:MarkPhase("src.external")

marauth.util:IncludeDirectory("ui")
marauth.util:MarkPhase("src.ui")

local grouped = marauth.util:GroupSystemsByTier("services", { tiers = TIERS, tier = DEFAULT_TIER })
marauth.util:SetServiceTiers(grouped)
marauth.util:MarkPhase("src.services.manifests")

for i = 1, #TIERS do
    local tier = TIERS[i]
    local systems = grouped[tier]
    for j = 1, #systems do
        marauth.util:IncludeDirectory("services/" .. systems[j], nil, SKIP_MANIFEST)
    end

    marauth.util:MarkPhase(TIER_MARKS[tier])
end

marauth.util:IncludeDirectory("hooks")
marauth.util:MarkPhase("src.hooks")

marauth.util:EndListingCache()
