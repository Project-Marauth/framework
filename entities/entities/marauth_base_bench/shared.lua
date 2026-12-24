ENT.Type        = "anim"
ENT.Base        = "base_anim"

ENT.PrintName   = "#marauth.ent.marauth_base_bench.name"
ENT.Information = "#marauth.ent.marauth_base_bench.information"
ENT.Author      = "riggs9162"

ENT.Spawnable   = false
ENT.Category    = "Marauth"

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.ent.marauth_base_bench.name", "entities.marauth_base_bench.name")
    marauth.language:AddEngine("marauth.ent.marauth_base_bench.information", "entities.marauth_base_bench.information")
end
