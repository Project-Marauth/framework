marauth.addon:Require("vgui/components")

local UI = marauth.crafting.ui
local kit = marauth.kit

--- The empty detail walks a new crafter through the loop, one numbered section per step.
local GUIDE_STEPS = {
    { "crafting.recipes.guide.pick.title", "crafting.recipes.guide.pick.body" },
    { "crafting.recipes.guide.gather.title", "crafting.recipes.guide.gather.body" },
    { "crafting.recipes.guide.craft.title", "crafting.recipes.guide.craft.body" },
    { "crafting.recipes.guide.claim.title", "crafting.recipes.guide.claim.body" },
}

---@class marauth.crafting.recipes : EditablePanel
--- The Recipes page: the catalog listed by category beside the open recipe, folding to a drill-down on narrow panes. Catalog rows are kept per recipe group and only reordered or hidden as the search and filters change, so their item previews are never rebuilt for a keystroke. The open recipe is built once per structure and its values are updated in place, so a changing batch size or inventory never replays the page.
local PAGE = {}

--- Binds the page to its tab and builds it.
---@realm client
---@param workspace Panel The `marauth.tab.crafting` panel.
function PAGE:Setup(workspace)
    self.workspace = workspace
    self.rows = {}
    self.sections = {}
    self.bound = nil

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetListWidth(0.42, 130, 190)

    self.split.ClearDetail = function(split)
        split.detailBuild = nil
        split.bDetailOpen = false
        split.detail:Reset()
        self.bound = nil
        self.detailSignature = nil
        self:BuildGuide(split.detail)
    end

    self.split.OnDetailClosed = function()
        self:OnDetailClosed()
    end

    self.split:ClearDetail()
    self:BuildFilters()
    self:Refresh()
end

--- Builds the filter chips at the top of the list.
---@realm client
function PAGE:BuildFilters()
    local workspace = self.workspace
    local list = self.split:GetList()

    local function Filter(id, name, description)
        return {
            id = id,
            name = name,
            description = description,
            get = function()
                return workspace:IsFilterOn(id)
            end,
            toggle = function()
                workspace:ToggleFilter(id)
            end,
        }
    end

    self.filters = UI.ToggleRow(list, {
        Filter("bReady", marauth.language:Get("crafting.recipes.ready"), marauth.language:Get("crafting.recipes.filter.ready")),
        Filter("bFavorites", marauth.language:Get("crafting.recipes.favourites"), marauth.language:Get("crafting.recipes.filter.favourites")),
        Filter("bBench", marauth.language:Get("crafting.recipes.bench_filter"), marauth.language:Get("crafting.recipes.filter.bench")),
    })

    self.empty = list:Add("marauth.kit.empty")
    self.empty:Dock(TOP)
    self.empty:SetVisible(false)
end

--- Refreshes the list and the open recipe in place.
---@realm client
function PAGE:Refresh()
    self:RefreshDetail()
    self:RefreshList()
end

--- Creates the pooled row for a recipe group.
---@realm client
---@param list Panel
---@param groupID string
---@return Panel row
function PAGE:CreateRow(list, groupID)
    local row = list:Add("marauth.crafting.recipe")
    row:Dock(TOP)
    row:SetClickable(true)
    row:SetClickSound(MARAUTH_SOUNDS_UI_ENTER)

    row.DoClick = function(this)
        self.workspace:SelectRecipe(this.recipeID)
    end

    kit.Stamp(list, row)
    self.rows[groupID] = row

    return row
end

--- Creates the pooled header for a category.
---@realm client
---@param list Panel
---@param category string
---@return Panel section
function PAGE:CreateSection(list, category)
    local section = kit.Section(list, category, { index = false })
    self.sections[category] = section

    return section
end

--- Lays the catalog out: categories in name order, each a section with its count over its recipes. Rows and sections are reused; ones not listed are hidden, and rows whose recipe was removed are dropped.
---@realm client
function PAGE:RefreshList()
    local workspace = self.workspace
    local list = self.split:GetList()
    local entries = workspace:GetCatalogEntries()
    local byCategory, categories = {}, {}

    for _, entry in ipairs(entries) do
        if ( !byCategory[entry.category] ) then
            byCategory[entry.category] = {}
            categories[#categories + 1] = entry.category
        end

        local group = byCategory[entry.category]
        group[#group + 1] = entry
    end

    table.sort(categories)

    local ids = {}

    for _, entry in ipairs(entries) do
        ids[#ids + 1] = entry.id
    end

    local signature = table.concat(ids, ",")
    local bChanged = signature != self.listSignature

    self.listSignature = signature

    if ( bChanged ) then
        kit.ResetCounters(list)
    end

    local order = 1
    local shownRows, shownSections = {}, {}
    local selectedID = self.split:IsDetailOpen() and workspace.selectedGroupID or nil

    self.filters:SetZPos(order)

    for index, category in ipairs(categories) do
        local section = self.sections[category] or self:CreateSection(list, category)
        local group = byCategory[category]

        order = order + 1
        section:SetZPos(order)
        section:SetVisible(true)
        section:SetTrailing(tostring(#group))
        section:DockMargin(0, ScreenScale(index == 1 and 2 or 7), 0, ScreenScale(2))
        shownSections[category] = true

        for _, entry in ipairs(group) do
            local row = self.rows[entry.id] or self:CreateRow(list, entry.id)

            order = order + 1
            row:SetZPos(order)
            row:SetVisible(true)
            row:SetEntry(entry, workspace:GetTileStatus(entry))
            row:SetSelected(entry.id == selectedID)
            shownRows[entry.id] = true
        end
    end

    for id, row in pairs(self.rows) do
        if ( shownRows[id] ) then continue end

        if ( !marauth.crafting:GetRecipe(row.recipeID or "") ) then
            row:Remove()
            self.rows[id] = nil
            continue
        end

        row:SetVisible(false)
    end

    for category, section in pairs(self.sections) do
        if ( !shownSections[category] ) then
            section:SetVisible(false)
        end
    end

    self.empty:SetVisible(#entries == 0)
    self.empty:SetZPos(order + 1)

    if ( #entries == 0 ) then
        self.empty:SetInfo(workspace:GetEmptyCatalogText())
    end

    list:GetCanvas():InvalidateLayout()
    list:InvalidateLayout()

    if ( bChanged and self.bListed ) then
        list:GlideTo(0)
    end

    self.bListed = true
end

--- Opens, rebuilds or updates the open recipe: a new structure builds the detail, the same structure only takes the new values.
---@realm client
function PAGE:RefreshDetail()
    local workspace = self.workspace
    local recipe, group = workspace:GetSelectedRecipe()
    local character = workspace:GetCharacter()

    if ( !recipe or !character ) then
        if ( self.split:IsDetailOpen() ) then
            self.split:CloseDetail()

            if ( self.split:IsCompact() ) then
                self.split:ClearDetail()
            end
        end

        return
    end

    local signature = workspace:GetDetailSignature(recipe, group)

    if ( signature == self.detailSignature and self.split:IsDetailOpen() and self.bound ) then
        self:UpdateDetail(recipe, character)
        return
    end

    local bSameGroup = group != nil and self.detailGroupID == group.id and self.split:IsDetailOpen()

    self.detailSignature = signature
    self.detailGroupID = group and group.id

    self.split:ShowDetail(function(detail)
        self:BuildDetail(detail)
    end, bSameGroup)
end

--- Called when the tab opens another recipe or variant.
---@realm client
function PAGE:OnSelectionChanged()
    self:RefreshDetail()
    self:RefreshList()
end

--- Clears the list's selection after the narrow pane's back link closed the detail.
---@realm client
function PAGE:OnDetailClosed()
    for _, row in pairs(self.rows) do
        row:SetSelected(false)
    end
end

--- Fills the empty detail with a four-step primer on how crafting works.
---@realm client
---@param detail Panel
function PAGE:BuildGuide(detail)
    detail:Hero(marauth.language:Get("crafting.recipes.guide.title"), marauth.language:Get("crafting.workspace.title"), marauth.language:Get("crafting.recipes.guide.hero"))

    for _, step in ipairs(GUIDE_STEPS) do
        detail:Section(marauth.language:Get(step[1]))
        detail:Body(marauth.language:Get(step[2]))
    end
end

--- Docks one requirement row per class, sorted by item name, bound under `key` for in-place updates.
---@realm client
---@param detail Panel
---@param key string
---@param items table Map of item class to count.
---@param mode string `consume`, `tool`, `output` or `return`.
function PAGE:AddRequirementRows(detail, key, items, mode)
    local classes = table.GetKeys(items or {})

    table.sort(classes, function(first, second)
        return UI.ItemName(first) < UI.ItemName(second)
    end)

    for _, class in ipairs(classes) do
        local row = detail:Add("marauth.crafting.item")
        row:Dock(TOP)
        row:SetItem(class)
        row:SetInfo(UI.ItemName(class), mode == "return" and marauth.language:Get("crafting.recipes.handed_back.short") or nil)
        row.class = class
        row.mode = mode
        kit.Stamp(detail, row)

        local rows = self.bound.rows[key]
        rows[#rows + 1] = row
    end
end

--- Builds the open recipe's structure; `UpdateDetail` fills its values.
---@realm client
---@param detail Panel A `marauth.kit.page`.
function PAGE:BuildDetail(detail)
    local workspace = self.workspace
    local recipe, group = workspace:GetSelectedRecipe()
    local character = workspace:GetCharacter()

    if ( !recipe or !character ) then
        detail:Empty(marauth.language:Get("crafting.recipes.nothing"), marauth.language:Get("crafting.recipes.nothing.body"))
        return
    end

    local bound = { rows = { ingredients = {}, tools = {}, outputs = {}, returns = {} }, sections = {}, facts = {} }
    self.bound = bound

    bound.stage = detail:Add("marauth.crafting.stage")
    bound.stage:Dock(TOP)
    bound.stage:DockMargin(0, ScreenScale(2), 0, ScreenScale(4))
    kit.Stamp(detail, bound.stage)

    bound.stage.star.DoClick = function()
        workspace:ToggleFavorite()
    end

    local variants = workspace:GetEligibleVariants(group)

    if ( #variants > 1 ) then
        bound.variants = detail:Add("marauth.crafting.variants")
        bound.variants:Dock(TOP)
        bound.variants:DockMargin(0, 0, 0, ScreenScale(4))
        bound.variants:SetVariants(variants, recipe.id, marauth.language:Translate(group.name))
        kit.Stamp(detail, bound.variants)

        bound.variants.OnVariantSelected = function(_, id)
            workspace:SelectRecipe(id, true)
        end
    end

    bound.status = detail:Add("marauth.crafting.status")
    bound.status:Dock(TOP)
    bound.status:DockMargin(0, 0, 0, ScreenScale(5))
    kit.Stamp(detail, bound.status)

    bound.quantityCaption = kit.Caption(detail, marauth.language:Get("crafting.recipes.quantity"))
    self:BuildActions(detail, bound)
    UI.Feedback(detail, workspace)

    bound.figures = detail:Add("marauth.crafting.figures")
    bound.figures:Dock(TOP)
    bound.figures:DockMargin(0, ScreenScale(2), 0, 0)
    bound.figures:AddFigure("time", marauth.language:Get("crafting.recipes.time"))
    bound.figures:AddFigure("yield", marauth.language:Get("crafting.recipes.makes"))
    bound.figures:AddFigure("xp", marauth.language:Get("crafting.recipes.experience"))
    bound.figures:AddFigure("cost", marauth.language:Get("crafting.recipes.cost"))
    kit.Stamp(detail, bound.figures)

    if ( !table.IsEmpty(recipe.ingredients) ) then
        bound.sections.ingredients = detail:Section(marauth.language:Get("crafting.recipes.materials"))
        self:AddRequirementRows(detail, "ingredients", recipe.ingredients, "consume")
    end

    if ( !table.IsEmpty(recipe.tools) ) then
        bound.sections.tools = detail:Section(marauth.language:Get("crafting.recipes.tools"))
        self:AddRequirementRows(detail, "tools", recipe.tools, "tool")
    end

    bound.sections.receive = detail:Section(marauth.language:Get("crafting.recipes.receive"))
    self:AddRequirementRows(detail, "outputs", recipe.outputs, "output")
    self:AddRequirementRows(detail, "returns", recipe.returns, "return")

    detail:Section(marauth.language:Get("crafting.recipes.details"))
    bound.facts.skill = detail:Detail(marauth.language:Get("crafting.recipes.skill"), "")
    bound.facts.stations = detail:Detail(marauth.language:Get("crafting.recipes.workbench"), "")

    if ( recipe.blueprint ) then
        bound.facts.blueprint = detail:Detail(marauth.language:Get("crafting.recipes.blueprint"), "")
    end

    bound.facts.illegal = detail:Detail(marauth.language:Get("crafting.recipes.legality"), "")

    self:UpdateDetail(recipe, character)
end

--- Builds the quantity slider, the button that fills it to the most the backpack covers, and the craft action.
---@realm client
---@param detail Panel
---@param bound table
function PAGE:BuildActions(detail, bound)
    local workspace = self.workspace

    local row = detail:Add("EditablePanel")
    row:Dock(TOP)
    row:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))
    row:SetTall(ScreenScale(11))
    row.Think = kit.ApplyReveal
    kit.Stamp(detail, row)

    bound.submit = kit.Action(row, marauth.language:Get("crafting.common.craft"), function()
        workspace:Submit()
    end, { bPrimary = true, wide = ScreenScale(56) })

    bound.submit:Dock(RIGHT)

    bound.max = row:Add("marauth.kit.inline")
    bound.max:Dock(RIGHT)
    bound.max:DockMargin(ScreenScale(3), ScreenScale(1), ScreenScale(3), ScreenScale(1))
    bound.max:SetAction(marauth.language:Get("crafting.recipes.max_short"))

    bound.max:SetCallback(function()
        workspace:SetQuantity(math.min(workspace.maxBatch or 1, workspace:GetQuantityLimit()))
    end)

    bound.slider = row:Add("marauth.kit.slider")
    bound.slider:Dock(FILL)
    bound.slider:DockMargin(0, ScreenScale(1), 0, ScreenScale(1))
    bound.slider:SetRange(1, workspace:GetQuantityLimit(), 1, 0)
    bound.slider:SetValue(workspace.quantity, true)
    bound.sliderLimit = workspace:GetQuantityLimit()

    bound.slider.OnValueChanged = function(_, value)
        workspace:SetQuantity(value)
    end

    kit.Tip(bound.slider, marauth.language:Get("crafting.recipes.quantity"), marauth.language:Get("crafting.recipes.quantity.body"))
end

--- Fills every bound value from a fresh batch quote: heading, verdict, actions, figures, requirement rows and details.
---@realm client
---@param recipe table
---@param character table
function PAGE:UpdateDetail(recipe, character)
    local workspace = self.workspace
    local bound = self.bound
    if ( !bound or !IsValid(bound.stage) ) then return end

    local bAllowed, quote, code, maxBatch = workspace:GetBatchQuote(character, recipe)
    if ( !quote ) then return end

    local status = workspace:GetRecipeStatus(recipe, quote, code, bAllowed)

    self:UpdateStage(recipe)
    bound.status:SetStatus(status.title, status.body, status.color)
    self:UpdateActions(status, quote, maxBatch)
    self:UpdateFigures(recipe, quote, character)
    self:UpdateRequirements(recipe, quote, character)
    self:UpdateFacts(recipe, quote, character)
end

--- Updates the heading, its preview, the favourite star and the chosen variant.
---@realm client
---@param recipe table
function PAGE:UpdateStage(recipe)
    local workspace = self.workspace
    local bound = self.bound
    local group = workspace.recipeGroups and workspace.recipeGroups[recipe.id]
    local variants = workspace:GetEligibleVariants(group)
    local eyebrow = { marauth.language:Translate(tostring(recipe.category or marauth.language:Get("crafting.recipes.other"))) }

    if ( #variants > 1 ) then
        eyebrow[#eyebrow + 1] = marauth.language:GetPlural((IsValid(bound.variants) and bound.variants.bColor) and "crafting.recipes.colours" or "crafting.recipes.options", #variants)
    end

    bound.stage:SetInfo(marauth.language:Translate(recipe.name), table.concat(eyebrow, "  /  "), marauth.language:Translate(recipe.description))
    bound.stage:SetItem(UI.OutputClass(recipe))

    local bFavorite = workspace.favorites[recipe.id] == true
    bound.stage.star:SetActive(bFavorite)
    kit.Tip(bound.stage.star, bFavorite and marauth.language:Get("crafting.recipes.unfavourite") or marauth.language:Get("crafting.recipes.favourite"))

    if ( IsValid(bound.variants) and bound.variants.selectedID != recipe.id ) then
        bound.variants:Select(recipe.id)
    end
end

--- Updates the slider's range and value, the Max button and the craft action for the current verdict.
---@realm client
---@param status table
---@param quote table
---@param maxBatch number
function PAGE:UpdateActions(status, quote, maxBatch)
    local workspace = self.workspace
    local bound = self.bound
    local limit = workspace:GetQuantityLimit()
    local maxTarget = math.min(maxBatch, limit)
    local quantity = workspace.quantity

    workspace.maxBatch = maxBatch

    if ( bound.sliderLimit != limit ) then
        bound.sliderLimit = limit
        bound.slider:SetRange(1, limit, 1, 0)
    end

    if ( !bound.slider:IsDragging() ) then
        bound.slider:SetValue(quantity, true)
    end

    local bMax = maxTarget > 1 and maxTarget != quantity
    if ( bound.max:IsVisible() != bMax ) then
        bound.max:SetVisible(bMax)
        bound.max:GetParent():InvalidateLayout()
    end

    kit.Tip(bound.max, marauth.language:Get("crafting.recipes.max"), marauth.language:Get("crafting.recipes.max.body", math.max(0, maxTarget)))

    local caption = quantity > 1 and marauth.language:Get("crafting.recipes.total", UI.FormatDuration(quote.duration * quantity)) or marauth.language:Get("crafting.recipes.quantity")
    if ( caption != bound.captionText ) then
        bound.captionText = caption
        bound.quantityCaption:SetText(kit.Spaced(caption))
    end

    local label = status.bCanSubmit and (quantity > 1 and marauth.language:Get("crafting.recipes.craft_count", quantity) or marauth.language:Get("crafting.common.craft")) or status.action
    if ( label != bound.submitLabel ) then
        bound.submitLabel = label
        bound.submit:SetAction(label)
    end

    bound.submit:SetLocked(status.bCanSubmit != true)
    kit.Tip(bound.submit, status.title, status.body)
end

--- Updates the time, yield, experience and cost figures for the current batch.
---@realm client
---@param recipe table
---@param quote table
---@param character table
function PAGE:UpdateFigures(recipe, quote, character)
    local workspace = self.workspace
    local figures = self.bound.figures
    local progression = marauth.progression
    local quantity = workspace.quantity
    local yield = 0

    for _, count in pairs(recipe.outputs) do
        yield = yield + count
    end

    figures:SetFigure("time", UI.FormatDuration(quote.duration), nil, marauth.language:Get("crafting.recipes.time"), marauth.language:Get("crafting.recipes.time.body"))
    figures:SetFigure("yield", marauth.language:Get("crafting.common.times", yield), nil, marauth.language:Get("crafting.recipes.makes"), marauth.language:Get("crafting.recipes.makes.body"))

    local multiplier, bFirst, count = progression:GetCraftMultiplier(character, recipe)
    local experience = progression.skill:EstimateAward(character, recipe.craftingSkill, math.floor((recipe.craftingXP or 0) * multiplier))
    local lines = { marauth.language:Get("crafting.recipes.xp.body") }

    if ( bFirst ) then
        lines[#lines + 1] = marauth.language:Get("crafting.recipes.first", multiplier)
    elseif ( count > 0 ) then
        lines[#lines + 1] = marauth.language:Get("crafting.recipes.recent", math.Round(multiplier * 100))
    end

    if ( quantity > 1 and (recipe.craftingXP or 0) > 0 ) then
        local total, bKnown, repeats = 0, !bFirst, count

        for _ = 1, quantity do
            local each = progression:GetCraftMultiplier(character, recipe, nil, repeats, bKnown)
            total = total + progression.skill:EstimateAward(character, recipe.craftingSkill, math.floor(recipe.craftingXP * each))
            repeats = repeats + 1
            bKnown = true
        end

        lines[#lines + 1] = marauth.language:Get("crafting.recipes.batch", quantity, string.Comma(total))
    end

    if ( progression:UsesPractice(recipe.craftingSkill) ) then
        lines[#lines + 1] = marauth.language:Get("crafting.recipes.practice")
    end

    local xpColor = bFirst and MARAUTH_COLOR_SUCCESS or multiplier < 1 and MARAUTH_COLOR_WARNING or nil
    figures:SetFigure("xp", "+" .. string.Comma(experience), xpColor, marauth.language:Get("crafting.recipes.experience"), table.concat(lines, "\n"))

    local bScales = !table.IsEmpty(recipe.scalableInputs or {})
    local percent = bScales and math.Round(quote.costMultiplier * 100) or 100
    local costBody = bScales and marauth.language:Get("crafting.recipes.cost.scales", percent) or marauth.language:Get("crafting.recipes.cost.fixed")

    figures:SetFigure("cost", percent .. "%", percent > 100 and MARAUTH_COLOR_WARNING or nil, marauth.language:Get("crafting.recipes.cost"), costBody)
end

--- Readout pieces for stock against a requirement: what is carried, coloured by whether it covers the need, over the need itself.
---@param have number
---@param need number
---@param stored number
---@return table pieces
---@return Color color
local function StockReadout(have, need, stored)
    local color = have >= need and MARAUTH_COLOR_SUCCESS or have + stored >= need and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_ERROR

    return { { tostring(have), color }, { " / " .. need, MARAUTH_COLOR_WHITE_40 } }, color
end

--- Section trailing for a list of requirements: what can't be found anywhere first, then what is waiting in storage, then the fallback.
---@param short number Rows the backpack can't cover.
---@param inStorage number Of those, rows storage makes up.
---@param fallback string
---@return string
local function ShortageNote(short, inStorage, fallback)
    if ( short > inStorage ) then
        return marauth.language:Get("crafting.recipes.missing", short - inStorage)
    end

    if ( inStorage > 0 ) then
        return marauth.language:Get("crafting.recipes.in_storage", inStorage)
    end

    return fallback
end

--- Updates one stock row: readout, fill, storage note and tooltip. Returns whether it is short and whether storage covers it.
---@param row Panel
---@param have number
---@param need number
---@param tooltip string
---@return boolean bShort
---@return boolean bInStorage
local function UpdateStockRow(row, have, need, tooltip)
    local stored = UI.StoredItems(row.class)
    local pieces, color = StockReadout(have, need, stored)
    local bShort = have < need

    row:SetReadout(pieces)
    row:SetFill(need > 0 and have / need or 1, color, need > 0 and (have + stored) / need or 1)
    row:SetInfo(UI.ItemName(row.class), UI.StoredNote(row.class))
    kit.Tip(row, UI.ItemName(row.class), tooltip .. "\n\n" .. UI.DescribeStock(row.class, have))

    return bShort, bShort and have + stored >= need
end

--- Updates every requirement row and the section notes above them.
---@realm client
---@param recipe table
---@param quote table
---@param character table
function PAGE:UpdateRequirements(recipe, quote, character)
    local bound = self.bound
    local quantity = self.workspace.quantity
    local escrow = marauth.crafting.escrowTools or {}
    local short = { ingredients = 0, tools = 0 }
    local inStorage = { ingredients = 0, tools = 0 }

    for _, row in ipairs(bound.rows.ingredients) do
        local need = quote.ingredients[row.class] or 0
        local mastery = (recipe.ingredients[row.class] or 0) * quantity
        local tooltip = marauth.language:Get("crafting.recipes.used_up")

        if ( mastery != need ) then
            tooltip = tooltip .. " " .. marauth.language:Get("crafting.recipes.mastery", mastery)
        end

        local bShort, bStored = UpdateStockRow(row, UI.AvailableItems(character, row.class), need, tooltip)
        short.ingredients = short.ingredients + (bShort and 1 or 0)
        inStorage.ingredients = inStorage.ingredients + (bStored and 1 or 0)
    end

    for _, row in ipairs(bound.rows.tools) do
        local carrying = UI.AvailableItems(character, row.class) + (escrow[row.class] or 0)
        local bShort, bStored = UpdateStockRow(row, carrying, quote.tools[row.class] or 0, marauth.language:Get("crafting.recipes.tools.body"))

        short.tools = short.tools + (bShort and 1 or 0)
        inStorage.tools = inStorage.tools + (bStored and 1 or 0)
    end

    local outputs = bound.rows.outputs
    local outputClass = next(recipe.outputs)

    if ( #outputs == 1 and table.Count(recipe.outputs) == 1 and outputs[1].class != outputClass ) then
        outputs[1].class = outputClass
        outputs[1]:SetItem(outputClass)
    end

    for _, row in ipairs(outputs) do
        local definition = marauth.item:Get(row.class)
        local carrying = UI.AvailableItems(character, row.class)
        local owned = carrying + UI.StoredItems(row.class)
        local tooltip = definition and definition.description or ""

        row:SetInfo(UI.ItemName(row.class), owned > 0 and marauth.language:Get("crafting.recipes.have", owned) or nil)
        row:SetReadout({ { marauth.language:Get("crafting.common.times", quote.outputs[row.class] or 0), MARAUTH_COLOR_WHITE } })
        kit.Tip(row, UI.ItemName(row.class), owned > 0 and tooltip .. "\n\n" .. UI.DescribeStock(row.class, carrying) or tooltip)
    end

    for _, row in ipairs(bound.rows.returns) do
        row:SetReadout({ { marauth.language:Get("crafting.common.times", quote.returns[row.class] or 0), MARAUTH_COLOR_WHITE_60 } })
        kit.Tip(row, UI.ItemName(row.class), marauth.language:Get("crafting.recipes.handed_back"))
    end

    if ( IsValid(bound.sections.ingredients) ) then
        bound.sections.ingredients:SetTrailing(ShortageNote(short.ingredients, inStorage.ingredients, marauth.language:Get("crafting.recipes.all_carried")))
    end

    if ( IsValid(bound.sections.tools) ) then
        bound.sections.tools:SetTrailing(ShortageNote(short.tools, inStorage.tools, marauth.language:Get("crafting.recipes.kept")))
    end

    bound.sections.receive:SetTrailing(quantity > 1 and marauth.language:GetPlural("crafting.recipes.for", quantity) or nil)
end

--- Updates the skill, workbench, blueprint and legality lines.
---@realm client
---@param recipe table
---@param quote table
---@param character table
function PAGE:UpdateFacts(recipe, quote, character)
    local workspace = self.workspace
    local facts = self.bound.facts

    if ( quote.skill ) then
        local bMet = quote.level >= quote.requiredLevel
        local value = marauth.language:Get("crafting.recipes.skill_tier", UI.SkillRank(quote.skill, quote.requiredLevel), marauth.progression:GetTierName(quote.level))

        facts.skill:SetInfo(marauth.language:Get("crafting.recipes.skill"), value, bMet and MARAUTH_COLOR_WHITE_80 or MARAUTH_COLOR_ERROR)
    else
        facts.skill:SetInfo(marauth.language:Get("crafting.recipes.skill"), marauth.language:Get("crafting.recipes.anyone"))
    end

    local stations = table.concat(UI.StationNames(recipe), ", ")
    local stationColor

    if ( workspace.bStationContext ) then
        local bHere = recipe.workbenches[workspace.snapshot.stationID] != nil

        stations = stations .. (bHere and marauth.language:Get("crafting.recipes.this_bench") or marauth.language:Get("crafting.recipes.not_this_bench"))
        stationColor = bHere and MARAUTH_COLOR_WHITE_80 or MARAUTH_COLOR_WARNING
    end

    facts.stations:SetInfo(marauth.language:Get("crafting.recipes.workbench"), stations, stationColor)

    if ( IsValid(facts.blueprint) ) then
        local blueprint = marauth.crafting.blueprints[recipe.blueprint]
        local bKnown = marauth.crafting:KnowsBlueprint(character, recipe.blueprint)
        local name = marauth.language:Translate(blueprint and blueprint.name or recipe.blueprint)

        facts.blueprint:SetInfo(marauth.language:Get("crafting.recipes.blueprint"), name .. (bKnown and marauth.language:Get("crafting.recipes.learned") or marauth.language:Get("crafting.recipes.not_learned")), bKnown and MARAUTH_COLOR_WHITE_80 or MARAUTH_COLOR_INFO)
    end

    local bIllegal = UI.RecipeIsIllegal(recipe)
    facts.illegal:SetInfo(marauth.language:Get("crafting.recipes.legality"), bIllegal and marauth.language:Get("crafting.recipes.contraband") or marauth.language:Get("crafting.recipes.legal"), bIllegal and MARAUTH_COLOR_ERROR or nil)
end

vgui.Register("marauth.crafting.recipes", PAGE, "EditablePanel")
