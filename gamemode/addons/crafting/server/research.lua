local CRAFTING = marauth.crafting
CRAFTING.research = CRAFTING.research or {}
CRAFTING.researchMirrors = CRAFTING.researchMirrors or {}

--- Counts a map's keys.
---@param map table
---@return number
local function CountKeys(map)
    local count = 0
    for _ in pairs(map) do
        count = count + 1
    end

    return count
end

--- Whether two class to count maps hold exactly the same classes in exactly the same amounts.
---@param first table
---@param second table
---@return boolean
local function SameParts(first, second)
    for class, count in pairs(first) do
        if ( second[class] != count ) then return false end
    end

    for class in pairs(second) do
        if ( first[class] == nil ) then return false end
    end

    return true
end

--- Resolves an item's display name.
---@param class string
---@return string
local function ItemName(class)
    local definition = marauth.item:Get(class)
    return definition and definition.name or class
end

--- Names a design the way players see it, without the trailing "Blueprint".
---@param blueprint table
---@return string
local function DesignName(blueprint)
    return (string.gsub(blueprint.name or blueprint.id or "design", " Blueprint$", ""))
end

--- Reads an experiment request into a class to count map, refusing anything malformed, oversized or naming a medium class.
---@param slate any
---@return table|nil parts
local function ParseSlate(slate)
    if ( !istable(slate) ) then return nil end

    local maxParts = math.max(1, tonumber(MARAUTH_CONFIG_RESEARCH_MAX_PARTS) or 6)
    local maxCount = math.max(1, tonumber(MARAUTH_CONFIG_RESEARCH_MAX_COUNT) or 10)
    local parts, distinct = {}, 0

    for class, count in pairs(slate) do
        if ( !isstring(class) or #class > 64 or !isnumber(count) or count != math.floor(count) ) then return nil end
        if ( count < 1 or count > maxCount or !marauth.item:Get(class) or CRAFTING:IsResearchSupply(class) ) then return nil end

        distinct = distinct + 1
        if ( distinct > maxParts ) then return nil end

        parts[class] = count
    end

    if ( distinct == 0 ) then return nil end

    return parts
end

--- Picks exact backpack rows for a class to count map, skipping issued and broken items and any row already in `excluded`, which it fills as it picks. A supply class with substitutes takes its own class first and the classes standing in for it after.
---@param inventory table
---@param materials table
---@param excluded table
---@return table|nil rowIDs
local function SelectRows(inventory, materials, excluded)
    local result = {}

    for class, count in SortedPairs(materials) do
        local accepted = CRAFTING:GetResearchSupplyClasses(class)
        local found = 0

        for pass = 1, 2 do
            for key, entry in SortedPairs(inventory.items) do
                if ( found >= count ) then break end

                local bMatch = pass == 1 and entry.class == class or pass == 2 and entry.class != class and accepted[entry.class] == true
                local rowID = tonumber(key)
                local cached = bMatch and rowID and marauth.item.row:Get(rowID)
                if ( cached and !excluded[rowID] and cached.invID == inventory.id and !cached.data.bIssued and !marauth.durability:IsBroken(rowID) ) then
                    result[#result + 1] = rowID
                    excluded[rowID] = true
                    found = found + 1
                end
            end
        end

        if ( found < count ) then return nil end
    end

    return result
end

--- Wears every research tool an experiment was drawn with.
---@param client Player
---@param rows table Tool row ids.
local function WearTools(client, rows)
    for _, rowID in ipairs(rows or {}) do
        marauth.durability:Consume(rowID, MARAUTH_DURABILITY_CONTEXT_TOOL, client)
    end
end

--- Validates a research-capable bench the player is standing at.
---@param client Player
---@param station any
---@return boolean bAllowed
---@return string|nil code
local function CanResearchAt(client, station)
    if ( !isentity(station) ) then return false, "INVALID_STATION" end

    local bAllowed, definition, code = CRAFTING:CanUseStation(client, station)
    if ( !bAllowed ) then return false, code end
    if ( !definition.bResearch ) then return false, "NO_RESEARCH" end

    return true
end

--- Registers the secret parts list that researching a blueprint takes. Server only, so no client can read the answer out of its Lua state; players find it by experimenting. `sample` names the part that identifies the design once an experiment holds it.
---@realm server
---@param blueprintID string
---@param definition table `parts` (class to count) and optional `sample`.
---@param source? string Owning content package for selective rebuilds.
---@return boolean success
function CRAFTING:RegisterResearch(blueprintID, definition, source)
    if ( !isstring(blueprintID) or !self.blueprints[blueprintID] or !istable(definition) or !istable(definition.parts) ) then return false end

    local parts = {}
    for class, count in pairs(definition.parts) do
        count = tonumber(count)
        if ( !marauth.item:Get(class) or !count or count < 1 or count != math.floor(count) or self:IsResearchSupply(class) ) then return false end

        parts[class] = count
    end

    if ( table.IsEmpty(parts) ) then return false end

    self.research[blueprintID] = {
        id = blueprintID,
        parts = parts,
        sample = parts[definition.sample] and definition.sample or nil,
        source = source or "framework",
    }

    return true
end

--- Removes one package's research definitions before it registers them again.
---@realm server
---@param source string
function CRAFTING:RemoveResearchBySource(source)
    for id, research in pairs(self.research) do
        if ( research.source == source ) then
            self.research[id] = nil
        end
    end
end

--- Judges an experiment against every design. An exact match is a success, or too advanced when the character's skill is short; otherwise the closest design the character could work out and has not worked out yet is hinted at. Changes nothing.
---@realm server
---@param character table
---@param parts table Class to count map, without the medium.
---@return table outcome `code` (SUCCESS, TOO_ADVANCED, HINT or NOTHING) and the blueprint `id`.
function CRAFTING:EvaluateExperiment(character, parts)
    for id, research in SortedPairs(self.research) do
        if ( SameParts(parts, research.parts) ) then
            local bAllowed, level, skillID = self:CanResearch(character, id)
            if ( !bAllowed ) then return { code = "TOO_ADVANCED", id = id, level = level, skillID = skillID } end

            return { code = "SUCCESS", id = id }
        end
    end

    local journal = self:GetResearchJournal(character)
    local best, bestOverlap, bestMissing

    for id, research in SortedPairs(self.research) do
        local entry = journal[id]
        if ( !(entry and entry.bDiscovered) and self:CanResearch(character, id) ) then
            local overlap = 0
            for class in pairs(parts) do
                if ( research.parts[class] ) then overlap = overlap + 1 end
            end

            local missing = CountKeys(research.parts) - overlap
            if ( overlap > 0 and (!best or overlap > bestOverlap or overlap == bestOverlap and missing < bestMissing) ) then
                best, bestOverlap, bestMissing = id, overlap, missing
            end
        end
    end

    if ( !best ) then return { code = "NOTHING" } end

    return { code = "HINT", id = best }
end

--- Folds what one experiment showed about a design into a copy of its journal entry. Counts the insights that were new (a part confirmed, an exact amount found, the design named) and writes the lines the player reads.
---@realm server
---@param entry? table Current journal entry.
---@param research table
---@param blueprint table
---@param parts table
---@return table entry
---@return number insights
---@return table lines
function CRAFTING:LearnFromExperiment(entry, research, blueprint, parts)
    entry = entry and table.Copy(entry) or {}
    entry.parts = entry.parts or {}
    entry.excluded = entry.excluded or {}
    entry.total = CountKeys(research.parts)
    entry.updated = os.time()

    local recipe = self:GetRecipe(blueprint.recipe)
    entry.category = recipe and recipe.category or entry.category

    local insights, lines = 0, {}
    if ( research.sample and parts[research.sample] and !entry.name ) then
        entry.name = DesignName(blueprint)
        insights = insights + 1
    end

    for class, tried in SortedPairs(parts) do
        local need = research.parts[class]
        local name = ItemName(class)

        if ( !need ) then
            entry.excluded[class] = true
            lines[#lines + 1] = marauth.language:Pack("crafting.research.notpart", name)
            continue
        end

        local part = entry.parts[class]
        if ( !part ) then
            part = {}
            entry.parts[class] = part
            insights = insights + 1
        end

        local bKnown = part.count != nil

        if ( tried == need ) then
            part.count, part.min, part.max = need, nil, nil
            lines[#lines + 1] = marauth.language:Pack("crafting.research.exact", name)
        elseif ( tried < need ) then
            if ( !bKnown ) then part.min = math.max(part.min or 1, tried + 1) end

            lines[#lines + 1] = marauth.language:Pack("crafting.research.more", name)
        else
            if ( !bKnown ) then part.max = math.min(part.max or tried - 1, tried - 1) end

            lines[#lines + 1] = marauth.language:Pack("crafting.research.less", name)
        end

        if ( !part.count and part.min and part.max and part.min >= part.max ) then
            part.count, part.min, part.max = part.min, nil, nil
        end

        if ( !bKnown and part.count ) then
            insights = insights + 1
        end
    end

    local absent = 0
    for class in pairs(research.parts) do
        if ( !parts[class] ) then absent = absent + 1 end
    end

    if ( absent == 1 ) then
        lines[#lines + 1] = "@crafting.research.missing.one"
    elseif ( absent > 1 ) then
        lines[#lines + 1] = marauth.language:Pack("crafting.research.missing.other", absent)
    end

    return entry, insights, lines
end

--- Marks a design fully worked out in a copy of its journal entry, revealing every part and amount.
---@realm server
---@param entry? table
---@param blueprint table
---@return table entry
function CRAFTING:DiscoverResearch(entry, blueprint)
    entry = entry and table.Copy(entry) or {}
    entry.parts = {}
    entry.excluded = nil
    entry.name = DesignName(blueprint)
    entry.bDiscovered = true
    entry.updated = os.time()

    local recipe = self:GetRecipe(blueprint.recipe)
    entry.category = recipe and recipe.category or entry.category

    local research = self.research[blueprint.id]
    for class, count in pairs(research and research.parts or {}) do
        entry.parts[class] = { count = count }
    end

    entry.total = CountKeys(entry.parts)

    return entry
end

--- Raw experience a research action pays: the recipe's `craftingXP` times a config scale.
---@realm server
---@param blueprint table
---@param scale number
---@return number amount
---@return string|nil skillID
function CRAFTING:GetResearchXP(blueprint, scale)
    local recipe = self:GetRecipe(blueprint.recipe)
    if ( !recipe or !recipe.craftingSkill ) then return 0, nil end

    return math.max(0, math.floor((recipe.craftingXP or 0) * (tonumber(scale) or 0))), recipe.craftingSkill
end

--- Sends the owner the outcome of an experiment or a reverse engineering attempt.
---@realm server
---@param client Player
---@param result table `code`, plus `title`, `lines`, `id` and `xp` for completed work.
function CRAFTING:SendResearchResult(client, result)
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    result.characterID = istable(character) and character:GetID() or 0

    net.Start("marauth.crafting.researchResult")
        net.WriteTable(result)
    net.Send(client)
end

--- Sends the owner their research journal when it changed since the last send.
---@realm server
---@param charID number
---@param state table
function CRAFTING:PublishResearch(charID, state)
    local journal = state.research or {}
    local encoded = util.TableToJSON(journal)
    if ( self.researchMirrors[charID] == encoded ) then return end

    local character = marauth.character and marauth.character.stored[charID]
    local client = character and character:GetPlayer()
    if ( !IsValid(client) or client:GetCharacter() != character ) then return end

    self.researchMirrors[charID] = encoded

    local packed = sfs.encode({ characterID = charID, journal = table.Copy(journal) })
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.crafting.research")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end

--- Commits a research change: the item rows it uses up and gives, the new journal and any experience, in one inventory exchange.
---@param client Player
---@param character table
---@param state table New crafting state.
---@param spec table `remove` and `give` for the exchange.
---@param skillID? string
---@param amount number Raw experience.
---@param callback function Receives `bSuccess` and the failure code.
local function CommitResearch(client, character, state, spec, skillID, amount, callback)
    local charID = character:GetID()
    local award = skillID and amount > 0 and marauth.progression:StageSkillAward(character, skillID, amount) or nil
    local statements = CRAFTING:StateStatements(charID, state)

    for _, statement in ipairs(award and award.statements or {}) do
        statements[#statements + 1] = statement
    end

    CRAFTING.pending[charID] = true

    character.inventory:Exchange({
        remove = spec.remove or {},
        give = spec.give,
        statements = statements,
        publish = function()
            CRAFTING:PublishState(charID, state)

            if ( award ) then award.publish() end
        end,
    }, function(bSuccess, _, code)
        CRAFTING.pending[charID] = nil
        callback(bSuccess, code)
    end)
end

--- Starts an experiment at a research bench: the chosen parts plus the research medium, judged after a short timed study. A match draws up the blueprint item; anything else uses up the failure cost and writes what it showed into the journal. Too advanced or unmatched work costs only the failure cost, and nothing at all is taken before the study finishes.
---@realm server
---@param client Player
---@param station Entity
---@param slate table Class to count map of the parts, without the medium.
function CRAFTING:Experiment(client, station, slate)
    local parts = ParseSlate(slate)
    if ( !parts ) then
        self:SendResearchResult(client, { code = "INVALID_REQUEST" })
        return
    end

    local bAllowed, code = CanResearchAt(client, station)
    if ( !bAllowed ) then
        self:SendResearchResult(client, { code = code })
        return
    end

    local character = client:GetCharacter()
    local charID = character:GetID()
    if ( !self.states[charID] ) then
        self:LoadCharacter(character)
        self:SendResearchResult(client, { code = "LOADING" })
        return
    end

    if ( self.pending[charID] ) then
        self:SendResearchResult(client, { code = "BUSY" })
        return
    end

    if ( !SelectRows(character.inventory, self.researchMedium, {}) or !SelectRows(character.inventory, self.researchTools, {}) ) then
        self:SendResearchResult(client, { code = "NO_MEDIUM" })
        return
    end

    if ( !SelectRows(character.inventory, parts, {}) ) then
        self:SendResearchResult(client, { code = "MISSING_MATERIALS" })
        return
    end

    local function Check(actor)
        return actor:GetCharacter() == character and CanResearchAt(actor, station) and self.states[charID] != nil
    end

    local interaction = marauth.interaction:Begin(client, {
        duration = math.max(1, tonumber(MARAUTH_CONFIG_RESEARCH_DURATION) or 10),
        label = "@crafting.progress.experiment",
        cancelOnMovement = true,
        onCheck = Check,
        onComplete = function(actor)
            if ( Check(actor) ) then
                CRAFTING:CompleteExperiment(actor, character, parts)
            end
        end,
        onCancel = function()
            CRAFTING:SendResearchResult(client, { code = "RESEARCH_CANCELLED" })
        end,
    })

    if ( interaction == nil ) then
        self:SendResearchResult(client, { code = "BUSY" })
    end
end

--- Resolves a finished experiment against the rows still in the backpack and commits its outcome.
---@realm server
---@param client Player
---@param character table
---@param parts table
function CRAFTING:CompleteExperiment(client, character, parts)
    local charID = character:GetID()
    if ( self.pending[charID] ) then
        self:SendResearchResult(client, { code = "BUSY" })
        return
    end

    local inventory = character.inventory
    local excluded = {}
    local mediumRows = SelectRows(inventory, self.researchMedium, excluded)
    local toolRows = SelectRows(inventory, self.researchTools, excluded)
    local partRows = SelectRows(inventory, parts, excluded)

    if ( !mediumRows or !toolRows ) then
        self:SendResearchResult(client, { code = "NO_MEDIUM" })
        return
    end

    if ( !partRows ) then
        self:SendResearchResult(client, { code = "MISSING_MATERIALS" })
        return
    end

    local outcome = self:EvaluateExperiment(character, parts)
    if ( outcome.code == "TOO_ADVANCED" ) then
        local skill = marauth.progression.skill:Get(outcome.skillID)
        self:SendResearchResult(client, {
            code = "TOO_ADVANCED",
            title = "@crafting.research.beyond",
            lines = { marauth.language:Pack("crafting.research.advanced", skill and skill.name or "@crafting.skill.generic", outcome.level) },
        })

        return
    end

    local failureRows = SelectRows(inventory, self.researchFailureCost, {}) or {}
    if ( outcome.code == "NOTHING" ) then
        local result = { code = "NOTHING", title = "@crafting.research.nothing", lines = { "@crafting.research.nothing_body" } }
        if ( #failureRows == 0 ) then
            WearTools(client, toolRows)
            self:SendResearchResult(client, result)
            return
        end

        inventory:Exchange({ remove = failureRows }, function(bSuccess, _, code)
            if ( bSuccess ) then WearTools(client, toolRows) end

            CRAFTING:SendResearchResult(client, bSuccess and result or { code = code or "SAVE_FAILED" })
        end)

        return
    end

    local id = outcome.id
    local blueprint = self.blueprints[id]
    local research = self.research[id]
    local state = table.Copy(self.states[charID])
    state.research = state.research or {}

    if ( outcome.code == "SUCCESS" ) then
        local previous = state.research[id]
        local bFirst = !(previous and previous.bDiscovered)
        local amount, skillID = self:GetResearchXP(blueprint, bFirst and MARAUTH_CONFIG_RESEARCH_DISCOVERY_XP_SCALE or MARAUTH_CONFIG_RESEARCH_COPY_XP_SCALE)
        state.research[id] = self:DiscoverResearch(previous, blueprint)

        local remove = table.Copy(mediumRows)
        table.Add(remove, partRows)

        CommitResearch(client, character, state, { remove = remove, give = { { class = blueprint.item, count = 1 } } }, skillID, amount, function(bSuccess, code)
            if ( !bSuccess ) then
                CRAFTING:SendResearchResult(client, { code = code or "SAVE_FAILED" })
                return
            end

            WearTools(client, toolRows)
            hook.Run("OnBlueprintResearched", client, id, blueprint, bFirst)
            CRAFTING:SendResearchResult(client, {
                code = "SUCCESS",
                id = id,
                title = bFirst and "@crafting.research.worked_out" or "@crafting.research.copy",
                lines = { marauth.language:Pack("crafting.research.drew", blueprint.name or "@crafting.blueprint.generic") },
                xp = skillID and marauth.progression.skill:EstimateAward(character, skillID, amount) or 0,
                skillID = skillID,
            })
        end)

        return
    end

    local entry, insights, lines = self:LearnFromExperiment(state.research[id], research, blueprint, parts)
    state.research[id] = entry

    local perInsight, skillID = self:GetResearchXP(blueprint, MARAUTH_CONFIG_RESEARCH_INSIGHT_XP_SCALE)
    local amount = perInsight * insights
    local title = entry.name and marauth.language:Pack("crafting.research.toward.named", entry.name) or marauth.language:Pack("crafting.research.toward.unknown", self:GetUnknownDesignNoun(entry.category))

    CommitResearch(client, character, state, { remove = failureRows }, skillID, amount, function(bSuccess, code)
        if ( !bSuccess ) then
            CRAFTING:SendResearchResult(client, { code = code or "SAVE_FAILED" })
            return
        end

        WearTools(client, toolRows)
        CRAFTING:SendResearchResult(client, {
            code = "HINT",
            id = id,
            title = title,
            lines = lines,
            insights = insights,
            xp = skillID and marauth.progression.skill:EstimateAward(character, skillID, amount) or 0,
            skillID = skillID,
        })
    end)
end

--- Starts reverse engineering at a research bench: a timed study that takes a crafted item apart for good and draws up its blueprint. Needs the same skill as researching that blueprint and pays the same experience.
---@realm server
---@param client Player
---@param station Entity
---@param rowID number Backpack row of the item to take apart.
function CRAFTING:ReverseEngineer(client, station, rowID)
    if ( !isnumber(rowID) or rowID < 1 or rowID != math.floor(rowID) ) then
        self:SendResearchResult(client, { code = "INVALID_REQUEST" })
        return
    end

    local bAllowed, code = CanResearchAt(client, station)
    if ( !bAllowed ) then
        self:SendResearchResult(client, { code = code })
        return
    end

    local character = client:GetCharacter()
    local charID = character:GetID()
    if ( !self.states[charID] ) then
        self:LoadCharacter(character)
        self:SendResearchResult(client, { code = "LOADING" })
        return
    end

    local function ResolveRow()
        local entry = character.inventory.items[rowID]
        local cached = marauth.item.row:Get(rowID)
        if ( !entry or !cached or cached.invID != character.inventory.id or cached.data.bIssued ) then return nil end

        return entry.class
    end

    local class = ResolveRow()
    local id, blueprint = self:GetBlueprintForItem(class)

    if ( !class ) then
        self:SendResearchResult(client, { code = "NO_SUCH_ITEM" })
        return
    end

    if ( !id or !marauth.item:Get(blueprint.item) ) then
        self:SendResearchResult(client, { code = "NOT_REVERSIBLE" })
        return
    end

    if ( !self:CanResearch(character, id) ) then
        self:SendResearchResult(client, { code = "SKILL_REQUIRED" })
        return
    end

    local function Check(actor)
        return actor:GetCharacter() == character and CanResearchAt(actor, station) and ResolveRow() == class and self.states[charID] != nil
    end

    local interaction = marauth.interaction:Begin(client, {
        duration = math.max(1, tonumber(MARAUTH_CONFIG_REVERSE_ENGINEER_DURATION) or 30),
        label = marauth.language:Pack("crafting.progress.apart", ItemName(class)),
        cancelOnMovement = true,
        onCheck = Check,
        onComplete = function(actor)
            if ( Check(actor) ) then
                CRAFTING:CompleteReverseEngineer(actor, character, rowID, class, id)
            end
        end,
        onCancel = function()
            CRAFTING:SendResearchResult(client, { code = "RESEARCH_CANCELLED" })
        end,
    })

    if ( interaction == nil ) then
        self:SendResearchResult(client, { code = "BUSY" })
    end
end

--- Commits a finished reverse engineering: the item is gone, its blueprint drawn up and its design marked worked out.
---@realm server
---@param client Player
---@param character table
---@param rowID number
---@param class string
---@param id string Blueprint id.
function CRAFTING:CompleteReverseEngineer(client, character, rowID, class, id)
    local charID = character:GetID()
    if ( self.pending[charID] ) then
        self:SendResearchResult(client, { code = "BUSY" })
        return
    end

    local blueprint = self.blueprints[id]
    local state = table.Copy(self.states[charID])
    state.research = state.research or {}

    local previous = state.research[id]
    local bFirst = !(previous and previous.bDiscovered)
    local amount, skillID = self:GetResearchXP(blueprint, bFirst and MARAUTH_CONFIG_RESEARCH_DISCOVERY_XP_SCALE or MARAUTH_CONFIG_RESEARCH_COPY_XP_SCALE)
    state.research[id] = self:DiscoverResearch(previous, blueprint)

    local definition = marauth.item:Get(class)

    CommitResearch(client, character, state, { remove = { rowID }, give = { { class = blueprint.item, count = 1 } } }, skillID, amount, function(bSuccess, code)
        if ( !bSuccess ) then
            CRAFTING:SendResearchResult(client, { code = code or "SAVE_FAILED" })
            return
        end

        hook.Run("OnItemReverseEngineered", client, definition, id, blueprint, bFirst)
        CRAFTING:SendResearchResult(client, {
            code = "REVERSED",
            id = id,
            title = bFirst and "@crafting.research.worked_out" or "@crafting.research.copy",
            lines = { marauth.language:Pack("crafting.research.reversed", ItemName(class), blueprint.name or "@crafting.blueprint.generic") },
            xp = skillID and marauth.progression.skill:EstimateAward(character, skillID, amount) or 0,
            skillID = skillID,
        })
    end)
end

net.Receive("marauth.crafting.experiment", function(len, client)
    local station = net.ReadEntity()
    local slate = net.ReadTable()

    CRAFTING:Experiment(client, station, slate)
end)

net.Receive("marauth.crafting.reverseEngineer", function(len, client)
    local station
    if ( net.ReadBool() ) then
        station = net.ReadEntity()
    end

    local rowID = net.ReadUInt(32)

    CRAFTING:ReverseEngineer(client, station, rowID)
end)
