--- Registers every network string the spawnmenu addon sends or receives.
---@realm server

util.AddNetworkString("marauth.duplicator.arm")
util.AddNetworkString("marauth.duplicator.copied")
util.AddNetworkString("marauth.duplicator.transport")
util.AddNetworkString("marauth.spawnmenu.give.item")
util.AddNetworkString("marauth.spawnmenu.lootables")
util.AddNetworkString("marauth.spawnmenu.lootables.request")
util.AddNetworkString("marauth.spawnmenu.spawn.item")

marauth.flood:Exempt("marauth.duplicator.arm")
