--- Client-side network handlers for the director addon.

net.Receive("marauth.director.cutscene.start", function()
    local bCompressed = net.ReadBool()
    local serialised = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        serialised = util.Decompress(serialised)
    end

    serialised = sfs.decode(serialised)
    if ( !istable(serialised) ) then return end

    local cutscene = marauth.director:DeserializeCutscene(serialised)
    if ( !istable(cutscene) ) then return end

    marauth.director:Play(cutscene)
end)

net.Receive("marauth.director.cutscene.stop", function()
    marauth.director:Stop(false)
end)

-- Editor inbound --------------------------------------------------------------

---@class marauth.director.editor
--- Client-side cutscene editor state populated by inbound director network acks.
---@field summaries table List of lightweight cutscene summaries received from the server.
marauth.director.editor = marauth.director.editor or {}
marauth.director.editor.summaries = marauth.director.editor.summaries or {}

net.Receive("marauth.director.editor.list.ack", function()
    local bCompressed = net.ReadBool()
    local summaries = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        summaries = util.Decompress(summaries)
    end

    summaries = sfs.decode(summaries)
    if ( !istable(summaries) ) then return end

    marauth.director.editor.summaries = summaries
    hook.Run("DirectorEditorListChanged", summaries)
end)

net.Receive("marauth.director.editor.load.ack", function()
    local bCompressed = net.ReadBool()
    local serialised = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        serialised = util.Decompress(serialised)
    end

    serialised = sfs.decode(serialised)
    if ( !istable(serialised) ) then return end

    local cutscene = marauth.director:DeserializeCutscene(serialised)
    if ( !istable(cutscene) ) then return end

    hook.Run("DirectorEditorLoaded", cutscene)
end)

net.Receive("marauth.director.editor.deleted", function()
    local id = net.ReadString()
    if ( !isstring(id) ) then return end

    hook.Run("DirectorEditorDeleted", id)
end)
