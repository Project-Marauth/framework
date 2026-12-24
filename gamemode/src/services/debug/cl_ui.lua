---@class marauth.debug
--- Modular developer HUD. Addons register named sections that stack at the top or bottom of the screen. Sections are gated on `developer 1` by default; each section may override the gate with its own `enabled` function (useful for tool HUDs that should show regardless of developer mode).

if ( !CLIENT ) then return end

marauth.debug = marauth.debug or {}
marauth.debug.sections = marauth.debug.sections or {}
marauth.debug.sectionOrder = marauth.debug.sectionOrder or {}

local DEBUG = marauth.debug

DEBUG.LINE_HEIGHT = 14
DEBUG.COLUMN_GAP  = 96
DEBUG.SECTION_GAP = 6
DEBUG.MARGIN_X    = 16
DEBUG.TOP_Y       = 128
DEBUG.BOTTOM_Y    = 16

local FONT = "DermaDefault"

--- Draw a single HUD line using the shared debug font. Exposed so that sections using custom `paint` functions render in the same style as the built-in row renderer.
---@realm client
---@param text string
---@param x number
---@param y number
---@param color? Color Defaults to `MARAUTH_COLOR_WHITE`.
function DEBUG.DrawLine(text, x, y, color)
    draw.SimpleText(tostring(text), FONT, x, y, color or MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

local function isDebugEnabled()
    return marauth.util:GetDeveloperMode()
end

local function sectionOptionId(id)
    return "debug." .. id
end

local function hasOptionService()
    return istable(marauth.option)
        and isfunction(marauth.option.Add)
        and isfunction(marauth.option.Get)
        and isfunction(marauth.option.Set)
end

local function ensureSectionOption(section)
    if ( !section.optionID or section.bOptionRegistered ) then return end
    if ( !hasOptionService() ) then return end

    marauth.option:Add(section.optionID, "boolean", true, {
        networked = false,
        category = "@debug.category",
        name = section.title,
        description = isfunction(section.enabled)
            and "@debug.option.toolDescription"
            or "@debug.option.developerDescription",
    })
    section.bOptionRegistered = true
end

local function isSectionToggled(section)
    if ( !section.optionID ) then return true end

    ensureSectionOption(section)
    if ( !section.bOptionRegistered ) then return true end

    return marauth.option:Get(section.optionID, true) and true or false
end

local function isSectionVisible(section)
    if ( !isSectionToggled(section) ) then return false end

    if ( isfunction(section.enabled) ) then
        return section.enabled(section) and true or false
    end

    return isDebugEnabled()
end

--- Register a debug section. A section must provide either `rows` (simple key/value lines rendered by the base) or `paint` (custom drawing); paint sections must also provide `measure` so bottom-anchored stacks can be positioned before drawing. Each registered section auto-registers a persistent client option `debug.<id>` (boolean, default `true`) via `marauth.option:Add`; setting it to `false` hides the section regardless of developer mode or any custom `enabled` callback. The backing ConVar is `marauth_option_debug_<id>` (the option addon sanitises `.`/`-`/whitespace to `_`).
---@realm client
---@param id string Unique identifier. Re-registering updates the definition in place.
---@param def table Section definition. Fields: `title` string header text; `order` number stacking order within an anchor (ascending, default 100); `anchor` string `"top"` or `"bottom"` (default `"top"`); `enabled` function(section) visibility gate replacing the default `developer 1` gate; `rows` function(section) returning `{ { key, value }, ... }`; `paint` function(section, x, y) custom drawer returning the final `y`; `measure` function(section) required with `paint`, returning pixel height.
function DEBUG:RegisterSection(id, def)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[DEBUG] RegisterSection requires a non-empty id\n")
        return
    end

    if ( !istable(def) ) then
        marauth.util:PrintError("[DEBUG] Section '" .. id .. "' definition must be a table\n")
        return
    end

    if ( !isfunction(def.rows) and !isfunction(def.paint) ) then
        marauth.util:PrintError("[DEBUG] Section '" .. id .. "' must provide rows or paint\n")
        return
    end

    if ( isfunction(def.paint) and !isfunction(def.measure) ) then
        marauth.util:PrintError("[DEBUG] Section '" .. id .. "' uses paint and must provide measure\n")
        return
    end

    def.id     = id
    def.order  = tonumber(def.order) or 100
    def.anchor = def.anchor == "bottom" and "bottom" or "top"
    def.title  = isstring(def.title) and def.title or id
    def.bOptionRegistered = false

    local optionID = sectionOptionId(id)
    def.optionID = optionID

    ensureSectionOption(def)

    if ( !self.sections[id] ) then
        self.sectionOrder[#self.sectionOrder + 1] = id
    end

    self.sections[id] = def
end

--- Toggle (or set) a section's visibility. Convenience wrapper around the section's auto-registered option.
---@realm client
---@param id string Section id.
---@param state? boolean When omitted, flips the current state.
---@return boolean state The resulting on/off state, or `false` if the section is unknown.
function DEBUG:SetSectionEnabled(id, state)
    local section = self.sections[id]
    if ( !section or !section.optionID ) then return false end

    ensureSectionOption(section)
    if ( !section.bOptionRegistered ) then return false end

    if ( state == nil ) then
        state = !( marauth.option:Get(section.optionID, true) )
    end

    marauth.option:Set(section.optionID, state and true or false)

    return state and true or false
end

concommand.Add("marauth_debug_sections", function()
    marauth.util:Print("[DEBUG] registered sections:")

    for i = 1, #DEBUG.sectionOrder do
        local section = DEBUG.sections[DEBUG.sectionOrder[i]]
        if ( !section ) then continue end

        ensureSectionOption(section)

        local bHasOption = section.bOptionRegistered
        local state = section.optionID and bHasOption and marauth.option:Get(section.optionID, true) or true
        local cvarName = section.optionID and bHasOption and marauth.option:GetCVarName(section.optionID) or "<no option>"
        marauth.util:Print(string.format("  %-24s %s  (%s)",
            section.id, state and "on " or "off", cvarName))
    end
end)

--- Remove a previously registered section.
---@realm client
---@param id string
function DEBUG:UnregisterSection(id)
    if ( !isstring(id) or !self.sections[id] ) then return end

    self.sections[id] = nil

    for i = #self.sectionOrder, 1, -1 do
        if ( self.sectionOrder[i] == id ) then
            table.remove(self.sectionOrder, i)
            break
        end
    end
end

local function byOrder(a, b)
    return a.order < b.order
end

local function collectVisible(self, anchor)
    local list = {}

    for i = 1, #self.sectionOrder do
        local section = self.sections[self.sectionOrder[i]]
        if ( section and section.anchor == anchor and isSectionVisible(section) ) then
            list[#list + 1] = section
        end
    end

    table.sort(list, byOrder)

    return list
end

local function paintRows(section, x, y, rows)
    DEBUG.DrawLine("[" .. marauth.language:Translate(section.title) .. "]", x, y, MARAUTH_COLOR_WHITE)
    y = y + DEBUG.LINE_HEIGHT

    for i = 1, #rows do
        local row = rows[i]
        DEBUG.DrawLine(row[1], x, y, MARAUTH_COLOR_WHITE_60)
        DEBUG.DrawLine(row[2], x + DEBUG.COLUMN_GAP, y, MARAUTH_COLOR_WHITE)
        y = y + DEBUG.LINE_HEIGHT
    end

    return y
end

--- Paints every visible section. Driven by `HUDPaint`. Top-anchored sections stack downward from `DEBUG.TOP_Y`; bottom-anchored sections are measured first, then stacked upward from the screen bottom so that lower `order` values visually appear first in reading order.
---@realm client
function DEBUG:Paint()
    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local topSections = collectVisible(self, "top")
    local y = self.TOP_Y
    for i = 1, #topSections do
        local section = topSections[i]
        if ( isfunction(section.paint) ) then
            y = section.paint(section, self.MARGIN_X, y) or y
        else
            y = paintRows(section, self.MARGIN_X, y, section.rows(section) or {})
        end

        y = y + self.SECTION_GAP
    end

    local bottomSections = collectVisible(self, "bottom")
    if ( #bottomSections == 0 ) then return end

    local heights = {}
    local cachedRows = {}
    local totalHeight = 0

    for i = 1, #bottomSections do
        local section = bottomSections[i]
        local height

        if ( isfunction(section.paint) ) then
            height = section.measure(section) or 0
        else
            local rows = section.rows(section) or {}
            cachedRows[i] = rows
            height = self.LINE_HEIGHT * (1 + #rows)
        end

        heights[i] = height
        totalHeight = totalHeight + height
    end

    totalHeight = totalHeight + math.max(#bottomSections - 1, 0) * self.SECTION_GAP

    local by = ScrH() - self.BOTTOM_Y - totalHeight
    for i = 1, #bottomSections do
        local section = bottomSections[i]
        if ( cachedRows[i] ) then
            paintRows(section, self.MARGIN_X, by, cachedRows[i])
        else
            section.paint(section, self.MARGIN_X, by)
        end

        by = by + heights[i] + self.SECTION_GAP
    end
end

-- ---------------------------------------------------------------------------
-- Built-in framework sections: player + character.
-- ---------------------------------------------------------------------------

local function formatVector(vec)
    if ( !isvector(vec) ) then return "<none>" end

    return string.format("%.0f  %.0f  %.0f", vec.x, vec.y, vec.z)
end

local function formatAngle(ang)
    if ( !isangle(ang) ) then return "<none>" end

    return string.format("%.0f  %.0f  %.0f", ang.p, ang.y, ang.r)
end

DEBUG:RegisterSection("player", {
    title = "Player",
    order = 10,
    anchor = "top",
    rows = function(section)
        local client = marauth.client
        if ( !IsValid(client) ) then return {} end

        local weapon = client:GetActiveWeapon()
        local weaponName = IsValid(weapon) and weapon:GetClass() or "<none>"

        return {
            { "steam name",   client:SteamName() },
            { "steam id 64",  client:SteamID64() },
            { "usergroup",    client:GetUserGroup() },
            { "country",      client:GetCountryCode() },
            { "team",         tostring(client:Team()) },
            { "model",        client:GetModel() },
            { "skin",         tostring(client:GetSkin()) },
            { "color",        tostring(client:GetPlayerColor()) },
            { "health",       client:Health() .. " / " .. client:GetMaxHealth() },
            { "armor",        tostring(client:Armor()) },
            { "ping",         client:Ping() .. " ms" },
            { "fps",          tostring(math.floor(1 / math.max(FrameTime(), 0.0001))) },
            { "position",     formatVector(client:GetPos()) },
            { "eye position", formatVector(client:EyePos()) },
            { "eye angles",   formatAngle(client:EyeAngles()) },
            { "weapon",       weaponName },
            { "alive",        client:Alive() and "true" or "false" },
            { "move type",    tostring(client:GetMoveType()) },
        }
    end,
})

DEBUG:RegisterSection("character", {
    title = "Character",
    order = 20,
    anchor = "top",
    rows = function(section)
        local client = marauth.client
        if ( !IsValid(client) ) then return {} end

        local character = client:GetCharacter()
        if ( !istable(character) ) then
            return { { "status", "<no character>" } }
        end

        local factionIndex = character:GetFaction()
        local faction = marauth.faction:GetByIndex(factionIndex)
        local factionLabel = istable(faction) and ( faction.name or faction.Name or faction.id ) or tostring(factionIndex)

        local classIndex = character:GetClass()
        local class = marauth.class and marauth.class:GetByIndex(classIndex) or nil
        local classLabel = istable(class) and ( class.name or class.id ) or ( classIndex == 0 and "<none>" or tostring(classIndex) )

        local rows = {
            { "id",      tostring(character:GetID()) },
            { "name",    character:GetName() },
            { "model",   character:GetModel() },
            { "skin",    tostring(character:GetSkin()) },
            { "gender",  character:GetGender() },
            { "faction", factionLabel .. " [" .. factionIndex .. "]" },
            { "class",   classLabel .. " [" .. classIndex .. "]" },
        }

        if ( istable(character.data) ) then
            local count = 0
            for _ in pairs(character.data) do count = count + 1 end
            rows[#rows + 1] = { "data keys", tostring(count) }
        end

        return rows
    end,
})
