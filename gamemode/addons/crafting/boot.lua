ADDON.name = "Crafting"
ADDON.description = "Persistent character crafting queues, blueprints and reusable stations, plus gathering, salvage, repair, cooking and timed production."
ADDON.author = "riggs9162"

marauth.crafting = marauth.crafting or {}
marauth.crafting.states = marauth.crafting.states or {}
marauth.crafting.pending = marauth.crafting.pending or {}
marauth.crafting.escrowToolCounts = marauth.crafting.escrowToolCounts or {}
marauth.crafting.quotes = marauth.crafting.quotes or {}
marauth.crafting.requests = marauth.crafting.requests or {}
marauth.crafting.quoteSerial = marauth.crafting.quoteSerial or 0
marauth.crafting.storedLookups = marauth.crafting.storedLookups or {}
marauth.crafting.storedSources = marauth.crafting.storedSources or {}
marauth.crafting.storedCounts = marauth.crafting.storedCounts or {}

marauth.gathering = marauth.gathering or {}
marauth.breakdown = marauth.breakdown or {}
marauth.production = marauth.production or {}
marauth.crafting.repair = marauth.crafting.repair or {}
marauth.crafting.cooking = marauth.crafting.cooking or {}
marauth.crafting.ecosystem = marauth.crafting.ecosystem or {}

if ( SERVER ) then
    marauth.database.tables.crafting = {
        key = "crafting",
        primaryKey = "charID",
        columns = {
            {"charID", "INT NOT NULL"},
            {"state", "LONGTEXT"},
        },
    }
end

--- Refreshes salvage actions, then establishes the crafting persistence barrier after hot reloads and fresh database initialization.
function ADDON:OnLoaded()
    marauth.breakdown:Refresh()

    if ( SERVER and marauth.database:IsConnected() ) then
        marauth.crafting:ProvisionPersistence()
        marauth.crafting:RecoverPersistentDrops()
    end
end
