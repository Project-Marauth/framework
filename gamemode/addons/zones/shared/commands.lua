marauth.addon:Require("editor")
marauth.addon:Require("zone")

local ZONE = marauth.zone
local boxCorners = {}

local function RequireBuilder(client)
    if ( !ZONE.editor:CanUse(client) ) then
        return "@zones.error.builder"
    end
end

local TYPE_DESCRIPTIONS = {
    box = "@zones.command.zonebox.description",
    sphere = "@zones.command.zonesphere.description",
    pvs = "@zones.command.zonepvs.description",
    trace = "@zones.command.zonetrace.description",
}

local function RegisterCommand(name, description, arguments, callback)
    marauth.command:Add(name, {
        displayName = name,
        description = description,
        category = "@zones.command.category",
        privilege = MARAUTH_PRIV_EDIT_ZONES,
        bAllowConsole = false,
        arguments = arguments or {},
        OnRun = callback,
    })
end

RegisterCommand("zoneeditor", "@zones.command.zoneeditor.description", {}, function(_, client)
    local reason = RequireBuilder(client)
    if ( reason ) then
        return reason
    end

    local payload = { active = true }

    net.Start("marauth.zones.editor.state")
        net.WriteTable(payload)
    net.Send(client)

    return "@zones.command.zoneeditor.opened"
end)

for _, typeName in ipairs({ "box", "sphere", "pvs", "trace" }) do
    local geometryType = typeName
    RegisterCommand("zone" .. typeName, TYPE_DESCRIPTIONS[typeName], {
        { name = "name", type = MARAUTH_TYPE.string },
        { name = "priority", type = MARAUTH_TYPE.number },
        { name = "size", type = MARAUTH_TYPE.number, optional = true },
    }, function(_, client, name, priority, size)
        local reason = RequireBuilder(client)
        if ( reason ) then
            return reason
        end

        local position = client:GetEyeTrace().HitPos
        local spec = {
            name = name,
            type = geometryType,
            priority = priority,
            flags = {},
            data = {},
        }

        if ( geometryType == "box" ) then
            local extent = (size or ZONE:GetTrackingSetting("default_box_extent") * 2) / 2
            spec.mins = position - Vector(extent, extent, extent)
            spec.maxs = position + Vector(extent, extent, extent)
        elseif ( geometryType == "sphere" ) then
            spec.center = position
            spec.radius = size or ZONE:GetTrackingSetting("default_radius")
        else
            spec.origin = position
            spec.radius = size
        end

        local id, errorText = ZONE:Add(client, spec)

        return id and marauth.language:Pack("zones.command.created", name, id) or errorText
    end)
end

RegisterCommand("zoneboxcustom", "@zones.command.zoneboxcustom.description", {
    { name = "name", type = MARAUTH_TYPE.string, optional = true },
    { name = "priority", type = MARAUTH_TYPE.number, optional = true },
}, function(_, client, name, priority)
    local reason = RequireBuilder(client)
    if ( reason ) then
        return reason
    end

    local key = client:SteamID64()
    local position = client:GetEyeTrace().HitPos
    local pending = boxCorners[key]

    if ( !pending or CurTime() - pending.time > 300 ) then
        if ( !name or name == "" ) then
            return "@zones.command.boxcustom.name"
        end

        boxCorners[key] = { name = name, priority = priority or 0, corner = position, time = CurTime() }
        return "@zones.command.boxcustom.first"
    end

    local box = ZONE:MakeBox(pending.corner, position)
    if ( !box ) then
        return "@zones.command.boxcustom.second"
    end

    local id, errorText = ZONE:Add(client, {
        name = pending.name,
        priority = pending.priority,
        type = "box",
        mins = box.mins,
        maxs = box.maxs,
        flags = {},
        data = {},
    })

    if ( id ) then
        boxCorners[key] = nil
    end

    return id and marauth.language:Pack("zones.command.created", pending.name, id) or errorText
end)

RegisterCommand("zoneremove", "@zones.command.zoneremove.description", {
    { name = "identifier", type = MARAUTH_TYPE.string },
}, function(_, client, identifier)
    local bSuccess, reason = ZONE:Remove(client, identifier)
    return bSuccess and "@zones.command.removed" or reason
end)

RegisterCommand("zonepriority", "@zones.command.zonepriority.description", {
    { name = "identifier", type = MARAUTH_TYPE.string },
    { name = "priority", type = MARAUTH_TYPE.number },
}, function(_, client, identifier, priority)
    local current = ZONE.stored[identifier]
    if ( !current ) then
        return "@zones.command.exactId"
    end

    local record = table.Copy(current)
    record.priority = priority
    local bSuccess, reason = ZONE:Update(client, identifier, record)

    return bSuccess and "@zones.command.priority" or reason
end)

RegisterCommand("zonelist", "@zones.command.zonelist.description", {}, function(_, client)
    local reason = RequireBuilder(client)
    if ( reason ) then
        return reason
    end

    local entries = {}
    for id, zone in pairs(ZONE.stored) do
        entries[#entries + 1] = id .. ": " .. zone.name .. " (" .. zone.type .. ")"
    end

    table.sort(entries)
    client:PrintMessage(HUD_PRINTCONSOLE, table.concat(entries, "\n"))

    return marauth.language:Pack("zones.command.listed", #entries)
end)

RegisterCommand("zoneinfo", "@zones.command.zoneinfo.description", {
    { name = "identifier", type = MARAUTH_TYPE.string },
}, function(_, client, identifier)
    local reason = RequireBuilder(client)
    if ( reason ) then
        return reason
    end

    local zone = ZONE.stored[identifier]
    if ( !zone ) then
        return "@zones.command.exactId"
    end

    client:PrintMessage(HUD_PRINTCONSOLE, util.TableToJSON(zone, true))

    return marauth.language:Pack("zones.command.details", zone.name)
end)

RegisterCommand("zonetp", "@zones.command.zonetp.description", {
    { name = "identifier", type = MARAUTH_TYPE.string },
}, function(_, client, identifier)
    ZONE:HandleEditorAction(client, { action = "teleport", zoneId = identifier })
end)

RegisterCommand("zoneclear", "@zones.command.zoneclear.description", {
    { name = "confirm", type = MARAUTH_TYPE.bool, optional = true },
}, function(_, client, bConfirm)
    local reason = RequireBuilder(client)
    if ( reason ) then
        return reason
    end

    if ( !bConfirm ) then
        return "@zones.command.clear.confirm"
    end

    local bSuccess, errorText = marauth.builder:Commit(client, "Clear saved zones", function(layout)
        layout.zones = {}
        return true
    end)

    return bSuccess and "@zones.command.cleared" or errorText
end)

RegisterCommand("zoneconfig", "@zones.command.zoneconfig.description", {
    { name = "key", type = MARAUTH_TYPE.string },
    { name = "value", type = MARAUTH_TYPE.string },
}, function(_, client, key, rawValue)
    local value = tonumber(rawValue)
    if ( key == "use_last_dominant" ) then
        if ( rawValue == "true" ) then
            value = true
        elseif ( rawValue == "false" ) then
            value = false
        end
    end

    local bSuccess, reason = ZONE:SetTrackingSetting(client, key, value)

    return bSuccess and "@zones.command.setting" or reason
end)
