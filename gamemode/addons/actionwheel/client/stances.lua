--- Client side of weapon idle stances: sends the stance chosen on the wheel for the current character, and the player's on/off toggle, to the server.
---@realm client

local WHEEL = marauth.actionwheel

marauth.option:Add("actionwheel.stances", "boolean", true, {
    networked = false,
    category = "@actionwheel.category.gameplay",
    name = "@actionwheel.option.stances",
    description = "@actionwheel.option.stances.description",
    OnChanged = function()
        WHEEL:SendStancesEnabled()
    end,
})

--- Tells the server whether the local player wants weapon stances, applying it locally at once.
---@realm client
function WHEEL:SendStancesEnabled()
    local bEnabled = marauth.option:Get("actionwheel.stances", true) == true

    if ( IsValid(marauth.client) ) then
        marauth.client:SetSyncVar(MARAUTH_ACTIONWHEEL_STANCE_DISABLED_SYNCVAR, !bEnabled)
    end

    net.Start("marauth.actionwheel.stances.enabled")
        net.WriteBool(bEnabled)
    net.SendToServer()
end

--- Stores the stance a wheel item picks for the weapon the local player holds on their current character, turning stances back on first, and plays the click. The choice is applied locally at once and the server's answer overwrites it.
---@realm client
---@param item table
function WHEEL:ChooseStance(item)
    local client = marauth.client
    local character = IsValid(client) and client:GetCharacter()
    if ( !character ) then return end

    local slotKey = self:GetStanceSlot(client)
    if ( !slotKey ) then return end

    local value = item.stance
    if ( item.id == MARAUTH_ACTIONWHEEL_STANCE_NONE ) then
        value = false
    end

    if ( !isstring(value) and value != false ) then return end

    if ( !marauth.option:Get("actionwheel.stances", true) ) then
        marauth.option:Set("actionwheel.stances", true)
    end

    local slots = table.Copy(self:GetStanceSlots(client))
    slots[slotKey] = value
    character.data = character.data or {}
    character.data[MARAUTH_ACTIONWHEEL_STANCE_DATA] = slots

    net.Start("marauth.actionwheel.stance")
        net.WriteString(slotKey)
        net.WriteType(value)
    net.SendToServer()

    surface.PlaySound("ui/buttonclick.wav")
end
