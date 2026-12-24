local ADDON = ADDON
local INSTRUCTOR = marauth.tutorial.instructor

INSTRUCTOR.locators = INSTRUCTOR.locators or {}
INSTRUCTOR.panels = INSTRUCTOR.panels or setmetatable({}, {__mode = "v"})
INSTRUCTOR.panelResolvers = INSTRUCTOR.panelResolvers or {}
INSTRUCTOR.icons = INSTRUCTOR.icons or {}

marauth.fonts:Create("marauth.instructor.binding", "DIN Pro Bold", 10)
marauth.fonts:Create("marauth.instructor.source", "Tahoma", 10, {weight = 700})

local ARROW = Material("vgui/hud/icon_locator_arrow", "smooth")

--- Registers a live panel or panel resolver under a stable lesson target name.
---@param name string
---@param panel Panel|function
function INSTRUCTOR:RegisterPanelTarget(name, panel)
    if ( isfunction(panel) ) then
        self.panelResolvers[name] = panel
        self.panels[name] = nil
    else
        self.panels[name] = panel
        self.panelResolvers[name] = nil
    end
end

--- Removes a named panel target without retaining a removed panel.
function INSTRUCTOR:UnregisterPanelTarget(name)
    self.panels[name] = nil
    self.panelResolvers[name] = nil
end

--- Loads Source texture definitions into cached atlas regions or font glyphs.
function INSTRUCTOR:LoadTextures(path)
    local text = file.Read(path, "GAME")

    if ( !text ) then
        return false
    end

    local nodes, err = self:ParseKeyValues(text)

    if ( !nodes ) then
        self:Diagnostic(path .. ": " .. err)

        return false
    end

    for _, root in ipairs(nodes) do
        for _, section in ipairs(root.children or {}) do
            if ( section.key:lower() != "texturedata" ) then
                continue
            end

            for _, node in ipairs(section.children or {}) do
                local icon = {}

                for _, field in ipairs(node.children or {}) do
                    icon[field.key:lower()] = field.value
                end

                if ( icon.file ) then
                    icon.material = Material(icon.file, "smooth")
                end

                self.icons[node.key] = icon
            end
        end
    end

    return true
end

--- Preloads material manifests and the standard and mod texture dictionaries.
function INSTRUCTOR:LoadTextureManifest(path)
    local text = file.Read(path, "GAME")
    local nodes = text and self:ParseKeyValues(text)

    for _, root in ipairs(nodes or {}) do
        for _, node in ipairs(root.children or {}) do
            if ( node.key:lower() == "material" and node.value ) then
                Material(node.value, "smooth")
            end
        end
    end
end

INSTRUCTOR:LoadTextureManifest("scripts/instructor_texturemanifest.txt")
INSTRUCTOR:LoadTextures("scripts/instructor_textures.txt")
INSTRUCTOR:LoadTextures("scripts/instructor_modtextures.txt")

--- Resolves localized captions and the Source caption parameter token.
function INSTRUCTOR:GetCaption(data)
    local caption = tostring(marauth.language:Translate(data.caption or ""))

    if ( caption:sub(1, 1) == "#" ) then
        caption = language.GetPhrase(caption:sub(2))
    end

    local parameter = tostring(marauth.language:Translate(data.caption_param or ""))

    if ( parameter:sub(1, 1) == "#" ) then
        parameter = language.GetPhrase(parameter:sub(2))
    end

    caption = caption:gsub("%%s1", function()
        return parameter
    end)

    caption = caption:gsub("%%s", function()
        return parameter
    end)

    return caption:gsub("%%([^%%]+)%%", function(command)
        return string.upper(input.LookupBinding(command) or marauth.language:Get("tutorials.binding.unbound"))
    end)
end

--- Resolves up to eight active keyboard or controller bindings and cycles alternate bindings.
function INSTRUCTOR:GetBinding(data)
    self.bindingCache = self.bindingCache or {}

    local command = data.bGamepad and data.gamepad_binding != "" and data.gamepad_binding or data.binding
    local key = tostring(data.bGamepad) .. ":" .. command
    local cached = self.bindingCache[key]

    if ( !cached or cached.expiresAt < CurTime() ) then
        local choices = {}
        local first, last = 1, KEY_LAST

        if ( data.bGamepad ) then
            first, last = JOYSTICK_FIRST_BUTTON, JOYSTICK_LAST_BUTTON
        end

        for button = first, last do
            local binding = input.LookupKeyBinding(button)

            if ( binding == command ) then
                choices[#choices + 1] = input.GetKeyName(button) or marauth.language:Get("tutorials.binding.unbound")

                if ( #choices >= 8 ) then
                    break
                end
            end
        end

        if ( #choices == 0 and !data.bGamepad ) then
            choices[1] = input.LookupBinding(command) or marauth.language:Get("tutorials.binding.unbound")
        end

        cached = {choices = choices, expiresAt = CurTime() + 1}
        self.bindingCache[key] = cached
    end

    local choices = cached.choices

    return string.upper(#choices > 0 and choices[math.floor(CurTime()) % #choices + 1] or marauth.language:Get("tutorials.binding.unbound"))
end

--- Locates entity, named-panel and fixed-position targets without HUD shader displacement.
function INSTRUCTOR:GetLocatorPosition(locator, row)
    local data = locator.data
    local width, height = ScrW(), ScrH()

    if ( data.vgui_target_name != "" ) then
        local panel = self.panelResolvers[data.vgui_target_name] or self.panels[data.vgui_target_name]

        if ( isfunction(panel) ) then
            local bOk, result = pcall(panel, data.vgui_target_lookup)

            if ( !bOk ) then
                self:Diagnostic("panel resolver failed: " .. data.vgui_target_name)

                return nil
            end

            panel = result
        end

        if ( !IsValid(panel) or !panel:IsVisible() ) then
            return nil
        end

        local x, y = panel:LocalToScreen(panel:GetWide() * 0.5, panel:GetTall() * 0.5)
        local edge = data.vgui_target_edge

        if ( edge == 1 ) then
            x = x - panel:GetWide() * 0.5
        end

        if ( edge == 2 ) then
            x = x + panel:GetWide() * 0.5
        end

        if ( edge == 3 ) then
            y = y - panel:GetTall() * 0.5
        end

        if ( edge == 4 ) then
            y = y + panel:GetTall() * 0.5
        end

        return x, y, false, false
    end

    if ( data.fixed_position ) then
        return width * data.fixed_position_x, height * data.fixed_position_y, false, false
    end

    if ( data.no_icon_target or bit.band(data.flags, 256) != 0 or data.icon_target == LocalPlayer() ) then
        local elapsed = CurTime() - locator.startedAt
        local fraction = math.Clamp((elapsed - 2.25) / 1.75, 0, 1)

        fraction = fraction * fraction * (3 - 2 * fraction)

        return width * 0.5, Lerp(fraction, height * 0.58, height * 0.72) + row * ScreenScale(24), false, false
    end

    local target = data.icon_target

    if ( !IsValid(target) and !isvector(data.targetPosition) ) then
        return nil
    end

    if ( IsValid(target) and target:GetNoDraw() and !data.allow_nodraw_target ) then
        return nil
    end

    local position = IsValid(target) and target:GetPos() or data.targetPosition
    local targetHeight = IsValid(target) and target:OBBMaxs().z or (data.targetHeight or 0)

    if ( IsValid(target) and data.icon_target_center ) then
        position = target:WorldSpaceCenter()
    end

    position = position + Vector(0, 0, data.icon_offset + targetHeight * data.icon_relative_offset)

    local client = LocalPlayer()

    if ( data.range > 0 and client:GetPos():DistToSqr(position) > data.range * data.range ) then
        return nil
    end

    if ( (locator.nextTrace or 0) < CurTime() ) then
        locator.nextTrace = CurTime() + 0.25

        local trace = util.TraceLine({start = EyePos(), endpos = position, filter = client, mask = MASK_VISIBLE})

        locator.bOccluded = trace.Hit and trace.Entity != target and trace.HitPos:DistToSqr(position) > 4
    end

    if ( locator.bOccluded and !data.show_when_occluded and !data.force_caption and bit.band(data.flags, 1024) == 0 ) then
        return nil
    end

    local screen = position:ToScreen()
    local margin = ScreenScale(20)
    local bOffscreen = !screen.visible or screen.x < margin or screen.x > width - margin or screen.y < margin or screen.y > height - margin

    if ( bOffscreen and ( data.no_offscreen or bit.band(data.flags, 512) != 0 ) ) then
        return nil
    end

    local x, y = screen.x, screen.y

    if ( bOffscreen ) then
        local direction = (position - EyePos()):GetNormalized()
        local angles = EyeAngles()
        local dx, dy = direction:Dot(angles:Right()), -direction:Dot(angles:Up())

        if ( math.abs(dx) + math.abs(dy) < 0.001 ) then
            dy = 1
        end

        local factor = math.min((width * 0.5 - margin) / math.max(math.abs(dx), 0.001), (height * 0.5 - margin) / math.max(math.abs(dy), 0.001))

        x, y = width * 0.5 + dx * factor, height * 0.5 + dy * factor
        locator.arrowAngle = math.deg(math.atan2(-dy, dx))
    end

    if ( data.bPresenting and !bOffscreen ) then
        local fraction = math.Clamp((CurTime() - (locator.presentStartedAt or locator.startedAt) - 2.25) / 1.75, 0, 1)

        fraction = fraction * fraction * (3 - 2 * fraction)
        x = Lerp(fraction, width * 0.5, x)
        y = Lerp(fraction, height * 0.58, y)
    end

    return x, y, bOffscreen, locator.bOccluded
end

--- Draws an atlas icon, glyph, or a clear unknown-icon fallback.
function INSTRUCTOR:DrawIcon(name, x, y, size, color)
    if ( name == "icon_none" ) then
        return
    end

    local icon = self.icons[name]

    if ( icon and icon.material and !icon.material:IsError() ) then
        local material = icon.material
        local width, height = material:Width(), material:Height()
        local left, top = tonumber(icon.x) or 0, tonumber(icon.y) or 0
        local wide, tall = tonumber(icon.width) or width, tonumber(icon.height) or height

        surface.SetMaterial(material)
        surface.SetDrawColor(color)

        local drawWide, drawTall = size * wide / math.max(wide, tall), size * tall / math.max(wide, tall)

        surface.DrawTexturedRectUV(x - drawWide * 0.5, y - drawTall * 0.5, drawWide, drawTall, (left + 0.5) / width, (top + 0.5) / height, (left + wide - 0.5) / width, (top + tall - 0.5) / height)
    elseif ( icon and icon.character ) then
        local character = tonumber(icon.character) and utf8.char(tonumber(icon.character)) or icon.character

        draw.SimpleText(character, "marauth.instructor.source", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    else
        draw.SimpleText("!", "marauth.instructor.binding", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

--- Applies Source pulse and shake rates and smooth presentation fades.
function INSTRUCTOR:GetEffects(locator)
    local flags, now = locator.data.flags, CurTime()
    local pulse, alpha, shake = 0, 1, 0

    if ( bit.band(flags, 1) != 0 or now - locator.startedAt < 1 ) then
        pulse = math.abs(math.sin((now - locator.startedAt) * math.pi))
    elseif ( bit.band(flags, 2) != 0 ) then
        pulse = math.abs(math.sin(now * 2 * math.pi))
    elseif ( bit.band(flags, 4) != 0 ) then
        pulse = math.abs(math.sin(now * 4 * math.pi))
    end

    if ( bit.band(flags, 8) != 0 ) then
        alpha = 0.5 + 0.5 * math.abs(math.sin(now * 3))
    elseif ( bit.band(flags, 16) != 0 ) then
        alpha = 0.5 + 0.5 * math.abs(math.sin(now * 7))
    elseif ( bit.band(flags, 32) != 0 ) then
        alpha = 0.5 + 0.5 * math.abs(math.sin(now * 10))
    end

    if ( bit.band(flags, 64) != 0 ) then
        shake = math.sin(now * 80) * 2
    elseif ( bit.band(flags, 128) != 0 ) then
        shake = math.sin(now * 80) * 5
    end

    alpha = alpha * math.Clamp((now - locator.startedAt) / 0.3, 0, 1)

    if ( bit.band(flags, 2048) != 0 ) then
        alpha = alpha * (1 - math.Clamp((now - (locator.effectAt or locator.startedAt)) / 0.3, 0, 1))
    end

    if ( bit.band(flags, 4096) != 0 ) then
        alpha = alpha * math.Clamp((now - (locator.effectAt or locator.startedAt)) / 0.3, 0, 1)
    end

    if ( locator.removedAt ) then
        alpha = alpha * (1 - math.Clamp((now - locator.removedAt) / 0.3, 0, 1))
    end

    return 1 + pulse * 0.5, alpha, shake
end

--- Draws the original icon-and-caption treatment independently of the Marauth cinematic style.
function INSTRUCTOR:DrawSourceLocator(locator, x, y, size, color, bOffscreen, bOccluded)
    local data = locator.data
    local font = "marauth.instructor.source"
    local lineHeight = draw.GetFontHeight(font)
    local lines = locator.layout.lines
    local textWidth = locator.layout.width
    local captionX = x + size * 0.5 + ScreenScale(4)

    if ( captionX + textWidth > ScrW() - ScreenScale(4) ) then
        captionX = x - size * 0.5 - ScreenScale(4) - textWidth
    end

    local icon = bOffscreen and data.offscreen_icon or data.onscreen_icon

    if ( icon == "use_binding" ) then
        local binding = self:GetBinding(data)

        surface.SetFont("marauth.instructor.binding")

        local bindingWidth = math.max(size, surface.GetTextSize(binding) + ScreenScale(6))

        marauth.render.DrawOutlined(2, x - bindingWidth * 0.5, y - size * 0.35, bindingWidth, size * 0.7, color, 1)
        draw.SimpleText(binding, "marauth.instructor.binding", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    else
        self:DrawIcon(icon, x, y, size, color)
    end

    if ( !bOccluded or data.force_caption or data.show_when_occluded or bit.band(data.flags, 1024) != 0 ) then
        for index, line in ipairs(lines) do
            draw.SimpleTextOutlined(line, font, captionX, y - #lines * lineHeight * 0.5 + (index - 1) * lineHeight, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, Color(0, 0, 0, color.a))
        end
    end
end

--- Positions animated locators and delegates their paint to the selected style.
function INSTRUCTOR:DrawLocator(locator, row, occupied)
    local x, y, bOffscreen, bOccluded = self:GetLocatorPosition(locator, row)

    if ( !x ) then
        locator.visibleSince = nil

        return
    end

    locator.visibleSince = locator.visibleSince or CurTime()

    local data = locator.data
    local bSource = marauth.option:Get("tutorial.instructor.style", "marauth") == "source" or !self.GetMarauthLayout or !self.DrawMarauthLocator
    local scale, alpha, shake = self:GetEffects(locator)
    local size = math.Clamp(ScrW() * 0.04, 24, 64) * scale
    local caption = self:GetCaption(data)
    local height, width

    if ( bSource ) then
        local font = "marauth.instructor.source"
        local wrapWidth = math.min(ScreenScale(150), ScrW() * 0.35)
        if ( !locator.layout or locator.layout.caption != caption or locator.layout.font != font or locator.layout.wrapWidth != wrapWidth ) then
            local lines = marauth.tooltip:Wrap(caption, font, wrapWidth)
            local textWidth = 0

            surface.SetFont(font)

            for _, line in ipairs(lines) do
                textWidth = math.max(textWidth, surface.GetTextSize(line))
            end

            locator.layout = {caption = caption, font = font, wrapWidth = wrapWidth, lines = lines, width = textWidth}
        end

        height = math.max(size, #locator.layout.lines * draw.GetFontHeight(font)) + ScreenScale(8)
        width = ScreenScale(170)
    else
        local layout = self:GetMarauthLayout(locator, caption)

        height = layout.height
        width = layout.width + ScreenScale(16)
        x = math.Clamp(x, width * 0.5, ScrW() - width * 0.5)
    end

    for _, other in ipairs(occupied) do
        if ( math.abs(x - other.x) < width and math.abs(y - other.y) < height ) then
            y = other.y + height
        end
    end

    y = math.Clamp(y, height * 0.5, ScrH() - height * 0.5)
    occupied[#occupied + 1] = {x = x, y = y}
    locator.x = Lerp(1 - math.exp(-FrameTime() * 5), locator.x or x, x)
    locator.y = Lerp(1 - math.exp(-FrameTime() * 5), locator.y or y, y)
    x, y = locator.x + shake, locator.y

    if ( locator.captionR == nil or locator.captionSource != data.caption_color ) then
        local rgb = {}

        for channel in tostring(data.caption_color):gmatch("%d+") do
            rgb[#rgb + 1] = math.Clamp(tonumber(channel), 0, 255)
        end

        locator.captionSource = data.caption_color
        locator.captionR, locator.captionG, locator.captionB = rgb[1] or 255, rgb[2] or 255, rgb[3] or 255
    end

    locator.color = locator.color or Color(0, 0, 0)

    local color = locator.color
    color.r, color.g, color.b, color.a = locator.captionR, locator.captionG, locator.captionB, 255 * alpha

    if ( bSource ) then
        self:DrawSourceLocator(locator, x, y, size, color, bOffscreen, bOccluded)
    else
        self:DrawMarauthLocator(locator, x, y, size, color, bOffscreen, bOccluded)
    end

    if ( bOffscreen and !ARROW:IsError() ) then
        surface.SetMaterial(ARROW)
        surface.SetDrawColor(color)

        local arrowY = bSource and y - size * 0.65 or y - height * 0.5 - size * 0.2

        surface.DrawTexturedRectRotated(x, arrowY, size * 0.4, size * 0.4, locator.arrowAngle or 0)
    end

    if ( !locator.bAcknowledged and !locator.removedAt and alpha > 0.5 and CurTime() - locator.visibleSince >= 1.5 ) then
        locator.bAcknowledged = true

        net.Start("marauth.tutorial.instructor.displayed")
            net.WriteUInt(data.id, 32)
            net.WriteBool(self.characterID != nil)
            if ( self.characterID != nil ) then
                net.WriteUInt(self.characterID, 32)
            end
        net.SendToServer()

        if ( data.start_sound != "" and CurTime() >= (self.nextSound or 0) ) then
            local properties = sound.GetProperties(data.start_sound)
            local path = properties and properties.sound or data.start_sound

            if ( istable(path) ) then
                path = path[1]
            end

            if ( isstring(path) ) then
                surface.PlaySound(path)
            end

            self.nextSound = CurTime() + 4
        end
    end
end

--- Resolves shared instructor visibility without suppressing lessons that explicitly allow dead players.
function INSTRUCTOR:CanPaint()
    local client = LocalPlayer()

    if ( !IsValid(client) or !client:GetCharacter() or client:IsUsingCamera() ) then
        return false
    end

    if ( !marauth.option:Get("tutorial.instructor.enabled", true) or gui.IsGameUIVisible() or marauth.spawn:IsOpen() ) then
        return false
    end

    if ( hook.Run("GetTutorialHUDPlacement", client) == false ) then
        return false
    end

    local enabled = GetConVar("gameinstructor_enable")

    if ( enabled and !enabled:GetBool() ) then
        return false
    end

    return true
end

-- Scratch lists reused every frame: the locator ids in sorted order, and the rectangles already claimed this frame.
local sortedIDs = {}
local occupiedScratch = {}

--- Paints world locators below VGUI and named panel locators above VGUI with identical visibility rules.
function INSTRUCTOR:PaintLocators(bPanels)
    if ( !self:CanPaint() ) then
        for _, locator in pairs(self.locators) do locator.visibleSince = nil end

        return
    end

    local occupied, row = occupiedScratch, 0
    local ids = sortedIDs

    for i = #occupied, 1, -1 do occupied[i] = nil end
    for i = #ids, 1, -1 do ids[i] = nil end

    for id in pairs(self.locators) do
        ids[#ids + 1] = id
    end

    table.sort(ids)

    for _, id in ipairs(ids) do
        local locator = self.locators[id]

        if ( locator.removedAt and CurTime() > locator.removedAt + 0.3 ) then
            self.locators[id] = nil
            continue
        end

        if ( !LocalPlayer():Alive() and !locator.data.can_open_when_dead ) then
            locator.visibleSince = nil
            continue
        end

        if ( (locator.data.vgui_target_name != "") != bPanels ) then continue end

        self:DrawLocator(locator, row, occupied)
        row = row + 1
    end
end

--- Keeps projected world hints aligned with their unwarped scene targets.
function ADDON:HUDPaint()
    INSTRUCTOR:PaintLocators(false)
end

--- Keeps named panel hints visible above the panels they explain.
function ADDON:PostRenderVGUI()
    INSTRUCTOR:PaintLocators(true)
end

--- Reconciles authoritative snapshots while preserving each locator's animation state.
net.Receive("marauth.tutorial.instructor.snapshot", function()
    local snapshot = net.ReadTable(true)
    local characterID = net.ReadUInt(32)

    if ( !istable(snapshot) ) then
        return
    end

    local character = IsValid(LocalPlayer()) and LocalPlayer():GetCharacter()

    if ( characterID != 0 and ( !character or character:GetID() != characterID ) ) then
        return
    end

    if ( INSTRUCTOR.characterID != characterID ) then
        INSTRUCTOR.locators = {}
        INSTRUCTOR.bGamepad = nil
    end

    INSTRUCTOR.characterID = characterID

    local seen = {}

    for _, data in ipairs(snapshot) do
        seen[data.id] = true

        local locator = INSTRUCTOR.locators[data.id] or {startedAt = CurTime()}

        if ( !locator.data or locator.data.flags != data.flags ) then
            locator.effectAt = CurTime()
        end

        if ( !locator.data or locator.data.presentAt != data.presentAt ) then
            locator.presentStartedAt = CurTime()
        end

        locator.data = data
        locator.removedAt = nil
        INSTRUCTOR.locators[data.id] = locator
    end

    for id, locator in pairs(INSTRUCTOR.locators) do
        if ( !seen[id] ) then
            locator.removedAt = locator.removedAt or CurTime()
        end
    end
end)

--- Drops old-character locators immediately when leaving a character.
hook.Add("OnCharacterUnloaded", "marauth.tutorial.instructor.clear", function(client)
    if ( client != LocalPlayer() ) then
        return
    end

    INSTRUCTOR.locators = {}
    INSTRUCTOR.characterID = nil
end)

--- Tracks the most recently used input device without granting gameplay authority to the client.
hook.Add("PlayerButtonDown", "marauth.tutorial.instructor.device", function(client, button)
    if ( client != LocalPlayer() or !IsFirstTimePredicted() ) then
        return
    end

    local bGamepad = button >= JOYSTICK_FIRST_BUTTON

    if ( INSTRUCTOR.bGamepad == bGamepad ) then
        return
    end

    INSTRUCTOR.bGamepad = bGamepad

    net.Start("marauth.tutorial.instructor.device")
        net.WriteBool(bGamepad)
    net.SendToServer()
end)

--- Repeats this character's instructor lessons without resetting checklist rewards.
concommand.Add("gameinstructor_reset_counts", function()
    net.Start("marauth.tutorial.instructor.reset")
    net.SendToServer()
end)
