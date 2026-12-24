--- The actions other people read when someone is tired: a forced `/me` for every yawn, nod, collapse and waking, picked at random from a pool so the chat does not repeat itself. Lines are written to follow the character's name, and `{their}`, `{them}` and `{themselves}` become the character's own pronouns.
---@realm server

local EXHAUSTION = marauth.exhaustion

--- Pools of action lines by moment. A schema may replace or extend any of them.
---@type table<string, string[]>
EXHAUSTION.emotes = {
    yawn = {
        "yawns widely.",
        "lets out a long, jaw-cracking yawn.",
        "yawns into the back of {their} hand.",
        "stifles a yawn, eyes watering.",
        "yawns, stretching until something pops.",
        "fails to hold back a yawn.",
        "yawns so hard {their} eyes squeeze shut.",
        "covers {their} mouth as a yawn takes over.",
        "yawns and blinks the tears out of {their} eyes.",
        "gives a slow, shuddering yawn.",
        "yawns mid-breath and loses the thread for a second.",
        "tries to swallow a yawn and loses.",
    },
    caught = {
        "catches the yawn and yawns too.",
        "watches someone yawn and can't help joining in.",
        "yawns right back.",
        "tries not to yawn, and yawns anyway.",
        "feels a yawn coming on and gives in.",
        "yawns as well, as if on cue.",
        "yawns in sympathy.",
        "rolls {their} eyes at the yawning, then yawns.",
    },
    nod = {
        "nods off for a second and jerks awake.",
        "sways, eyes sliding shut, then startles awake.",
        "drifts off standing up and catches {themselves} with a gasp.",
        "blinks slowly, much too slowly, then jolts upright.",
        "stares into nothing as {their} eyelids drop, then flinches awake.",
        "lets {their} head sink forward before snapping it back up.",
        "nearly falls asleep on {their} feet.",
        "zones out completely for a moment.",
        "jerks awake, looking around as if lost.",
        "sags for a heartbeat, then shakes {their} head hard.",
        "loses a few seconds and comes back with a start.",
        "rubs {their} eyes hard after nearly dozing off.",
    },
    collapse = {
        "sways on {their} feet, eyes rolling back.",
        "staggers, fighting to keep {their} eyes open.",
        "reaches for something to lean on as {their} legs start to give.",
        "blinks hard, but the world keeps tilting.",
        "stumbles as {their} knees buckle.",
        "mumbles something and starts to slump.",
        "loses the fight to stay awake.",
        "goes pale and unsteady, eyes drooping shut.",
    },
    faint = {
        "collapses, out cold from exhaustion.",
        "crumples to the ground and doesn't get up.",
        "slumps over, asleep before hitting the floor.",
        "drops like a stone, utterly spent.",
        "folds to the ground, breathing slow and heavy.",
        "keels over, dead asleep.",
        "sinks to the floor, gone to the world.",
        "falls asleep mid-step and hits the ground.",
    },
    steady = {
        "sways, then catches {themselves} at the last moment.",
        "shakes {their} head hard and stays on {their} feet.",
        "stumbles, but somehow stays upright.",
        "blinks rapidly and steadies {themselves}.",
    },
    wake = {
        "stirs and blinks groggily awake.",
        "comes to with a groan.",
        "wakes with a start, squinting at the light.",
        "slowly opens {their} eyes, still half asleep.",
        "jerks awake, disoriented.",
        "groans and pushes {themselves} up off the floor.",
        "wakes up, rubbing {their} face.",
        "comes around, heavy-limbed and slow.",
    },
}

-- Pronoun sets by character gender. Anything else reads as they.
local PRONOUNS = {
    male = { their = "his", them = "him", themselves = "himself" },
    female = { their = "her", them = "her", themselves = "herself" },
    neutral = { their = "their", them = "them", themselves = "themselves" },
}

---@type table<Player, table<string, number>> The last line each player used for each moment, so the same one never comes twice in a row.
EXHAUSTION.lastEmote = EXHAUSTION.lastEmote or {}

---@type table<Player, number> When each player last reported nodding off.
EXHAUSTION.lastNod = EXHAUSTION.lastNod or {}

--- Fills the pronoun placeholders in a line for a player's character.
---@realm server
---@param client Player
---@param line string
---@return string text
function EXHAUSTION:FillPronouns(client, line)
    local character = client:GetCharacter()
    local gender = istable(character) and character:GetGender() or "neutral"
    local pronouns = PRONOUNS[gender] or PRONOUNS.neutral

    return ( string.gsub(line, "{(%a+)}", pronouns) )
end

--- Picks a line for a moment, never the one this player used last time.
---@realm server
---@param client Player
---@param kind string Key in `EXHAUSTION.emotes`.
---@return string|nil line
function EXHAUSTION:PickEmote(client, kind)
    local lines = self.emotes[kind]
    if ( !istable(lines) or #lines == 0 ) then return end

    self.lastEmote[client] = self.lastEmote[client] or {}

    local last = self.lastEmote[client][kind]
    local index = math.random(#lines)

    if ( #lines > 1 and index == last ) then
        index = index % #lines + 1
    end

    self.lastEmote[client][kind] = index

    return lines[index]
end

--- Makes a player perform a tired action in chat as a `/me`, so everyone within earshot reads it. Turned off for every moment by `MARAUTH_EXHAUSTION_EMOTES`, and for any one by `CanPlayerExhaustionEmote(client, kind)` returning false.
---@realm server
---@param client Player
---@param kind string Key in `EXHAUSTION.emotes`.
function EXHAUSTION:Emote(client, kind)
    if ( !MARAUTH_EXHAUSTION_EMOTES or !IsValid(client) ) then return end
    if ( hook.Run("CanPlayerExhaustionEmote", client, kind) == false ) then return end

    local line = self:PickEmote(client, kind)
    if ( !line ) then return end

    marauth.chat:Send(client, "me", self:FillPronouns(client, line))
end

--- Handles a client saying it just nodded off. Nods are scheduled on the client, so the report is checked against the server's own view: the player has to be tired enough to nod at all, on their feet, and past the cooldown.
---@realm server
---@param client Player
function EXHAUSTION:OnNod(client)
    if ( !client:Alive() or client:IsRagdolled() ) then return end
    if ( self:GetFatigue(client) < MARAUTH_EXHAUSTION_NOD_FATIGUE ) then return end

    local now = CurTime()
    if ( now - ( self.lastNod[client] or 0 ) < MARAUTH_EXHAUSTION_NOD_EMOTE_COOLDOWN ) then return end

    self.lastNod[client] = now
    self:Emote(client, "nod")
end
