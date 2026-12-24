--- Registers every network string the option service sends or receives.
---@realm server

util.AddNetworkString("marauth.option.changed")
util.AddNetworkString("marauth.option.replay")

marauth.flood:Exempt("marauth.option.changed")
marauth.flood:Exempt("marauth.option.replay")
