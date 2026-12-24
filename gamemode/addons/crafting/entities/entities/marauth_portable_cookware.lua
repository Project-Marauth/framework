ENT.Type = "anim"
ENT.Base = "marauth_crafting_station"
ENT.PrintName = "#marauth.crafting.cookware"
ENT.Spawnable = false

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.crafting.cookware", "crafting.entity.cookware")
end

if ( SERVER ) then
    --- Restricts a placed station to its owner and the original cookware instance.
    ---@param client Player
    ---@return boolean
    function ENT:CanPlayerUse(client)
        return client:GetCharacter() == self.cookwareCharacter and marauth.crafting.cooking:IsCookwareAvailable(self)
    end

    --- Removes the temporary station when the underlying item or character is unavailable.
    function ENT:Think()
        if ( !marauth.crafting.cooking:IsCookwareAvailable(self) ) then
            self:Remove()
            return
        end

        self:NextThink(CurTime() + 1)

        return true
    end

    --- Clears the same-instance placement registry after the entity is removed.
    function ENT:OnRemove()
        if ( marauth.crafting.cooking.deployed[self.cookwareRowID] == self ) then
            marauth.crafting.cooking.deployed[self.cookwareRowID] = nil
        end
    end
end
