--- Registers every network string the reload service sends or receives.
---@realm server

util.AddNetworkString("marauth.devload.addons")
util.AddNetworkString("marauth.devload.file")
util.AddNetworkString("marauth.reload.changes")
util.AddNetworkString("marauth.reload.query")

marauth.flood:Exempt("marauth.reload.query")
