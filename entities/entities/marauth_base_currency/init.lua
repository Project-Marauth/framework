AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel(Model("models/props_interiors/VendingMachineSoda01a.mdl"))

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:PhysWake()
end

function ENT:Use(client)
    local currencyClass = self:GetCurrencyClass()
    if ( !currencyClass or currencyClass == "" ) then
        marauth.util:PrintWarning("How the fuck did this happen\tCurrency class invalid for\t" .. tostring(self))
        return
    end

    local currencyTable = marauth.currency.stored[currencyClass]
    if ( !currencyTable ) then
        marauth.util:PrintWarning("How the fuck did this happen\tCurrency table invalid for\t" .. tostring(self) .. "\tCurrency class:\t" .. tostring(currencyClass))
        return
    end

    local character = client:GetCharacter()
    if ( !character ) then
        marauth.util:PrintWarning("How the fuck did this happen\tCharacter invalid for\t" .. tostring(self))
        return
    end

    if ( character:GiveCurrency(self:GetCurrencyAmount(), currencyClass) ) then
        self:Remove()
    end
end

