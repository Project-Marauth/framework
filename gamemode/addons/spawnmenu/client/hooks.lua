--- Client-side gamemode hooks: undo/cleanup/limit toast notifications routed through `marauth.notifications`, plus the populate hooks that the spawnmenu/toolmenu/contextmenu fire while building. The actual VGUI panels live in `interface/`.
---@realm client
local ADDON = ADDON

-- Helper: pull a localised string. If a `Hint_<name>` phrase exists in the language file, sub in the player's bindings.
local function lookupBinding(group)
    local key = input.LookupBinding(group)
    if ( !key ) then
        return marauth.language:Get("spawnmenu.hint.unbound", string.lower(group))
    end

    return "'" .. string.upper(key) .. "'"
end

local function notify(text, typeID)
    if ( marauth.notifications and isfunction(marauth.notifications.Add) ) then
        marauth.notifications:Add(text, 4, typeID or MARAUTH_TYPE_NOTICE)
        return
    end

    notification.AddLegacy(text, NOTIFY_GENERIC, 4)
end

--- Shows a warning notification and plays a sound when a spawn limit is reached.
---@realm client
---@param name string Limit identifier (e.g. "props") used to look up the localised message.
function ADDON:LimitHit(name)
    local key = "#SBoxLimit_" .. name
    local translated = language.GetPhrase(key)
    if ( key == translated ) then
        translated = string.format(language.GetPhrase("hint.hitXlimit"), language.GetPhrase(name))
    end

    notify(translated, MARAUTH_TYPE_WARNING)
    surface.PlaySound("buttons/button10.wav")
end

--- Shows an info notification and plays a sound when an undo is performed.
---@realm client
---@param name string Name of the undone action used to look up the localised message.
---@param strCustomString? string Custom message overriding the looked-up text.
function ADDON:OnUndo(name, strCustomString)
    local text = strCustomString
    local bOverwritten = false

    if ( !text ) then
        local strId = "#Undone_" .. name
        text = language.GetPhrase(strId)
        if ( strId == text ) then
            text = string.format(language.GetPhrase("hint.undoneX"), language.GetPhrase(name))
            bOverwritten = true
        end
    end

    if ( !bOverwritten ) then
        local strMatch = string.match(text, "^Undone (.*)$")
        if ( strMatch ) then
            text = string.format(language.GetPhrase("hint.undoneX"), language.GetPhrase(strMatch))
        end
    end

    notify(text, MARAUTH_TYPE_INFO)
    surface.PlaySound("buttons/button15.wav")
end

--- Shows an info notification and plays a sound when a cleanup is performed.
---@realm client
---@param name string Name of the cleaned category used to look up the localised message.
function ADDON:OnCleanup(name)
    local key = "#Cleaned_" .. name
    local translated = language.GetPhrase(key)
    if ( key == translated ) then
        translated = string.format(language.GetPhrase("hint.cleanedX"), language.GetPhrase(name))
    end

    notify(translated, MARAUTH_TYPE_INFO)
    surface.PlaySound("buttons/button15.wav")
end

-- Server SendLua's into this hook from `OnPhysgunReload` (see `server/hooks.lua`).
hook.Add("OnUnfrozeObjects", "marauth.spawnmenu.OnUnfrozeObjects", function(num)
    notify(string.format(language.GetPhrase("hint.unfrozeX"), num), MARAUTH_TYPE_INFO)
    surface.PlaySound("npc/roller/mine/rmine_chirp_answer1.wav")
end)

-- ---------------------------------------------------------------------------
-- Sandbox compatibility hooks: AddNotify, AddHint, SuppressHint.
-- Other addons / tools call GAMEMODE:AddNotify, so route to marauth.notifications.
-- ---------------------------------------------------------------------------

local NOTIFY_TO_TYPE = {
    [NOTIFY_GENERIC] = MARAUTH_TYPE_NOTICE,
    [NOTIFY_ERROR]   = MARAUTH_TYPE_ERROR,
    [NOTIFY_UNDO]    = MARAUTH_TYPE_INFO,
    [NOTIFY_HINT]    = MARAUTH_TYPE_TIP,
    [NOTIFY_CLEANUP] = MARAUTH_TYPE_INFO,
}

--- Sandbox compatibility shim: routes `GAMEMODE:AddNotify` calls into `marauth.notifications`.
---@realm client
---@param str string Notification text.
---@param kind number `NOTIFY_*` enum mapped to a marauth notification type.
---@param length number Display duration in seconds.
function ADDON:AddNotify(str, kind, length)
    local typeID = NOTIFY_TO_TYPE[kind] or MARAUTH_TYPE_NOTICE
    if ( marauth.notifications and isfunction(marauth.notifications.Add) ) then
        marauth.notifications:Add(str, length or 4, typeID)
        return
    end

    notification.AddLegacy(str, kind, length)
end

local cl_showhints = CreateClientConVar("cl_showhints", "1", true, false, "Whether to display popup hints.")
local processedHints = {}

local function throwHint(name)
    if ( !cl_showhints:GetBool() or engine.IsPlayingDemo() ) then return end

    local text = language.GetPhrase("Hint_" .. name)
    text = string.gsub(text, "%%([^%%]+)%%", lookupBinding)

    notify(text, MARAUTH_TYPE_TIP)
    surface.PlaySound("ambient/water/drip" .. math.random(1, 4) .. ".wav")
end

--- Schedules a one-time popup hint to be shown after a delay, deduplicated per name.
---@realm client
---@param name string Hint identifier used to look up the `Hint_<name>` phrase.
---@param delay number Seconds to wait before showing the hint.
function ADDON:AddHint(name, delay)
    if ( processedHints[name] ) then return end

    timer.Create("marauth.spawnmenu.hint." .. name, delay, 1, function() throwHint(name) end)
    processedHints[name] = true
end

--- Cancels a pending hint timer so the hint is never shown.
---@realm client
---@param name string Hint identifier previously passed to `AddHint`.
function ADDON:SuppressHint(name)
    timer.Remove("marauth.spawnmenu.hint." .. name)
end

-- ---------------------------------------------------------------------------
-- Empty defaults so addons that hook into them can attach.
-- ---------------------------------------------------------------------------

function ADDON:AddToolMenuTabs()
end

--- Registers the gamemode's default tool menu tabs (Main, Utilities).
---@realm client
function ADDON:AddGamemodeToolMenuTabs()
    if ( !spawnmenu or !spawnmenu.AddToolTab ) then return end

    spawnmenu.AddToolTab("Main",      "#spawnmenu.tools_tab",     "icon16/wrench.png")
    spawnmenu.AddToolTab("Utilities", "#spawnmenu.utilities_tab", "icon16/page_white_wrench.png")
end

function ADDON:AddToolMenuCategories()
end

--- Registers the gamemode's default tool menu categories under the Main tab.
---@realm client
function ADDON:AddGamemodeToolMenuCategories()
    if ( !spawnmenu or !spawnmenu.AddToolCategory ) then return end

    spawnmenu.AddToolCategory("Main", "Constraints",   "#spawnmenu.tools.constraints")
    spawnmenu.AddToolCategory("Main", "Construction",  "#spawnmenu.tools.construction")
    spawnmenu.AddToolCategory("Main", "Poser",         "#spawnmenu.tools.posing")
    spawnmenu.AddToolCategory("Main", "Render",        "#spawnmenu.tools.render")
end

function ADDON:PopulateToolMenu()
end

function ADDON:PreReloadToolsMenu()
end

function ADDON:PostReloadToolsMenu()
end

--- Populates the prop spawn menu from the engine's spawnlist text files.
---@realm client
function ADDON:PopulatePropMenu()
    if ( !spawnmenu or !spawnmenu.PopulateFromEngineTextFiles ) then return end

    spawnmenu.PopulateFromEngineTextFiles()
end

function ADDON:SpawnMenuCreated(spawnmenu)
end

function ADDON:SpawnMenuOpened()
end

function ADDON:SpawnMenuClosed()
end

function ADDON:ContextMenuCreated()
end

function ADDON:ContextMenuOpened()
end

function ADDON:ContextMenuClosed()
end
