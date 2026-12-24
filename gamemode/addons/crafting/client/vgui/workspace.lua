marauth.addon:Require("vgui/components")

local CRAFTING = marauth.crafting
local UI = marauth.crafting.ui
local kit = marauth.kit

local CRAFTING_ICON = Material("marauth/icons/anvil-impact.png", "smooth mips")

--- Seconds between checks of whether the player still stands at the bench.
local STATION_CHECK_INTERVAL = 2

--- Furthest, in units, the player may stand from the bench for the tab to treat them as working at it.
local STATION_RANGE = 160

--- Identifies output variants with the same model, costs, tools, stations, skill requirements and rewards; multi-output recipes remain separate.
---@param recipe table
---@return string
local function GroupSignature(recipe)
    if ( table.Count(recipe.outputs) != 1 ) then
        return "recipe:" .. recipe.id
    end

    local fields = {}

    local function Append(value)
        local text = tostring(value)
        fields[#fields + 1] = #text .. ":" .. text
    end

    for _, field in ipairs({ "source", "category", "model", "craftingSkill", "craftingSkillLevel", "craftingXP", "duration", "OnStartCrafting", "OnFinishCrafting" }) do
        Append(recipe[field])
    end

    for _, field in ipairs({ "ingredients", "tools", "returns", "returnInputs", "scalableInputs", "workbenches" }) do
        Append(field)
        Append(table.Count(recipe[field] or {}))

        for class, count in SortedPairs(recipe[field] or {}) do
            Append(class)
            Append(count)
        end
    end

    for _, count in pairs(recipe.outputs) do
        Append(count)
    end

    return table.concat(fields, "|")
end

--- Finds a shared garment or output name without removing individual variant names from search or crafting requests.
---@param variants table
---@return string
local function GroupName(variants)
    local words = string.Explode(" ", variants[1].name)
    local prefix, suffix = #words, #words

    for index = 2, #variants do
        local other = string.Explode(" ", variants[index].name)
        local first, last = 0, 0

        while ( first < math.min(prefix, #other) and words[first + 1] == other[first + 1] ) do
            first = first + 1
        end

        while ( last < math.min(suffix, #other) and words[#words - last] == other[#other - last] ) do
            last = last + 1
        end

        prefix, suffix = first, last
    end

    if ( suffix > 0 ) then
        return table.concat(words, " ", #words - suffix + 1)
    end

    if ( prefix > 0 ) then
        return table.concat(words, " ", 1, prefix)
    end

    return marauth.language:Get("crafting.workspace.variants", variants[1].name)
end

--- Builds catalog groups while retaining every concrete recipe identity for quotes, blueprints, favorites and saved jobs.
---@realm client
---@return table groups Ordered catalog entries.
---@return table byRecipe Groups indexed by concrete recipe identity.
function CRAFTING:GetRecipeGroups()
    local signatures, groups, byRecipe = {}, {}, {}

    for id, recipe in SortedPairs(self:GetRecipes()) do
        local signature = GroupSignature(recipe)
        local group = signatures[signature]

        if ( !group ) then
            group = { id = id, variants = {} }
            signatures[signature] = group
            groups[#groups + 1] = group
        end

        group.variants[#group.variants + 1] = recipe
        byRecipe[id] = group
    end

    for _, group in ipairs(groups) do
        table.sort(group.variants, function(first, second)
            return first.name == second.name and first.id < second.id or first.name < second.name
        end)

        group.name = GroupName(group.variants)
    end

    table.sort(groups, function(first, second)
        return first.name == second.name and first.id < second.id or first.name < second.name
    end)

    return groups, byRecipe
end

--- Tracks authored detail structure without treating changing inventory quantities as new content.
---@param recipe table
---@return string
local function RecipeSignature(recipe)
    local fields = { recipe.id, recipe.name, recipe.description or "", recipe.model or "", recipe.blueprint or "", tostring(recipe.craftingSkillLevel), tostring(recipe.duration) }

    for _, field in ipairs({ "ingredients", "tools", "outputs", "returns", "workbenches" }) do
        for class, count in SortedPairs(recipe[field] or {}) do
            fields[#fields + 1] = field .. ":" .. class .. ":" .. tostring(count)
        end
    end

    return table.concat(fields, "|")
end

--- Compares flat owner-only mirrors without treating timer fields or quote tokens as catalog changes.
---@param first table|nil
---@param second table|nil
---@return boolean
local function SameMirror(first, second)
    first, second = first or {}, second or {}

    for key, value in pairs(first) do
        if ( second[key] != value ) then
            return false
        end
    end

    for key, value in pairs(second) do
        if ( first[key] != value ) then
            return false
        end
    end

    return true
end

---@class marauth.tab.crafting : EditablePanel
--- The Crafting tab: a `marauth.kit.shell` with a Recipes page (the catalog beside the open recipe), a Queue page, a Bench page for the station's services and, at a research bench or once the journal has entries, a Research page. The tab holds everything the pages share: the server snapshot, the catalog and its filters, quotes, the batch size, result messages and the requests it sends. The header shows where the player stands and how full the queue is.
local PANEL = {}

function PANEL:Init()
    marauth.crafting.panel = self

    self.snapshot = marauth.crafting.lastSnapshot or { stationID = "", queue = {} }
    self.selectedID = marauth.crafting.selectedID
    self.selectedVariants = {}
    self.filters = { bReady = false, bFavorites = false, bBench = false }
    self.query = ""
    self.requestSequence = 0
    self.quantity = 1
    self.pages = {}
    self.bDirty = false
    self.bStationContext = self:HasStationContext()
    self.nextStationCheck = 0

    local storedFavorites = marauth.option:Get("crafting.favorites", "")
    local canonicalFavorites
    self.favorites, canonicalFavorites = marauth.crafting:NormalizeFavorites(storedFavorites)

    if ( storedFavorites != canonicalFavorites ) then
        marauth.option:Set("crafting.favorites", canonicalFavorites)
    end

    self.shell = self:Add("marauth.kit.shell")
    self.shell:Dock(FILL)
    self.shell:SetMemoryKey("crafting")

    self.shell.OnPageChanged = function(_, id)
        self:OnPageChanged(id)
    end

    self:BuildSearch()
    self:RefreshPages()
    self.shell:Open()
    self:RefreshQueueCount()

    marauth.crafting:RequestStored()
end

function PANEL:OnRemove()
    if ( marauth.crafting.panel == self ) then
        marauth.crafting.panel = nil
    end
end

--- Builds the recipe search in the strip's trailing slot. It only shows while the Recipes page is open.
---@realm client
function PANEL:BuildSearch()
    local trailing = self.shell:GetTrailing()
    kit.KeepDockOrder(trailing)

    self.searchClear = trailing:Add("marauth.kit.inline")
    self.searchClear:Dock(RIGHT)
    self.searchClear:DockMargin(ScreenScale(2), ScreenScale(2.5), 0, ScreenScale(2.5))
    self.searchClear:SetAction(marauth.language:Get("crafting.common.clear"))
    self.searchClear:SetVisible(false)

    self.searchClear:SetCallback(function()
        self.search:SetText("")
        self:SetQuery("")
    end)

    self.search = kit.Search(trailing, marauth.language:Get("crafting.workspace.search"), function(text)
        self:SetQuery(text)
    end)

    self.search:Dock(FILL)
    self.search:DockMargin(ScreenScale(4), ScreenScale(1.5), 0, ScreenScale(1.5))

    self.search.OnEnter = function()
        self:SelectFirstResult()
    end

    kit.Tip(self.search, marauth.language:Get("crafting.workspace.search_btn"), marauth.language:Get("crafting.workspace.search.tip"))
end

--- Applies a new search and refreshes the catalog at once.
---@realm client
---@param text string
function PANEL:SetQuery(text)
    self.query = string.lower(string.Trim(tostring(text or "")))
    self.searchClear:SetVisible(self.query != "")
    self.shell:GetTrailing():InvalidateLayout()

    if ( IsValid(self.pages.recipes) ) then
        self.pages.recipes:RefreshList()
    end
end

--- Shows the search only on the Recipes page.
---@realm client
---@param id string
function PANEL:OnPageChanged(id)
    self.bSearchShown = id == "recipes"
    self.shell:GetTrailing():SetVisible(self.bSearchShown)
    self:SizeSearch(self:GetWide())
end

--- Gives the search a third of a narrow tab and at most 96 units of a wide one, and no room at all while it is hidden.
---@realm client
---@param width number
function PANEL:SizeSearch(width)
    local wide = self.bSearchShown and math.floor(math.min(ScreenScale(96), width * 0.34)) or 0
    if ( wide == self.searchWide ) then return end

    self.searchWide = wide
    self.shell:SetTrailingWide(wide)
end

function PANEL:PerformLayout(width)
    self:SizeSearch(width)
end

--- The shell's page definitions. The Research page is offered at a research bench, or anywhere once the journal has something in it.
---@realm client
---@return table definitions
function PANEL:GetPageDefinitions()
    local definitions = {
        { id = "recipes", title = marauth.language:Get("crafting.workspace.recipes"), order = 1, class = "marauth.crafting.recipes" },
        { id = "queue", title = marauth.language:Get("crafting.queue.title"), order = 2, class = "marauth.crafting.queue" },
        { id = "bench", title = marauth.language:Get("crafting.workspace.bench"), order = 3, class = "marauth.crafting.bench" },
    }

    if ( self:HasResearch() ) then
        definitions[#definitions + 1] = { id = "research", title = marauth.language:Get("crafting.research.title"), order = 4, class = "marauth.crafting.research" }
    end

    for _, definition in ipairs(definitions) do
        definition.bKeepAlive = true

        definition.build = function(container)
            local page = container:Add(definition.class)
            page:Dock(FILL)
            page:Setup(self)

            self.pages[definition.id] = page
        end
    end

    return definitions
end

--- Rebuilds the strip when the set of pages changes, falling back to Recipes when the open page went away.
---@realm client
function PANEL:RefreshPages()
    local definitions = self:GetPageDefinitions()
    local ids = {}

    for _, definition in ipairs(definitions) do
        ids[#ids + 1] = definition.id
    end

    local signature = table.concat(ids, ",")
    if ( signature == self.pageSignature ) then return end

    self.pageSignature = signature
    self.shell:SetPages(definitions)
    self:RefreshQueueCount()

    local active = self.shell:GetActiveID()
    if ( !active or string.find("," .. signature .. ",", "," .. active .. ",", 1, true) ) then return end

    self.shell:SelectPage("recipes")
end

--- Whether the tab offers the Research page.
---@realm client
---@return boolean
function PANEL:HasResearch()
    if ( self:IsAtResearchBench() ) then return true end

    local character = self:GetCharacter()

    return character != nil and !table.IsEmpty(CRAFTING:GetResearchJournal(character))
end

--- Whether the player stands at a bench that offers research.
---@realm client
---@return boolean
function PANEL:IsAtResearchBench()
    if ( !self:HasStationContext() ) then return false end

    local workbench = CRAFTING:GetWorkbench(self.snapshot.stationID)

    return workbench != nil and workbench.bResearch == true
end

--- The local player's loaded character, or nil.
---@realm client
---@return table|nil
function PANEL:GetCharacter()
    local character = LocalPlayer():GetCharacter()

    return istable(character) and character or nil
end

--- Returns the F1 header title.
---@realm client
---@return table
function PANEL:GetTabHeader()
    return { { text = marauth.language:Get("crafting.workspace.title") } }
end

--- Figures on the header's right: where the player stands, how full the queue is, and what is ready to claim.
---@realm client
---@return table meta
function PANEL:GetTabHeaderMeta()
    local queue = self.snapshot and self.snapshot.queue or {}
    local ready = 0

    for _, job in ipairs(queue) do
        if ( job.status == "complete" or job.status == "refund" ) then
            ready = ready + 1
        end
    end

    local meta = {
        { glyph = "anvil", text = self.bStationContext and (marauth.language:Translate(self.snapshot.title) or marauth.language:Get("crafting.recipes.workbench")) or marauth.language:Get("crafting.workspace.browsing") },
        { glyph = "layers", text = #queue .. " / " .. UI.QUEUE_LIMIT },
    }

    if ( ready > 0 ) then
        meta[#meta + 1] = { glyph = "package", text = marauth.language:Get("crafting.workspace.ready_count", ready) }
    end

    return meta
end

--- Checks whether the last validated station context is still physically available to this character.
---@realm client
---@return boolean
function PANEL:HasStationContext()
    local station = self.snapshot and self.snapshot.station
    if ( !IsValid(station) or !LocalPlayer():Alive() ) then return false end

    local position = LocalPlayer():GetShootPos()

    return position:DistToSqr(station:NearestPoint(position)) <= STATION_RANGE ^ 2
end

--- Returns whether a recipe can be made at the current workbench type.
---@realm client
---@param recipe table
---@return boolean
function PANEL:IsSupportedByWorkbench(recipe)
    return !self:HasStationContext() or recipe.workbenches and recipe.workbenches[self.snapshot.stationID] != nil
end

--- Quotes compatible inputs for catalog browsing while keeping physical station actions separate.
---@realm client
---@param character table
---@param recipe table
---@return boolean
---@return table|nil
---@return string|nil
function PANEL:GetRecipeQuote(character, recipe)
    local stationID = self.snapshot.stationID

    if ( !self:HasStationContext() ) then
        local stations = table.GetKeys(recipe.workbenches)
        table.sort(stations)
        stationID = stations[1]
    end

    return marauth.crafting:Quote(character, recipe.id, stationID)
end

--- Queues a refresh of every built page for the next think, so bursts of updates land as one.
---@realm client
function PANEL:MarkDirty()
    self.bDirty = true
end

--- Kept for callers from before the kit tab; refreshes on the next think.
---@realm client
function PANEL:RefreshRecipes()
    self:MarkDirty()
end

--- Kept for callers from before the kit tab; refreshes on the next think.
---@realm client
function PANEL:RefreshDetails()
    self:MarkDirty()
end

--- Refreshes the strip and every built page in place.
---@realm client
function PANEL:Refresh()
    self.bDirty = false
    self.bStationContext = self:HasStationContext()

    self:RefreshPages()
    self:RefreshQueueCount()

    for id, page in pairs(self.pages) do
        if ( !IsValid(page) ) then
            self.pages[id] = nil
            continue
        end

        page:Refresh()
    end
end

function PANEL:Think()
    if ( RealTime() >= self.nextStationCheck ) then
        self.nextStationCheck = RealTime() + STATION_CHECK_INTERVAL

        if ( self:HasStationContext() != self.bStationContext ) then
            self:MarkDirty()
        end
    end

    if ( !self.bDirty ) then return end

    self:Refresh()
end

function PANEL:Paint(width, height)
end

--- Applies a new server snapshot. A refresh that only moved timers updates the queue alone.
---@realm client
---@param snapshot table
function PANEL:SetSnapshot(snapshot)
    local previous = self.snapshot or {}
    local bProgressOnly = snapshot.bRefresh == true and previous.station == snapshot.station
        and previous.stationID == snapshot.stationID and previous.title == snapshot.title
        and previous.bReady == snapshot.bReady and SameMirror(previous.blueprints, snapshot.blueprints)
        and SameMirror(previous.escrowTools, snapshot.escrowTools) and SameMirror(previous.issuedRows, snapshot.issuedRows)

    self.snapshot = snapshot
    self.snapshotReceivedAt = SysTime()

    if ( bProgressOnly and self:HasStationContext() == self.bStationContext ) then
        self:RefreshQueue()
        return
    end

    self:Refresh()
end

--- Applies compact authoritative timer state without refreshing the catalog or the bench.
---@realm client
---@param queue table
function PANEL:SetProgress(queue)
    self.snapshot.queue = queue
    self.snapshotReceivedAt = SysTime()
    self:RefreshQueue()
end

--- Refreshes the queue page and the strip's count, and the open recipe when the queue's length changed how many crafts fit.
---@realm client
function PANEL:RefreshQueue()
    self:RefreshQueueCount()

    if ( IsValid(self.pages.queue) ) then
        self.pages.queue:Refresh()
    end

    local length = #(self.snapshot.queue or {})
    if ( length == self.lastQueueLength ) then return end

    self.lastQueueLength = length

    if ( IsValid(self.pages.recipes) ) then
        self.pages.recipes:RefreshDetail()
    end
end

--- Shows how many jobs are queued beside the Queue label.
---@realm client
function PANEL:RefreshQueueCount()
    local count = #(self.snapshot and self.snapshot.queue or {})

    self.shell:SetPageCount("queue", count > 0 and count or nil)
end

--- Turns a validated server response into a short, readable message.
---@realm client
---@param result table
function PANEL:SetResult(result)
    self.result = result

    if ( result.ok ) then
        self:ShowFeedback(marauth.language:Translate(UI.SUCCESS_MESSAGES[self.lastAction] or "@crafting.workspace.done"), MARAUTH_COLOR_SUCCESS)
        return
    end

    self:ShowFeedback(UI.DescribeResult(result.code), MARAUTH_COLOR_ERROR)
end

--- Passes a research outcome to the Research page, and says it in the feedback line for whichever page is open.
---@realm client
---@param result table
function PANEL:SetResearchResult(result)
    if ( IsValid(self.pages.research) ) then
        self.pages.research:SetResult(result)
    end

    local bSuccess = result.code == "SUCCESS" or result.code == "REVERSED"
    local text = bSuccess and marauth.language:Translate(result.lines and result.lines[1] or result.title) or UI.DescribeResearchCode(result.code)

    if ( bSuccess and (result.xp or 0) > 0 ) then
        local skill = marauth.progression.skill:Get(result.skillID)
        text = text .. marauth.language:Get("crafting.workspace.xp", string.Comma(result.xp), skill and skill.name or marauth.language:Get("crafting.research.xp.word"))
    end

    self:ShowFeedback(text, bSuccess and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR)
end

--- Shows a transient message in every feedback line; it holds for a few seconds, then fades.
---@realm client
---@param text string
---@param color Color
function PANEL:ShowFeedback(text, color)
    self.feedback = { text = text, color = color, time = RealTime() }
end

--- Returns the current feedback text and its faded colour, or nil once it has expired.
---@realm client
---@return string|nil text
---@return Color|nil color
function PANEL:GetFeedback()
    local feedback = self.feedback
    if ( !feedback ) then return nil end

    local fraction = 1 - math.Clamp((RealTime() - feedback.time - UI.FEEDBACK_HOLD) / 1, 0, 1)

    if ( fraction <= 0 ) then
        self.feedback = nil
        return nil
    end

    return feedback.text, ColorAlpha(feedback.color, 255 * fraction)
end

--- Whether a variant set should show as colourways: every variant declares colours.
---@realm client
---@param variants table
---@return boolean
local function IsColorway(variants)
    if ( #variants < 2 ) then return false end

    for _, recipe in ipairs(variants) do
        if ( #UI.GetVariantColors(recipe) == 0 ) then
            return false
        end
    end

    return true
end

--- Filters groups through their concrete variants by skill, bench, search, favourites and readiness, and quotes each survivor once.
---@realm client
---@return table entries Visible catalog entries, each `{ id, name, category, variants, recipe, bFavorite, bColorway, bAllowed, quote, code }`.
function PANEL:GetCatalogEntries()
    local groups, byRecipe = marauth.crafting:GetRecipeGroups()
    local character = self:GetCharacter()
    local search = self.query
    local filters = self.filters
    local entries = {}

    self.recipeGroups = byRecipe
    self.selectedGroupID = byRecipe[self.selectedID] and byRecipe[self.selectedID].id

    if ( !character ) then return entries end

    for _, group in ipairs(groups) do
        local variants = {}
        local matching, favoriteMatch, selected
        local bFavorite = false

        for _, recipe in ipairs(group.variants) do
            local bSkill = marauth.progression.skill:CanUseRecipe(character, recipe)
            local bWorkbench = !filters.bBench or self:IsSupportedByWorkbench(recipe)

            if ( bSkill and bWorkbench ) then
                variants[#variants + 1] = recipe

                local bMatch = search == "" or string.find(string.lower(group.name .. " " .. recipe.name .. " " .. recipe.id .. " " .. marauth.language:Translate(group.name) .. " " .. marauth.language:Translate(recipe.name)), search, 1, true) != nil
                local bSaved = self.favorites[recipe.id] == true
                bFavorite = bFavorite or bSaved

                if ( bMatch ) then
                    matching = matching or recipe

                    if ( bSaved ) then
                        favoriteMatch = favoriteMatch or recipe
                    end
                end

                if ( recipe.id == self.selectedID or recipe.id == self.selectedVariants[group.id] ) then
                    selected = recipe
                end
            end
        end

        local viewMatch = filters.bFavorites and favoriteMatch or !filters.bFavorites and matching

        if ( viewMatch ) then
            local recipe = search == "" and selected or viewMatch
            local bAllowed, quote, code = self:GetRecipeQuote(character, recipe)

            if ( !filters.bReady or bAllowed ) then
                entries[#entries + 1] = {
                    id = group.id,
                    name = marauth.language:Translate(group.name),
                    category = tostring(group.variants[1].category or marauth.language:Get("crafting.recipes.other")),
                    variants = variants,
                    recipe = recipe,
                    bFavorite = bFavorite,
                    bColorway = IsColorway(variants),
                    bAllowed = bAllowed,
                    quote = quote,
                    code = code,
                }
            end
        end
    end

    return entries
end

--- Resolves the readiness tag, its colour and the tooltip line a catalog row shows.
---@realm client
---@param entry table Catalog entry from `GetCatalogEntries`.
---@return table status `text`, `color`, `detail`, `bReady`, `bNear`.
function PANEL:GetTileStatus(entry)
    local recipe = entry.recipe

    if ( entry.bAllowed ) then
        local detail = self.bStationContext and marauth.language:Get("crafting.workspace.have_all_short") or marauth.language:Get("crafting.workspace.have_all_bench")
        return { text = marauth.language:Get("crafting.recipes.ready"), color = MARAUTH_COLOR_SUCCESS, bReady = true, detail = detail }
    end

    local code = entry.code

    if ( code == "MISSING_MATERIALS" and entry.quote ) then
        local missing = entry.quote.missing

        if ( UI.StorageCovers(missing) ) then
            return { text = marauth.language:Get("crafting.workspace.in_storage"), color = MARAUTH_COLOR_INFO, bNear = true, detail = marauth.language:Get("crafting.workspace.bring", UI.DescribeItems(missing, 4), UI.StorageNames(missing)) }
        end

        return { text = marauth.language:Get("crafting.workspace.missing"), color = MARAUTH_COLOR_WARNING, bNear = true, detail = marauth.language:Get("crafting.workspace.still_needed", UI.DescribeItems(missing, 4), UI.DescribeStoredShare(missing)) }
    end

    if ( code == "BLUEPRINT_REQUIRED" ) then
        return { text = marauth.language:Get("crafting.recipes.blueprint"), color = MARAUTH_COLOR_INFO, bNear = true, detail = marauth.language:Get("crafting.workspace.blueprint_first") }
    end

    if ( code == "WRONG_STATION" ) then
        return { text = marauth.language:Get("crafting.workspace.other_bench"), color = MARAUTH_COLOR_WHITE_40, detail = marauth.language:Get("crafting.workspace.made_at", UI.JoinList(UI.StationNames(recipe))) }
    end

    if ( code == "SKILL_REQUIRED" ) then
        return { text = marauth.language:Get("crafting.recipes.skill"), color = MARAUTH_COLOR_ERROR, detail = marauth.language:Get("crafting.workspace.requires", UI.SkillRank(recipe.craftingSkill, recipe.craftingSkillLevel)) }
    end

    return { text = marauth.language:Get("crafting.workspace.unavailable"), color = MARAUTH_COLOR_ERROR, detail = UI.DescribeResult(code) }
end

--- Explains an empty catalog in terms of whatever is currently filtering it.
---@realm client
---@return string title
---@return string body
function PANEL:GetEmptyCatalogText()
    if ( self.query != "" ) then
        return marauth.language:Get("crafting.workspace.no_matches"), marauth.language:Get("crafting.workspace.no_match", self.query)
    end

    if ( self.filters.bReady ) then
        return marauth.language:Get("crafting.workspace.nothing_ready"), marauth.language:Get("crafting.workspace.nothing_ready.body")
    end

    if ( self.filters.bFavorites ) then
        return marauth.language:Get("crafting.workspace.no_favourites"), marauth.language:Get("crafting.workspace.no_favourites.body")
    end

    return marauth.language:Get("crafting.workspace.no_recipes"), marauth.language:Get("crafting.workspace.no_recipes.body")
end

--- Toggles one of the catalog filters (`bReady`, `bFavorites`, `bBench`).
---@realm client
---@param key string
function PANEL:ToggleFilter(key)
    self.filters[key] = !self.filters[key]

    if ( IsValid(self.pages.recipes) ) then
        self.pages.recipes:RefreshList()
    end
end

--- Whether a filter is on. The bench filter only counts while standing at a bench.
---@realm client
---@param key string
---@return boolean
function PANEL:IsFilterOn(key)
    if ( key == "bBench" and !self.bStationContext ) then return false end

    return self.filters[key] == true
end

--- Opens the first recipe the catalog lists, so typing a search and pressing Enter opens the best match.
---@realm client
function PANEL:SelectFirstResult()
    local first = self:GetCatalogEntries()[1]
    if ( !first ) then return end

    self:SelectRecipe(first.recipe.id)
end

--- The open recipe and its group, or nil when none is open or the character may no longer craft it.
---@realm client
---@return table|nil recipe
---@return table|nil group
function PANEL:GetSelectedRecipe()
    local recipe = marauth.crafting:GetRecipe(self.selectedID)
    local character = self:GetCharacter()
    if ( !recipe or !character or !marauth.progression.skill:CanUseRecipe(character, recipe) ) then return nil end

    if ( !self.recipeGroups ) then
        local _, byRecipe = marauth.crafting:GetRecipeGroups()
        self.recipeGroups = byRecipe
    end

    return recipe, self.recipeGroups[recipe.id]
end

--- Opens a concrete recipe while remembering its group's choice; picking another colourway keeps the batch size and the scroll position.
---@realm client
---@param id string
---@param bVariant? boolean
function PANEL:SelectRecipe(id, bVariant)
    self.selectedID = id
    marauth.crafting.selectedID = id

    local group = self.recipeGroups and self.recipeGroups[id]
    if ( group ) then
        self.selectedVariants[group.id] = id
        self.selectedGroupID = group.id
    end

    self.result = nil

    if ( !bVariant ) then
        self.quantity = 1
    end

    if ( IsValid(self.pages.recipes) ) then
        self.pages.recipes:OnSelectionChanged()
    end
end

--- Writes the local favourites as a persisted, non-networked string option.
---@realm client
function PANEL:ToggleFavorite()
    if ( !self.selectedID ) then return end

    local bAdding = !self.favorites[self.selectedID]

    if ( bAdding and table.Count(self.favorites) >= 128 ) then
        self:ShowFeedback(marauth.language:Get("crafting.workspace.favourites_limit"), MARAUTH_COLOR_WARNING)
        return
    end

    self.favorites[self.selectedID] = bAdding or nil

    local ids = table.GetKeys(self.favorites)
    table.sort(ids)

    local canonicalFavorites
    self.favorites, canonicalFavorites = marauth.crafting:NormalizeFavorites(table.concat(ids, ","))
    marauth.option:Set("crafting.favorites", canonicalFavorites)

    if ( IsValid(self.pages.recipes) ) then
        self.pages.recipes:Refresh()
    end
end

--- Variants of a group the character may currently craft, in display order.
---@realm client
---@param group table|nil
---@return table
function PANEL:GetEligibleVariants(group)
    local character = self:GetCharacter()
    local variants = {}

    for _, recipe in ipairs(group and group.variants or {}) do
        if ( marauth.progression.skill:CanUseRecipe(character, recipe) ) then
            variants[#variants + 1] = recipe
        end
    end

    return variants
end

--- Identifies detail structure. A colourway group shares one structure, so switching between its variants updates in place instead of rebuilding.
---@realm client
---@param recipe table
---@param group table|nil
---@return string
function PANEL:GetDetailSignature(recipe, group)
    local variants = self:GetEligibleVariants(group)
    if ( #variants < 2 ) then
        return RecipeSignature(recipe)
    end

    local ids = {}

    for _, variant in ipairs(variants) do
        ids[#ids + 1] = variant.id
    end

    return "group:" .. group.id .. ":" .. RecipeSignature(group.variants[1]) .. ":" .. table.concat(ids, ",")
end

--- Free job slots left in this character's queue.
---@realm client
---@return number
function PANEL:GetFreeQueueSlots()
    return math.max(0, UI.QUEUE_LIMIT - #(self.snapshot and self.snapshot.queue or {}))
end

--- Largest batch the quantity slider offers: the queue's free slots, and never less than one.
---@realm client
---@return number
function PANEL:GetQuantityLimit()
    return math.max(1, math.min(UI.QUEUE_LIMIT, self:GetFreeQueueSlots()))
end

--- Changes the batch size within its limits and updates the open recipe in place.
---@realm client
---@param quantity number
function PANEL:SetQuantity(quantity)
    quantity = math.Clamp(math.floor(tonumber(quantity) or 1), 1, self:GetQuantityLimit())
    if ( quantity == self.quantity ) then return end

    self.quantity = quantity

    if ( IsValid(self.pages.recipes) ) then
        self.pages.recipes:RefreshDetail()
    end
end

--- Quotes the selected batch: the server's single-craft quote scaled to the chosen quantity, plus the largest batch the backpack can currently cover.
---@realm client
---@param character table
---@param recipe table
---@return boolean bAllowed
---@return table|nil quote
---@return string|nil code
---@return number maxBatch
function PANEL:GetBatchQuote(character, recipe)
    self.quantity = math.Clamp(self.quantity, 1, self:GetQuantityLimit())

    local bAllowed, quote, code = self:GetRecipeQuote(character, recipe)
    if ( !quote ) then
        return bAllowed, quote, code, 0
    end

    local maxBatch = UI.QUEUE_LIMIT

    for class, count in pairs(quote.ingredients) do
        maxBatch = math.min(maxBatch, math.floor(UI.AvailableItems(character, class) / math.max(1, count)))
    end

    for class in pairs(quote.tools) do
        if ( quote.missing[class] ) then
            maxBatch = 0
        end
    end

    if ( self.quantity > 1 ) then
        quote.missing = {}

        for _, field in ipairs({ "ingredients", "outputs", "returns" }) do
            for class, count in pairs(quote[field]) do
                quote[field][class] = count * self.quantity
            end
        end

        for class, count in pairs(quote.ingredients) do
            local shortage = math.max(0, count - UI.AvailableItems(character, class))

            if ( shortage > 0 ) then
                quote.missing[class] = shortage
                bAllowed = false
                code = code or "MISSING_MATERIALS"
            end
        end

        for class, count in pairs(quote.tools) do
            local available = UI.AvailableItems(character, class) + ((marauth.crafting.escrowTools or {})[class] or 0)

            if ( available < count ) then
                quote.missing[class] = count - available
            end
        end
    end

    return bAllowed, quote, code, math.max(0, maxBatch)
end

--- Decides the one thing the player most needs to know about the open recipe, in the order they would have to fix it.
---@realm client
---@param recipe table
---@param quote table
---@param code string|nil
---@param bAllowed boolean
---@return table status `title`, `body`, `color`, `action` (the locked button's label) and `bCanSubmit`.
function PANEL:GetRecipeStatus(recipe, quote, code, bAllowed)
    local character = self:GetCharacter()
    local stations = UI.StationNames(recipe)
    local free = self:GetFreeQueueSlots()

    if ( recipe.bInvalid or code == "INVALID_RECIPE" ) then
        return { title = marauth.language:Get("crafting.workspace.unavailable"), body = marauth.language:Get("crafting.workspace.misconfigured"), color = MARAUTH_COLOR_ERROR, action = marauth.language:Get("crafting.workspace.unavailable") }
    end

    if ( quote.skill and quote.level < quote.requiredLevel ) then
        return { title = marauth.language:Get("crafting.workspace.skill_low_title"), body = marauth.language:Get("crafting.workspace.skill_low", UI.SkillRank(quote.skill, quote.requiredLevel), UI.SkillRank(quote.skill, quote.level)), color = MARAUTH_COLOR_ERROR, action = marauth.language:Get("crafting.workspace.skill_low_title") }
    end

    if ( recipe.blueprint and !marauth.crafting:KnowsBlueprint(character, recipe.blueprint) ) then
        local blueprint = marauth.crafting.blueprints[recipe.blueprint]
        local name = marauth.language:Translate(blueprint and blueprint.name or recipe.blueprint)

        return { title = marauth.language:Get("crafting.workspace.blueprint_required"), body = marauth.language:Get("crafting.workspace.study", name), color = MARAUTH_COLOR_INFO, action = marauth.language:Get("crafting.workspace.needs_blueprint") }
    end

    if ( !table.IsEmpty(quote.missing) ) then
        local bBatch = self.quantity > 1

        if ( UI.StorageCovers(quote.missing) ) then
            return { title = marauth.language:Get("crafting.workspace.fetch"), body = bBatch and marauth.language:Get("crafting.workspace.fetch_batch", UI.DescribeItems(quote.missing), UI.StorageNames(quote.missing), self.quantity) or marauth.language:Get("crafting.workspace.fetch_body", UI.DescribeItems(quote.missing), UI.StorageNames(quote.missing)), color = MARAUTH_COLOR_INFO, action = marauth.language:Get("crafting.workspace.in_storage") }
        end

        return { title = marauth.language:Get("crafting.research.missing"), body = bBatch and marauth.language:Get("crafting.workspace.missing_batch", UI.DescribeItems(quote.missing), self.quantity, UI.DescribeStoredShare(quote.missing)) or marauth.language:Get("crafting.workspace.missing_body", UI.DescribeItems(quote.missing), UI.DescribeStoredShare(quote.missing)), color = MARAUTH_COLOR_WARNING, action = marauth.language:Get("crafting.research.missing") }
    end

    if ( !self.bStationContext ) then
        local where = #stations == 1 and marauth.language:Get("crafting.workspace.stand_one", stations[1]) or marauth.language:Get("crafting.workspace.stand_any", UI.JoinList(stations))
        return { title = marauth.language:Get("crafting.workspace.visit"), body = marauth.language:Get("crafting.workspace.have_all", where), color = MARAUTH_COLOR_WHITE, action = marauth.language:Get("crafting.workspace.visit_bench") }
    end

    if ( code == "WRONG_STATION" ) then
        return { title = marauth.language:Get("crafting.workspace.wrong"), body = marauth.language:Get("crafting.workspace.wrong_bench", self.snapshot.title or marauth.language:Get("crafting.workspace.current_bench"), UI.JoinList(stations)), color = MARAUTH_COLOR_WARNING, action = marauth.language:Get("crafting.workspace.wrong_bench_short") }
    end

    if ( free < self.quantity ) then
        local body = free > 0 and marauth.language:GetPlural("crafting.workspace.slots", free) or marauth.language:Get("crafting.workspace.queue_full", UI.QUEUE_LIMIT)
        return { title = marauth.language:Get("crafting.workspace.queue_full_title"), body = body, color = MARAUTH_COLOR_WARNING, action = marauth.language:Get("crafting.workspace.queue_full_title") }
    end

    if ( !bAllowed ) then
        return { title = marauth.language:Get("crafting.workspace.cant_yet"), body = UI.DescribeResult(code), color = MARAUTH_COLOR_WARNING, action = marauth.language:Get("crafting.workspace.unavailable") }
    end

    local body = self.quantity > 1 and marauth.language:Get("crafting.workspace.ready_many", self.quantity) or marauth.language:Get("crafting.workspace.ready_one")

    return { title = marauth.language:Get("crafting.workspace.ready"), body = body, color = MARAUTH_COLOR_SUCCESS, bCanSubmit = true }
end

--- Smooths at most one polling interval of authorized active work; completion remains a server state.
---@realm client
---@param job table
---@return number fraction
---@return number remaining
function PANEL:GetJobProgress(job)
    local duration = math.max(1, tonumber(job.duration) or 1)
    local progress = math.Clamp(tonumber(job.progress) or 0, 0, duration)

    if ( job.status == "complete" ) then
        return 1, 0
    end

    if ( job.status == "running" and self:HasStationContext() ) then
        local age = math.max(0, os.time() - (tonumber(job.serverTime) or os.time()))
        local sinceSnapshot = math.max(0, SysTime() - (self.snapshotReceivedAt or SysTime()))
        progress = math.min(duration, progress + math.Clamp(age + sinceSnapshot, 0, 1))
    end

    return progress / duration, math.max(0, duration - progress)
end

--- Explains a job's state in plain words, without promising offline progress.
---@realm client
---@param job table
---@return string text
---@return Color color
function PANEL:GetJobStateText(job)
    local _, remaining = self:GetJobProgress(job)

    if ( job.status == "complete" ) then
        return marauth.language:Get("crafting.workspace.ready_claim"), MARAUTH_COLOR_SUCCESS
    end

    if ( job.status == "refund" ) then
        return marauth.language:Get("crafting.workspace.cancelled"), MARAUTH_COLOR_WARNING
    end

    if ( !isnumber(job.duration) or !isnumber(job.progress) ) then
        return marauth.language:Get("crafting.workspace.waiting_station"), MARAUTH_COLOR_WHITE_60
    end

    if ( self.snapshotReceivedAt and SysTime() - self.snapshotReceivedAt > UI.STALE_AFTER ) then
        return marauth.language:Get("crafting.workspace.stale", UI.FormatDuration(remaining)), MARAUTH_COLOR_WARNING
    end

    if ( job.status == "paused" ) then
        local reason = marauth.language:Translate(UI.PAUSE_REASONS[job.pauseReason] or "@crafting.workspace.pause.unknown")
        return marauth.language:Get("crafting.workspace.paused", reason, UI.FormatDuration(remaining)), MARAUTH_COLOR_WARNING
    end

    if ( job.status == "running" ) then
        if ( remaining > 0 ) then
            return marauth.language:Get("crafting.workspace.left", UI.FormatDuration(remaining)), MARAUTH_COLOR_WHITE
        end

        return marauth.language:Get("crafting.workspace.finishing"), MARAUTH_COLOR_WHITE
    end

    return marauth.language:Get("crafting.workspace.queued"), MARAUTH_COLOR_WHITE_60
end

--- Sends a craft request whose inventory, blueprint and station eligibility are rechecked server-side.
---@realm client
function PANEL:Submit()
    if ( !self:HasStationContext() or !self.selectedID ) then return end

    self.requestSequence = self.requestSequence + 1

    local requestID = tostring(math.floor(SysTime() * 1000)) .. ":" .. self.requestSequence
    self.lastAction = "submit"

    net.Start("marauth.crafting.submit")
        net.WriteEntity(self.snapshot.station)
        net.WriteString(self.selectedID)
        net.WriteUInt(self.quantity, 8)
        net.WriteString(self.snapshot.quoteToken)
        net.WriteString(requestID)
    net.SendToServer()
end

--- Claims completed results from the current station.
---@realm client
function PANEL:Claim()
    if ( !self:HasStationContext() ) then return end

    self.lastAction = "claim"

    net.Start("marauth.crafting.claim")
        net.WriteEntity(self.snapshot.station)
    net.SendToServer()
end

--- Cancels a queued or running job at its accepted bench, returning the reserved materials.
---@realm client
---@param job table
function PANEL:CancelJob(job)
    if ( !istable(job) or !self.snapshot ) then return end

    self.lastAction = "cancel"

    net.Start("marauth.crafting.cancel")
        net.WriteBool(self.snapshot.station != nil)
        if ( self.snapshot.station != nil ) then
            net.WriteEntity(self.snapshot.station)
        end
        net.WriteUInt(job.id, 32)
    net.SendToServer()
end

vgui.Register("marauth.tab.crafting", PANEL, "EditablePanel")

hook.Add("CreateTabButtons", "marauth.crafting.tab", function(buttons)
    buttons[#buttons + 1] = {
        title = marauth.language:Get("crafting.workspace.title"),
        description = marauth.language:Get("crafting.workspace.browse.body"),
        icon = CRAFTING_ICON,
        glyph = "anvil",
        panel = "marauth.tab.crafting",
    }
end)
