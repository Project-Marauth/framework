local ADDON = ADDON

ADDON.trackerVersion = 2

--- Wraps the current objective's instructions and practice hint in the existing subdued body style.
function ADDON:GetTutorialHUDHints(step)
    if ( !istable(step) ) then return {} end

    local text = tostring(marauth.language:Translate(step.Description or ""))
    local hint = isstring(step.Hint) and marauth.language:Translate(step.Hint) or ""
    if ( hint != "" and hint != text ) then
        text = text .. ( text != "" and "\n" or "" ) .. hint
    end

    if ( ( step.CompletionMode or "manual" ) == "manual" ) then
        text = marauth.language:Get("tutorials.hud.finish", text)
    end

    return marauth.tooltip:Wrap(text, "marauth.tutorial.body", math.min(ScreenScale(170), ScrW() * 0.38))
end

--- Returns the focused tutorial's unfinished objectives in declaration order.
function ADDON:GetTutorialHUDSteps(def, entry)
    local steps = {}
    for _, step in ipairs(def.Steps or {}) do
        local state = istable(entry.steps) and entry.steps[step.ID]
        if ( ( step.Required or def.CompletionMode == "all" ) and !( istable(state) and state.bComplete ) ) then
            steps[#steps + 1] = step
        end
    end

    return steps
end

--- Reserves the rendered tracker height for neighbouring HUD columns without changing its position.
function ADDON:GetTutorialHUDBottom()
    if ( !marauth.tutorial.client ) then return 0 end

    local def, entry = marauth.tutorial.client:GetFocusedDetail()
    if ( !istable(def) or !istable(entry) ) then return 0 end

    local width = ScrW() - ScreenScale(8)
    local gap = ScreenScale(1)
    local titleFont, bodyFont = "marauth.tutorial.hud.title", "marauth.tutorial.hud.body"
    local height = ScreenScale(16) + #marauth.tooltip:Wrap("?    " .. tostring(marauth.language:Translate(def.Name or def.ID)), titleFont, width) * ( draw.GetFontHeight(titleFont) + gap )
    local steps = self:GetTutorialHUDSteps(def, entry)
    height = height + #self:GetTutorialHUDHints(steps[1]) * draw.GetFontHeight("marauth.tutorial.body")
    local extraRows = math.Clamp(math.floor(tonumber(marauth.tutorial.config.hudExtraRows) or 0), 0, 2)
    for index = 1, math.min(#steps, extraRows + 1) do
        height = height + #marauth.tooltip:Wrap("\xC2\xAB " .. tostring(marauth.language:Translate(steps[index].Name)), bodyFont, width - ScreenScale(8)) * ( draw.GetFontHeight(bodyFont) + gap )
    end

    return height
end

--- Draws the original text-only tracker with wrapped objectives and schema-provided safe placement.
---@realm client
function ADDON:HUDPaintShaded()
    if ( !marauth.tutorial.client ) then return end

    local client = LocalPlayer()
    if ( !IsValid(client) or !client:Alive() or client:IsUsingCamera() or gui.IsGameUIVisible() or marauth.spawn:IsOpen() ) then return end

    local def, entry = marauth.tutorial.client:GetFocusedDetail()
    if ( !istable(def) or !istable(entry) ) then return end

    local placement = hook.Run("GetTutorialHUDPlacement", client)
    if ( placement == false ) then return end

    placement = istable(placement) and placement or {}
    local x, y = placement.x or ScreenScale(4), placement.y or ScreenScale(16)
    local width = placement.width or ScrW() - x - ScreenScale(4)
    local gap, indent = ScreenScale(1), ScreenScale(8)
    local titleFont, bodyFont = "marauth.tutorial.hud.title", "marauth.tutorial.hud.body"
    for _, text in ipairs(marauth.tooltip:Wrap("?    " .. tostring(marauth.language:Translate(def.Name or def.ID)), titleFont, width)) do
        draw.SimpleText(text, titleFont, x, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + draw.GetFontHeight(titleFont) + gap
    end

    local steps = self:GetTutorialHUDSteps(def, entry)
    local extraRows = math.Clamp(math.floor(tonumber(marauth.tutorial.config.hudExtraRows) or 0), 0, 2)
    for index = 1, math.min(#steps, extraRows + 1) do
        local color = index == 1 and MARAUTH_COLOR_WHITE_80 or MARAUTH_COLOR_WHITE_40
        for _, text in ipairs(marauth.tooltip:Wrap("\xC2\xAB " .. tostring(marauth.language:Translate(steps[index].Name)), bodyFont, width - indent)) do
            draw.SimpleText(text, bodyFont, x + indent, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            y = y + draw.GetFontHeight(bodyFont) + gap
        end

        if ( index == 1 ) then
            for _, text in ipairs(self:GetTutorialHUDHints(steps[index])) do
                draw.SimpleText(text, "marauth.tutorial.body", x + indent, y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                y = y + draw.GetFontHeight("marauth.tutorial.body")
            end
        end
    end
end
