--- Registers every network string the chat service sends or receives.
---@realm server

util.AddNetworkString("marauth.chat.connection")
util.AddNetworkString("marauth.chat.message")
util.AddNetworkString("marauth.chat.send")
util.AddNetworkString("marauth.chat.typing")
util.AddNetworkString("marauth.command.error")

marauth.flood:Exempt("marauth.chat.typing")
