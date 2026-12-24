---@class marauth.tutorial.instructor
--- Source instructor definitions and ordered KeyValues support shared by tutorials and schema content.
marauth.tutorial.instructor = marauth.tutorial.instructor or {}

local INSTRUCTOR = marauth.tutorial.instructor

INSTRUCTOR.lessons = INSTRUCTOR.lessons or {}
INSTRUCTOR.groups = INSTRUCTOR.groups or {}
INSTRUCTOR.sessions = INSTRUCTOR.sessions or setmetatable({}, {__mode = "k"})
INSTRUCTOR.diagnostics = INSTRUCTOR.diagnostics or {}
INSTRUCTOR.sources = INSTRUCTOR.sources or {}
INSTRUCTOR.convarNames = INSTRUCTOR.convarNames or {}
INSTRUCTOR.convarRevision = INSTRUCTOR.convarRevision or 0
INSTRUCTOR.flags = {
    pulseSlow = 1,
    pulseFast = 2,
    pulseUrgent = 4,
    alphaSlow = 8,
    alphaFast = 16,
    alphaUrgent = 32,
    shakeNarrow = 64,
    shakeWide = 128,
    static = 256,
    noOffscreen = 512,
    forceCaption = 1024,
    fadeOut = 2048,
    fadeIn = 4096,
}

INSTRUCTOR.defaults = {
    output = 0,
    entity1 = NULL,
    entity2 = NULL,
    string1 = "",
    string2 = "",
    integer1 = 0,
    integer2 = 0,
    float1 = 0,
    float2 = 0,
    icon_target = NULL,
    icon_target_center = false,
    vgui_target_name = "",
    vgui_target_lookup = "",
    vgui_target_edge = 0,
    fixed_position_x = 0,
    fixed_position_y = 0,
    fixed_position = false,
    no_icon_target = false,
    allow_nodraw_target = false,
    visible = true,
    show_when_occluded = true,
    no_offscreen = false,
    force_caption = false,
    onscreen_icon = "icon_tip",
    offscreen_icon = "icon_tip",
    icon_offset = 0,
    icon_relative_offset = 0,
    range = 0,
    flags = 0,
    caption_color = "255,255,255",
    group = "",
    caption = "",
    caption_param = "",
    binding = "",
    gamepad_binding = "",
    priority = 0,
    replace_key = "",
    lock_duration = 0,
    can_open_when_dead = false,
    bump_with_timeout_when_learned = false,
    can_timeout_while_inactive = false,
    timeout = 0,
    update_interval = 0.5,
    start_sound = "",
}

--- Records a bounded diagnostic once and sends it through the framework logger.
---@param message string
function INSTRUCTOR:Diagnostic(message)
    if ( self.diagnostics[message] ) then
        return
    end

    if ( table.Count(self.diagnostics) >= 128 ) then
        self.diagnostics = {}
    end

    self.diagnostics[message] = true
    marauth.util:PrintWarning("[Instructor] " .. message)
end

--- Parses KeyValues without flattening repeated keys or changing instruction order.
---@param text string
---@return table|nil nodes
---@return string|nil error
function INSTRUCTOR:ParseKeyValues(text)
    if ( !isstring(text) or #text > 2097152 ) then
        return nil, "invalid or oversized KeyValues"
    end

    local tokens, index, line = {}, 1, 1

    while ( index <= #text ) do
        local char = text:sub(index, index)

        if ( char:match("%s") ) then
            if ( char == "\n" ) then
                line = line + 1
            end

            index = index + 1
        elseif ( text:sub(index, index + 1) == "//" ) then
            index = text:find("\n", index, true) or (#text + 1)
        elseif ( text:sub(index, index + 1) == "/*" ) then
            local finish = text:find("*/", index + 2, true)

            if ( !finish ) then
                return nil, "unterminated comment at line " .. line
            end

            local _, count = text:sub(index, finish + 1):gsub("\n", "")

            line = line + count
            index = finish + 2
        elseif ( char == "\"" ) then
            local value, bClosed = {}, false

            index = index + 1

            while ( index <= #text ) do
                char = text:sub(index, index)

                if ( char == "\"" ) then
                    bClosed = true
                    index = index + 1
                    break
                end

                if ( char == "\\" ) then
                    index = index + 1
                    char = text:sub(index, index)
                    char = ({n = "\n", t = "\t", r = "\r"})[char] or char
                end

                value[#value + 1] = char
                index = index + 1
            end

            if ( !bClosed ) then
                return nil, "unterminated string at line " .. line
            end

            tokens[#tokens + 1] = {value = table.concat(value), line = line, bQuoted = true}
        elseif ( char == "{" or char == "}" ) then
            tokens[#tokens + 1] = {value = char, line = line}
            index = index + 1
        else
            local finish = index

            while ( finish <= #text and !text:sub(finish, finish):match("[%s{}\"]") ) do
                finish = finish + 1
            end

            tokens[#tokens + 1] = {value = text:sub(index, finish - 1), line = line}
            index = finish
        end
    end

    local cursor = 1
    local function ReadNodes(depth)
        if ( depth > 32 ) then
            return nil, "KeyValues nesting exceeds 32"
        end

        local nodes = {}

        while ( cursor <= #tokens ) do
            local key = tokens[cursor]

            cursor = cursor + 1

            if ( key.value == "}" and !key.bQuoted ) then
                if ( depth == 0 ) then
                    return nil, "unexpected closing brace"
                end

                return nodes
            end

            local value = tokens[cursor]

            if ( !value or ( !value.bQuoted and ( value.value == "}" or key.value == "{" ) ) ) then
                return nil, "missing value at line " .. key.line
            end

            cursor = cursor + 1

            local node = {key = key.value, line = key.line}

            if ( value.value == "{" and !value.bQuoted ) then
                local children, err = ReadNodes(depth + 1)

                if ( !children ) then
                    return nil, err
                end

                node.children = children
            else
                node.value = value.value
            end

            nodes[#nodes + 1] = node
        end

        if ( depth > 0 ) then
            return nil, "missing closing brace"
        end

        return nodes
    end

    return ReadNodes(0)
end

--- Registers a native lesson with Source field names and ordered event blocks.
---@param name string
---@param definition table
---@return boolean success
function INSTRUCTOR:RegisterLesson(name, definition)
    if ( !isstring(name) or name == "" or #name > 128 or !istable(definition) ) then
        return false
    end

    local lesson = table.Copy(definition)

    lesson.name = name
    lesson.fields = lesson.fields or {}
    lesson.events = lesson.events or {}
    lesson.prerequisites = lesson.prerequisites or {}
    lesson.instanceType = math.Clamp(tonumber(lesson.instanceType or lesson.instance_type) or 0, 0, 3)
    lesson.fixedInstancesMax = math.Clamp(tonumber(lesson.fixedInstancesMax or lesson.fixed_instances_max) or 1, 1, 10)
    lesson.displayLimit = math.max(tonumber(lesson.displayLimit or lesson.display_limit) or 0, 0)
    lesson.successLimit = math.max(tonumber(lesson.successLimit or lesson.success_limit) or 0, 0)

    for key, value in pairs(self.defaults) do
        if ( lesson[key] != nil ) then
            lesson.fields[key] = lesson[key]
        end

        if ( lesson.fields[key] == nil ) then
            lesson.fields[key] = value
        end

        local field = lesson.fields[key]

        if ( isnumber(value) and ( !isnumber(field) or field != field or math.abs(field) == math.huge ) ) then
            if ( !isstring(field) or field:sub(1, 7) != "convar " ) then
                self:Diagnostic(name .. ": invalid numeric field " .. key)

                return false
            end
        elseif ( isstring(value) and ( !isstring(field) or #field > 4096 ) ) then
            self:Diagnostic(name .. ": invalid string field " .. key)

            return false
        elseif ( isbool(value) and !isbool(field) ) then
            self:Diagnostic(name .. ": invalid boolean field " .. key)

            return false
        elseif ( isentity(value) and !isentity(field) ) then
            if ( field == "null" ) then
                lesson.fields[key] = NULL
            else
                self:Diagnostic(name .. ": invalid entity field " .. key)

                return false
            end
        end
    end

    for kind, events in pairs(lesson.events) do
        if ( kind != "open" and kind != "close" and kind != "success" and kind != "onopen" and kind != "update" ) then
            self:Diagnostic(name .. ": unsupported event group " .. kind)

            return false
        end

        for _, event in ipairs(events) do
            local depth = 0

            for _, element in ipairs(event.elements or {}) do
                local bOk, err = self:ValidateElement(element)

                if ( !bOk ) then
                    self:Diagnostic(name .. "/" .. kind .. ": " .. err)

                    return false
                end

                if ( element.action == "scope in" ) then
                    depth = depth + 1
                end

                if ( element.action == "scope out" ) then
                    depth = depth - 1
                end

                if ( depth < 0 ) then
                    self:Diagnostic(name .. ": unbalanced scope")

                    return false
                end
            end

            if ( depth != 0 ) then
                self:Diagnostic(name .. ": unbalanced scope")

                return false
            end
        end
    end

    self.lessons[name] = lesson

    if ( SERVER and self.BindLessonEvents ) then
        self:BindLessonEvents(lesson)
    end

    local function RegisterConVar(convar)
        if ( convar == "" or self.convarNames[convar] or table.Count(self.convarNames) >= 128 ) then
            return
        end

        self.convarNames[convar] = true
        self.convarRevision = self.convarRevision + 1
    end

    for _, value in pairs(lesson.fields) do
        if ( isstring(value) and value:sub(1, 7) == "convar " ) then
            RegisterConVar(value:sub(8))
        end
    end

    for _, events in pairs(lesson.events) do
        for _, event in ipairs(events) do
            for _, element in ipairs(event.elements) do
                if ( element.kind == "convar" ) then
                    RegisterConVar(element.parameter)
                end
            end
        end
    end

    for _, session in pairs(self.sessions) do
        for _, instance in ipairs(session.instances) do
            if ( instance.lesson.name == name ) then
                instance.lesson = lesson
            end
        end
    end

    hook.Run("MarauthInstructorLessonRegistered", name)

    return true
end

--- Finds `scripts/<name>` in the content folder of the running gamemode or one it derives from, schema first. Mounted games such as CS:GO ship their own lesson files, so the bare GAME path is never used.
---@param name string File name inside `scripts/`, such as `mod_lessons.txt`.
---@return string|nil path Path relative to the GAME filesystem.
function INSTRUCTOR:FindLessonFile(name)
    local gamemode = GAMEMODE or GM

    while ( gamemode ) do
        local path = "gamemodes/" .. tostring(gamemode.FolderName) .. "/content/scripts/" .. name

        if ( gamemode.FolderName and file.Exists(path, "GAME") ) then
            return path
        end

        gamemode = gamemode.BaseClass
    end
end

--- Compiles an original lesson file, preserving duplicate events and action statements.
---@param path string Path relative to the mounted GAME filesystem.
---@return boolean success
function INSTRUCTOR:LoadLessons(path)
    local text = file.Read(path, "GAME")

    if ( !text ) then
        self:Diagnostic("missing lesson file " .. tostring(path))

        return false
    end

    local nodes, err = self:ParseKeyValues(text)

    if ( !nodes ) then
        self:Diagnostic(path .. ": " .. err)

        return false
    end

    if ( nodes[1] and nodes[1].key:lower() == "instructor_lessons" ) then
        nodes = nodes[1].children or {}
    end

    local bValid = true

    for _, node in ipairs(nodes) do
        if ( !node.children ) then
            continue
        end

        if ( node.key:lower() == "groupconvartoggle" or node.key:lower() == "lesson group convar toggler" ) then
            local toggle = {}

            for _, child in ipairs(node.children) do
                toggle[child.key:lower()] = child.value
            end

            self.groups[toggle.group or ""] = {convar = toggle.convar}
            continue
        end

        local definition = {fields = {}, events = {}, prerequisites = {}}

        for _, child in ipairs(node.children) do
            local key = child.key:lower()

            if ( child.children ) then
                definition.events[key] = definition.events[key] or {}

                for _, event in ipairs(child.children) do
                    local elements = {}

                    for _, action in ipairs(event.children or {}) do
                        elements[#elements + 1] = {key = action.key:lower(), value = action.value or "void"}
                    end

                    definition.events[key][#definition.events[key] + 1] = {name = event.key, elements = elements}
                end
            elseif ( key == "prereq" ) then
                definition.prerequisites[#definition.prerequisites + 1] = child.value
            elseif ( self.defaults[key] != nil ) then
                local default = self.defaults[key]
                local value = child.value

                if ( isnumber(default) ) then
                    value = tonumber(value) or value
                end

                if ( isbool(default) ) then
                    value = value == "1" or value == "true"
                end

                definition.fields[key] = value
            else
                definition[key] = child.value
            end
        end

        if ( self.sources[node.key] and self.sources[node.key] != path ) then
            continue
        end

        local bRegistered = self:RegisterLesson(node.key, definition)

        if ( bRegistered ) then
            self.sources[node.key] = path
        end

        bValid = bRegistered and bValid
    end

    return bValid
end

--- Reloads Source file definitions with mod-first precedence while retaining character learning.
function INSTRUCTOR:ReloadLessons()
    for name in pairs(self.eventBindings or {}) do
        hook.Remove(name, "marauth.tutorial.instructor.event." .. name)
    end

    self.eventBindings = {}

    for name in pairs(self.sources) do
        self.lessons[name] = nil

        for client in pairs(self.sessions) do
            self:StopHint(client, name)
        end
    end

    self.sources = {}

    local modPath = self:FindLessonFile("mod_lessons.txt")

    if ( modPath ) then
        self:LoadLessons(modPath)
    end

    local bValid = self:LoadLessons(self:FindLessonFile("instructor_lessons.txt") or "scripts/instructor_lessons.txt")

    for _, lesson in pairs(self.lessons) do
        self:BindLessonEvents(lesson)
    end

    return bValid
end
