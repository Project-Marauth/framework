local ADDON = ADDON

local MAX_VALUE_LENGTH = 96
local MAX_RESULT_LENGTH = 256
local MAX_MESSAGE_LENGTH = 768

--- Bounds activity text and keeps names, arguments and command feedback on one chat line. A phrase reference passes through untouched, since its separators are what the client reads it by.
---@param value any
---@param limit number
---@return string text
local function CleanText(value, limit)
    if ( marauth.language:IsPhrase(value) ) then return value end

    local cleaned = string.gsub(tostring(value), "[%z\1-\31\127]", " ")
    local text = string.Trim(cleaned)

    if ( #text > limit ) then
        return string.sub(text, 1, limit - 3) .. "..."
    end

    return text
end

--- Names the acting account independently of its current character, including console-issued actions.
---@param client Player|nil
---@return string name
local function ActorName(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then
        return "@admin.server.activity.console"
    end

    return CleanText(client:SteamName(), MAX_VALUE_LENGTH)
end

--- Formats resolved arguments rather than the partial names originally typed by the caller.
---@param value any
---@return string text
local function FormatArgument(value)
    if ( isentity(value) ) then
        value = IsValid(value) and value:Nick() or "<disconnected>"
    elseif ( istable(value) ) then
        value = isfunction(value.GetName) and value:GetName() or "<value>"
    end

    local text = CleanText(value, MAX_VALUE_LENGTH)

    if ( isstring(value) ) then
        return '"' .. text .. '"'
    end

    return text
end

--- Relays executed admin-tier commands only to accounts inheriting the admin tier, including the actor when eligible. A command that sets `bNoActivity` is skipped, for systems such as moderation that write their own line in the feed however an action was taken.
---@realm server
---@param caller Player|nil
---@param def table Command definition.
---@param values table Resolved command arguments.
---@param result any Caller feedback; may describe a refusal or queued work rather than a completed action.
---@param activityText? string|boolean Actor-relative sentence, or true to use the handler's completed-action feedback.
function ADDON:PostPlayerRunCommand(caller, def, values, result, activityText)
    if ( !istable(def) or isstring(def.chatClass) or def.bNoActivity ) then return end
    if ( def.minAccess != "admin" and def.minAccess != "superadmin" and !def.bAdminOnly and !def.bSuperAdminOnly ) then return end

    local receivers = {}

    for _, listener in player.Iterator() do
        if ( IsValid(listener) and listener:IsAdmin() ) then
            receivers[#receivers + 1] = listener
        end
    end

    if ( #receivers == 0 ) then return end

    if ( isstring(result) ) then
        result = marauth.language:Translate(result)
    end

    if ( activityText == true and isstring(result) ) then
        net.Start("marauth.admin.activity")
            net.WriteString("admin.server.activity.action")
            net.WriteTable({ ActorName(caller), CleanText(result, MAX_MESSAGE_LENGTH), true }, true)
        net.Send(receivers)

        return
    end

    if ( isstring(activityText) and activityText != "" and result != false ) then
        net.Start("marauth.admin.activity")
            net.WriteString("admin.server.activity.action")
            net.WriteTable({ ActorName(caller), CleanText(activityText, MAX_MESSAGE_LENGTH), false }, true)
        net.Send(receivers)

        return
    end

    local arguments = {}

    for i = 1, #def.arguments do
        local value = values and values[i]

        if ( value != nil ) then
            arguments[#arguments + 1] = FormatArgument(value)
        end
    end

    local bArgs = #arguments > 0
    local form = bArgs and "admin.server.activity.ran.args" or "admin.server.activity.ran"
    local parts = { ActorName(caller), def.name }

    if ( bArgs ) then
        parts[#parts + 1] = CleanText(table.concat(arguments, " "), MAX_MESSAGE_LENGTH)
    end

    if ( isstring(result) and result != "" ) then
        parts[#parts + 1] = CleanText(result, MAX_RESULT_LENGTH)
        form = bArgs and "admin.server.activity.ran.args.result" or "admin.server.activity.ran.result"
    elseif ( result == false ) then
        form = bArgs and "admin.server.activity.ran.args.refused" or "admin.server.activity.ran.refused"
    end

    net.Start("marauth.admin.activity")
        net.WriteString(form)
        net.WriteTable(parts, true)
    net.Send(receivers)
end
