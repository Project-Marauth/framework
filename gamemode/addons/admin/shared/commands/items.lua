--- Staff item-catalog commands with bounded output and exact definition lookups.
---@realm shared

local PAGE_SIZE = 10

marauth.command:Add("itemlognote", {
    displayName = "@admin.commands.itemlognote.name",
    description = "@admin.commands.itemlognote.description",
    category = "@admin.shared.category.inventory",
    arguments = {
        { name = "@admin.commands.arg.note", type = MARAUTH_TYPE.text },
    },
    CanRun = function(def, caller)
        if ( !IsValid(caller) ) then return false, marauth.language:Pack("admin.commands.itemlognote.console") end
        if ( caller:HasPrivilege(MARAUTH_PRIV_NOCLIP) or caller:HasPrivilege(MARAUTH_PRIV_SPAWN_ITEM) ) then return true end

        return false, marauth.language:Pack("admin.commands.itemlognote.permission")
    end,
    OnRun = function(def, caller, note)
        local logs = marauth.admin.logs
        if ( !istable(logs) or !isfunction(logs.Add) ) then return marauth.language:Pack("admin.commands.itemlognote.unavailable") end

        note = logs:ScrubText(string.Trim(tostring(note or "")))
        if ( note == "" ) then return marauth.language:Pack("admin.commands.itemlognote.empty") end

        local payload = logs:Snapshot(caller)
        payload.note = note
        logs:Add("item_log_note", payload)

        return marauth.language:Pack("admin.commands.itemlognote.recorded")
    end,
})

marauth.command:Add("itemlist", {
    displayName = "@admin.commands.itemlist.name",
    description = "@admin.commands.itemlist.description",
    category = "@admin.shared.category.inventory",
    bAdminOnly = true,
    arguments = {
        { name = "@admin.commands.arg.filter", type = MARAUTH_TYPE.string, optional = true, default = "*" },
        { name = "@admin.commands.arg.page", type = MARAUTH_TYPE.number, min = 1, decimals = 0, optional = true, default = 1 },
    },
    OnRun = function(def, caller, filter, page)
        filter = string.lower(filter or "*")
        page = page or 1

        local matches = {}
        for id, definition in pairs(marauth.item:GetAll()) do
            if ( rawget(definition, "isBase") != true and (filter == "*" or string.find(string.lower(id), filter, 1, true)
                or string.find(string.lower(definition.name or id), filter, 1, true)) ) then
                matches[#matches + 1] = definition
            end
        end

        table.sort(matches, function(a, b) return a.id < b.id end)

        if ( #matches == 0 ) then return marauth.language:Pack("admin.commands.itemlist.none") end

        local pages = math.ceil(#matches / PAGE_SIZE)
        if ( page > pages ) then return marauth.language:Pack("admin.commands.itemlist.page", pages) end

        local lines = { marauth.language:Pack("admin.commands.itemlist.header", #matches, page, pages) }
        for i = (page - 1) * PAGE_SIZE + 1, math.min(page * PAGE_SIZE, #matches) do
            local definition = matches[i]
            lines[#lines + 1] = definition.id .. " - " .. (definition.name or definition.id)
        end

        for i = 1, #lines do lines[i] = marauth.language:Translate(lines[i]) end

        return table.concat(lines, "\n")
    end,
})

marauth.command:Add("iteminfo", {
    displayName = "@admin.commands.iteminfo.name",
    description = "@admin.commands.iteminfo.description",
    category = "@admin.shared.category.inventory",
    bAdminOnly = true,
    arguments = {
        { name = "@admin.commands.arg.item", type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, class)
        local definition = marauth.item:Get(class) or marauth.item:Get(string.lower(class))
        if ( !istable(definition) or rawget(definition, "isBase") == true ) then
            return marauth.language:Pack("admin.commands.iteminfo.unknown")
        end

        return marauth.language:Get("admin.commands.iteminfo.summary",
            definition.name or definition.id, definition.id, marauth.item:GetCategoryLabel(definition.category),
            definition.width or 1, definition.height or 1, definition.maxStack == 0 and "@admin.commands.common.unlimited" or tostring(definition.maxStack or 1),
            definition.equipSlot or "@admin.commands.common.none", definition.apparelSlot or "@admin.commands.common.none")
    end,
})
