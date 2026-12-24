--- Client-side chat hooks: broadcasts typing state to the server as the chatbox opens and closes. Voice mode (the cycle key, its concommand, and the HUD badge) lives in `src/services/voice/cl_mode.lua`.
---@realm client

hook.Add("StartChat", "marauth.chat.typingStart", function()
    net.Start("marauth.chat.typing")
        net.WriteBool(true)
    net.SendToServer()
end)

hook.Add("FinishChat", "marauth.chat.typingFinish", function()
    net.Start("marauth.chat.typing")
        net.WriteBool(false)
    net.SendToServer()
end)
