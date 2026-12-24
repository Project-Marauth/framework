--- Registers every network string the quiz service sends or receives.
---@realm server

util.AddNetworkString("marauth.quiz.begin")
util.AddNetworkString("marauth.quiz.cancel")
util.AddNetworkString("marauth.quiz.open")
util.AddNetworkString("marauth.quiz.questions")
util.AddNetworkString("marauth.quiz.request")
util.AddNetworkString("marauth.quiz.result")
util.AddNetworkString("marauth.quiz.submit")

marauth.flood:Exempt("marauth.quiz.cancel")
