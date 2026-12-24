marauth.addon:Require("vgui/components")

local CRAFTING = marauth.crafting
local UI = marauth.crafting.ui
local kit = marauth.kit

--- Cooking level from which a meal may take an extra ingredient.
local MEAL_EXTRA_LEVEL = 90

--- Longest meal name the server accepts.
local MEAL_NAME_LENGTH = 64

--- What each service lists when the backpack holds nothing it applies to.
local EMPTY_TEXT = {
    blueprint = "crafting.bench.empty.blueprint",
    repair = "crafting.bench.empty.repair",
    prepare = "crafting.bench.empty.prepare",
    meal = "crafting.bench.empty.meal",
    reverse = "crafting.bench.empty.reverse",
}

---@class marauth.crafting.bench : EditablePanel
--- The Bench page: the services of the bench the player stands at beside the open service, which lists what in the backpack it applies to with one action per item. Composing a meal walks through food, an optional drink and an optional extra in the same detail before asking for a name.
local PAGE = {}

--- Binds the page to its tab and builds it.
---@realm client
---@param workspace Panel The `marauth.tab.crafting` panel.
function PAGE:Setup(workspace)
    self.workspace = workspace
    self.meal = {}

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetEmptyText(marauth.language:Get("crafting.bench.pick_service"), marauth.language:Get("crafting.bench.pick_service.body"))

    self.split.OnDetailClosed = function()
        self:OnDetailClosed()
    end

    self:Refresh()
end

--- The services this bench offers, in display order. Learning a blueprint works anywhere; the others need their kind of bench.
---@realm client
---@return table services Array of `{ id, name, description, glyph }`.
function PAGE:GetServices()
    local workspace = self.workspace
    local bStation = workspace:HasStationContext()
    local workbench = bStation and CRAFTING:GetWorkbench(workspace.snapshot.stationID)
    local services = {
        { id = "blueprint", name = marauth.language:Get("crafting.service.blueprint.name"), description = marauth.language:Get("crafting.service.blueprint.description"), glyph = "book-open" },
    }

    if ( workbench and workbench.bResearch ) then
        services[#services + 1] = { id = "reverse", name = marauth.language:Get("crafting.service.reverse.name"), description = marauth.language:Get("crafting.service.reverse.description"), glyph = "split" }
    end

    if ( workbench and workbench.bRepair ) then
        services[#services + 1] = { id = "repair", name = marauth.language:Get("crafting.service.repair.name"), description = marauth.language:Get("crafting.service.repair.description"), glyph = "wrench" }
    elseif ( bStation and workspace.snapshot.stationID == "food_preparation" ) then
        services[#services + 1] = { id = "prepare", name = marauth.language:Get("crafting.service.prepare.name"), description = marauth.language:Get("crafting.service.prepare.description"), glyph = "utensils" }
        services[#services + 1] = { id = "meal", name = marauth.language:Get("crafting.service.meal.name"), description = marauth.language:Get("crafting.service.meal.description"), glyph = "flame" }
    end

    return services
end

--- Rebuilds the list when the bench's services change and refreshes the open service in place.
---@realm client
function PAGE:Refresh()
    local services = self:GetServices()
    local ids = { tostring(self.workspace.bStationContext) }

    self.services = {}

    for _, service in ipairs(services) do
        ids[#ids + 1] = service.id
        self.services[service.id] = service
    end

    local signature = table.concat(ids, ",")

    if ( signature != self.signature ) then
        self.signature = signature
        self:BuildList(services)
    end

    if ( self.selectedID and !self.services[self.selectedID] ) then
        self.selectedID = nil
        self.meal = {}
        self.split:CloseDetail()
        self:MarkSelected()
        return
    end

    if ( self.split:IsDetailOpen() ) then
        self.split:RefreshDetail()
    end
end

--- Builds the service list.
---@realm client
---@param services table
function PAGE:BuildList(services)
    local workspace = self.workspace
    local list = self.split:GetList()

    list:Reset(self.bListed == true)
    self.bListed = true
    self.rows = {}

    list:Section(marauth.language:Get("crafting.bench.services"), { index = false, trailing = workspace.bStationContext and (marauth.language:Translate(workspace.snapshot.title) or marauth.language:Get("crafting.bench.workbench")) or marauth.language:Get("crafting.bench.away") })

    for _, service in ipairs(services) do
        local row = list:Row(marauth.language:Translate(service.name), marauth.language:Translate(service.description), {
            icon = marauth.glyph:Get(service.glyph),
            onClick = function()
                self:OpenService(service.id)
            end,
        })

        row:SetClickSound(MARAUTH_SOUNDS_UI_ENTER)
        self.rows[service.id] = row
    end

    if ( !workspace.bStationContext ) then
        list:Body(marauth.language:Get("crafting.bench.services.body"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
    end

    self:MarkSelected()
end

--- Marks the open service's row.
---@realm client
function PAGE:MarkSelected()
    for id, row in pairs(self.rows or {}) do
        row:SetSelected(self.split:IsDetailOpen() and id == self.selectedID)
    end
end

--- Opens a service's detail. A meal always starts from the choice of food.
---@realm client
---@param id string
function PAGE:OpenService(id)
    if ( !self.services[id] ) then return end
    if ( self.selectedID == id and self.split:IsDetailOpen() ) then return end

    self.selectedID = id
    self.meal = {}

    self.split:ShowDetail(function(detail)
        self:BuildDetail(detail)
    end)

    self:MarkSelected()
end

--- Clears the selection after the narrow pane's back link closed the detail.
---@realm client
function PAGE:OnDetailClosed()
    self.selectedID = nil
    self.meal = {}
    self:MarkSelected()
end

--- The backpack's rows in a stable order, as `{ rowID, entry, definition }`.
---@realm client
---@return table rows
function PAGE:GetBackpack()
    local character = self.workspace:GetCharacter()
    local inventory = character and character:GetInventory()
    local rows = {}

    for rowID, entry in SortedPairs(inventory and inventory.items or {}) do
        local definition = marauth.item:Get(entry.class)

        if ( definition ) then
            rows[#rows + 1] = { rowID = rowID, entry = entry, definition = definition }
        end
    end

    return rows
end

--- The backpack items a service can act on, each `{ rowID, class, primary, secondary?, action, accent?, callback }`.
---@realm client
---@param service string
---@return table options
function PAGE:GetOptions(service)
    local workspace = self.workspace
    local character = workspace:GetCharacter()
    local options = {}

    for _, row in ipairs(self:GetBackpack()) do
        local rowID, entry, definition = row.rowID, row.entry, row.definition
        local option

        if ( service == "blueprint" and definition.blueprintID != nil ) then
            option = { action = marauth.language:Get("crafting.bench.action.learn"), secondary = marauth.language:Get("crafting.bench.learn.secondary"), callback = function()
                workspace.lastAction = "blueprint"

                net.Start("marauth.crafting.learnBlueprint")
                    net.WriteUInt(rowID, 32)
                net.SendToServer()
            end }
        elseif ( service == "prepare" and entry.class == "food_breadroll" ) then
            option = { action = marauth.language:Get("crafting.bench.action.prepare"), callback = function()
                workspace.lastAction = "service"

                net.Start("marauth.ecosystem.prepare")
                    net.WriteBool(workspace.snapshot.station != nil)
                    if ( workspace.snapshot.station != nil ) then
                        net.WriteEntity(workspace.snapshot.station)
                    end
                    net.WriteString("bread_slicing")
                    net.WriteUInt(rowID, 32)
                net.SendToServer()
            end }
        elseif ( service == "meal" and definition.bMealFood == true ) then
            option = { action = marauth.language:Get("crafting.bench.action.choose"), callback = function()
                self.meal = { food = rowID }
                self.split:RefreshDetail()
            end }
        elseif ( service == "reverse" ) then
            option = self:GetReverseOption(character, rowID, entry, definition)
        elseif ( service == "repair" ) then
            option = self:GetRepairOption(rowID, definition)
        end

        if ( option ) then
            option.rowID = rowID
            option.class = entry.class
            option.primary = option.primary or marauth.language:Translate(definition.name)
            options[#options + 1] = option
        end
    end

    table.sort(options, function(first, second)
        return first.primary == second.primary and first.rowID < second.rowID or first.primary < second.primary
    end)

    return options
end

--- The reverse engineering option for a backpack row, or nil when it has no design to work out.
---@realm client
---@param character table
---@param rowID number
---@param entry table
---@param definition table
---@return table|nil option
function PAGE:GetReverseOption(character, rowID, entry, definition)
    local id, blueprint = CRAFTING:GetBlueprintForItem(entry.class)
    if ( !id or (entry.data or {}).bIssued == true or (CRAFTING.issuedRows or {})[tonumber(rowID)] ) then return nil end

    local bAllowed, level, skillID = CRAFTING:CanResearch(character, id)
    local skill = skillID and marauth.progression.skill:Get(skillID)
    local name = blueprint and blueprint.name or marauth.language:Get("crafting.bench.blueprint")

    if ( !bAllowed ) then
        return { action = marauth.language:Get("crafting.bench.action.take_apart"), accent = UI.DIM, secondary = marauth.language:Get("crafting.bench.needs", skill and skill.name or marauth.language:Get("crafting.bench.skill"), level), callback = function()
            self.workspace:ShowFeedback(marauth.language:Get("crafting.bench.working_out", name, skill and skill.name or marauth.language:Get("crafting.bench.skill"), level), MARAUTH_COLOR_WARNING)
        end }
    end

    return { action = marauth.language:Get("crafting.bench.action.take_apart"), accent = MARAUTH_COLOR_ERROR, secondary = marauth.language:Get("crafting.bench.drawsup", name), callback = function()
        self:ConfirmReverseEngineer(rowID, definition, name)
    end }
end

--- The repair option for a backpack row, or nil when it does not wear or is in full condition.
---@realm client
---@param rowID number
---@param definition table
---@return table|nil option
function PAGE:GetRepairOption(rowID, definition)
    if ( !marauth.durability:IsTracked(definition) ) then return nil end

    local value, maximum = marauth.durability:Resolve(rowID, definition)
    if ( !value or !maximum or value >= maximum ) then return nil end

    if ( value <= 0 ) then
        return { action = marauth.language:Get("crafting.bench.action.repair"), accent = UI.DIM, secondary = marauth.language:Get("crafting.bench.broken"), callback = function()
            self.workspace:ShowFeedback(marauth.language:Get("crafting.bench.broken.refused"), MARAUTH_COLOR_WARNING)
        end }
    end

    local costs = CRAFTING.repair:CalculateCost(definition, value, maximum)
    local cost = table.IsEmpty(costs) and marauth.language:Get("crafting.bench.no_materials") or UI.DescribeItems(costs)

    return { action = marauth.language:Get("crafting.bench.action.repair"), secondary = marauth.language:Get("crafting.bench.repair.condition", math.floor(value / maximum * 100), cost), callback = function()
        self:ConfirmRepair(rowID, definition, value, maximum, costs)
    end }
end

--- Builds the open service's detail: its heading, the result line and the items it applies to, or the current step of composing a meal.
---@realm client
---@param detail Panel A `marauth.kit.page`.
function PAGE:BuildDetail(detail)
    local service = self.services[self.selectedID]

    if ( !service ) then
        detail:Empty(marauth.language:Get("crafting.bench.pick_service"), marauth.language:Get("crafting.bench.pick_service.short"))
        return
    end

    detail:Hero(marauth.language:Translate(service.name), marauth.language:Get("crafting.bench.kicker"), marauth.language:Translate(service.description))
    UI.Feedback(detail, self.workspace)

    if ( service.id == "meal" and self.meal.food ) then
        self:BuildMealStep(detail)
        return
    end

    self:BuildOptions(detail, marauth.language:Get("crafting.bench.from_backpack"), self:GetOptions(service.id), EMPTY_TEXT[service.id] or "crafting.bench.nothing_to_choose")
end

--- Docks a section of backpack items, each with its action, or an empty state.
---@realm client
---@param detail Panel
---@param title string
---@param options table
---@param emptyText string
function PAGE:BuildOptions(detail, title, options, emptyText)
    detail:Section(title, { trailing = #options > 0 and tostring(#options) or nil })

    if ( #options == 0 ) then
        detail:Empty(marauth.language:Get("crafting.bench.nothing_here"), emptyText != "" and marauth.language:Get(emptyText) or "")
        return
    end

    for _, option in ipairs(options) do
        local row = detail:Add("marauth.crafting.item")
        row:Dock(TOP)
        row:SetItem(option.class)
        row:SetInfo(option.primary, option.secondary)
        kit.Stamp(detail, row)

        local action = vgui.Create("marauth.kit.inline")
        action:SetAction(option.action, option.accent)
        action:SetCallback(option.callback)
        row:AddTrailing(action)
    end
end

--- Builds the step of composing a meal after the food is chosen: a drink, then an extra for cooks who have reached the level for it.
---@realm client
---@param detail Panel
function PAGE:BuildMealStep(detail)
    local meal = self.meal
    local rows = {}

    for _, row in ipairs(self:GetBackpack()) do
        rows[row.rowID] = row
    end

    local food = rows[meal.food]

    if ( !food ) then
        self.meal = {}
        self:BuildOptions(detail, marauth.language:Get("crafting.bench.from_backpack"), self:GetOptions("meal"), EMPTY_TEXT.meal)
        return
    end

    detail:Detail(marauth.language:Get("crafting.bench.food"), marauth.language:Translate(food.definition.name))

    if ( meal.drink and rows[meal.drink] ) then
        detail:Detail(marauth.language:Get("crafting.bench.drink"), marauth.language:Translate(rows[meal.drink].definition.name))
    end

    detail:Back(marauth.language:Get("crafting.bench.start_over"), function()
        self.meal = {}
        self.split:RefreshDetail()
    end)

    if ( !meal.bDrinkChosen ) then
        local options = { { rowID = 0, class = food.entry.class, primary = marauth.language:Get("crafting.bench.food_only"), secondary = marauth.language:Get("crafting.bench.food_only.secondary"), action = marauth.language:Get("crafting.bench.action.choose"), callback = function()
            self:ChooseDrink(nil)
        end } }

        for rowID, row in SortedPairs(rows) do
            if ( rowID != meal.food and row.definition.bMealDrink ) then
                options[#options + 1] = { rowID = rowID, class = row.entry.class, primary = marauth.language:Translate(row.definition.name), action = marauth.language:Get("crafting.bench.action.add"), callback = function()
                    self:ChooseDrink(rowID)
                end }
            end
        end

        self:BuildOptions(detail, marauth.language:Get("crafting.bench.add_drink"), options, "")
        return
    end

    local options = { { rowID = 0, class = food.entry.class, primary = marauth.language:Get("crafting.bench.no_extra"), action = marauth.language:Get("crafting.bench.action.choose"), callback = function()
        self:NameMeal(nil)
    end } }

    for rowID, row in SortedPairs(rows) do
        if ( rowID != meal.food and rowID != meal.drink and row.definition.bMealExtra ) then
            options[#options + 1] = { rowID = rowID, class = row.entry.class, primary = marauth.language:Translate(row.definition.name), action = marauth.language:Get("crafting.bench.action.add"), callback = function()
                self:NameMeal(rowID)
            end }
        end
    end

    self:BuildOptions(detail, marauth.language:Get("crafting.bench.add_extra"), options, "")
end

--- Records the drink, then moves on to the extra for cooks who may add one, or straight to naming the meal.
---@realm client
---@param drinkRowID number|nil
function PAGE:ChooseDrink(drinkRowID)
    local character = self.workspace:GetCharacter()

    self.meal.drink = drinkRowID
    self.meal.bDrinkChosen = true

    if ( !character or character:GetSkillLevel("cooking") < MEAL_EXTRA_LEVEL ) then
        self:NameMeal(nil)
        return
    end

    self.split:RefreshDetail()
end

--- Asks for the meal's name in a dialog and sends the composed meal.
---@realm client
---@param extraRowID number|nil
function PAGE:NameMeal(extraRowID)
    local workspace = self.workspace
    local meal = table.Copy(self.meal)
    local modal = kit.Modal(marauth.language:Get("crafting.service.meal.name"), math.min(ScreenScale(170), ScrW() * 0.9), ScreenScale(72))
    local field = kit.Field(modal, marauth.language:Get("crafting.bench.meal.name"), "Prepared meal", marauth.language:Get("crafting.bench.meal.hint", MEAL_NAME_LENGTH))

    field:SetText("Prepared meal")

    local row = modal:Add("EditablePanel")
    row:Dock(BOTTOM)
    row:SetTall(ScreenScale(11))

    local cancel = kit.Action(row, marauth.language:Get("crafting.common.cancel"), function()
        modal:Close()
    end)

    cancel:Dock(LEFT)
    cancel:DockMargin(0, 0, ScreenScale(3), 0)

    local function Compose()
        local title = string.sub(string.Trim(field:GetText()), 1, MEAL_NAME_LENGTH)

        modal:Close()

        if ( !IsValid(workspace) or !workspace.snapshot ) then return end

        workspace.lastAction = "service"

        net.Start("marauth.ecosystem.meal")
            net.WriteBool(workspace.snapshot.station != nil)
            if ( workspace.snapshot.station != nil ) then
                net.WriteEntity(workspace.snapshot.station)
            end
            net.WriteUInt(meal.food, 32)
            net.WriteBool(meal.drink != nil)
            if ( meal.drink != nil ) then
                net.WriteUInt(meal.drink, 32)
            end
            net.WriteString(title != "" and title or "Prepared meal")
            net.WriteBool(extraRowID != nil)
            if ( extraRowID != nil ) then
                net.WriteUInt(extraRowID, 32)
            end
        net.SendToServer()

        if ( IsValid(self) ) then
            self.meal = {}
            self.split:RefreshDetail()
        end
    end

    local confirm = kit.Action(row, marauth.language:Get("crafting.bench.action.compose"), Compose, { bPrimary = true })
    confirm:Dock(FILL)

    field.OnEnter = Compose

    row.PerformLayout = function(_, width)
        cancel:SetWide(math.floor(width * 0.35))
    end

    field:RequestFocus()
end

--- Warns that reverse engineering destroys the item before asking the server to start it.
---@realm client
---@param rowID number
---@param definition table
---@param blueprintName string
function PAGE:ConfirmReverseEngineer(rowID, definition, blueprintName)
    local workspace = self.workspace
    local seconds = UI.FormatDuration(MARAUTH_CONFIG_REVERSE_ENGINEER_DURATION or 30)
    local body = marauth.language:Get("crafting.bench.reverse.body", definition.name, blueprintName, seconds)

    kit.Confirm(marauth.language:Get("crafting.service.reverse.name"), body, marauth.language:Get("crafting.bench.action.take_it_apart"), MARAUTH_COLOR_ERROR, function()
        if ( !IsValid(workspace) or !workspace.snapshot ) then return end

        workspace.lastAction = "reverse"

        net.Start("marauth.crafting.reverseEngineer")
            net.WriteBool(workspace.snapshot.station != nil)
            if ( workspace.snapshot.station != nil ) then
                net.WriteEntity(workspace.snapshot.station)
            end
            net.WriteUInt(rowID, 32)
        net.SendToServer()
    end)
end

--- Shows the repair price before requesting the validated server repair.
---@realm client
---@param rowID number
---@param definition table
---@param value number
---@param maximum number
---@param costs table
function PAGE:ConfirmRepair(rowID, definition, value, maximum, costs)
    local workspace = self.workspace
    local cost = table.IsEmpty(costs) and marauth.language:Get("crafting.bench.repair.nomaterials") or marauth.language:Get("crafting.bench.repair.costs", UI.DescribeItems(costs, 6))
    local body = marauth.language:Get("crafting.bench.repair.body", definition.name, string.format("%.0f", value), string.format("%.0f", maximum), cost)

    kit.Confirm(marauth.language:Get("crafting.service.repair.name"), body, marauth.language:Get("crafting.bench.action.repair"), MARAUTH_COLOR_WHITE, function()
        if ( !IsValid(workspace) or !workspace.snapshot ) then return end

        workspace.lastAction = "service"

        net.Start("marauth.ecosystem.repair")
            net.WriteBool(workspace.snapshot.station != nil)
            if ( workspace.snapshot.station != nil ) then
                net.WriteEntity(workspace.snapshot.station)
            end
            net.WriteUInt(rowID, 32)
        net.SendToServer()
    end)
end

function PAGE:PerformLayout(width, height)
    if ( self.split:IsDetailOpen() or kit.IsCompact(width) or !self.services ) then return end

    local first = self:GetServices()[1]
    if ( first ) then
        self:OpenService(first.id)
    end
end

vgui.Register("marauth.crafting.bench", PAGE, "EditablePanel")
