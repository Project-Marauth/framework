AddCSLuaFile()

--- Invisible point entity repositioned by `marauth.spawn:PlaceMarker` and handed to the engine from `GM:PlayerSelectSpawn`, which requires an Entity rather than a Vector. Given its own class instead of reusing a spare `info_player_start` because both the engine and map logic enumerate that class, and a marker teleporting around the map on every spawn would poison the default spawn pool for anyone the framework declines to place.
---@class marauth_spawn_marker : ENT
ENT.Type = "point"
ENT.Base = "base_point"
ENT.PrintName = "#marauth.ent.marauth_spawn_marker.name"
ENT.Author = "riggs9162"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.Editable = false

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.ent.marauth_spawn_marker.name", "entities.marauth_spawn_marker.name")
end
