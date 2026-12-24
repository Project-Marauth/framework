---@class marauth.credits
--- Registry of credit sections and entries rendered by the F1 credits tab. Entries are keyed by name within their section, so repeated registration (lua refresh, schema reload) updates in place instead of duplicating.
marauth.credits = marauth.credits or {}
marauth.credits.sections = marauth.credits.sections or {}

--- Registers a credit section, or retitles / reorders it when the ID already exists. Sections render sorted by `order`, then title.
---@realm shared
---@param id string Unique section identifier (e.g. "libraries").
---@param title string Display title for the section header.
---@param order? number Sort weight; lower renders first. Defaults to 100.
---@return table|nil section The section record, or nil on invalid input.
function marauth.credits:AddSection(id, title, order)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintWarning("credits: AddSection called without a valid id!")
        return nil
    end

    local section = self.sections[id]
    if ( !istable(section) ) then
        section = {
            id = id,
            entries = {},
            entryIndex = {},
        }

        self.sections[id] = section
    end

    section.title = isstring(title) and title or id
    section.order = isnumber(order) and order or section.order or 100

    return section
end

--- Adds a credit entry to a section, creating the section on the fly when it doesn't exist yet. Re-adding a name updates the existing entry in place.
---@realm shared
---@param sectionID string The section to file the entry under.
---@param entry table Entry record: `name` (required), optional `role`, `url`, and `order` (sort weight; lower renders first, ties keep registration order; defaults to 100).
---@return table|nil entry The stored entry record, or nil on invalid input.
function marauth.credits:Add(sectionID, entry)
    if ( !istable(entry) or !isstring(entry.name) or entry.name == "" ) then
        marauth.util:PrintWarning("credits: Add called without a valid entry name!")
        return nil
    end

    local section = self.sections[sectionID] or self:AddSection(sectionID, sectionID)
    if ( !istable(section) ) then return nil end

    local stored = section.entryIndex[entry.name]
    if ( !istable(stored) ) then
        stored = {}
        section.entries[#section.entries + 1] = stored
        section.entryIndex[entry.name] = stored
    end

    stored.sequence = stored.sequence or #section.entries

    stored.name = entry.name
    stored.role = isstring(entry.role) and entry.role or nil
    stored.url = isstring(entry.url) and entry.url or nil
    stored.order = isnumber(entry.order) and entry.order or stored.order or 100

    return stored
end

--- Comparator for entries within a section: sort weight first, then registration order (stable).
---@param a table First entry record.
---@param b table Second entry record.
---@return boolean bBefore Whether `a` sorts before `b`.
local function SortEntries(a, b)
    if ( a.order != b.order ) then
        return a.order < b.order
    end

    return a.sequence < b.sequence
end

--- Returns every non-empty section as an array sorted by order, then title, for the tab to render. Each section's entries are sorted by entry order, then registration order.
---@realm shared
---@return table sections Array of section records, each with `title` and a sorted `entries` array.
function marauth.credits:GetOrdered()
    local ordered = {}
    for _, section in pairs(self.sections) do
        if ( section.entries[1] != nil ) then
            table.sort(section.entries, SortEntries)
            ordered[#ordered + 1] = section
        end
    end

    table.sort(ordered, function(a, b)
        if ( a.order != b.order ) then
            return a.order < b.order
        end

        return marauth.language:Translate(a.title) < marauth.language:Translate(b.title)
    end)

    return ordered
end

-- ---------------------------------------------------------------------------
-- Framework defaults (schemas add their own entries from their addons)
-- ---------------------------------------------------------------------------

marauth.credits:AddSection("development", "@credits.section.development", 10)
marauth.credits:Add("development", {
    name = "Riggs",
    role = "@credits.role.riggs",
})

marauth.credits:AddSection("framework", "@credits.section.framework", 20)
marauth.credits:Add("framework", {
    name = "Parallax Framework",
    role = "@credits.role.parallax",
    url = "https://github.com/Parallax-Framework/parallax",
})
marauth.credits:Add("framework", {
    name = "Helix",
    role = "@credits.role.helix",
    url = "https://github.com/NebulousCloud/helix",
})
marauth.credits:Add("framework", {
    name = "NutScript",
    role = "@credits.role.nutscript",
    url = "https://github.com/NutScript/NutScript",
})
marauth.credits:Add("framework", {
    name = "Facepunch",
    role = "@credits.role.facepunch",
    url = "https://github.com/Facepunch/garrysmod",
})

marauth.credits:AddSection("libraries", "@credits.section.libraries", 30)
marauth.credits:Add("libraries", {
    name = "Srlion",
    role = "@credits.role.srlion",
    url = "https://github.com/Srlion",
})
marauth.credits:Add("libraries", {
    name = "darkfated",
    role = "@credits.role.darkfated",
    url = "https://github.com/darkfated/mantle",
})
marauth.credits:Add("libraries", {
    name = "Winkarst",
    role = "@credits.role.winkarst",
    url = "https://github.com/Winkarst-cpu",
})
marauth.credits:Add("libraries", {
    name = "Alex Grist-Hucker",
    role = "@credits.role.mysql_wrapper",
    url = "https://github.com/alexgrist/GLua-MySQL-Wrapper",
})
marauth.credits:Add("libraries", {
    name = "ds-kimi",
    role = "@credits.role.auris",
    url = "https://github.com/ds-kimi/Auris",
})
marauth.credits:Add("libraries", {
    name = "longsword: Remastered",
    role = "@credits.role.longsword",
    url = "https://github.com/vingard/longsword",
})

marauth.credits:AddSection("assets", "@credits.section.assets", 40)
marauth.credits:Add("assets", {
    name = "Valve",
    role = "@credits.role.valve",
    url = "https://www.valvesoftware.com",
})
marauth.credits:Add("assets", {
    name = "National Eye Institute, NIH",
    role = "@credits.role.nih",
    url = "https://commons.wikimedia.org/wiki/File:Fundus_photograph-normal_retina_EDA06.JPG",
})
marauth.credits:Add("assets", {
    name = "bart, Independent.nu & mikeask",
    role = "@credits.role.heartbeat",
    url = "https://opengameart.org/content/heartbeat-sounds",
})
marauth.credits:Add("assets", {
    name = "game-icons.net",
    role = "@credits.role.game_icons",
    url = "https://game-icons.net",
    order = 999,
})
marauth.credits:Add("assets", {
    name = "Lucide Contributors",
    role = "@credits.role.lucide",
    url = "https://lucide.dev",
})

marauth.credits:AddSection("thanks", "@credits.section.thanks", 90)
marauth.credits:Add("thanks", {
    name = "Thrawn",
    role = "@credits.role.thrawn",
})
