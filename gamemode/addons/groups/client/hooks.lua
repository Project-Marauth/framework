local ADDON = ADDON

--- Adds group invite entries to the scoreboard's player context menu, one per group the local character may recruit into. The server re-validates permission, membership, online-ness, duplicates and the member cap, so this only has to decide what is worth offering.
---@realm client
---@param target Player The player whose row was clicked.
---@param menu Panel The DermaMenu being built.
function ADDON:PlayerScoreboardOptions(target, menu)
    if ( !IsValid(target) or target == marauth.client ) then return end
    if ( !istable(target:GetCharacter()) ) then return end

    local character = marauth.client and marauth.client:GetCharacter()
    if ( !istable(character) ) then return end

    local localCharID = character:GetID()
    local steamID64 = target:SteamID64()

    local candidates = {}
    local groups = character:GetGroups()
    for i = 1, #groups do
        local group = groups[i]
        if ( !group:HasPermission(localCharID, MARAUTH_GROUP_PERM_INVITE) ) then continue end
        if ( group:HasMemberSteamID64(steamID64) ) then continue end

        candidates[#candidates + 1] = group
    end

    if ( #candidates == 0 ) then return end

    --- Adds one entry, disabled when the group cannot take the invite right now.
    ---@realm client
    ---@param parent Panel Menu or submenu to add to.
    ---@param group table Group record.
    ---@param label string Entry label.
    local function addEntry(parent, group, label)
        local bPending = false
        for _, record in pairs(group:GetInvites()) do
            if ( record.steamID64 == steamID64 ) then
                bPending = true
                break
            end
        end

        if ( bPending ) then
            parent:AddOption(marauth.language:Get("groups.invite.pending", label), function() end):SetEnabled(false)
            return
        end

        if ( group:IsFull() ) then
            parent:AddOption(marauth.language:Get("groups.invite.full", label), function() end):SetEnabled(false)
            return
        end

        parent:AddOption(label, function()
            net.Start("marauth.groups.invite")
                net.WriteUInt(group:GetID(), 32)
                net.WriteString(steamID64)
            net.SendToServer()
        end)
    end

    if ( #candidates == 1 ) then
        addEntry(menu, candidates[1], marauth.language:Get("groups.invite.single", candidates[1]:GetName()))
    else
        local submenu = menu:AddSubMenu(marauth.language:Get("groups.invite.submenu"))
        for i = 1, #candidates do
            addEntry(submenu, candidates[i], candidates[i]:GetName())
        end
    end

    menu:AddSpacer()
end
