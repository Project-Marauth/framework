--- Registers every network string the radio addon sends or receives.
---@realm server

util.AddNetworkString("marauth.radio.frequency")
util.AddNetworkString("marauth.radio.incoming")
util.AddNetworkString("marauth.radio.open")
util.AddNetworkString("marauth.radio.toggle")
util.AddNetworkString("marauth.radio.transmit")

marauth.flood:Exempt("marauth.radio.transmit")
