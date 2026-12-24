ENT.Type        = "anim"
ENT.Base        = "base_anim"

ENT.PrintName   = "#marauth.ent.marauth_base_lootable.name"
ENT.Information = "#marauth.ent.marauth_base_lootable.information"
ENT.Author      = "riggs9162"

ENT.Spawnable   = false
ENT.Category    = "Marauth"

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.ent.marauth_base_lootable.name", "entities.marauth_base_lootable.name")
    marauth.language:AddEngine("marauth.ent.marauth_base_lootable.information", "entities.marauth_base_lootable.information")
end
