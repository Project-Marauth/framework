ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName   = "#marauth.ent.marauth_base_currency.name"
ENT.Information = "#marauth.ent.marauth_base_currency.information"
ENT.Author      = "bloodycop6385 & riggs9162"
ENT.Spawnable = false
ENT.Category = "Marauth"

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.ent.marauth_base_currency.name", "entities.marauth_base_currency.name")
    marauth.language:AddEngine("marauth.ent.marauth_base_currency.information", "entities.marauth_base_currency.information")
end

function ENT:SetupDataTables()
    self:NetworkVar("String", 0, "CurrencyClass")
    self:NetworkVar("Float", 0, "CurrencyAmount")

    self:NetworkVarNotify("CurrencyClass", function(ent, name, old, new)
        self:OnCurrencyClassChanged(new, old)
    end)
end

function ENT:OnCurrencyClassChanged(new, old)
    local currencyTable = marauth.currency.stored[new]
    if ( !currencyTable ) then return end
    if ( !currencyTable.model ) then return end

    self:SetModel(currencyTable.model)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:PhysWake()
end
