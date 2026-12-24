DeriveGamemode("base")

marauth = marauth or {}

AddCSLuaFile("src/boot/boot.lua")
include("src/boot/boot.lua")

AddCSLuaFile("src/boot.lua")
include("src/boot.lua")

widgets.PlayerTick = nil
widgets.RenderMe = nil

hook.Remove("OnEntityCreated", "CreateWidgets")
hook.Remove("PlayerTick", "TickWidgets")
hook.Remove("EntityRemoved", "RemoveWidgets")
