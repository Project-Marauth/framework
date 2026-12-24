---@class marauth.director.browser : DPanel
--- Left-side cutscene browser panel. Lists every cutscene known to the server, plus +New / Delete / Play / Reload controls. Selection drives the rest of the editor.
local PANEL = {}

--- Builds the browser's title, toolbar, list, and play controls, then requests the cutscene list.
---@realm client
function PANEL:Init()
    self:DockPadding(6, 6, 6, 6)

    self.title = vgui.Create("marauth.text", self)
    self.title:Dock(TOP)
    self.title:DockMargin(0, 0, 0, 4)
    self.title:SetFont("marauth.director.title")
    self.title:SetTextColor(MARAUTH_COLOR_WHITE)
    self.title:SetText(marauth.language:Get("director.browser.title"))
    self.title:SetTall(20)

    self.toolbar = vgui.Create("DPanel", self)
    self.toolbar:Dock(TOP)
    self.toolbar:DockMargin(0, 0, 0, 4)
    self.toolbar:SetTall(22)
    self.toolbar.Paint = function() end

    self.btnNew    = self:CreateToolButton(marauth.language:Get("director.browser.new"),   function() self:OnNewClicked()    end, 56)
    self.btnDelete = self:CreateToolButton(marauth.language:Get("director.delete"),  function() self:OnDeleteClicked() end, 56)
    self.btnReload = self:CreateToolButton(marauth.language:Get("director.browser.reload"),  function() self:OnReloadClicked() end, 56)

    self.list = vgui.Create("DListView", self)
    self.list:Dock(FILL)
    self.list:SetMultiSelect(false)
    self.list:AddColumn(marauth.language:Get("director.browser.column.id"))
    self.list:AddColumn(marauth.language:Get("director.common.duration")):SetFixedWidth(56)

    self.list.OnRowSelected = function(_, _, row)
        local id = row:GetValue(1)
        if ( !isstring(id) ) then return end

        self:OnSelected(id)
    end

    self.playRow = vgui.Create("DPanel", self)
    self.playRow:Dock(BOTTOM)
    self.playRow:DockMargin(0, 4, 0, 0)
    self.playRow:SetTall(22)
    self.playRow.Paint = function() end

    self.btnPlaySelf = self:CreatePlayButton(marauth.language:Get("director.browser.play.self"),      "self")
    self.btnPlayAll  = self:CreatePlayButton(marauth.language:Get("director.browser.play.broadcast"), "broadcast")

    hook.Add("DirectorEditorListChanged", "marauth.director.browser.refresh." .. self:GetName(), function(summaries)
        if ( !IsValid(self) ) then return end

        self:Populate(summaries)
    end)

    hook.Add("DirectorEditorDeleted", "marauth.director.browser.delete." .. self:GetName(), function()
        if ( !IsValid(self) ) then return end

        net.Start("marauth.director.editor.list")
        net.SendToServer()
    end)

    net.Start("marauth.director.editor.list")
    net.SendToServer()
end

--- Creates a docked toolbar button on the browser.
---@realm client
---@param label string The button caption.
---@param onClick function The DoClick handler.
---@param width? number The button width in pixels (default 56).
---@return Panel button The created button panel.
function PANEL:CreateToolButton(label, onClick, width)
    local btn = vgui.Create("marauth.button.general", self.toolbar)
    btn:Dock(LEFT)
    btn:SetContentXPadding(2)
    btn:SetContentYPadding(2)
    btn:SetFont("marauth.director.body")
    btn:SetTextColor(MARAUTH_COLOR_WHITE)
    btn:SetText(label)
    btn:SetWide(width or 56)
    btn.DoClick = onClick

    return btn
end

--- Creates a play button that requests playback of the selected cutscene for the given target.
---@realm client
---@param label string The button caption.
---@param target string The playback target ("self" or "broadcast").
---@return Panel button The created button panel.
function PANEL:CreatePlayButton(label, target)
    local btn = vgui.Create("marauth.button.general", self.playRow)
    btn:Dock(LEFT)
    btn:SetContentXPadding(2)
    btn:SetContentYPadding(2)
    btn:SetFont("marauth.director.body")
    btn:SetTextColor(MARAUTH_COLOR_WHITE)
    btn:SetText(label)

    btn.DoClick = function()
        local id = self:GetSelectedID()
        if ( !id ) then return end

        local request = { id = id, target = target }

        net.Start("marauth.director.editor.play")
            net.WriteTable(request)
        net.SendToServer()
    end

    return btn
end

--- Rebuilds the list from cutscene summaries and restores the previous (or first) selection.
---@realm client
---@param summaries table Array of cutscene summary tables ({ id, duration }).
function PANEL:Populate(summaries)
    self.list:Clear()

    if ( !istable(summaries) ) then return end

    for i = 1, #summaries do
        local entry = summaries[i]
        local row = self.list:AddLine(entry.id, string.format("%.2fs", entry.duration or 0))
        row.summary = entry
    end

    local desired = ( marauth.director.editorState and marauth.director.editorState.lastID ) or summaries[1] and summaries[1].id
    if ( desired ) then
        self:SelectByID(desired)
    end
end

--- Returns the id of the currently selected cutscene row, if any.
---@realm client
---@return string|nil id The selected cutscene id, or nil when nothing is selected.
function PANEL:GetSelectedID()
    local _, row = self.list:GetSelectedLine()
    if ( !IsValid(row) ) then return nil end

    return row:GetValue(1)
end

--- Selects the row with the given id and triggers its load.
---@realm client
---@param id string The cutscene id to select.
function PANEL:SelectByID(id)
    if ( !isstring(id) ) then return end

    for _, row in pairs(self.list:GetLines()) do
        if ( row:GetValue(1) == id ) then
            self.list:SelectItem(row)
            return
        end
    end
end

--- Requests the server to load the selected cutscene into the editor.
---@realm client
---@param id string The selected cutscene id.
function PANEL:OnSelected(id)
    net.Start("marauth.director.editor.load")
        net.WriteString(id)
    net.SendToServer()
end

--- Prompts for a new cutscene id, creates it, and auto-saves it to disk.
---@realm client
function PANEL:OnNewClicked()
    Derma_StringRequest(marauth.language:Get("director.browser.new.title"), marauth.language:Get("director.browser.new.body"), "",
        function(text)
            if ( !isstring(text) or text == "" ) then return end

            local cutscene = marauth.director:NewCutscene(text)
            hook.Run("DirectorEditorLoaded", cutscene)

            local payload = marauth.director:SerializeCutscene(cutscene)

            net.Start("marauth.director.editor.save")
                net.WriteTable(payload)
            net.SendToServer()
        end)
end

--- Confirms and requests deletion of the selected cutscene.
---@realm client
function PANEL:OnDeleteClicked()
    local id = self:GetSelectedID()
    if ( !id ) then return end

    Derma_Query(marauth.language:Get("director.browser.delete.body", id), marauth.language:Get("director.browser.delete.title"),
        marauth.language:Get("director.delete"), function()
            net.Start("marauth.director.editor.delete")
                net.WriteString(id)
            net.SendToServer()
        end,
        marauth.language:Get("director.common.cancel"))
end

--- Re-requests the cutscene list from the server.
---@realm client
function PANEL:OnReloadClicked()
    net.Start("marauth.director.editor.list")
    net.SendToServer()
end

--- Removes the panel's hooks when it is destroyed.
---@realm client
function PANEL:OnRemove()
    hook.Remove("DirectorEditorListChanged", "marauth.director.browser.refresh." .. self:GetName())
    hook.Remove("DirectorEditorDeleted",     "marauth.director.browser.delete." .. self:GetName())
end

--- Paints the panel's dark background.
---@realm client
---@param w number The panel width in pixels.
---@param h number The panel height in pixels.
function PANEL:Paint(w, h)
    marauth.render().Rect(0, 0, w, h):Color(20, 20, 24, 230):Draw()
end

vgui.Register("marauth.director.browser", PANEL, "DPanel")
