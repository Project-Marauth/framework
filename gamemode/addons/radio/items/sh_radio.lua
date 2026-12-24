ITEM.name = "@radio.item.name"
ITEM.description = "@radio.item.description"

ITEM.category = MARAUTH_ITEM_GEAR
ITEM.equipSlot = MARAUTH_EQUIPMENT_MISC

ITEM.model = "models/props_lab/citizenradio.mdl"
ITEM.stackable = false
ITEM.noDurability = true
ITEM.dropOnDeath = true

-- The flag the radio subsystem keys off. Any schema item carrying it counts as a radio, so a schema can ship its own models and worths without touching the addon.
ITEM.bIsRadio = true

ITEM.iconCamData = {
    pos = Vector(0, 0, 16),
    ang = Angle(90, 0, 0),
    entAng = Angle(0, 90, 0),
    fov = 25,
}

--- Opens the radio menu straight from the inventory, so the item's Use verb does the same thing the HUD badge and the radio key do. The subsystem only recognises an *equipped* radio, so using one that is still in the backpack says so rather than opening a menu that controls nothing.
---@realm server
---@param client Player The player using the item.
---@return boolean bConsume Always false; a radio is never eaten by being used.
function ITEM:OnUse(client, entry, rowID)
    if ( !marauth.radio:HasRadio(client) ) then
        client:ChatAddText("@radio.reason.equip")
        return false
    end

    net.Start("marauth.radio.open")
    net.Send(client)

    return false
end
