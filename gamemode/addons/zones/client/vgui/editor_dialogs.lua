local EDITOR = marauth.zone.editor

--- Draws readable monochrome type with a soft offset shadow against the world.
---@param text string
---@param font string
---@param x number
---@param y number
---@param color Color
---@param horizontal? number
---@param vertical? number
function EDITOR:DrawTextShadow(text, font, x, y, color, horizontal, vertical)
    return marauth.builder.creativeUI.DrawTextShadow(text, font, x, y, color, horizontal, vertical)
end

--- Releases open prompts and menus with the editor when Build Mode ends.
---@param panel Panel
---@return Panel
function EDITOR:TrackDialog(panel)
    self.dialogs = self.dialogs or {}
    self.dialogs[panel] = true
    local onRemove = panel.OnRemove
    panel.OnRemove = function(target)
        self.dialogs[target] = nil

        if ( isfunction(onRemove) ) then
            onRemove(target)
        end
    end

    return panel
end

--- Creates a monochrome context menu shared with the creative workspace.
---@return Panel
function EDITOR:CreateMenu()
    return self:TrackDialog(marauth.builder.creativeUI.StyleMenu(DermaMenu()))
end

--- Prompts for authored text or structured JSON using the cinematic creative presentation.
---@param title string
---@param subtitle string
---@param defaultValue string
---@param callback function
function EDITOR:PromptForText(title, subtitle, defaultValue, callback)
    local ui = marauth.builder.creativeUI
    local bMultiline = string.find(defaultValue or "", "\n", 1, true) != nil
    local window = self:TrackDialog(ui.Modal(title, ScreenScale(bMultiline and 245 or 210), ScreenScale(bMultiline and 145 or 100)))
    ui.Body(window, subtitle)

    local entry = window:Add("DTextEntry")
    entry:Dock(TOP)
    entry:DockMargin(0, ScreenScale(6), 0, ScreenScale(8))
    entry:SetTall(ScreenScale(bMultiline and 64 or 14))
    entry:SetMultiline(bMultiline)
    entry:SetText(defaultValue or "")
    ui.StyleEntry(entry)
    entry:RequestFocus()

    local actions = window:Add("EditablePanel")
    actions:Dock(BOTTOM)
    actions:SetTall(ScreenScale(15))
    local cancel = actions:Add("marauth.builder.action")
    cancel:Dock(LEFT)
    cancel:SetAction(marauth.language:Get("zones.common.cancel"))

    cancel:SetCallback(function()
        window:Close()
    end)

    local apply = actions:Add("marauth.builder.action")
    apply:Dock(RIGHT)
    apply:SetAction(marauth.language:Get("zones.common.apply"))

    apply:SetCallback(function()
        local value = entry:GetValue()
        window:Close()

        if ( isfunction(callback) ) then
            callback(value)
        end
    end)

    if ( !bMultiline ) then
        entry.OnEnter = function()
            apply:DoClick()
        end
    end
end

--- Presents authoring choices without native boxes or colored panel chrome.
---@param body string
---@param title string
---@param ... any Alternating choice labels and callbacks.
function EDITOR:Query(body, title, ...)
    local ui = marauth.builder.creativeUI
    local window = self:TrackDialog(ui.Modal(title, ScreenScale(220), ScreenScale(100)))
    ui.Body(window, body)

    local actions = window:Add("DIconLayout")
    actions:Dock(BOTTOM)
    actions:SetTall(ScreenScale(20))
    actions:SetSpaceX(ScreenScale(12))
    actions:SetSpaceY(ScreenScale(2))
    local options = { ... }

    for i = 1, select("#", ...), 2 do
        local label = options[i]
        local callback = options[i + 1]
        local button = actions:Add("marauth.builder.action")
        button:SetAction(label)

        button:SetCallback(function()
            window:Close()

            if ( isfunction(callback) ) then
                callback()
            end
        end)
    end
end
