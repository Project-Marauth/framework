--- The "Main menu" button at the foot of the F1 rail: asks for confirmation, then has the server put the local player's character down and return them to character selection.
---@realm client

--- Phrase key of the warning sentence in the confirmation body, shown under the character's name.
local LEAVE_WARNING = "character.leave.warning"

--- Asks the server to return the local player to the main menu. The server checks again and answers a refusal with a notification.
---@realm client
function marauth.character:RequestLeave()
    net.Start("marauth.character.leave")
    net.SendToServer()
end

--- Opens the confirmation for returning to the main menu, or says why the player cannot leave their character right now. Nothing is sent unless the confirming action is picked.
---@realm client
---@return Panel|nil modal The confirmation, or nil when leaving was refused.
function marauth.character:PromptLeave()
    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return nil end

    local bAllowed, reason = self:CanLeave(client)
    if ( !bAllowed ) then
        if ( isstring(reason) ) then
            client:EmitSound("buttons/button10.wav", 75, 100, 0.4)
            client:Notify(reason, MARAUTH_TYPE_NOTICE)
        end

        return nil
    end

    local character = client:GetCharacter()
    local body = marauth.language:Get("character.leave.body", character:GetName(), marauth.language:Get(LEAVE_WARNING))

    return marauth.kit.Confirm(marauth.language:Get("character.leave.title"), body, marauth.language:Get("character.leave.confirm"), MARAUTH_COLOR_ERROR, function()
        marauth.character:RequestLeave()
    end)
end

hook.Add("CreateTabButtons", "marauth.tab.buttons.leave", function(buttons)
    buttons[#buttons + 1] = {
        title = "@character.leave.tab",
        description = "@character.leave.description",
        icon = "icon16/door_out.png",
        glyph = "log-out",
        bBottom = true,
        order = 100,
        action = function()
            marauth.character:PromptLeave()
        end,
    }
end)
