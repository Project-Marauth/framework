local ADDON = ADDON

require("reqwest")

MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK = ""

function ADDON:FormatStack(stack)
    --[[
    [1]:
            ["File"]	=	[C]
            ["Function"]	=	pcall
            ["Line"]	=	-1
    [2]:
            ["File"]	=	gamemodes/marauth/gamemode/src/boot/sh_file.lua
            ["Function"]	=	dispatch
            ["Line"]	=	38
    [3]:
            ["File"]	=	gamemodes/marauth/gamemode/src/boot/sh_file.lua
            ["Function"]	=	Include
            ["Line"]	=	334
    [4]:
            ["File"]	=	gamemodes/marauth/gamemode/src/services/addon/sh_addon.lua
            ["Function"]	=	loadDirectoryAddon
            ["Line"]	=	103
    [5]:
            ["File"]	=	gamemodes/marauth/gamemode/src/services/addon/sh_addon.lua
            ["Function"]	=	Include
            ["Line"]	=	160
    [6]:
            ["File"]	=	gamemodes/marauth/gamemode/src/hooks/sh_hooks.lua
            ["Function"]	=
            ["Line"]	=	13
    ]]

    local output = ""
    for i = 1, #stack do
        local entry = stack[i]
        output = output .. string.format(
            "%d. %s - %s:%d\n",
            i,
            "",
            (entry.File or "unknown"),
            (entry.Line or "?")
        )
    end

    return output
end

function ADDON:OnClientLuaError(error, client, stack, name)
    if ( !game.IsDedicated() ) then return end
    if ( !isstring(MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK) or MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK == "" ) then return end
    if ( !IsValid(client) ) then return end
    if ( ( client.discordErrorLoggerNext or 0 ) > CurTime() ) then return end

    client.discordErrorLoggerNext = CurTime() + 5

    local stackText = ""

    if ( stack[1] != nil ) then
        stackText = stackText .. "\n```lua\n"
        stackText = stackText .. ADDON:FormatStack(stack)
        stackText = stackText .. "```"
    end

    local TEMPLATE_DISCORD_EMBED = {
        ["username"] = "Lua Error Runtime Reporter",
        ["embeds"] = {
            {
                ["description"] = "```lua\n" .. error .. "\n```" .. stackText,
                ["color"] = "16767817",
                ["footer"] = {
                    ["text"] = client:SteamName() .. " (" .. client:SteamID64() .. ")"
                }
            }
        }
    }

    if ( name != "ERROR" ) then
        TEMPLATE_DISCORD_EMBED.embeds[1].footer.text = TEMPLATE_DISCORD_EMBED.embeds[1].footer.text .. " - " .. name
    end

    reqwest({
        method = "POST",
        url = MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK,
        timeout = 30,
        body = util.TableToJSON(TEMPLATE_DISCORD_EMBED), -- https://discord.com/developers/docs/resources/webhook#execute-webhook
        type = "application/json",

        headers = {
            ["User-Agent"] = "My User Agent", -- This is REQUIRED to dispatch a Discord webhook
        },

        success = function(status, body, headers)
        end,

        failed = function(err, errExt)
            print("Error: " .. err .. " (" .. errExt .. ")")
        end
    })
end

function ADDON:OnLuaError(strError, realm, stack, addonTitle, addonID)
    if ( !game.IsDedicated() ) then return end
    if ( !isstring(MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK) or MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK == "" ) then return end

    local TEMPLATE_DISCORD_EMBED = {
        ["username"] = "Lua Error Runtime Reporter",
        ["embeds"] = {
            {
                ["description"] = "```lua\n" .. strError .. "\n```",
                ["color"] = "4842239",
            }
        }
    }

    if (addonTitle and addonID) then
        TEMPLATE_DISCORD_EMBED.embeds[1].footer = {
            ["text"] = addonTitle .. " (" .. addonID .. ")"
        }
    end

    local stackText = ""

    if ( stack[1] != nil ) then
        stackText = stackText .. "\n```lua\n"
        stackText = stackText .. ADDON:FormatStack(stack)
        stackText = stackText .. "```"
    end

    TEMPLATE_DISCORD_EMBED.embeds[1].description = TEMPLATE_DISCORD_EMBED.embeds[1].description .. stackText

    reqwest({
        method = "POST",
        url = MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK,
        timeout = 30,
        body = util.TableToJSON(TEMPLATE_DISCORD_EMBED), -- https://discord.com/developers/docs/resources/webhook#execute-webhook
        type = "application/json",

        headers = {
            ["User-Agent"] = "My User Agent", -- This is REQUIRED to dispatch a Discord webhook
        },

        success = function(status, body, headers)
        end,

        failed = function(err, errExt)
            print("Error: " .. err .. " (" .. errExt .. ")")
        end
    })
end
