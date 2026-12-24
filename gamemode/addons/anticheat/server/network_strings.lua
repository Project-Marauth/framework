--- Registers every network string the anticheat addon sends or receives.
---@realm server

util.AddNetworkString("marauth.anticheat.dismiss")
util.AddNetworkString("marauth.anticheat.exempt")
util.AddNetworkString("marauth.anticheat.identify")
util.AddNetworkString("marauth.anticheat.identity")
util.AddNetworkString("marauth.anticheat.link")
util.AddNetworkString("marauth.anticheat.mint")
util.AddNetworkString("marauth.anticheat.request")
util.AddNetworkString("marauth.anticheat.result")
util.AddNetworkString("marauth.anticheat.sync")
util.AddNetworkString("marauth.anticheat.toggle")

marauth.flood:Exempt("marauth.anticheat.identity")
