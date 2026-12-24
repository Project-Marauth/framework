---@class marauth.introText
--- Registry for map-specific intro text used by the intro_text addon.
marauth.introText = marauth.introText or {}
marauth.introText.stored = marauth.introText.stored or {}

local DEFAULT_INTRO = {
    title = "@introtext.default.title",
    subtitle = "@introtext.default.subtitle",
}

--- Register the intro text that should play when a player spawns on a map.
---@realm shared
---@param map string Map name (as returned by `game.GetMap()`).
---@param title string Primary title shown at the center of the screen.
---@param subtitle? string Secondary line shown beneath the title.
function marauth.introText:AddMapIntro(map, title, subtitle)
    if ( !isstring(map) or map == "" ) then
        marauth.util:PrintError("[IntroText] AddMapIntro: map must be a non-empty string.")
        return
    end

    if ( !isstring(title) or title == "" ) then
        marauth.util:PrintError("[IntroText] AddMapIntro: title must be a non-empty string.")
        return
    end

    self.stored[map] = {
        title = title,
        subtitle = isstring(subtitle) and subtitle or "",
    }
end

--- Retrieve the intro text registered for a given map.
---@realm shared
---@param map? string Map name; defaults to the current map.
---@return table data Intro definition with `title` and `subtitle` fields.
function marauth.introText:GetMapIntro(map)
    map = map or game.GetMap()

    local data = self.stored[map]
    if ( !istable(data) ) then
        return DEFAULT_INTRO
    end

    return data
end

--- Return true when the given map has an explicit intro registered.
---@realm shared
---@param map? string Map name; defaults to the current map.
---@return boolean
function marauth.introText:HasMapIntro(map)
    map = map or game.GetMap()
    return self.stored[map] != nil
end

--- Remove the intro text for a given map.
---@realm shared
---@param map string Map name.
function marauth.introText:RemoveMapIntro(map)
    if ( !isstring(map) ) then return end

    self.stored[map] = nil
end
