--- Registers every network string the animation service sends or receives.
---@realm server

util.AddNetworkString("marauth.animation.flinch")
util.AddNetworkString("marauth.animation.raiseTap")
util.AddNetworkString("marauth.animation.refresh")
util.AddNetworkString("marauth.animation.refreshAll")

marauth.flood:Exempt("marauth.animation.raiseTap")
