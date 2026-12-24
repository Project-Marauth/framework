--- Recording. Each character and account in play has a state here: what it has already reached, loaded from the database before anything new is recorded, and the clock its milestones are timed on. A character's clock is its own play time. An account's is the time funnels have seen it on the server, since the framework keeps no running total for accounts.
---
--- A character or account met for the first time is new when it was made in the last hour; anything older is tracked from partway through and left out of the report by default. For a character like that, the items it already holds and the play time marks it already passed are written down as a baseline that never counts, so they are not mistaken for things it just did; what it reaches afterwards counts, since its play time is its own and complete. An account like that never counts at all, because its clock only started when funnels first saw it.
---@realm server

local funnels = marauth.funnels

-- How recent a character's creation or an account's first join must be for the addon to count it as seen from the start.
local FRESH_WINDOW = 3600

-- Most play time a character may already have and still count as new.
local FRESH_PLAYTIME = 600

-- Most levels one level-up is expanded into, so a staff command setting a skill to its ceiling cannot queue thousands of rows.
local LEVEL_SPAN_LIMIT = 200

-- Seconds a staff-given item stays marked, so the scan that follows the give files it as excluded.
local STAFF_MARK_SECONDS = 10

funnels.characters = funnels.characters or {}
funnels.accounts = funnels.accounts or {}

--- The faction id a character is in now, or empty.
---@realm server
---@param character table
---@return string id
local function factionID(character)
    local faction = character:GetFactionTable()

    return istable(faction) and isstring(faction.id) and string.sub(faction.id, 1, 64) or ""
end

--- Whether a character was made recently enough, and played little enough, to have been seen from its start.
---@realm server
---@param character table
---@return boolean
local function looksNew(character)
    local created = tonumber(character.createTime) or 0
    if ( created <= 0 or os.time() - created > FRESH_WINDOW ) then return false end

    return character:GetPlayTime() < FRESH_PLAYTIME
end

--- Replays the milestones that arrived while a state was still loading.
---@realm server
---@param state table
---@param record fun(entry: table)
local function replayPending(state, record)
    local pending = state.pending
    state.pending = {}

    for i = 1, #pending do
        record(pending[i])
    end
end

-- ---------------------------------------------------------------------------
-- Characters
-- ---------------------------------------------------------------------------

--- Starts tracking a character, or returns the state it already has. Loading its row and milestones is asynchronous; anything reached meanwhile waits in the state and is recorded once loading is done.
---@realm server
---@param character table
---@param bCreated? boolean The character was made just now.
---@return table|nil state
function funnels:TrackCharacter(character, bCreated)
    if ( !self:IsActive() or !istable(character) ) then return nil end

    local id = tonumber(character.id) or 0
    if ( id <= 0 ) then return nil end

    local state = self.characters[id]
    if ( state ) then
        state.character = character
        return state
    end

    local client = character:GetPlayer()
    if ( IsValid(client) and client:IsBot() ) then return nil end

    state = {
        id = id,
        character = character,
        steamID64 = tostring(character.steamID64 or ( IsValid(client) and client:SteamID64() ) or ""),
        reached = {},
        pending = {},
        staffItems = {},
        bLoaded = false,
    }

    self.characters[id] = state
    self:Flush()

    self:Select("SELECT bFromStart, version FROM " .. self:Table("funnels_characters") .. " WHERE id = ?", { id }, function(rows)
        funnels:Select("SELECT milestone, count FROM " .. funnels:Table("funnels_character_milestones") .. " WHERE charID = ?", { id }, function(milestones, bSuccess)
            if ( funnels.characters[id] != state ) then return end

            funnels:OnCharacterStateLoaded(state, rows[1], milestones, bCreated == true, bSuccess)
        end)
    end)

    return state
end

--- Finishes loading a character's state: files it as new or as tracked from partway through when it has no row yet, then records what waited, then looks through its belongings.
---@realm server
---@param state table
---@param row table|nil Its row, when it has one.
---@param milestones table Its milestone rows.
---@param bCreated boolean
---@param bSuccess boolean Whether the milestone read worked. When it failed nothing is recorded for this character this session, rather than risk recording everything again.
function funnels:OnCharacterStateLoaded(state, row, milestones, bCreated, bSuccess)
    if ( !bSuccess ) then
        state.bBroken = true
        return
    end

    for i = 1, #milestones do
        local entry = milestones[i]
        state.reached[entry.milestone] = math.max(state.reached[entry.milestone] or 0, tonumber(entry.count) or 1)
    end

    local character = state.character

    if ( istable(row) ) then
        state.bFromStart = tonumber(row.bFromStart) == 1
        state.version = tostring(row.version or "")
    else
        state.bFromStart = bCreated or looksNew(character)
        state.version = self:GetVersion()
        state.bBaseline = !state.bFromStart

        self:Queue("INSERT INTO " .. self:Table("funnels_characters") .. " (id, steamID64, createdAt, bFromStart, version, faction, playTime, lastSeen, bStaff, bGone) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0)", {
            state.id,
            state.steamID64,
            tonumber(character.createTime) or os.time(),
            state.bFromStart and 1 or 0,
            state.version,
            factionID(character),
            math.floor(character:GetPlayTime()),
            os.time(),
            self:IsStaffCharacter(character) and 1 or 0,
        })
    end

    state.bLoaded = true

    replayPending(state, function(entry)
        funnels:RecordCharacter(state, entry.id, entry.opts, entry.playTime, entry.time)
    end)

    if ( MARAUTH_CONFIG_FUNNELS_ITEMS == true ) then
        self:ScanItems(character)
    end

    self:CheckPlayTime(character)

    state.bBaseline = nil

    self:SaveCharacter(character)
end

--- Whether a character belongs to a staff account, whose characters the report leaves out by default.
---@realm server
---@param character table
---@return boolean
function funnels:IsStaffCharacter(character)
    local client = character:GetPlayer()

    return IsValid(client) and isfunction(client.IsStaff) and client:IsStaff() or false
end

--- Writes a character's play time, faction, last sighting and staff mark to its row.
---@realm server
---@param character table
function funnels:SaveCharacter(character)
    local state = istable(character) and self.characters[tonumber(character.id) or 0]
    if ( !state or !state.bLoaded ) then return end

    self:Queue("UPDATE " .. self:Table("funnels_characters") .. " SET playTime = ?, faction = ?, lastSeen = ?, bStaff = ? WHERE id = ?", {
        math.floor(character:GetPlayTime()),
        factionID(character),
        os.time(),
        self:IsStaffCharacter(character) and 1 or 0,
        state.id,
    })
end

--- Records that a character reached a milestone. The first time writes the play time it took; later times only add to its count, unless `opts.bOnce` says repeats mean nothing. This is the call a schema makes for its own milestones.
---@realm server
---@param character table
---@param id string Milestone id.
---@param opts? table `{ bOnce?: boolean, bExcluded?: boolean }`. `bExcluded` records it without counting it, for something staff handed out.
---@return boolean bRecorded False when funnels are off or the id is not valid.
function funnels:Reach(character, id, opts)
    if ( !self:IsActive() or !self:IsValidID(id) ) then return false end

    local state = self:TrackCharacter(character)
    if ( !state or state.bBroken ) then return false end

    opts = istable(opts) and opts or {}

    local playTime = math.floor(character:GetPlayTime())

    if ( !state.bLoaded ) then
        state.pending[#state.pending + 1] = { id = id, opts = opts, playTime = playTime, time = os.time() }
        return true
    end

    self:RecordCharacter(state, id, opts, playTime, os.time())

    return true
end

--- Writes one character milestone, or adds to its count.
---@realm server
---@param state table
---@param id string
---@param opts table
---@param playTime number Seconds played when it happened.
---@param time number When it happened.
---@return boolean bFirst Whether this was the first time.
function funnels:RecordCharacter(state, id, opts, playTime, time)
    local count = state.reached[id]

    if ( count ) then
        if ( opts.bOnce ) then return false end

        state.reached[id] = count + 1
        self:Queue("UPDATE " .. self:Table("funnels_character_milestones") .. " SET count = count + 1 WHERE charID = ? AND milestone = ?", { state.id, id })

        return false
    end

    local bExcluded = opts.bExcluded == true or state.bBaseline == true
    state.reached[id] = 1

    self:Queue("INSERT INTO " .. self:Table("funnels_character_milestones") .. " (charID, milestone, playTime, reachedAt, version, count, bExcluded) VALUES (?, ?, ?, ?, ?, 1, ?)", {
        state.id,
        id,
        playTime,
        time,
        self:GetVersion(),
        bExcluded and 1 or 0,
    })

    hook.Run("OnFunnelMilestoneReached", MARAUTH_FUNNELS_SUBJECT_CHARACTER, state.id, id, playTime, bExcluded)

    return true
end

--- Records a milestone at each level between two, so a jump of several levels at once still marks every one passed.
---@realm server
---@param character table
---@param prefix string Id parts before the level, already joined.
---@param level number
---@param previous number|nil
function funnels:ReachLevels(character, prefix, level, previous)
    level = math.floor(tonumber(level) or 0)
    previous = math.floor(tonumber(previous) or ( level - 1 ))

    local from = math.max(previous + 1, level - LEVEL_SPAN_LIMIT + 1, 1)

    for each = from, level do
        self:Reach(character, prefix .. ":" .. each, { bOnce = true })
    end
end

--- Marks an item staff just gave a character, so the scan that follows files it as excluded.
---@realm server
---@param character table
---@param class string
function funnels:MarkStaffItem(character, class)
    local state = self:TrackCharacter(character)
    if ( !state or !isstring(class) ) then return end

    state.staffItems[class] = CurTime() + STAFF_MARK_SECONDS
end

--- Every item class a character holds, in its backpack, its equipment and what it wears. Issued gear, which the framework hands out on every spawn, is not something the character got.
---@realm server
---@param character table
---@return table classes `{ [class] = true }`
function funnels:CollectItemClasses(character)
    local classes = {}
    local inventory = character:GetInventory()

    if ( istable(inventory) and istable(inventory.items) ) then
        for rowID, entry in pairs(inventory.items) do
            if ( !istable(entry) or !isstring(entry.class) ) then continue end
            if ( marauth.item.row:GetData(rowID).bIssued == true ) then continue end

            classes[entry.class] = true
        end
    end

    for _, _, definition, _, data in character:IterEquipment() do
        if ( istable(definition) and !( istable(data) and data.bIssued == true ) ) then
            classes[definition.id] = true
        end
    end

    for _, definition, _, data in character:IterApparel() do
        if ( istable(definition) and !( istable(data) and data.bIssued == true ) ) then
            classes[definition.id] = true
        end
    end

    return classes
end

--- Records each kind of item a character holds for the first time. Run shortly after every change to its belongings, which catches an item however it arrived: picked up, bought, crafted, traded or taken from storage.
---@realm server
---@param character table
function funnels:ScanItems(character)
    local state = self.characters[tonumber(character.id) or 0]
    if ( !state or !state.bLoaded or state.bBroken ) then return end

    local now = CurTime()

    for class in pairs(self:CollectItemClasses(character)) do
        local id = "item:" .. class
        if ( state.reached[id] or !self:IsValidID(id) ) then continue end

        local mark = state.staffItems[class]
        self:Reach(character, id, { bOnce = true, bExcluded = mark != nil and mark > now })
    end

    for class, deadline in pairs(state.staffItems) do
        if ( deadline <= now ) then
            state.staffItems[class] = nil
        end
    end
end

--- Schedules an item scan a moment after a change, so a burst of changes is looked at once.
---@realm server
---@param character table
function funnels:QueueItemScan(character)
    if ( MARAUTH_CONFIG_FUNNELS_ITEMS != true ) then return end

    local id = tonumber(character.id) or 0
    if ( !self.characters[id] ) then return end

    timer.Create("marauth.funnels.scan." .. id, 1, 1, function()
        local state = funnels.characters[id]
        if ( state and istable(state.character) ) then
            funnels:ScanItems(state.character)
        end
    end)
end

--- Records the play time milestones a character has passed.
---@realm server
---@param character table
function funnels:CheckPlayTime(character)
    local state = self.characters[tonumber(character.id) or 0]
    if ( !state or !state.bLoaded ) then return end

    local hours = character:GetPlayTime() / 3600
    local steps = MARAUTH_CONFIG_FUNNELS_PLAYTIME_HOURS or {}

    for i = 1, #steps do
        local step = tonumber(steps[i])
        if ( step and hours >= step ) then
            self:Reach(character, "character:played:" .. step, { bOnce = true })
        end
    end
end

--- Stops tracking a character, after writing its row.
---@realm server
---@param id number
function funnels:ForgetCharacter(id)
    local state = self.characters[id]
    if ( !state ) then return end

    if ( istable(state.character) ) then
        self:SaveCharacter(state.character)
    end

    timer.Remove("marauth.funnels.scan." .. id)
    self.characters[id] = nil
end

-- ---------------------------------------------------------------------------
-- Accounts
-- ---------------------------------------------------------------------------

--- The seconds an account has been on the server since funnels first saw it.
---@realm server
---@param state table
---@return number seconds
local function accountPlayTime(state)
    local running = state.sessionStart and math.max(0, CurTime() - state.sessionStart) or 0

    return ( state.banked or 0 ) + running
end

--- Starts tracking an account for this session, or returns the state it already has.
---@realm server
---@param client Player
---@return table|nil state
function funnels:TrackAccount(client)
    if ( !self:IsActive() or !IsValid(client) or client:IsBot() ) then return nil end

    local steamID64 = client:SteamID64()
    local state = self.accounts[steamID64]
    if ( state ) then return state end

    state = {
        steamID64 = steamID64,
        client = client,
        reached = {},
        pending = {},
        banked = 0,
        sessions = 1,
        sessionStart = CurTime(),
        bLoaded = false,
    }

    self.accounts[steamID64] = state
    self:Flush()

    self:Select("SELECT bFromStart, version, playTime, sessions FROM " .. self:Table("funnels_accounts") .. " WHERE steamID64 = ?", { steamID64 }, function(rows)
        funnels:Select("SELECT milestone, count FROM " .. funnels:Table("funnels_account_milestones") .. " WHERE steamID64 = ?", { steamID64 }, function(milestones, bSuccess)
            if ( funnels.accounts[steamID64] != state ) then return end

            if ( istable(rows[1]) ) then
                funnels:OnAccountStateLoaded(state, rows[1], milestones, nil, bSuccess)
                return
            end

            funnels:Select("SELECT firstJoin FROM " .. marauth.database:Table("players") .. " WHERE steamID64 = ?", { steamID64 }, function(players)
                if ( funnels.accounts[steamID64] != state ) then return end

                local firstJoin = istable(players[1]) and tonumber(players[1].firstJoin) or 0
                funnels:OnAccountStateLoaded(state, nil, milestones, firstJoin, bSuccess)
            end)
        end)
    end)

    return state
end

--- Finishes loading an account's state, filing it as new or as tracked from partway through when it has no row yet.
---@realm server
---@param state table
---@param row table|nil
---@param milestones table
---@param firstJoin number|nil When the account first joined, read only for one without a row.
---@param bSuccess boolean
function funnels:OnAccountStateLoaded(state, row, milestones, firstJoin, bSuccess)
    if ( !bSuccess ) then
        state.bBroken = true
        return
    end

    for i = 1, #milestones do
        local entry = milestones[i]
        state.reached[entry.milestone] = math.max(state.reached[entry.milestone] or 0, tonumber(entry.count) or 1)
    end

    if ( istable(row) ) then
        state.bFromStart = tonumber(row.bFromStart) == 1
        state.version = tostring(row.version or "")
        state.banked = tonumber(row.playTime) or 0
        state.sessions = ( tonumber(row.sessions) or 0 ) + 1
    else
        firstJoin = tonumber(firstJoin) or 0
        state.bFromStart = firstJoin > 0 and os.time() - firstJoin <= FRESH_WINDOW
        state.version = self:GetVersion()

        self:Queue("INSERT INTO " .. self:Table("funnels_accounts") .. " (steamID64, firstSeen, bFromStart, version, playTime, sessions, lastSeen, bStaff) VALUES (?, ?, ?, ?, 0, 1, ?, ?)", {
            state.steamID64,
            firstJoin > 0 and firstJoin or os.time(),
            state.bFromStart and 1 or 0,
            state.version,
            os.time(),
            self:IsStaffAccount(state) and 1 or 0,
        })
    end

    state.bLoaded = true

    if ( state.bFromStart ) then
        self:RecordAccount(state, "account:joined", { bOnce = true }, 0, os.time())
    end

    replayPending(state, function(entry)
        funnels:RecordAccount(state, entry.id, entry.opts, entry.playTime, entry.time)
    end)

    self:SaveAccount(state)
end

--- Whether an account's player is staff.
---@realm server
---@param state table
---@return boolean
function funnels:IsStaffAccount(state)
    local client = state.client

    return IsValid(client) and isfunction(client.IsStaff) and client:IsStaff() or false
end

--- Writes an account's clock, session count, last sighting and staff mark to its row.
---@realm server
---@param state table
function funnels:SaveAccount(state)
    if ( !state or !state.bLoaded ) then return end

    self:Queue("UPDATE " .. self:Table("funnels_accounts") .. " SET playTime = ?, sessions = ?, lastSeen = ?, bStaff = ? WHERE steamID64 = ?", {
        math.floor(accountPlayTime(state)),
        state.sessions,
        os.time(),
        self:IsStaffAccount(state) and 1 or 0,
        state.steamID64,
    })
end

--- Records that an account reached a milestone, timed on the account's own clock. The account counterpart of `Reach`, for things that belong to the person rather than to one character, such as finishing a tutorial.
---@realm server
---@param client Player
---@param id string Milestone id.
---@param opts? table `{ bOnce?: boolean, bExcluded?: boolean }`.
---@return boolean bRecorded
function funnels:ReachAccount(client, id, opts)
    if ( !self:IsActive() or !self:IsValidID(id) ) then return false end

    local state = self:TrackAccount(client)
    if ( !state or state.bBroken ) then return false end

    opts = istable(opts) and opts or {}

    local playTime = math.floor(accountPlayTime(state))

    if ( !state.bLoaded ) then
        state.pending[#state.pending + 1] = { id = id, opts = opts, playTime = playTime, time = os.time() }
        return true
    end

    self:RecordAccount(state, id, opts, playTime, os.time())

    return true
end

--- Writes one account milestone, or adds to its count.
---@realm server
---@param state table
---@param id string
---@param opts table
---@param playTime number
---@param time number
---@return boolean bFirst
function funnels:RecordAccount(state, id, opts, playTime, time)
    local count = state.reached[id]

    if ( count ) then
        if ( opts.bOnce ) then return false end

        state.reached[id] = count + 1
        self:Queue("UPDATE " .. self:Table("funnels_account_milestones") .. " SET count = count + 1 WHERE steamID64 = ? AND milestone = ?", { state.steamID64, id })

        return false
    end

    local bExcluded = opts.bExcluded == true or !state.bFromStart
    state.reached[id] = 1

    self:Queue("INSERT INTO " .. self:Table("funnels_account_milestones") .. " (steamID64, milestone, playTime, reachedAt, version, count, bExcluded) VALUES (?, ?, ?, ?, ?, 1, ?)", {
        state.steamID64,
        id,
        playTime,
        time,
        self:GetVersion(),
        bExcluded and 1 or 0,
    })

    hook.Run("OnFunnelMilestoneReached", MARAUTH_FUNNELS_SUBJECT_ACCOUNT, state.steamID64, id, playTime, bExcluded)

    return true
end

--- Records the play time milestones an account has passed.
---@realm server
---@param client Player
function funnels:CheckAccountPlayTime(client)
    local state = self.accounts[client:SteamID64()]
    if ( !state or !state.bLoaded ) then return end

    local hours = accountPlayTime(state) / 3600
    local steps = MARAUTH_CONFIG_FUNNELS_PLAYTIME_HOURS or {}

    for i = 1, #steps do
        local step = tonumber(steps[i])
        if ( step and hours >= step ) then
            self:ReachAccount(client, "account:played:" .. step, { bOnce = true })
        end
    end
end

--- Stops tracking an account and every character of it, after writing their rows.
---@realm server
---@param steamID64 string
function funnels:ForgetAccount(steamID64)
    for id, state in pairs(self.characters) do
        if ( state.steamID64 == steamID64 ) then
            self:ForgetCharacter(id)
        end
    end

    local state = self.accounts[steamID64]
    if ( state ) then
        self:SaveAccount(state)
        self.accounts[steamID64] = nil
    end
end

--- Writes every tracked row, for the periodic save and for shutdown.
---@realm server
function funnels:SaveEveryone()
    for _, state in pairs(self.characters) do
        if ( istable(state.character) ) then
            self:SaveCharacter(state.character)
        end
    end

    for _, state in pairs(self.accounts) do
        self:SaveAccount(state)
    end
end
