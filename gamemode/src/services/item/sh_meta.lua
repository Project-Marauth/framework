--- Item definition meta. Mirrors the layout of `meta/sh_character.lua`: the table itself lives in `marauth.item.meta` (set by `core/sh_item.lua`), this file only attaches the accessor methods. Loaded after `core/` per the framework boot order, so `marauth.item.meta` is guaranteed to exist.
---@realm shared

local ITEM = marauth.item.meta

--- Returns a debug string of the form `Item[<id>]`.
---@realm shared
---@return string
function ITEM:__tostring()
    return string.format("Item[%s]", tostring(self.id or "unsaved"))
end

--- Returns the item's class id as a string.
---@realm shared
---@return string
function ITEM:GetID()
    return tostring(self.id)
end

--- Returns the item's display name.
---@realm shared
---@return string
function ITEM:GetName()
    return marauth.language:Translate(tostring(self.name))
end

--- Returns the item's display description.
---@realm shared
---@return string
function ITEM:GetDescription()
    return marauth.language:Translate(tostring(self.description))
end

--- Returns the item's category, defaulting to `"miscellaneous"`.
---@realm shared
---@return string
function ITEM:GetCategory()
    return self.category or "miscellaneous"
end

--- Returns whether the item may stack.
---@realm shared
---@return boolean
function ITEM:IsStackable()
    return self.stackable == true
end

--- Returns the maximum stack size, or 1 for non-stackable items.
---@realm shared
---@return number
function ITEM:GetMaxStack()
    if ( !self.stackable ) then return 1 end

    return tonumber(self.maxStack) or MARAUTH_DEFAULT_MAX_STACK
end

--- Returns the item's grid width in cells, defaulting to 1.
---@realm shared
---@return number
function ITEM:GetWidth()
    return tonumber(self.width) or 1
end

--- Returns the item's grid height in cells, defaulting to 1.
---@realm shared
---@return number
function ITEM:GetHeight()
    return tonumber(self.height) or 1
end

--- Sets a per-definition data field and, on the server, networks the change to the appropriate recipients based on `syncType`.
---@realm shared
---@param key any Data key to write.
---@param value any Value to store.
---@param syncType? number One of `marauth.sync.enums.TYPE.*`. Defaults to RECIPIENTS on the server.
---@param recipientArg? Player|Vector|table Recipient hint whose meaning depends on `syncType`.
function ITEM:SetData(key, value, syncType, recipientArg)
    self.data = self.data or {}
    self.data[key] = value

    if ( SERVER ) then
        if ( syncType == nil ) then syncType = marauth.sync.enums.TYPE.RECIPIENTS end

        local itemOwner

        for k, v in pairs(marauth.inventory.stored) do
            if ( v.items[self.id] ) then
                itemOwner = v:GetOwner()
                break
            end
        end

        if ( recipientArg == nil ) then recipientArg = itemOwner end

        if ( syncType == marauth.sync.enums.TYPE.ALL or syncType == marauth.sync.enums.TYPE.RECIPIENTS ) then
            net.Start("marauth.item.syncvar")
                net.WriteType(self.id)
                net.WriteString(key)
                net.WriteType(value)

            if ( syncType == marauth.sync.enums.TYPE.RECIPIENTS and recipientArg or nil ) then
                net.Send(syncType == marauth.sync.enums.TYPE.RECIPIENTS and recipientArg or nil)
            else
                net.Broadcast()
            end
        elseif ( syncType == marauth.sync.enums.TYPE.PAS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.item.syncvar")
                net.WriteType(self.id)
                net.WriteString(key)
                net.WriteType(value)
            net.SendPAS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.PVS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.item.syncvar")
                net.WriteType(self.id)
                net.WriteString(key)
                net.WriteType(value)
            net.SendPVS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.RECIPIENTS_OMIT ) then
            net.Start("marauth.item.syncvar")
                net.WriteType(self.id)
                net.WriteString(key)
                net.WriteType(value)
            net.SendOmit(recipientArg)
        end
    end
end

--- Reads a per-definition data field, returning `fallback` when the key is unset.
---@realm shared
---@param key any Data key to read.
---@param fallback? any Value returned when the key is absent.
---@return any
function ITEM:GetData(key, fallback)
    if ( !istable(self.data) ) then return fallback end

    local stored = self.data[key]
    if ( stored == nil ) then return fallback end

    return stored
end
