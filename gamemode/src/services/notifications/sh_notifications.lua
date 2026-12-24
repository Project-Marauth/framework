---@class marauth.notifications
--- HUD notification popups with registrable types.
---@field types table Registered notification type entries keyed by numeric id.
---@field active table Active client-side notification entries currently being drawn.
marauth.notifications = marauth.notifications or {}
marauth.notifications.types = marauth.notifications.types or {}
marauth.notifications.active = marauth.notifications.active or {}

--- Register a notification type and publish its `MARAUTH_TYPE_<NAME>` global.
---@realm shared
---@param name string Uppercase identifier used to build the global (e.g. `"NOTICE"` creates `MARAUTH_TYPE_NOTICE`).
---@param data table Table with `title` (string or `@key` phrase reference) and `color` (Color).
---@return number id The numeric id assigned to the registered type.
function marauth.notifications:RegisterType(name, data)
    if ( !isstring(name) or name == "" ) then
        marauth.util:PrintError("[Notifications] RegisterType: name must be a non-empty string.")
        return
    end

    if ( !istable(data) ) then
        marauth.util:PrintError("[Notifications] RegisterType: data must be a table.")
        return
    end

    local globalKey = "MARAUTH_TYPE_" .. string.upper(name)
    local existingId = _G[globalKey]
    local id = isnumber(existingId) and existingId or (#self.types + 1)

    self.types[id] = {
        id = id,
        name = name,
        title = isstring(data.title) and data.title or name,
        color = IsColor(data.color) and data.color or MARAUTH_COLOR_WHITE,
    }

    _G[globalKey] = id

    return id
end

--- Retrieve a registered type by id.
---@realm shared
---@param id number Type id (e.g. `MARAUTH_TYPE_NOTICE`).
---@return table|nil Type entry with `id`, `name`, `title`, `color`.
function marauth.notifications:GetType(id)
    return self.types[id]
end

-- Defaults. Registering here makes the constants available everywhere the shared library loads (which is before networking/hooks/interface).
marauth.notifications:RegisterType("NOTICE",  { title = "@notifications.type.notice",  color = MARAUTH_COLOR_GRAY_LIGHT })
marauth.notifications:RegisterType("INFO",    { title = "@notifications.type.info",    color = MARAUTH_COLOR_INFO })
marauth.notifications:RegisterType("WARNING", { title = "@notifications.type.warning", color = MARAUTH_COLOR_WARNING })
marauth.notifications:RegisterType("TIP",     { title = "@notifications.type.tip",     color = MARAUTH_COLOR_SUCCESS })
marauth.notifications:RegisterType("SUCCESS", { title = "@notifications.type.success", color = MARAUTH_COLOR_SUCCESS })
marauth.notifications:RegisterType("ALERT",   { title = "@notifications.type.alert",   color = MARAUTH_COLOR_ERROR })
marauth.notifications:RegisterType("ERROR",   { title = "@notifications.type.error",   color = MARAUTH_COLOR_ERROR })
marauth.notifications:RegisterType("ADMIN",   { title = "@notifications.type.admin",   color = Color(138, 43, 226) })
marauth.notifications:RegisterType("PUSH",    { title = "@notifications.type.push",    color = MARAUTH_COLOR_INFO })

if ( !CLIENT ) then return end

MARAUTH_NOTIFICATION_LENGTH = 7
MARAUTH_NOTIFICATION_FONT = "marauth.notifications.title"
MARAUTH_NOTIFICATION_WRAP_WIDTH = ScrW() / 3
MARAUTH_NOTIFICATION_BASE_HEIGHT = ScreenScale(12)
MARAUTH_NOTIFICATION_LINE_HEIGHT = ScreenScale(10)
MARAUTH_NOTIFICATION_OFFSET = 0

--- Word-wrap `text` to `maxWidth` pixels in `font`, returning a table of lines and the line count. A word wider than the line, such as a run of Chinese or Japanese text with no spaces, breaks between characters.
---@realm client
---@param text string Text to wrap.
---@param font string Font name to measure with.
---@param maxWidth number Maximum line width in pixels.
---@return table lines Table of wrapped lines.
---@return number count Number of lines produced.
local function wrapText(text, font, maxWidth)
    surface.SetFont(font)

    local lines = {}
    local currentLine = ""

    for word in string.gmatch(text, "%S+") do
        if ( surface.GetTextSize(word) > maxWidth and utf8.len(word) ) then
            for _, code in utf8.codes(word) do
                local character = utf8.char(code)
                local candidate = currentLine .. character

                if ( surface.GetTextSize(candidate) > maxWidth and currentLine != "" ) then
                    lines[#lines + 1] = currentLine
                    currentLine = character
                else
                    currentLine = candidate
                end
            end

            continue
        end

        local candidate = currentLine == "" and word or (currentLine .. " " .. word)
        local candidateWidth = surface.GetTextSize(candidate)

        if ( candidateWidth > maxWidth and currentLine != "" ) then
            lines[#lines + 1] = currentLine
            currentLine = word
        else
            currentLine = candidate
        end
    end

    if ( currentLine != "" ) then
        lines[#lines + 1] = currentLine
    end

    if ( lines[1] == nil ) then
        return { text }, 1
    end

    return lines, #lines
end

--- Push a notification onto the client-side draw queue.
---@realm client
---@param text string Body text of the notification, or a phrase reference from `marauth.language:Pack`; must be non-empty.
---@param duration? number Seconds the popup stays visible; defaults to 7.
---@param typeId? number Registered type id; defaults to `MARAUTH_TYPE_NOTICE`.
function marauth.notifications:Add(text, duration, typeId)
    if ( !isstring(text) or text == "" ) then return end

    text = marauth.language:Translate(text)
    typeId = isnumber(typeId) and typeId or MARAUTH_TYPE_NOTICE
    duration = isnumber(duration) and duration or MARAUTH_NOTIFICATION_LENGTH

    local typeData = self:GetType(typeId) or self:GetType(MARAUTH_TYPE_NOTICE)

    local entry = {
        text = text,
        color = typeData.color,
        duration = duration,
        t = duration,
        xPos = -15,
        yPos = 0,
    }

    marauth.util:Print("[NOTIFICATIONS] " .. text)

    self.active[#self.active + 1] = entry
end

--- Works out how an entry's text wraps and how big each wrapped line is, and keeps the result on the entry until the font generation moves. The text never changes after `Add`, so the paint reads these instead of measuring every word again each frame.
---@realm client
---@param entry table The active entry; gets `wrapped`, `lines`, `widths`, `heights`, `height` and `generation`.
---@param generation number The current `marauth.fonts.generation`.
local function measureEntry(entry, generation)
    local wrapped, lines = wrapText(tostring(entry.text), MARAUTH_NOTIFICATION_FONT, MARAUTH_NOTIFICATION_WRAP_WIDTH)
    local widths, heights = {}, {}

    surface.SetFont(MARAUTH_NOTIFICATION_FONT)

    for lineIndex = 1, lines do
        widths[lineIndex], heights[lineIndex] = surface.GetTextSize(wrapped[lineIndex])
    end

    local height = MARAUTH_NOTIFICATION_BASE_HEIGHT
    if ( lines > 1 ) then
        height = height + ((lines - 1) * MARAUTH_NOTIFICATION_LINE_HEIGHT)
    end

    entry.wrapped = wrapped
    entry.lines = lines
    entry.widths = widths
    entry.heights = heights
    entry.height = height
    entry.generation = generation
end

local paintShadowColor = Color(0, 0, 0)
local paintTextColor = Color(0, 0, 0)

--- Copies a colour's channels into a reused colour at a new alpha, standing in for `ColorAlpha` so the paint does not allocate two colours for every line each frame.
---@realm client
---@param target Color The reused colour to write into.
---@param source Color The colour whose channels are copied.
---@param alpha number The alpha to write, truncated to a whole value.
local function setAlphaColor(target, source, alpha)
    target.r = source.r
    target.g = source.g
    target.b = source.b
    target.a = math.floor(alpha)
end

--- Draw all active notifications. Called from `PostHUDDraw`. They stack from the top-left corner, or from wherever `GetNotificationsTop()` says when something else holds that corner, such as the staff ticket board.
---@realm client
function marauth.notifications:Paint()
    local count = #self.active
    if ( count == 0 ) then return end

    local top = hook.Run("GetNotificationsTop")
    top = isnumber(top) and top or 32
    local yOffset = 0
    local toRemove
    local generation = marauth.fonts.generation

    for i = 1, count do
        local entry = self.active[i]
        if ( !entry ) then continue end

        entry.t = (entry.t or MARAUTH_NOTIFICATION_LENGTH) - FrameTime()

        if ( entry.generation != generation ) then
            measureEntry(entry, generation)
        end

        if ( entry.yPos == 0 ) then
            entry.yPos = yOffset
        end

        entry.yPos = Lerp(10 * FrameTime(), entry.yPos, yOffset)

        if ( entry.t <= 0 ) then

                toRemove = toRemove or {}
                toRemove[#toRemove + 1] = i
                continue
        else
            entry.xPos = Lerp(10 * FrameTime(), entry.xPos, 48)
        end

        local lines = entry.lines
        local notifHeight = entry.height
        local baseX = entry.xPos
        local baseY = entry.yPos + top
        local textY = baseY + (notifHeight / 2) - 8 - ((lines - 1) * 10)

        local alpha = 255 * (entry.t / entry.duration)
        setAlphaColor(paintShadowColor, MARAUTH_COLOR_BLACK_20, alpha)
        setAlphaColor(paintTextColor, entry.color, alpha)

        for lineIndex = 1, lines do
            local line = entry.wrapped[lineIndex]
            local lineY = textY + ((lineIndex - 1) * MARAUTH_NOTIFICATION_LINE_HEIGHT)
            local w, h = entry.widths[lineIndex], entry.heights[lineIndex]

            marauth.render.Rect(baseX, lineY, w, h):Rad(h):Color(paintShadowColor):Shadow(12, -6, 0, 0, true):Draw()

            draw.SimpleText(line, MARAUTH_NOTIFICATION_FONT, baseX + 8 + 2, lineY + 2, paintShadowColor)
            draw.SimpleText(line, MARAUTH_NOTIFICATION_FONT, baseX + 8, lineY, paintTextColor)
        end

        yOffset = yOffset + notifHeight
    end

    MARAUTH_NOTIFICATION_OFFSET = yOffset

    if ( toRemove ) then
        for j = #toRemove, 1, -1 do
            table.remove(self.active, toRemove[j])
        end
    end
end

--- Clear every active notification (client-side).
---@realm client
function marauth.notifications:Clear()
    self.active = {}
end
