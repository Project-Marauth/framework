--- Vendor NPC type: minimal stub. Lists the NPC's items in a placeholder
-- panel. Currency, purchase logic, and stock management are intentionally
-- left out: this lives elsewhere (or doesn't exist yet) and a follow-up will
-- wire up `onAction("buy", itemId)` once a wallet system lands.
--
-- Schemas register vendor NPCs via:
--   marauth.npc:Register("gunshop", {
--       type = "vendor",
--       pos  = Vector(...),
--       data = {
--           storeId = 1,                      -- arbitrary tag for downstream wallet code
--           items   = { "smg1", "pistol" },   -- ids that resolve via marauth.item:Get
--       },
--   })

local function validate(record)
    local data = istable(record.data) and record.data or nil
    if ( !data ) then return false, "missing data table" end

    if ( data.items != nil and !istable(data.items) ) then
        return false, "data.items must be a table when set"
    end

    return true
end

local function buildPhrase(record)
    return marauth.language:Get("npcs.phrase.shop", marauth.npc:GetDisplayName(record))
end

local function onUse(client, entity, record)
    marauth.npc:OpenClient(client, entity)
end

local function onOpen(entity, record)
    if ( IsValid(marauth.ui.npcMenu) ) then
        marauth.ui.npcMenu:Remove()
    end

    local panel = vgui.Create("marauth.npc.vendor.menu")
    if ( !IsValid(panel) ) then return end

    panel:SetNpc(entity)
    marauth.ui.npcMenu = panel
end

local function onAction(client, entity, record, actionId, payload)
    marauth.npc:SendResult(client, false, "@npcs.vendor.closed")
end

marauth.npc:RegisterType("vendor", {
    label       = "@npcs.type.vendor",
    validate    = validate,
    buildPhrase = buildPhrase,
    onUse       = onUse,
    onOpen      = onOpen,
    onAction    = onAction,
})
