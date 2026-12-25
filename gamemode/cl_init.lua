DeriveGamemode("base")

marauth = marauth or {}

include("src/boot/boot.lua")
include("src/boot.lua")

widgets.PlayerTick = nil
widgets.RenderMe = nil

hook.Remove("OnEntityCreated", "CreateWidgets")
hook.Remove("PlayerTick", "TickWidgets")
hook.Remove("PostDrawEffects", "RenderWidgets")
hook.Remove("EntityRemoved", "RemoveWidgets")

-- Is it really that time again...
