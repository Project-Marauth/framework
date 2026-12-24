---@class marauth.devload
--- Client half of hot loading an addon: loads what the server names, once each, and asks on joining for what was loaded before.
---@field loaded table<string, boolean> Workshop ids this client has already loaded.
marauth.devload = marauth.devload or {}
marauth.devload.loaded = marauth.devload.loaded or {}

--- Loads every addon in a list the server sent that this client has not loaded yet. Ignored unless the server has development hot loading on.
---@realm client
---@param ids table Workshop ids.
function marauth.devload:HandleAddons(ids)
    if ( !self:IsActive() or !istable(ids) ) then return end

    for i = 1, #ids do
        local id = ids[i]

        if ( isstring(id) and !self.loaded[id] ) then
            self.loaded[id] = true

            self:LoadAddon(id, function(bLoaded, detail)
                if ( bLoaded ) then
                    marauth.util:PrintSuccess("Hot loaded addon " .. id .. ": " .. detail .. " file(s) mounted.")
                else
                    marauth.devload.loaded[id] = nil
                    marauth.util:PrintWarning("Could not hot load addon " .. id .. ": " .. tostring(detail) .. ".")
                end
            end)
        end
    end
end

net.Receive("marauth.devload.addons", function()
    local ids = {}
    for i = 1, net.ReadUInt(16) do
        ids[i] = net.ReadString()
    end

    marauth.devload:HandleAddons(ids)
end)

hook.Add("InitPostEntity", "marauth.devload.addons", function()
    net.Start("marauth.devload.addons")
    net.SendToServer()
end)

--- Runs a loose Lua file the server named from this client's own disk. Ignored unless the server has development hot loading on.
---@realm client
---@param path string Path relative to the game folder.
function marauth.devload:HandleFile(path)
    if ( !self:IsActive() ) then return end

    local bRan, reason = self:RunLooseFile(path)
    if ( bRan ) then
        marauth.util:PrintSuccess("Hot loaded " .. tostring(path) .. ".")
    else
        marauth.util:PrintWarning("Could not hot load " .. tostring(path) .. ": " .. tostring(reason) .. ".")
    end
end

net.Receive("marauth.devload.file", function()
    local path = net.ReadString()

    marauth.devload:HandleFile(path)
end)
