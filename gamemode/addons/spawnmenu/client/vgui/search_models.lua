--- Spawnmenu search providers for props, entities, vehicles, NPCs, and weapons. Builds an in-memory model index then registers a `search.AddProvider` for each list.
---@realm client

local sbox_search_maxresults = CreateClientConVar("sbox_search_maxresults", "1024", true, false, "The maximum amount of results the spawnmenu search should show.", 1024)

local totalCalls = 0
local expectedCalls = 1
local queuedSearch = {}

--- Recursively indexes files under a folder, queuing subfolders for later passes and updating the indexing progress notification.
---@realm client
---@param tab table Destination list that matching file paths are appended to.
---@param folder string Folder path to search, with a trailing slash.
---@param extension string File extension to match, e.g. ".mdl".
---@param path string Search path identifier, e.g. "GAME".
local function GetAllFiles(tab, folder, extension, path)
    totalCalls = totalCalls + 1

    local files, folders = file.Find(folder .. "*", path)
    if ( !files ) then return end

    for _, v in ipairs(files) do
        if ( v:EndsWith(extension) ) then
            table.insert(tab, (folder .. v):lower())
        end
    end

    for _, v in ipairs(folders) do
        expectedCalls = expectedCalls + 1
        table.insert(queuedSearch, { tab, folder .. v .. "/", extension, path })
    end

    notification.AddProgress("SandboxSearchIndexing", "#spawnmenu.searchindex", totalCalls / expectedCalls)
    if ( totalCalls >= expectedCalls ) then notification.Kill("SandboxSearchIndexing") end
end

hook.Add("Think", "marauth.spawnmenu.QueuedSearch", function()
    if ( #queuedSearch < 1 ) then return end

    local call = queuedSearch[1]
    GetAllFiles(unpack(call))
    table.remove(queuedSearch, 1)

    if ( !timer.Exists("search_models_update") or #queuedSearch < 1 ) then
        timer.Create("search_models_update", 1, 1, function() hook.Run("SearchUpdate") end)
    end
end)

local model_list = nil
search.AddProvider(function(str)
    if ( model_list == nil ) then
        model_list = {}
        GetAllFiles(model_list, "models/", ".mdl", "GAME")
    end

    local models = {}

    for _, v in ipairs(model_list) do
        local modelpath = v
        if ( modelpath:StartsWith("models/") and modelpath:EndsWith(".mdl") and !str:EndsWith(".mdl") ) then
            modelpath = modelpath:sub(8, modelpath:len() - 4)
        end

        if ( modelpath:find(str, nil, true) ) then
            if ( IsUselessModel(v) ) then continue end

            table.insert(models, {
                text  = v:GetFileFromFilename(),
                func  = function() RunConsoleCommand("gm_spawn", v) end,
                icon  = spawnmenu.CreateContentIcon("model", g_SpawnMenu.SearchPropPanel, { model = v }),
                words = { v },
            })
        end

        if ( #models >= sbox_search_maxresults:GetInt() / 2 ) then break end
    end

    return models
end, "props")

hook.Add("GameContentChanged", "marauth.spawnmenu.ResetModelSearchCache", function()
    model_list = nil
    totalCalls = 0
    expectedCalls = 1
    queuedSearch = {}
end)

--- Registers a spawnmenu search provider that matches entries from a global list by print name or class name.
---@realm client
---@param listname string Name of the `list.Get` list to search, e.g. "SpawnableEntities".
---@param ctype string Scripted entity type used for the content icon, e.g. "entity".
---@param stype string Search provider type tag, e.g. "entities".
local function AddSearchProvider(listname, ctype, stype)
    search.AddProvider(function(str)
        local results = {}
        local entities = {}

        for k, v in pairs(list.Get(listname)) do
            if ( !istable(v) ) then continue end
            if ( listname == "Weapon" and !v.Spawnable ) then continue end

            v.ClassName = k
            v.PrintName = v.PrintName or v.Name
            v.ScriptedEntityType = ctype
            table.insert(entities, v)
        end

        for _, v in ipairs(entities) do
            local name = v.PrintName
            local nameClass = v.ClassName
            if ( !isstring(name) and !isstring(nameClass) ) then continue end

            if ( (isstring(name) and name:lower():find(str, nil, true)) or (isstring(nameClass) and nameClass:lower():find(str, nil, true)) ) then
                local contentIconData = {
                    nicename  = v.PrintName or v.ClassName,
                    spawnname = v.ClassName,
                    material  = "entities/" .. v.ClassName .. ".png",
                    admin     = v.AdminOnly,
                }

                if ( listname == "NPC" ) then contentIconData.weapon = v.Weapons end

                table.insert(results, {
                    text  = v.PrintName or v.ClassName,
                    icon  = spawnmenu.CreateContentIcon(v.ScriptedEntityType or "entity", nil, contentIconData),
                    words = { v },
                })
            end

            if ( #results >= sbox_search_maxresults:GetInt() / 4 ) then break end
        end

        table.SortByMember(results, "text", true)

        return results
    end, stype)
end

AddSearchProvider("SpawnableEntities", "entity",  "entities")
AddSearchProvider("Vehicles",          "vehicle", "vehicles")
AddSearchProvider("NPC",               "npc",     "npcs")
AddSearchProvider("Weapon",            "weapon",  "weapons")
