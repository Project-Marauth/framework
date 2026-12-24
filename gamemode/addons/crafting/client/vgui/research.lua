marauth.addon:Require("vgui/components")

local CRAFTING = marauth.crafting
local UI = marauth.crafting.ui
local kit = marauth.kit

--- Player-facing explanations for research result codes the server sends without a title of its own.
local RESEARCH_MESSAGES = {
    BUSY = "crafting.research.msg.busy",
    DATABASE_FAILED = "crafting.research.msg.database_failed",
    INTERACTION_BLOCKED = "crafting.research.msg.interaction_blocked",
    INVALID_REQUEST = "crafting.research.msg.invalid_request",
    INVALID_STATION = "crafting.research.msg.invalid_station",
    LOADING = "crafting.research.msg.loading",
    MISSING_MATERIALS = "crafting.research.msg.missing_materials",
    NO_RESEARCH = "crafting.research.msg.no_research",
    NO_SPACE = "crafting.research.msg.no_space",
    NO_SUCH_ITEM = "crafting.research.msg.no_such_item",
    NOT_REVERSIBLE = "crafting.research.msg.not_reversible",
    RESEARCH_CANCELLED = "crafting.research.msg.research_cancelled",
    SAVE_FAILED = "crafting.research.msg.save_failed",
    SKILL_REQUIRED = "crafting.research.msg.skill_required",
    TOO_FAR = "crafting.research.msg.too_far",
}

--- What the page calls a supply: its substitute name, such as "Any paper", or the item's own name.
---@param class string
---@return string
local function SupplyName(class)
    return marauth.language:Translate(isfunction(CRAFTING.GetResearchSupplyName) and CRAFTING:GetResearchSupplyName(class) or UI.ItemName(class))
end

--- Counts the backpack rows an experiment could use for a supply: its own class and every class standing in for it, not issued and not broken.
---@param class string
---@return number
local function SupplyCount(class)
    local accepted = isfunction(CRAFTING.GetResearchSupplyClasses) and CRAFTING:GetResearchSupplyClasses(class) or { [class] = true }
    local character = LocalPlayer():GetCharacter()
    local count = 0

    for other in pairs(accepted) do
        count = count + UI.AvailableItems(character, other)
    end

    return count
end

--- Names everything every experiment needs, the medium and the tools, the way the page tells players about it.
---@return string
local function SupplyText()
    local names = {}

    for _, supply in ipairs({ CRAFTING.researchMedium or {}, CRAFTING.researchTools or {} }) do
        for class, count in SortedPairs(supply) do
            local name = SupplyName(class)
            local bGeneric = isfunction(CRAFTING.GetResearchSupplyName) and CRAFTING:GetResearchSupplyName(class) != nil

            names[#names + 1] = (count > 1 and count .. " " or "") .. (bGeneric and string.lower(name) or name)
        end
    end

    return UI.JoinList(names)
end

--- Whether an item class is part of every experiment's medium or tools, and so is never offered as one of a design's parts. Falls back to the medium alone while the shared research file that knows about tools has not reloaded yet.
---@param class string
---@return boolean
local function IsSupply(class)
    if ( isfunction(CRAFTING.IsResearchSupply) ) then
        return CRAFTING:IsResearchSupply(class)
    end

    return (CRAFTING.researchMedium or {})[class] != nil
end

--- Counts the backpack rows of a class an experiment could use: not issued and not broken.
---@param class string
---@return number
local function CarriedCount(class)
    return UI.AvailableItems(LocalPlayer():GetCharacter(), class)
end

--- Explains a research result code to the player.
---@realm client
---@param code? string
---@return string
function UI.DescribeResearchCode(code)
    if ( code == "NO_MEDIUM" ) then
        return marauth.language:Get("crafting.research.needs", SupplyText())
    end

    if ( RESEARCH_MESSAGES[code] ) then return marauth.language:Get(RESEARCH_MESSAGES[code]) end

    return string.Replace(tostring(code or marauth.language:Get("crafting.research.msg.failed")), "_", " ")
end

---@class marauth.crafting.journal : marauth.button.base
--- One design in the research journal: its name and how much of it is known, every part found so far with its amount, a placeholder line for each part still unknown, and what has been ruled out. Clicking it loads what is known into the experiment.
local JOURNAL = {}

function JOURNAL:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetClickSound(MARAUTH_SOUNDS_UI_ENTER)
    self.rows = {}
    self.excludedLines = {}
    self.unknown = 0
end

--- Binds the card to a journal entry.
---@realm client
---@param id string Blueprint id.
---@param entry table
function JOURNAL:SetEntry(id, entry)
    self.id = id
    self.entry = entry
    self.title = marauth.language:Translate(entry.name or CRAFTING:GetUnknownDesignName(entry.category))

    if ( entry.bDiscovered ) then
        self.spacedNote, self.noteColor = kit.Spaced(marauth.language:Get("crafting.research.status.worked")), MARAUTH_COLOR_SUCCESS
    else
        self.spacedNote, self.noteColor = kit.Spaced(marauth.language:Get("crafting.research.parts", table.Count(entry.parts or {}), entry.total or "?")), MARAUTH_COLOR_WHITE_40
    end

    local rows = {}

    for class, part in SortedPairs(entry.parts or {}) do
        rows[#rows + 1] = { text = UI.ItemName(class), amount = marauth.language:Translate(CRAFTING:DescribeResearchAmount(part)), bExact = part.count != nil }
    end

    table.sort(rows, function(first, second)
        return first.text < second.text
    end)

    local excluded = {}

    for class in SortedPairs(entry.excluded or {}) do
        excluded[#excluded + 1] = UI.ItemName(class)
    end

    table.sort(excluded)

    self.rows = rows
    self.unknown = entry.bDiscovered and 0 or math.max(0, (entry.total or 0) - #rows)
    self.excludedText = #excluded > 0 and marauth.language:Get("crafting.research.not", UI.JoinList(excluded)) or nil
    self.layoutWide = nil

    kit.Tip(self, self.title, entry.bDiscovered and marauth.language:Get("crafting.research.load.copy") or marauth.language:Get("crafting.research.load.known"))
    self:InvalidateLayout(true)
end

function JOURNAL:PerformLayout(width)
    if ( self.layoutWide == width ) then return end

    self.layoutWide = width
    self.excludedLines = self.excludedText and kit.WrapText(self.excludedText, "marauth.kit.small", math.max(1, width - ScreenScale(6))) or {}

    local _, titleTall = kit.TextSize("Ag", "marauth.kit.strong")
    local _, lineTall = kit.TextSize("Ag", "marauth.kit.small")

    self.titleTall = titleTall
    self.lineTall = lineTall
    self:SetTall(math.ceil(ScreenScale(6) + titleTall + (#self.rows + self.unknown + #self.excludedLines) * lineTall))
end

function JOURNAL:Think()
    kit.ApplyReveal(self)
end

function JOURNAL:Paint(width, height)
    if ( !self.title ) then return end

    local frac = kit.Hover(self, self:IsHovered())
    local x = ScreenScale(3)
    local right = width - ScreenScale(2)
    local y = ScreenScale(2.5) + (1 - kit.Reveal(self)) * ScreenScale(2)
    local lineTall = self.lineTall or 0

    kit.Wash(width, height, frac)
    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)
    marauth.render.Draw(0, 0, 0, 1, height, ColorAlpha(self.entry.bDiscovered and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_WHITE, 120 + 100 * frac))

    local noteWide = kit.TextSize(self.spacedNote, "marauth.kit.meta")
    draw.SimpleText(self.spacedNote, "marauth.kit.meta", right, y + (self.titleTall or 0) / 2, self.noteColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    draw.SimpleText(kit.Ellipsize(self.title, "marauth.kit.strong", right - x - noteWide - ScreenScale(4)), "marauth.kit.strong", x, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    y = y + (self.titleTall or 0) + ScreenScale(1)

    for _, row in ipairs(self.rows) do
        draw.SimpleText(row.text, "marauth.kit.small", x, y, MARAUTH_COLOR_WHITE_70, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(row.amount, "marauth.kit.small", right, y, row.bExact and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WARNING, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        y = y + lineTall
    end

    for _ = 1, self.unknown do
        draw.SimpleText(marauth.language:Get("crafting.research.unknown"), "marauth.kit.small", x, y, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + lineTall
    end

    for _, line in ipairs(self.excludedLines) do
        draw.SimpleText(line, "marauth.kit.small", x, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + lineTall
    end
end

function JOURNAL:PaintOver()
end

vgui.Register("marauth.crafting.journal", JOURNAL, "marauth.button.base")

---@class marauth.crafting.research : EditablePanel
--- The Research page: what the backpack holds, click to add, beside the experiment: what every experiment needs, the materials being tried with their amounts, the experiment action and its last result, and the journal of designs come close to. On a narrow pane the list opens the experiment from an action at its top.
local PAGE = {}

--- Binds the page to its tab and builds it.
---@realm client
---@param workspace Panel The `marauth.tab.crafting` panel.
function PAGE:Setup(workspace)
    CRAFTING.researchPanel = self

    self.workspace = workspace
    self.slate = {}
    self.materialRows = {}

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetListWidth(0.38, 110, 160)
    self.split:SetEmptyText(marauth.language:Get("crafting.research.experiment"), marauth.language:Get("crafting.research.pick.short"))

    self:RefreshMaterials()
end

function PAGE:OnRemove()
    if ( CRAFTING.researchPanel == self ) then
        CRAFTING.researchPanel = nil
    end
end

--- Refreshes everything the page shows, for a change in the backpack or the journal.
---@realm client
function PAGE:Refresh()
    self:RefreshMaterials()
end

--- The most distinct materials and the most of one material an experiment may hold.
---@realm client
---@return number maxParts
---@return number maxCount
function PAGE:GetLimits()
    return math.max(1, tonumber(MARAUTH_CONFIG_RESEARCH_MAX_PARTS) or 6), math.max(1, tonumber(MARAUTH_CONFIG_RESEARCH_MAX_COUNT) or 10)
end

--- Whether the player stands at a bench that offers research.
---@realm client
---@return boolean
function PAGE:IsAtResearchBench()
    return self.workspace:IsAtResearchBench()
end

--- Rebuilds the material list from the backpack, then the experiment.
---@realm client
function PAGE:RefreshMaterials()
    local character = self.workspace:GetCharacter()
    local inventory = character and character:GetInventory()
    local list = self.split:GetList()
    local classes = {}

    for _, entry in pairs(inventory and inventory.items or {}) do
        if ( !IsSupply(entry.class) and marauth.item:Get(entry.class) ) then
            classes[entry.class] = true
        end
    end

    local ordered = table.GetKeys(classes)

    table.sort(ordered, function(first, second)
        return UI.ItemName(first) < UI.ItemName(second)
    end)

    list:Reset(self.bListed == true)
    self.bListed = true
    self.materialRows = {}

    if ( self.split:IsCompact() ) then
        local actions = list:Actions()

        kit.Action(actions, marauth.language:Get("crafting.research.open"), function()
            self:OpenExperiment()
        end, { bPrimary = true })
    end

    list:Section(marauth.language:Get("crafting.research.materials"), { index = false, trailing = marauth.language:Get("crafting.research.click_add") })

    for _, class in ipairs(ordered) do
        local count = CarriedCount(class)

        if ( count > 0 ) then
            local row = list:Add("marauth.crafting.item")
            row:Dock(TOP)
            row:SetItem(class)
            row:SetClickable(true)
            row.class = class
            row.count = count
            kit.Tip(row, UI.ItemName(class), marauth.language:Get("crafting.research.add_one"))
            kit.Stamp(list, row)

            row.DoClick = function()
                self:SetPartCount(class, (self.slate[class] or 0) + 1)
            end

            self.materialRows[class] = row
        end
    end

    if ( table.IsEmpty(self.materialRows) ) then
        list:Empty(marauth.language:Get("crafting.research.nothing_try"), marauth.language:Get("crafting.research.nothing_try.body"))
    end

    self:RefreshSlate()
end

--- Shows how many of each carried material the experiment already holds.
---@realm client
function PAGE:RefreshMaterialRows()
    for class, row in pairs(self.materialRows) do
        local used = self.slate[class] or 0

        row:SetInfo(UI.ItemName(class), used > 0 and marauth.language:Get("crafting.research.in_experiment", used) or nil)
        row:SetReadout({ { marauth.language:Get("crafting.common.times", math.max(0, row.count - used)), MARAUTH_COLOR_WHITE_60 } })
    end
end

--- Opens the experiment beside the list, or over it on a narrow pane.
---@realm client
function PAGE:OpenExperiment()
    self.split:ShowDetail(function(detail)
        self:BuildExperiment(detail)
    end)
end

--- Rebuilds the experiment in place, opening it beside the list when there is room.
---@realm client
function PAGE:RefreshSlate()
    self:RefreshMaterialRows()

    if ( self.split:IsDetailOpen() ) then
        self.split:RefreshDetail()
        return
    end

    if ( !self.split:IsCompact() ) then
        self:OpenExperiment()
    end
end

--- Sets one material's amount in the experiment; zero takes it out. A new material is refused once the experiment holds the most distinct materials allowed.
---@realm client
---@param class string
---@param count number
function PAGE:SetPartCount(class, count)
    local maxParts, maxCount = self:GetLimits()
    count = math.Clamp(math.floor(tonumber(count) or 0), 0, maxCount)

    if ( count > 0 and !self.slate[class] and table.Count(self.slate) >= maxParts ) then
        self:ShowMessage(marauth.language:Get("crafting.research.too_many"), marauth.language:Get("crafting.research.too_many.body", maxParts), MARAUTH_COLOR_WARNING)
        return
    end

    self.slate[class] = count > 0 and count or nil
    self:RefreshSlate()
end

--- Loads a journal entry into the experiment: every known part at its known or best-guess amount.
---@realm client
---@param entry table
function PAGE:LoadEntry(entry)
    self.slate = {}

    for class, part in pairs(entry.parts or {}) do
        self.slate[class] = part.count or part.min or part.max or 1
    end

    self:RefreshSlate()
end

--- What stops the experiment from running, as a button label and a reason, or nil when it can run.
---@realm client
---@return string|nil label
---@return string|nil reason
function PAGE:GetBlocker()
    if ( !self:IsAtResearchBench() ) then
        return marauth.language:Get("crafting.research.needs_bench"), marauth.language:Get("crafting.research.needs_bench.body")
    end

    if ( table.IsEmpty(self.slate) ) then
        return marauth.language:Get("crafting.research.add"), marauth.language:Get("crafting.research.add.body")
    end

    for class, count in pairs(self.slate) do
        if ( CarriedCount(class) < count ) then
            return marauth.language:Get("crafting.research.missing"), marauth.language:Get("crafting.research.msg.missing_materials")
        end
    end

    for _, supply in ipairs({ CRAFTING.researchMedium or {}, CRAFTING.researchTools or {} }) do
        for class, count in pairs(supply) do
            if ( SupplyCount(class) < count ) then
                return marauth.language:Get("crafting.research.missing_supplies"), UI.DescribeResearchCode("NO_MEDIUM")
            end
        end
    end

    return nil
end

--- Docks the rows for what every experiment needs: the medium, used up, and the tools, kept but worn.
---@realm client
---@param detail Panel
function PAGE:BuildSupplies(detail)
    local supplies = {
        { CRAFTING.researchMedium or {}, marauth.language:Get("crafting.research.used_up") },
        { CRAFTING.researchTools or {}, marauth.language:Get("crafting.research.kept") },
    }

    if ( table.IsEmpty(supplies[1][1]) and table.IsEmpty(supplies[2][1]) ) then return end

    detail:Section(marauth.language:Get("crafting.research.always"), { trailing = marauth.language:Get("crafting.research.draw") })

    for _, supply in ipairs(supplies) do
        for class, count in SortedPairs(supply[1]) do
            local carried = SupplyCount(class)
            local color = carried >= count and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR

            local row = detail:Add("marauth.crafting.item")
            row:Dock(TOP)
            row:SetItem(class)
            row:SetInfo(SupplyName(class))
            row:SetReadout({ { tostring(carried), color }, { " / " .. count, MARAUTH_COLOR_WHITE_40 } })
            row:SetFill(count > 0 and carried / count or 1, color)
            kit.Tip(row, SupplyName(class), supply[2])
            kit.Stamp(detail, row)
        end
    end
end

--- Docks one material being tried, with actions to change its amount or take it out.
---@realm client
---@param detail Panel
---@param class string
function PAGE:AddPart(detail, class)
    local _, maxCount = self:GetLimits()
    local count = self.slate[class]
    local carried = CarriedCount(class)
    local color = carried >= count and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_ERROR

    local row = detail:Add("marauth.crafting.item")
    row:Dock(TOP)
    row:SetItem(class)
    row:SetInfo(UI.ItemName(class), carried < count and marauth.language:Get("crafting.research.carry", carried) or nil)
    row:SetReadout({ { marauth.language:Get("crafting.common.times", count), color } })
    kit.Stamp(detail, row)

    local controls = {
        { marauth.language:Get("crafting.common.remove"), MARAUTH_COLOR_ERROR, 0 },
        { "+", count < maxCount and MARAUTH_COLOR_WHITE or UI.DIM, math.min(count + 1, maxCount) },
        { "\xE2\x88\x92", count > 1 and MARAUTH_COLOR_WHITE or UI.DIM, math.max(count - 1, 1) },
    }

    for _, control in ipairs(controls) do
        local action = vgui.Create("marauth.kit.inline")
        action:SetAction(control[1], control[2])

        action:SetCallback(function()
            self:SetPartCount(class, control[3])
        end)

        row:AddTrailing(action)
    end
end

--- Builds the experiment: its result, the action, the supplies, the materials tried and the journal.
---@realm client
---@param detail Panel A `marauth.kit.page`.
function PAGE:BuildExperiment(detail)
    local maxParts = self:GetLimits()
    local classes = table.GetKeys(self.slate)

    table.sort(classes, function(first, second)
        return UI.ItemName(first) < UI.ItemName(second)
    end)

    detail:Hero(marauth.language:Get("crafting.research.experiment"), marauth.language:Get("crafting.research.title"), marauth.language:Get("crafting.research.hero.body"))

    if ( self.message ) then
        local status = detail:Add("marauth.crafting.status")
        status:Dock(TOP)
        status:DockMargin(0, 0, 0, ScreenScale(4))
        status:SetStatus(self.message.title, self.message.body, self.message.color)
        kit.Stamp(detail, status)
    end

    local label, reason = self:GetBlocker()
    local actions = detail:Actions()
    local duration = UI.FormatDuration(MARAUTH_CONFIG_RESEARCH_DURATION or 10)

    kit.Action(actions, label or marauth.language:Get("crafting.research.experiment"), function()
        self:Submit()
    end, { bPrimary = label == nil, bLocked = label != nil, tip = marauth.language:Get("crafting.research.experiment"), tipBody = reason or marauth.language:Get("crafting.research.study", duration), wide = ScreenScale(60) })

    if ( #classes > 0 ) then
        kit.Action(actions, marauth.language:Get("crafting.common.clear"), function()
            self.slate = {}
            self:RefreshSlate()
        end, { tip = marauth.language:Get("crafting.common.clear"), tipBody = marauth.language:Get("crafting.research.clear.tip") })
    end

    self:BuildSupplies(detail)

    detail:Section(marauth.language:Get("crafting.research.trying"), { trailing = marauth.language:Get("crafting.common.count_of", #classes, maxParts) })

    if ( #classes == 0 ) then
        detail:Body(marauth.language:Get("crafting.research.pick.body", maxParts), MARAUTH_COLOR_WHITE_40)
    end

    for _, class in ipairs(classes) do
        self:AddPart(detail, class)
    end

    self:BuildJournal(detail)
end

--- Docks the journal: designs in progress first, worked out ones after.
---@realm client
---@param detail Panel
function PAGE:BuildJournal(detail)
    local journal = CRAFTING:GetResearchJournal(self.workspace:GetCharacter())
    local ids = table.GetKeys(journal)
    local discovered = 0

    table.sort(ids, function(first, second)
        local a, b = journal[first], journal[second]
        if ( (a.bDiscovered == true) != (b.bDiscovered == true) ) then return !a.bDiscovered end

        return (a.updated or 0) > (b.updated or 0)
    end)

    for _, id in ipairs(ids) do
        if ( journal[id].bDiscovered ) then
            discovered = discovered + 1
        end
    end

    detail:Section(marauth.language:Get("crafting.research.journal"), { trailing = discovered > 0 and marauth.language:Get("crafting.research.worked", discovered) or nil })

    if ( #ids == 0 ) then
        detail:Body(marauth.language:Get("crafting.research.journal.body"), MARAUTH_COLOR_WHITE_40)
        return
    end

    for _, id in ipairs(ids) do
        local entry = journal[id]

        local card = detail:Add("marauth.crafting.journal")
        card:Dock(TOP)
        card:SetEntry(id, entry)
        kit.Stamp(detail, card)

        card.DoClick = function()
            self:LoadEntry(entry)
        end
    end
end

--- Rebuilds the journal from the owner's mirror.
---@realm client
function PAGE:RefreshJournal()
    self:RefreshSlate()
end

--- Shows a message above the experiment.
---@realm client
---@param title string
---@param body string
---@param color Color
function PAGE:ShowMessage(title, body, color)
    self.message = { title = title, body = body, color = color }
    self:RefreshSlate()
end

--- Presents a server result: a success or a hint with its lines and experience, or an explanation of what stopped the work.
---@realm client
---@param result table
function PAGE:SetResult(result)
    local color = MARAUTH_COLOR_ERROR

    if ( result.code == "SUCCESS" or result.code == "REVERSED" ) then
        color = MARAUTH_COLOR_SUCCESS
        self.slate = {}
    elseif ( result.code == "HINT" ) then
        color = (result.insights or 0) > 0 and MARAUTH_COLOR_INFO or MARAUTH_COLOR_WHITE_70
    elseif ( result.code == "NOTHING" or result.code == "TOO_ADVANCED" ) then
        color = MARAUTH_COLOR_WARNING
    end

    local lines = istable(result.lines) and table.Copy(result.lines) or { UI.DescribeResearchCode(result.code) }

    for i = 1, #lines do
        lines[i] = marauth.language:Translate(lines[i])
    end

    if ( (result.xp or 0) > 0 ) then
        local skill = marauth.progression.skill:Get(result.skillID)
        lines[#lines + 1] = marauth.language:Get("crafting.research.xp", string.Comma(result.xp), skill and skill.name or marauth.language:Get("crafting.research.xp.word"))
    elseif ( result.code == "HINT" ) then
        lines[#lines + 1] = marauth.language:Get("crafting.research.nothing_new")
    end

    self:ShowMessage(marauth.language:Translate(result.title or "@crafting.research.failed"), table.concat(lines, "\n"), color)
end

--- Sends the experiment. The server rechecks the bench, the materials and the supplies before anything is used up.
---@realm client
function PAGE:Submit()
    local workspace = self.workspace
    if ( !self:IsAtResearchBench() or table.IsEmpty(self.slate) ) then return end

    self.message = { title = marauth.language:Get("crafting.research.progress"), body = marauth.language:Get("crafting.research.studying"), color = MARAUTH_COLOR_WHITE_70 }
    workspace.lastAction = "research"

    local slate = table.Copy(self.slate)

    net.Start("marauth.crafting.experiment")
        net.WriteEntity(workspace.snapshot.station)
        net.WriteTable(slate)
    net.SendToServer()

    self:RefreshSlate()
end

function PAGE:PerformLayout(width)
    local bCompact = kit.IsCompact(width)
    if ( bCompact == self.bCompactBuilt ) then return end

    self.bCompactBuilt = bCompact
    self:RefreshMaterials()
end

vgui.Register("marauth.crafting.research", PAGE, "EditablePanel")
