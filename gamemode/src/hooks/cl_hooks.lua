--- Fired when the character-creation UI completes; forwards the chosen options to the server.
---@realm client
---@param selection table The finalized character creation selection.
function GM:CharacterCreationFinalized(selection)
    net.Start("marauth.character.create")
        net.WriteTable(selection)
    net.SendToServer()
end

--- Fades the main menu and its music out behind black, then lifts the black to reveal the game, once the local player's character has loaded. Yields the reveal entirely to the spawn service when a picker is coming: that path holds the black, builds its overlay and takes the camera behind it, then lifts it itself.
---@realm client
---@param client Player The player whose character loaded.
---@param character table The loaded character.
function GM:OnCharacterLoaded(client, character)
    if ( client != marauth.client ) then return end
    if ( marauth.spawn:BeginHandoff(character) ) then return end

    if ( IsValid(marauth.ui.main) ) then
        marauth.ui.main:FadeOut()
        return
    end

    client:ScreenFade(SCREENFADE.IN, MARAUTH_COLOR_BLACK, 4, 1)
end

--- Puts the local player back in front of the main menu once the server has detached their character, and tears down the in-world UI that outlived it. The mirror of `OnCharacterLoaded`: everything that path opens behind the fade is closed here, including a spawn picker that was mid-handoff, whose black would otherwise sit over the menu until its own watchdog gave up.
---@realm client
---@param client Player The player whose character was unloaded.
---@param character table The character that was detached.
function GM:OnCharacterUnloaded(client, character)
    if ( client != marauth.client ) then return end

    if ( IsValid(marauth.ui.scoreboard) ) then
        marauth.ui.scoreboard:Remove()
    end

    marauth.spawn:AbortHandoff()

    if ( IsValid(marauth.ui.spawn) ) then
        marauth.ui.spawn:Remove()
    end

    if ( IsValid(marauth.ui.tab) ) then
        marauth.ui.tab:Remove()
    end

    local menu = IsValid(marauth.ui.main) and marauth.ui.main or vgui.Create("marauth.main")
    if ( !IsValid(menu) ) then return end

    menu:ShowSelect()
end

MARAUTH_CAMERA_WEAPONS = {
    ["gmod_camera"] = true
}

MARAUTH_CAMERA_FOV = CreateClientConVar("marauth_camera_fov", "75", true, false)

--- Preserves camera-weapon framing and exposes the default first-person view for post-composition adjustments.
---@realm client
---@param client Player The local player.
---@param origin Vector The default view origin.
---@param angles Angle The default view angles.
---@param fov number The default field of view.
---@return table|nil view A view table, or nil to use the default view.
function GM:CalcView(client, origin, angles, fov)
    if ( IsValid(client) and client:IsUsingCamera() ) then
        local view = {}
        view.origin = origin
        view.angles = angles
        view.fov = MARAUTH_CAMERA_FOV:GetFloat()
        return view
    end

    local view = { origin = origin, angles = angles, fov = fov }
    if ( hook.Run("MarauthAdjustFirstPersonView", client, view) == true ) then return view end
end

-- Engine HUD elements the framework hides outright. `CHudGMod` (the Lua HUD), `CHudWeaponSelection` (hiding it also blocks weapon switching, so the weapon_select addon toggles it), `CHudCloseCaption`, `CHudMessage` (game_text), `CHudGeiger` (hiding it silences the radiation sound) and the opt-in debug panels (`NetGraph`, `CFPSPanel`) are deliberately left alone.
MARAUTH_HUD_DISABLED_ELEMENTS = {
    ["CHUDQuickInfo"] = true,
    ["CHudAmmo"] = true,
    ["CHudBattery"] = true,
    ["CHudChat"] = true,
    ["CHudCrosshair"] = true,
    ["CHudDeathNotice"] = true,
    ["CHudHealth"] = true,
    ["CHudHintDisplay"] = true,
    ["CHudHistoryResource"] = true,
    ["CHudMenu"] = true,
    ["CHudSecondaryAmmo"] = true,
    ["CHudSquadStatus"] = true,
    ["CHudSuitPower"] = true,
    ["CHudTrain"] = true,
    ["CHudVehicle"] = true,
    ["CHudZoom"] = true
}

--- Suppresses the default HL2 HUD elements the gamemode replaces with its own UI.
---@realm client
---@param name string The internal name of the HUD element being queried.
---@return boolean bShouldDraw True to draw the element, false to hide it.
function GM:HUDShouldDraw(name)
    if ( MARAUTH_HUD_DISABLED_ELEMENTS[name] ) then
        return false
    end

    return true
end

-- The grade handed to `DrawColorModify`. One table is kept and its two moving fields rewritten each frame, where building a fresh one every frame was garbage for nothing.
MARAUTH_COLOR_MODIFIER = {
    ["$pp_colour_addr"] = 0,
    ["$pp_colour_addg"] = 0,
    ["$pp_colour_addb"] = 0,
    ["$pp_colour_brightness"] = 0.025,
    ["$pp_colour_contrast"] = 1.1,
    ["$pp_colour_colour"] = 0.75,
    ["$pp_colour_mulr"] = 0,
    ["$pp_colour_mulg"] = 0,
    ["$pp_colour_mulb"] = 0
}

--- Applies the gamemode's color-modify grade plus a low-health motion blur each frame.
---@realm client
function GM:RenderScreenspaceEffects()
    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local clientHealth = client:Health()

    MARAUTH_COLOR_MODIFIER["$pp_colour_colour"] = 0.75
    MARAUTH_COLOR_MODIFIER["$pp_colour_addr"] = clientHealth <= 80 and math.Clamp(1 - ( clientHealth / 80 ), 0, 1) * 0.1 or 0

    DrawColorModify(MARAUTH_COLOR_MODIFIER)

    if ( clientHealth <= 50 ) then
        local flBlurPercent = math.Clamp(1 - ( clientHealth / 50 ), 0, 1)

        local flAddAlpha = 0.1
        local flDrawAlpha = flBlurPercent * 0.80
        local flDelay = 0.01

        DrawMotionBlur(flAddAlpha, flDrawAlpha, flDelay)
    end
end

--- Sends the local player's country code to the server once entities are initialized.
---@realm client
function GM:InitPostEntity()
    local codeValue = system.GetCountry()

    net.Start("marauth.player.countryCode")
        net.WriteBool(codeValue != nil)
        if ( codeValue != nil ) then
            net.WriteString(codeValue)
        end
    net.SendToServer()
end

--- Creates the held scoreboard, replacing a closing panel immediately on a rapid second press.
---@realm client
---@return boolean bHandled Suppresses the default scoreboard.
function GM:ScoreboardShow()
    if ( IsValid(marauth.ui.scoreboard) and !marauth.ui.scoreboard.bHiding ) then return true end

    vgui.Create("marauth.scoreboard")

    return true
end

--- Hides the scoreboard panel when the scoreboard key is released.
---@realm client
function GM:ScoreboardHide()
    if ( !IsValid(marauth.ui.scoreboard) ) then return end

    marauth.ui.scoreboard:Hide()
end

--- Routes first-time-predicted button presses into the gamemode's own PlayerPressedButton hook, unless a `ShouldBlockKeybinds` hook has taken the keyboard, as a seated computer does.
---@realm client
---@param client Player The local player.
---@param button number The pressed key enum.
function GM:PlayerButtonDown(client, button)
    if ( !IsFirstTimePredicted() ) then return end
    if ( hook.Run("ShouldBlockKeybinds", client) == true ) then return end

    hook.Run("PlayerPressedButton", client, button)
end

-- The engine fires `OnSpawnMenuOpen` / `OnSpawnMenuClose` / `OnContextMenuOpen` / `OnContextMenuClose` through `gamemode.Call`, which invokes the method on the live GAMEMODE table and never consults `hook.Add` listeners - so the spawnmenu addon cannot bind itself with a hook, and binding by assignment loses the handler the moment autorefresh builds a new gamemode table. These four forwarders live here instead because `src/` is re-included in full by `cl_init.lua` every time that table is rebuilt, which is the only place the binding is guaranteed to come back. The addon listens on the `*KeyPressed` / `*KeyReleased` events below with an ordinary `hook.Add`, so a reload pass that skips the addon as unchanged leaves the key working.
--- Forwards the engine's spawn menu key press to the `SpawnMenuKeyPressed` hook.
---@realm client
function GM:OnSpawnMenuOpen()
    hook.Run("SpawnMenuKeyPressed")
end

--- Forwards the engine's spawn menu key release to the `SpawnMenuKeyReleased` hook.
---@realm client
function GM:OnSpawnMenuClose()
    hook.Run("SpawnMenuKeyReleased")
end

--- Forwards the engine's context menu key press to the `ContextMenuKeyPressed` hook.
---@realm client
function GM:OnContextMenuOpen()
    hook.Run("ContextMenuKeyPressed")
end

--- Forwards the engine's context menu key release to the `ContextMenuKeyReleased` hook.
---@realm client
function GM:OnContextMenuClose()
    hook.Run("ContextMenuKeyReleased")
end

-- Disables the stock pickup history; the engine only skips it when the field is a function.
GM.HUDDrawPickupHistory = function() end

--- Caches the local player on first creation and fires the PlayerReady hook.
---@realm client
---@param entity Entity The newly created entity.
function GM:OnEntityCreated(entity)
    if ( entity == LocalPlayer() and !IsValid(marauth.client) ) then
        marauth.client = LocalPlayer()
        LocalPlayer = function()
            if ( !marauth.client ) then marauth.client = LocalPlayer() end
            return marauth.client
        end

        hook.Run("PlayerReady")
    end
end

--- Returns the interaction bind, phrase, and color shown for a use-targeted entity.
---@realm client
---@param entity Entity The entity being looked at.
---@return string|nil bind The input bind name to display.
---@return string|nil phrase The use-prompt text.
---@return Color|nil color The prompt color.
function GM:GetEntityUseText(entity)
    if ( !IsValid(entity) ) then return end

    local class = entity:GetClass()
    if ( class == "prop_door_rotating" ) then
        local isLocked = entity:IsLocked()
        return "+use", isLocked and "@hooks.use.door.locked" or "@hooks.use.door.open", isLocked and MARAUTH_COLOR_DOOR_LOCKED or MARAUTH_COLOR_WHITE
    end

    local override = entity.GetUseText
    if ( isfunction(override) ) then
        return override(entity, marauth.client)
    end
end

-- The flex controllers a talking mouth is made of, in the order the base gamemode reads them.
local MOUTH_FLEX_NAMES = { "jaw_drop", "left_part", "right_part", "left_mouth_drop", "right_mouth_drop" }

-- Each model's mouth flex ids, looked up once. The base gamemode searched for all five by name, for every player, on every frame.
local mouthFlexes = {}

--- Returns the ids of a player's mouth flexes on their current model, stopping at the first one the model lacks, as the base gamemode does. A model with no mouth is not remembered, so one that is still loading is asked again.
---@realm client
---@param client Player
---@return table flexes Array of flex ids, possibly empty.
local function getMouthFlexes(client)
    local model = client:GetModel()
    local flexes = model and mouthFlexes[model]
    if ( flexes ) then return flexes end

    flexes = {}

    for i = 1, #MOUTH_FLEX_NAMES do
        local id = client:GetFlexIDByName(MOUTH_FLEX_NAMES[i])
        if ( id == nil ) then break end

        flexes[i] = id
    end

    if ( model and flexes[1] != nil ) then
        mouthFlexes[model] = flexes
    end

    return flexes
end

--- Moves the mouth for voice chat, unless `ShouldMoveMouth(client)` returns false. The jaw is written for every player every frame, as the base gamemode does it, so anything else shaping a face has to take it off the job first.
---@realm client
---@param client Player The player being animated.
function GM:MouthMoveAnimation(client)
    if ( hook.Run("ShouldMoveMouth", client) == false ) then return end

    local flexes = getMouthFlexes(client)
    local weight = client:IsSpeaking() and math.Clamp(client:VoiceVolume() * 2, 0, 2) or 0

    for i = 1, #flexes do
        client:SetFlexWeight(flexes[i], weight)
    end
end

--- Hides a player model until their character has loaded, so unassigned bodies never render in the world.
---@realm client
---@param client Player The player about to be drawn.
---@return boolean|nil bHide True to suppress drawing this player, nil to draw normally.
function GM:PrePlayerDraw(client)
    if ( !IsValid(client) ) then return end
    if ( !client:GetCharacter() ) then return true end
end

MARAUTH_NAMEPLATE_DEFAULT_ICON = MARAUTH_NAMEPLATE_DEFAULT_ICON or Material("icon16/user.png")

-- How far above the head bone a player's nameplate sits. Shared by every nameplate and never written to.
MARAUTH_NAMEPLATE_PLAYER_OFFSET = Vector(0, 0, 6)

--- Builds the nameplate descriptor (name, faction subtitle, icon, color) for another player.
---@realm client
---@param entity Entity The entity to build a nameplate for.
---@return table|nil nameplate The nameplate descriptor, or nil to draw none.
function GM:GetEntityNameplate(entity)
    if ( !IsValid(entity) ) then return end
    if ( !entity:IsPlayer() ) then return end
    if ( entity == marauth.client ) then return end
    if ( !entity:Alive() ) then return end
    if ( entity:GetNoDraw() ) then return end

    local character = entity:GetCharacter()
    if ( !character ) then return end

    local factionData = marauth.faction:GetByIndex(character:GetFaction())

    return {
        name = entity:GetDisplayName(marauth.client, "world"),
        subtitle = factionData and marauth.language:Translate(factionData.name) or marauth.language:Get("hooks.nameplate.unknown"),
        icon = marauth.faction:GetIconMaterial(factionData) or MARAUTH_NAMEPLATE_DEFAULT_ICON,
        color = factionData and factionData.color or MARAUTH_COLOR_WHITE,
        offset = MARAUTH_NAMEPLATE_PLAYER_OFFSET,
        subtitleColor = MARAUTH_COLOR_WHITE,
    }
end

MARAUTH_INTERACTION_ICON_SIZE = ScreenScale(12)
MARAUTH_HUD_USE_FADE_SPEED = 8

-- Cached interaction state so the use prompt can fade and recolor smoothly between frames instead of snapping when the targeted entity changes.
MARAUTH_HUD_USE_CACHE = MARAUTH_HUD_USE_CACHE or {
    entity = NULL,
    bind = nil,
    phrase = nil,
    color = Color(255, 255, 255, 255),
    targetColor = Color(255, 255, 255, 255),
    alpha = 0,
}

-- The prompt's two text colours, rewritten each frame so the fade does not allocate a colour per draw.
local useLabelColor = Color(255, 255, 255, 255)
local usePhraseColor = Color(255, 255, 255, 255)

--- Draws the use prompt for a targeted entity, fading and recoloring smoothly between targets.
---@realm client
---@param entity Entity|nil The currently use-targeted entity, or nil when none.
function GM:HUDPaintEntity(entity)
    local cache = MARAUTH_HUD_USE_CACHE
    local frameSpeed = FrameTime() * MARAUTH_HUD_USE_FADE_SPEED

    local bind, phrase, color

    if ( IsValid(entity) ) then
        bind, phrase, color = hook.Call("GetEntityUseText", self, entity)
        phrase = marauth.language:Translate(phrase)
    end

    color = color or MARAUTH_COLOR_WHITE
    local bHasUse = bind != nil and phrase != nil
    local bSameTarget = bHasUse and entity == cache.entity

    if ( bSameTarget ) then
        cache.bind = bind
        cache.phrase = phrase
        cache.targetColor = color
        cache.alpha = math.Approach(cache.alpha, 1, frameSpeed)
    elseif ( bHasUse and cache.alpha <= 0.01 ) then
        cache.entity = entity
        cache.bind = bind
        cache.phrase = phrase
        cache.targetColor = color
        cache.color.r, cache.color.g, cache.color.b, cache.color.a = color.r, color.g, color.b, color.a
        cache.alpha = math.Approach(cache.alpha, 1, frameSpeed)
    else
        cache.alpha = math.Approach(cache.alpha, 0, frameSpeed)
    end

    local cur, tgt = cache.color, cache.targetColor
    local t = math.min(frameSpeed, 1)
    cur.r = Lerp(t, cur.r, tgt.r)
    cur.g = Lerp(t, cur.g, tgt.g)
    cur.b = Lerp(t, cur.b, tgt.b)
    cur.a = Lerp(t, cur.a, tgt.a)

    if ( cache.alpha <= 0 or !cache.bind or !cache.phrase ) then return end

    local useKey = input.LookupBinding(cache.bind, true)
    if ( !useKey ) then return end

    local scrW, scrH = ScrW(), ScrH()
    local inputLabel = string.upper(useKey)


    local padding = ScreenScale(4)
    surface.SetFont("marauth.hud.use")
    local textWidth, _ = surface.GetTextSize(cache.phrase)
    local totalWidth = MARAUTH_INTERACTION_ICON_SIZE + textWidth + padding

    local x = scrW * 0.5 - totalWidth * 0.5
    local y = scrH * 0.9 - MARAUTH_INTERACTION_ICON_SIZE * 0.5

    local fadeAlpha = 255 * cache.alpha

    marauth.render.DrawOutlined(2, x, y, MARAUTH_INTERACTION_ICON_SIZE, MARAUTH_INTERACTION_ICON_SIZE, MARAUTH_COLOR_WHITE_70)

    x = x + MARAUTH_INTERACTION_ICON_SIZE * 0.5
    y = y + MARAUTH_INTERACTION_ICON_SIZE * 0.5

    useLabelColor.a = fadeAlpha
    draw.SimpleText(inputLabel, "marauth.hud.use", x, y, useLabelColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    x = x + MARAUTH_INTERACTION_ICON_SIZE / 2 + padding

    usePhraseColor.r, usePhraseColor.g, usePhraseColor.b, usePhraseColor.a = cur.r, cur.g, cur.b, fadeAlpha
    draw.SimpleText(cache.phrase, "marauth.hud.use", x, y, usePhraseColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    self:HUDPaintEntityHint(cache.entity, scrW * 0.5 - totalWidth * 0.5, scrH * 0.9 + MARAUTH_INTERACTION_ICON_SIZE * 0.5 + padding, fadeAlpha)
end

--- Draws a second, dimmer key hint under the use prompt when `GetEntityUseHint(entity)` names one, such as a fill key beside a drink prompt. The hint is read every frame, so it may come and go with the player's inventory without touching the prompt's fade.
---@realm client
---@param entity Entity|nil The use-targeted entity.
---@param x number Left edge of the main prompt.
---@param y number Top of the hint row.
---@param fadeAlpha number Alpha of the main prompt.
function GM:HUDPaintEntityHint(entity, x, y, fadeAlpha)
    if ( !IsValid(entity) ) then return end

    local bind, phrase = hook.Run("GetEntityUseHint", entity)
    if ( !isstring(bind) or !isstring(phrase) ) then return end

    phrase = marauth.language:Translate(phrase)

    local key = input.LookupBinding(bind, true)
    if ( !key ) then return end

    local size = MARAUTH_INTERACTION_ICON_SIZE * 0.75
    local padding = ScreenScale(3)
    local alpha = fadeAlpha * 0.7

    marauth.render.DrawOutlined(2, x, y, size, size, ColorAlpha(MARAUTH_COLOR_WHITE_70, alpha))
    draw.SimpleText(string.upper(key), "marauth.hud.use", x + size * 0.5, y + size * 0.5, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(phrase, "marauth.hud.use", x + size + padding, y + size * 0.5, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

MARAUTH_CROSSHAIR_RADIUS = 5

-- The use prompt's trace runs every frame, so its input and its result are one pair of tables written over each time. A `GetAimedUseEntity` listener is handed the result and must read it during the call, not keep it.
local useTraceResult = {}
local useTrace = { output = useTraceResult }
local useTraceStart = Vector()
local useTraceEnd = Vector()

--- Runs the use-prompt trace and paints its prompt on the framework's `hud` layer, so it picks up whatever shader the schema bound that layer to. Separate from `GM:HUDPaint` because the layer pass is what fires this event, and the crosshair below has to stay off the layer. `GetAimedUseEntity(client, trace)` may name an entity the trace cannot find, such as a non-solid volume the player is aiming into.
---@realm client
function GM:HUDPaintShaded()
    if ( hook.Run("ShouldDrawMarauthHUD") == false ) then return end
    if ( !IsValid(marauth.client) ) then return end
    if ( vgui.CursorVisible() or marauth.client:IsUsingCamera() ) then return end

    local client = marauth.client
    local origin = client:GetShootPos()

    useTraceStart:Set(origin)
    useTraceEnd:Set(client:GetAimVector())
    useTraceEnd:Mul(88)
    useTraceEnd:Add(origin)

    useTrace.start = useTraceStart
    useTrace.endpos = useTraceEnd
    useTrace.filter = client

    util.TraceLine(useTrace)

    local useEntity = hook.Run("GetAimedUseEntity", client, useTraceResult) or useTraceResult.Entity
    hook.Run("HUDPaintEntity", IsValid(useEntity) and useEntity or nil)
end

local crosshairResult = {}
local crosshairTrace = { mask = MASK_SHOT, output = crosshairResult }
local crosshairStart = Vector()
local crosshairEnd = Vector()

--- Hides the crosshair while the held weapon is aimed down its sights, unless the weapon sets SWEP.IronsightsCrosshair to keep it.
---@realm client
---@return boolean|nil bDraw
function GM:ShouldDrawCrosshair()
    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) or !weapon.GetIronsights or weapon.IronsightsCrosshair == nil ) then return end

    if ( weapon:GetIronsights() and !weapon.IronsightsCrosshair ) then return false end
end

--- Draws every HUD layer, then paints the crosshair on top of them.
---
--- The crosshair is deliberately kept off the layers. In third person it is placed at the traced impact point rather than at the middle of the screen, and a curved surface would move it off the spot the shot actually lands on - a HUD may lie about where a health bar sits, never about where a bullet goes. The middle of the screen is a fixed point of every warp here, so a first-person crosshair would have survived, but only by accident of where it happens to sit.
---@realm client
function GM:HUDPaint()
    marauth.hud:RenderPass(MARAUTH_HUD_PASS_HUD)

    if ( !IsValid(marauth.client) ) then return end
    if ( hook.Run("ShouldDrawMarauthHUD") == false ) then return end
    if ( vgui.CursorVisible() or marauth.client:IsUsingCamera() ) then return end
    if ( hook.Run("ShouldDrawCrosshair") == false ) then return end

    local x, y = ScrW() / 2, ScrH() / 2
    if ( hook.Run("ShouldDrawLocalPlayer", marauth.client) == true ) then
        local shootPos = marauth.client:GetShootPos()
        crosshairStart:Set(shootPos)
        crosshairEnd:Set(marauth.client:GetAimVector())
        crosshairEnd:Mul(8192)
        crosshairEnd:Add(shootPos)
        crosshairTrace.start = crosshairStart
        crosshairTrace.endpos = crosshairEnd
        crosshairTrace.filter = marauth.client
        util.TraceLine(crosshairTrace)

        if ( crosshairResult.Hit ) then
            local screen = crosshairResult.HitPos:ToScreen()
            x, y = screen.x, screen.y
        end
    end

    marauth.render.DrawCircleOutlined(x, y, MARAUTH_CROSSHAIR_RADIUS + 2, MARAUTH_COLOR_CROSSHAIR_OUTLINE, 2, 0)
    marauth.render.DrawCircle(x, y, MARAUTH_CROSSHAIR_RADIUS, MARAUTH_COLOR_CROSSHAIR)
end

--- Draws the full-screen vignette behind the HUD.
---@realm client
function GM:HUDPaintBackground()
    marauth.render.DrawMaterial(0, 0, 0, ScrW(), ScrH(), MARAUTH_COLOR_BLACK_80, MARAUTH_MATERIAL_VIGNETTE)
end

MARAUTH_STAGE_MARKER_INSET = ScreenScale(16)
MARAUTH_STAGE_MARKER_TAB_INSET = ScreenScale(8)
MARAUTH_STAGE_MARKER_PADDING = ScreenScale(3.5)
MARAUTH_STAGE_MARKER_LOGO_INSET = ScreenScale(1)
MARAUTH_STAGE_MARKER_RADIO_OFFSET = ScreenScale(48)
MARAUTH_STAGE_MARKER_SLIDE_SPEED = 8
MARAUTH_STAGE_MARKER_FILL_ALPHA = 255
MARAUTH_STAGE_MARKER_INK_ALPHA = 255
MARAUTH_STAGE_MARKER_LINE_ALPHA = 255
MARAUTH_STAGE_MARKER_TEXT_ALPHA = 255

-- Slide offset of the stage marker while the radio badge is open, how far it has eased toward the screen centre while the tab menu is open, and how far it has eased toward the bottom edge while the tab menu or the character creator is open. All three are eased every frame so the marker glides instead of jumping the moment any of them opens.
local stageMarkerOffset = 0
local stageMarkerCenter = 0
local stageMarkerLower = 0

-- The marker's wording, its measurements and its four colours. None of it changes from one frame to the next, so it is worked out again only when the stage, a version or the fonts do.
local stageMarkerText = {}

--- Returns the stage marker's text, sizes and colours, rebuilding them when what they were built from has changed.
---@realm client
---@param stage string The stage name to display.
---@return table text Fields `label`, `versions`, their widths and heights, and `fill`, `line`, `ink` and `text` colours.
local function getStageMarkerText(stage)
    local text = stageMarkerText
    local frameworkVersion = GAMEMODE.Version
    local schemaVersion = SCHEMA and SCHEMA.version
    local fonts = marauth.fonts.generation

    local language = marauth.language.generation

    if ( text.stage == stage and text.frameworkVersion == frameworkVersion and text.schemaVersion == schemaVersion and text.fonts == fonts and text.language == language ) then
        return text
    end

    local versions = marauth.language:Get("hooks.marker.framework", frameworkVersion)

    if ( schemaVersion != nil and schemaVersion != "" ) then
        versions = marauth.language:Get("hooks.marker.versions", frameworkVersion, tostring(schemaVersion))
    end

    text.stage = stage
    text.frameworkVersion = frameworkVersion
    text.schemaVersion = schemaVersion
    text.fonts = fonts
    text.language = language
    text.label = marauth.typography.LetterSpace(stage)
    text.versions = versions

    surface.SetFont("marauth.marker.title")
    text.labelWidth, text.labelHeight = surface.GetTextSize(text.label)

    surface.SetFont("marauth.marker.subtitle")
    text.versionsWidth, text.versionsHeight = surface.GetTextSize(versions)

    text.fill = ColorAlpha(MARAUTH_COLOR_WHITE, MARAUTH_STAGE_MARKER_FILL_ALPHA)
    text.line = ColorAlpha(MARAUTH_COLOR_WHITE, MARAUTH_STAGE_MARKER_LINE_ALPHA)
    text.ink = ColorAlpha(MARAUTH_COLOR_BLACK, MARAUTH_STAGE_MARKER_INK_ALPHA)
    text.text = ColorAlpha(MARAUTH_COLOR_WHITE, MARAUTH_STAGE_MARKER_TEXT_ALPHA)

    return text
end

--- Paints the build-stage marker in the bottom-right corner as a tag: a white chip holding the framework logo and the letterspaced stage name, joined to an outlined box with the framework and schema versions. The schema version is left out when the schema has none. Slides aside for the radio badge, glides to the horizontal centre of the screen while the tab menu is open, and drops closer to the bottom edge while the tab menu or the character creator is open, so it clears the creator's CONTINUE button.
---@realm client
---@param stage string The stage name to display, drawn upper-cased and letterspaced.
local function DrawStageMarker(stage)
    if ( marauth.client:IsUsingCamera() ) then return end

    local text = getStageMarkerText(stage)
    local label, versions = text.label, text.versions
    local labelWidth, labelHeight = text.labelWidth, text.labelHeight
    local versionsWidth, versionsHeight = text.versionsWidth, text.versionsHeight
    local bTabOpen = IsValid(marauth.ui.tab) and !marauth.ui.tab.bClosing
    local bRadioOpen = IsValid(marauth.radio.badge) and !marauth.radio.badge.bClosing
    local bCreatorOpen = IsValid(marauth.ui.create) and marauth.ui.create:IsVisible()
    local slide = FrameTime() * MARAUTH_STAGE_MARKER_SLIDE_SPEED
    stageMarkerOffset = Lerp(slide, stageMarkerOffset, bRadioOpen and MARAUTH_STAGE_MARKER_RADIO_OFFSET or 0)
    stageMarkerCenter = Lerp(slide, stageMarkerCenter, bTabOpen and 1 or 0)
    stageMarkerLower = Lerp(slide, stageMarkerLower, ( bTabOpen or bCreatorOpen ) and 1 or 0)

    local padding = MARAUTH_STAGE_MARKER_PADDING
    local height = math.max(labelHeight, versionsHeight) + padding
    local logoInset = MARAUTH_STAGE_MARKER_LOGO_INSET
    local logoSize = height - logoInset * 2

    local bottomInset = Lerp(stageMarkerLower, MARAUTH_STAGE_MARKER_INSET, MARAUTH_STAGE_MARKER_TAB_INSET)
    local top = ScrH() - bottomInset - height

    local versionsBoxWidth = versionsWidth + padding * 2
    local chipWidth = logoSize + logoInset * 2 + labelWidth + padding * 2 - logoInset
    local cornerRight = ScrW() - MARAUTH_STAGE_MARKER_INSET - stageMarkerOffset
    local centeredRight = ( ScrW() + chipWidth + versionsBoxWidth ) / 2
    local right = Lerp(stageMarkerCenter, cornerRight, centeredRight)
    local versionsX = right - versionsBoxWidth
    local chipX = versionsX - chipWidth


    marauth.render.Draw(0, chipX, top, chipWidth, height, text.fill)
    marauth.render.DrawOutlined(0, versionsX, top, versionsBoxWidth, height, text.line, 1)

    local ink = text.ink
    marauth.render.DrawMaterial(0, chipX + logoInset, top + logoInset, logoSize, logoSize, ink, MARAUTH_MATERIAL_LOGO_FLAT)
    draw.SimpleText(label, "marauth.marker.title", chipX + logoSize + logoInset + padding - logoInset, top + height / 2, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(versions, "marauth.marker.subtitle", versionsX + padding, top + height / 2, text.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

--- Draws every above-VGUI HUD layer, then the debug overlays, the work-in-progress stage marker and the black fade layer on top of all VGUI. A schema clears or blanks `GM.Stage` to drop the marker, and a player drops it for themselves with the Video Mode setting.
---
--- Everything after the layer pass is deliberately unshaded. The debug overlay has to stay pixel-exact to be read off the screen, the stage marker is a watermark rather than part of the HUD, and the fade is the one layer nothing may show through - routed through a shader that edge-fades and can be switched off entirely, a black that is meant to be opaque would stop being opaque.
---@realm client
function GM:PostRenderVGUI()
    marauth.hud:RenderPass(MARAUTH_HUD_PASS_OVERLAY)

    marauth.debug:Paint()

    if ( isstring(self.Stage) and self.Stage != "" and !( marauth.hud.IsVideoMode and marauth.hud:IsVideoMode() ) ) then
        DrawStageMarker(self.Stage)
    end

    marauth.fade:Render()
    marauth.boot:RenderCurtain()
end

--- Cancels an active interaction or closes the tab menu instead of opening the pause menu. Lets a player press ESC to bail out of a "hold to progress" action without the pause menu popping up over the dial.
---@realm client
---@return boolean|nil bShow False to suppress the pause menu, nil to allow it.
function GM:OnPauseMenuShow()
    if ( marauth.entityMenu and IsValid(marauth.entityMenu.panel) ) then
        marauth.entityMenu.panel:CloseMenu()
        return false
    end

    if ( marauth.interactionHUD and marauth.interactionHUD:IsActive() ) then
        net.Start("marauth.interaction.cancel")
            net.WriteDouble(marauth.interactionHUD.id)
        net.SendToServer()

        return false
    end

    if ( IsValid(marauth.ui.spawn) ) then return false end

    if ( IsValid(marauth.ui.tab) ) then
        marauth.ui.tab:Close()
        return false
    end
end
