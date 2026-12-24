---@class marauth.voice
--- Voice chat service. Central home for everything voice: the audibility rules consumed by `GM:PlayerCanHearPlayersVoice` (range + brush occlusion) and the registry of speaker icon sets rendered above talking players' heads. Each icon set pairs a static base texture with a "mover" texture that the client scales with the talker's live voice volume. Schemas and addons can register additional sets (e.g. a radio icon) and route players to them through the `GetPlayerVoiceIcon` hook.
marauth.voice = marauth.voice or {}
marauth.voice.icons = marauth.voice.icons or {}

--- Vector glyph drawers keyed by the same ids as `icons`, used by the HUD voice panel. The panel draws its badge contents from primitives rather than a texture, so an icon set that wants to appear there registers a drawer here as well.
---@type table<string, function>
marauth.voice.glyphs = marauth.voice.glyphs or {}

-- Fraction of a talker's range that still carries through brush geometry. Occlusion is only tested past this fraction, so a wall never mutes someone standing right next to you and only bites near the edge of the range.
MARAUTH_VOICE_OCCLUSION_SCALE = 0.65

-- Speaker indicator rendering.
MARAUTH_VOICE_FADE_SPEED = 6
MARAUTH_VOICE_VOLUME_SMOOTHING = 12
MARAUTH_VOICE_ICON_SIZE = 24
MARAUTH_VOICE_ICON_OFFSET = 12
MARAUTH_VOICE_MOVER_REVEAL_MIN = 0.15

-- How long a wall test between one listener and one talker is trusted, in seconds, and how much longer a single result may be held at random. Walls do not move, and people cross a doorway slowly next to how often the engine asks, so the traces are spent once per pair per hold instead of three times a second. The random part keeps the pairs of a crowd from all coming due in the same tick.
MARAUTH_VOICE_OCCLUSION_HOLD = 1
MARAUTH_VOICE_OCCLUSION_JITTER = 0.5

-- How far below the eyes the second occlusion sample sits: roughly chest height.
local OCCLUSION_CHEST_DROP = 20

-- How far a listener's second hearing point has to move, in units, before the wall verdicts taken from it are thrown away. A point that only drifts keeps them; one that jumps to another place has to be looked from again.
local EAR_SHIFT = 64

-- What the audibility test knows about each player, measured once per server tick. The engine asks about every listener and talker pair in a single burst, so a player is read the first time a burst names them and every other pair in that burst is settled from these numbers alone. Weak keys, so a player who leaves drops out with their entity.
local snapshots = setmetatable({}, { __mode = "k" })

-- Reused by every occlusion trace, so a burst of them allocates nothing.
local occlusionFilter = {}
local occlusionResult = {}
local occlusionTrace = {
    mask = MASK_SOLID_BRUSHONLY,
    filter = occlusionFilter,
    output = occlusionResult,
}

local TickCount = engine.TickCount

-- Voice modes, cycled with the rebindable voice-mode key (the `voice.key` option, default H). The mode a talker is on decides how far their voice carries.
MARAUTH_VOICE_MODE_WHISPER = 1
MARAUTH_VOICE_MODE_SPEAK = 2
MARAUTH_VOICE_MODE_YELL = 3

--- Ordered voice-mode registry, keyed by mode index and cycled in that order. `getRange` resolves the mode's audible radius at call time rather than capturing it here, so a schema that overrides `MARAUTH_CONFIG_CHAT_VOICE_*` after this file loads still takes effect. Colours are literals because `src/ui/sh_colors.lua` loads after the services pass, so `MARAUTH_COLOR_*` doesn't exist yet.
---@type table<number, table>
marauth.voice.modes = {
    [MARAUTH_VOICE_MODE_WHISPER] = {
        name = "whisper",
        label = "@voice.label.whisper",
        verb = "@voice.verb.whisper",
        color = Color(200, 200, 200),
        getRange = function() return MARAUTH_CONFIG_CHAT_VOICE_WHISPER end,
    },
    [MARAUTH_VOICE_MODE_SPEAK] = {
        name = "speak",
        label = "@voice.label.speak",
        verb = "@voice.verb.speak",
        color = Color(255, 255, 255),
        getRange = function() return MARAUTH_CONFIG_CHAT_VOICE_SPEAK end,
    },
    [MARAUTH_VOICE_MODE_YELL] = {
        name = "yell",
        label = "@voice.label.yell",
        verb = "@voice.verb.yell",
        color = Color(255, 100, 100),
        getRange = function() return MARAUTH_CONFIG_CHAT_VOICE_YELL end,
    },
}

--- Normalises an arbitrary value into a registered voice-mode index. Non-numeric, fractional, and out-of-range values all resolve to nil so callers can tell "no mode" from "the default mode".
---@realm shared
---@param mode any Candidate mode index.
---@return number|nil mode The validated index, or nil when it names no registered mode.
function marauth.voice:ValidateMode(mode)
    mode = math.floor(tonumber(mode) or 0)
    if ( self.modes[mode] == nil ) then return nil end

    return mode
end

--- Returns the voice mode a player is currently transmitting on, falling back to speak for invalid players and unseeded state.
---@realm shared
---@param client Player The player to read.
---@return number mode One of the `MARAUTH_VOICE_MODE_*` constants.
function marauth.voice:GetMode(client)
    if ( !IsValid(client) ) then return MARAUTH_VOICE_MODE_SPEAK end

    return self:ValidateMode(client:GetSyncVar("marauth.voicemode")) or MARAUTH_VOICE_MODE_SPEAK
end

--- Returns the registry entry for a voice mode, falling back to the speak entry so callers can index the result unguarded.
---@realm shared
---@param mode number Mode index.
---@return table data The mode's `{ name, label, verb, color, getRange }` entry.
function marauth.voice:GetModeData(mode)
    return self.modes[self:ValidateMode(mode) or MARAUTH_VOICE_MODE_SPEAK]
end

--- Returns how far a voice mode carries, in units.
---@realm shared
---@param mode number Mode index.
---@return number range Audible radius in units, never negative.
function marauth.voice:GetModeRange(mode)
    local range = self:GetModeData(mode).getRange()
    if ( !isnumber(range) ) then return 0 end

    return math.max(range, 0)
end

--- Returns the mode that follows `mode` in the cycle, wrapping past the last registered mode back to the first.
---@realm shared
---@param mode number Mode index to advance from.
---@return number mode The next mode index.
function marauth.voice:GetNextMode(mode)
    local nextMode = ( self:ValidateMode(mode) or MARAUTH_VOICE_MODE_SPEAK ) + 1
    if ( self.modes[nextMode] == nil ) then return MARAUTH_VOICE_MODE_WHISPER end

    return nextMode
end

--- Registers an icon set for the speaker indicator. Both textures cover the same square; the mover is revealed bottom-up across its fill band by the talker's voice volume, so it fills like a meter (more visible when loud, less when quiet).
---@realm shared
---@param id string Registry key, e.g. `"mic"`.
---@param base string Material path of the static outline texture.
---@param mover string Material path of the volume-driven inner texture.
---@param fillTop? number Top of the mover's opaque band, as a fraction of the texture height. Defaults to 0.
---@param fillBottom? number Bottom of the mover's opaque band, as a fraction of the texture height. Defaults to 1.
function marauth.voice:RegisterIcon(id, base, mover, fillTop, fillBottom)
    if ( !isstring(id) or id == "" ) then return end
    if ( !isstring(base) or !isstring(mover) ) then return end

    self.icons[id] = {
        base = base,
        mover = mover,
        fillTop = math.Clamp(tonumber(fillTop) or 0, 0, 1),
        fillBottom = math.Clamp(tonumber(fillBottom) or 1, 0, 1),
    }
end

--- Returns the icon set registered under `id`, or nil.
---@realm shared
---@param id string
---@return table|nil # `{ base = string, mover = string }`.
function marauth.voice:GetIcon(id)
    if ( !isstring(id) ) then return nil end

    return self.icons[id]
end

--- Registers the vector glyph the HUD voice panel draws inside its badge for an icon set. The drawer is handed a square box and paints into it with `marauth.render` primitives, the way the built-in microphone does.
---@realm client
---@param id string Registry key, matching the id passed to `RegisterIcon`.
---@param drawer fun(x: number, y: number, size: number, color: Color, fill: number) Draws the glyph into the box; `fill` is the talker's smoothed level in [0, 1].
function marauth.voice:RegisterGlyph(id, drawer)
    if ( !isstring(id) or id == "" ) then return end
    if ( !isfunction(drawer) ) then return end

    self.glyphs[id] = drawer
end

--- Returns the glyph drawer registered under `id`, falling back to the microphone so a caller can always draw something.
---@realm client
---@param id string
---@return function|nil drawer
function marauth.voice:GetGlyph(id)
    return self.glyphs[id] or self.glyphs["mic"]
end

--- Resolves which icon set id applies to a talker. Addons return a registered id from the `GetPlayerVoiceIcon` hook (e.g. `"radio"` while the talker is keyed up on a frequency); anything unregistered falls back to `"mic"`.
---@realm shared
---@param client Player The talking player.
---@return string id A registered icon id.
function marauth.voice:ResolveIconID(client)
    local id = hook.Run("GetPlayerVoiceIcon", client)
    if ( isstring(id) and self.icons[id] ) then return id end

    return "mic"
end

marauth.voice:RegisterIcon("mic", "marauth/voice/mic.png", "marauth/voice/mic_mover.png", 0.159, 0.5)
marauth.voice:RegisterIcon("radio", "marauth/voice/radio.png", "marauth/voice/radio_mover.png", 0.444, 0.535)

--- Returns how far a talker's voice carries, in units, resolved from the voice mode they cycled to with the voice-mode key (whisper / speak / yell). Addons and schemas can replace it per-player by returning a number from the `GetPlayerVoiceRange` hook (a radio suppressing the open mic, a concealed observer), or stretch the mode's radius by returning a multiplier from `GetPlayerVoiceRangeScale` (a megaphone). An override always wins over a scale, so nothing that mutes a player can be undone by an item that amplifies them. The audibility test asks both hooks once per talker each time the engine refreshes who hears whom, about three times a second while anyone talks, so they should answer from cached state.
---@realm shared
---@param talker Player The player transmitting.
---@return number range Audible radius in units.
function marauth.voice:GetRange(talker)
    if ( !IsValid(talker) ) then return 0 end

    local override = hook.Run("GetPlayerVoiceRange", talker)
    if ( isnumber(override) ) then return math.max(override, 0) end

    local range = self:GetModeRange(self:GetMode(talker))
    local scale = hook.Run("GetPlayerVoiceRangeScale", talker)
    if ( isnumber(scale) and scale > 0 ) then range = range * scale end

    return range
end

--- Returns a player's audibility record, creating it on first use.
---@param client Player
---@return table snapshot
local function snapshotOf(client)
    local snapshot = snapshots[client]

    if ( !snapshot ) then
        snapshot = {}
        snapshots[client] = snapshot
    end

    return snapshot
end

--- Measures a player for this tick: whether they are here and alive, where they stand, the id their voice bridges are filed under, and any second point they hear from that a `GetPlayerHearingOrigin` listener names for them.
---@param client Player
---@param tick number The current `engine.TickCount()`.
---@return table snapshot
local function capture(client, tick)
    local snapshot = snapshotOf(client)
    local bPresent = IsValid(client) and client:Alive()

    snapshot.tick = tick
    snapshot.bPresent = bPresent
    snapshot.ear = nil

    if ( bPresent ) then
        local ear = hook.Run("GetPlayerHearingOrigin", client)

        snapshot.x, snapshot.y, snapshot.z = client:GetPos():Unpack()
        snapshot.id = client:SteamID64() or tostring(client:EntIndex())

        if ( isvector(ear) ) then
            local anchor = snapshot.earAnchor

            if ( !anchor or anchor:DistToSqr(ear) > EAR_SHIFT * EAR_SHIFT ) then
                snapshot.earAnchor = Vector(ear)
                snapshot.earSerial = ( snapshot.earSerial or 0 ) + 1
            end

            snapshot.ear = ear
        end
    end

    return snapshot
end

--- Reads what a talker's voice does this tick: whether anything silences it outright, and how far it carries with and without a wall in the way.
---@param talker Player
---@param snapshot table The talker's audibility record.
---@param tick number The current `engine.TickCount()`.
local function captureVoice(talker, snapshot, tick)
    local bSilenced = hook.Run("CanPlayerTransmitVoice", talker) == false
    local range = bSilenced and 0 or marauth.voice:GetRange(talker)
    local clearRange = range * MARAUTH_VOICE_OCCLUSION_SCALE

    snapshot.voiceTick = tick
    snapshot.bSilenced = bSilenced
    snapshot.rangeSqr = range * range
    snapshot.clearSqr = clearRange * clearRange
end

--- Returns the two points a player is sampled at for occlusion this tick: their eyes and roughly their chest.
---@param client Player
---@param tick number The current `engine.TickCount()`.
---@return Vector eyes
---@return Vector chest
local function samplePoints(client, tick)
    local snapshot = snapshotOf(client)

    if ( snapshot.sampleTick != tick ) then
        local eyes = client:EyePos()

        snapshot.sampleTick = tick
        snapshot.eyes = eyes
        snapshot.chest = Vector(eyes.x, eyes.y, eyes.z - OCCLUSION_CHEST_DROP)
    end

    return snapshot.eyes, snapshot.chest
end

--- Whether brush geometry blocks the line between two points.
---@param from Vector
---@param to Vector
---@return boolean bBlocked
local function isLineBlocked(from, to)
    occlusionTrace.start = from
    occlusionTrace.endpos = to

    util.TraceLine(occlusionTrace)

    return occlusionResult.Hit or occlusionResult.StartSolid
end

--- Returns whether brush geometry blocks every sampled line between two players. Several eye/chest height pairs are traced instead of one eye-to-eye line, so a doorframe, railing, crouching player, or shallow corner doesn't read as a solid wall. Only geometry that blocks all of the samples counts as occluding. The sample points are read once per player per tick, however many pairs they appear in.
---@realm shared
---@param listener Player The player receiving the voice stream.
---@param talker Player The player transmitting.
---@return boolean bOccluded Whether every sampled line is blocked.
function marauth.voice:IsOccluded(listener, talker)
    local tick = TickCount()
    local listenerEyes, listenerChest = samplePoints(listener, tick)
    local talkerEyes, talkerChest = samplePoints(talker, tick)

    occlusionFilter[1] = listener
    occlusionFilter[2] = talker

    if ( !isLineBlocked(listenerEyes, talkerEyes) ) then return false end
    if ( !isLineBlocked(listenerEyes, talkerChest) ) then return false end
    if ( !isLineBlocked(listenerChest, talkerEyes) ) then return false end

    return isLineBlocked(listenerChest, talkerChest)
end

--- Whether a wall stands between a listener and a talker, remembered per pair for `MARAUTH_VOICE_OCCLUSION_HOLD` seconds. The verdict is filed on the talker's record as a signed deadline: positive while the pair is walled off, negative while it is clear.
---@param listener Player
---@param talker Player
---@param spoken table The talker's audibility record.
---@return boolean bOccluded
local function isOccludedHeld(listener, talker, spoken)
    local held = spoken.occlusion

    if ( !held ) then
        held = setmetatable({}, { __mode = "k" })
        spoken.occlusion = held
    end

    local now = CurTime()
    local verdict = held[listener]
    if ( verdict and math.abs(verdict) > now ) then return verdict > 0 end

    local bOccluded = marauth.voice:IsOccluded(listener, talker)
    local deadline = now + MARAUTH_VOICE_OCCLUSION_HOLD + math.Rand(0, MARAUTH_VOICE_OCCLUSION_JITTER)

    held[listener] = bOccluded and deadline or -deadline

    return bOccluded
end

--- Whether a talker is within earshot of a point their listener hears from besides their own body: inside the talker's range, and past the share of it that carries through walls only with a clear line to their eyes or chest. The wall test is remembered per pair like the body's, in tables of its own, so neither verdict overwrites the other, and it is filed with the serial of the place it was taken from, so a verdict from one place is never read back for another.
---@param heard table The listener's audibility record, with its listening point in `ear`.
---@param listener Player
---@param talker Player
---@param spoken table The talker's audibility record.
---@return boolean bHeard
local function isHeardFrom(heard, listener, talker, spoken)
    local ear = heard.ear
    local dx, dy, dz = ear.x - spoken.x, ear.y - spoken.y, ear.z - spoken.z
    local distSqr = dx * dx + dy * dy + dz * dz
    if ( distSqr > spoken.rangeSqr ) then return false end
    if ( distSqr <= spoken.clearSqr ) then return true end

    local held = spoken.earOcclusion
    local serials = spoken.earSerials

    if ( !held ) then
        held = setmetatable({}, { __mode = "k" })
        serials = setmetatable({}, { __mode = "k" })

        spoken.earOcclusion = held
        spoken.earSerials = serials
    end

    local now = CurTime()
    local serial = heard.earSerial
    local verdict = held[listener]
    if ( verdict and serials[listener] == serial and math.abs(verdict) > now ) then return verdict < 0 end

    local eyes, chest = samplePoints(talker, TickCount())

    occlusionFilter[1] = talker
    occlusionFilter[2] = nil

    local bOccluded = isLineBlocked(ear, eyes) and isLineBlocked(ear, chest)
    local deadline = now + MARAUTH_VOICE_OCCLUSION_HOLD + math.Rand(0, MARAUTH_VOICE_OCCLUSION_JITTER)

    held[listener] = bOccluded and deadline or -deadline
    serials[listener] = serial

    return !bOccluded
end

--- Voice chat audibility, consumed by `GM:PlayerCanHearPlayersVoice`. The talker's voice mode decides the radius (see `GetRange`); past `MARAUTH_VOICE_OCCLUSION_SCALE` of that radius a solid wall between the pair also cuts the stream, so distant muffled conversations drop out while nearby ones carry through cover. The engine already short-circuits muted and deafened pairs before the hook, so those aren't re-checked here.
---
--- The engine asks this for every listener of every talker, several times a second, so nothing here is worked out per pair that can be worked out per player. Each player's position and each talker's range are read once per tick and shared by every pair that names them, and a wall test is kept per pair for `MARAUTH_VOICE_OCCLUSION_HOLD` seconds. A talker is offered to the `CanPlayerTransmitVoice(talker)` hook once per tick as well: return false from it to silence them for everyone, bridges included. A rule that depends on who is listening still belongs on `PlayerCanHearPlayersVoice`.
---
--- A listener can hear from a second place as well as from their own body, such as a device they are looking through elsewhere on the map. Return its position from `GetPlayerHearingOrigin(listener)`, which is asked once per listener each tick: a talker out of the body's earshot is then measured from that point by the same range and the same wall rule, and still plays back positionally.
---@realm shared
---@param listener Player The player receiving the voice stream.
---@param talker Player The player transmitting.
---@return boolean bCanHear Whether the listener may hear the talker.
---@return boolean b3D Whether the stream plays back positionally.
function marauth.voice:CanHear(listener, talker)
    if ( !listener or !talker ) then return false, false end

    local tick = TickCount()

    local heard = snapshots[listener]
    if ( !heard or heard.tick != tick ) then heard = capture(listener, tick) end

    local spoken = snapshots[talker]
    if ( !spoken or spoken.tick != tick ) then spoken = capture(talker, tick) end

    if ( !heard.bPresent or !spoken.bPresent ) then return false, false end

    if ( spoken.voiceTick != tick ) then captureVoice(talker, spoken, tick) end
    if ( spoken.bSilenced ) then return false, false end

    if ( SERVER and self.IsRouted and self:IsRouted(heard.id, spoken.id) ) then return true, false end

    local rangeSqr = spoken.rangeSqr
    if ( rangeSqr <= 0 ) then return false, true end

    local dx, dy, dz = heard.x - spoken.x, heard.y - spoken.y, heard.z - spoken.z
    local distSqr = dx * dx + dy * dy + dz * dz
    if ( distSqr <= rangeSqr and !( distSqr > spoken.clearSqr and isOccludedHeld(listener, talker, spoken) ) ) then return true, true end

    if ( !heard.ear ) then return false, true end

    return isHeardFrom(heard, listener, talker, spoken), true
end
