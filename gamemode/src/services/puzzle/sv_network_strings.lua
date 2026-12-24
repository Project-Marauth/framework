--- Registers every network string the puzzle service sends or receives.
---@realm server

util.AddNetworkString("marauth.puzzle.cancel")
util.AddNetworkString("marauth.puzzle.close")
util.AddNetworkString("marauth.puzzle.move")
util.AddNetworkString("marauth.puzzle.open")
util.AddNetworkString("marauth.puzzle.update")

marauth.flood:Exempt("marauth.puzzle.cancel")
marauth.flood:Exempt("marauth.puzzle.move")
