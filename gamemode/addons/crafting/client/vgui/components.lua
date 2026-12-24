---@class marauth.crafting.ui
--- Shared pieces of the crafting tab, built on the menu kit: the wording every page uses for stock, storage, skills and server results, and the widgets the pages are made of. Widgets keep the kit's look: boxless, hairlines that fade at both ends, letterspaced captions and damped motion. Items always show as live `marauth.model` previews.
---@field QUEUE_LIMIT number Jobs a character may hold at once, mirroring the server's queue cap.
---@field STALE_AFTER number Seconds without a server update before queue timings read as stale.
---@field FEEDBACK_HOLD number Seconds a result message stays fully visible before it fades over one more second.
marauth.crafting.ui = marauth.crafting.ui or {}

local kit = marauth.kit
local UI = marauth.crafting.ui

UI.QUEUE_LIMIT = 10
UI.STALE_AFTER = 6
UI.FEEDBACK_HOLD = 5

--- Tint for rows that cannot be acted on yet. A kit row replaces its accent's alpha when it paints, so dimming has to come from the colour itself.
UI.DIM = Color(150, 150, 150)

--- Why a paused job is waiting, keyed by the server's pause reason.
UI.PAUSE_REASONS = {
    AWAY = "@crafting.pause.away",
    OWNER_ABSENT = "@crafting.pause.owner_absent",
    STATION_MISSING = "@crafting.pause.station_missing",
    INTERACTION_BLOCKED = "@crafting.pause.interaction_blocked",
    INVALID_PLAYER = "@crafting.pause.invalid_player",
    NO_CHARACTER = "@crafting.pause.no_character",
    LOADING = "@crafting.pause.loading",
    INVALID_STATION = "@crafting.pause.invalid_station",
    UNKNOWN_STATION = "@crafting.pause.unknown_station",
    ACCESS_DENIED = "@crafting.pause.access_denied",
    SAVE_FAILED = "@crafting.pause.save_failed",
    QUEUED = "@crafting.pause.queued",
}

--- Player-facing explanations for server result codes. Codes missing here fall back to the code itself in sentence case.
UI.RESULT_MESSAGES = {
    ACCESS_DENIED = "@crafting.result.access_denied",
    ALREADY_CANCELLED = "@crafting.result.already_cancelled",
    ALREADY_COMPLETE = "@crafting.result.already_complete",
    ALREADY_KNOWN = "@crafting.result.already_known",
    BAD_AMOUNT = marauth.language:Pack("crafting.result.bad_amount", UI.QUEUE_LIMIT),
    BATCH_TOO_LARGE = "@crafting.result.batch_too_large",
    BLUEPRINT_REQUIRED = "@crafting.result.blueprint_required",
    BUSY = "@crafting.result.busy",
    CHARACTER_CHANGED = "@crafting.result.character_changed",
    DATABASE_FAILED = "@crafting.result.database_failed",
    DUPLICATE_REQUEST = "@crafting.result.duplicate_request",
    INTERACTION_BLOCKED = "@crafting.result.interaction_blocked",
    INVALID_RECIPE = "@crafting.result.invalid_recipe",
    INVALID_REQUEST = "@crafting.result.invalid_request",
    INVALID_STATION = "@crafting.result.invalid_station",
    LOADING = "@crafting.result.loading",
    MISSING_MATERIALS = "@crafting.result.missing_materials",
    MISSING_TOOLS = "@crafting.result.missing_tools",
    NO_CHARACTER = "@crafting.result.no_character",
    NO_SPACE = "@crafting.result.no_space",
    NO_SUCH_ITEM = "@crafting.result.no_such_item",
    NOTHING_READY = "@crafting.result.nothing_ready",
    QUEUE_FULL = "@crafting.result.queue_full",
    RECIPE_REMOVED = "@crafting.result.recipe_removed",
    SAVE_FAILED = "@crafting.result.save_failed",
    SKILL_REQUIRED = "@crafting.result.skill_required",
    STALE_QUOTE = "@crafting.result.stale_quote",
    STATION_MISSING = "@crafting.result.station_missing",
    STUDY_CANCELLED = "@crafting.result.study_cancelled",
    TOO_FAR = "@crafting.result.too_far",
    TOOL_WORN = "@crafting.result.tool_worn",
    UNKNOWN_BLUEPRINT = "@crafting.result.unknown_blueprint",
    UNKNOWN_JOB = "@crafting.result.unknown_job",
    WRONG_STATION = "@crafting.result.wrong_station",
}

--- What a successful reply means, keyed by the last action the tab sent.
UI.SUCCESS_MESSAGES = {
    submit = "@crafting.success.submit",
    claim = "@crafting.success.claim",
    cancel = "@crafting.success.cancel",
    blueprint = "@crafting.success.blueprint",
    service = "@crafting.success.service",
}

--- Formats whole seconds as the short clock text the tab uses everywhere ("45s", "2m 05s", "1h 02m").
---@realm client
---@param seconds number
---@return string
function UI.FormatDuration(seconds)
    seconds = math.max(0, math.ceil(tonumber(seconds) or 0))

    if ( seconds < 60 ) then
        return seconds .. "s"
    end

    if ( seconds < 3600 ) then
        return string.format("%dm %02ds", math.floor(seconds / 60), seconds % 60)
    end

    return string.format("%dh %02dm", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

--- Resolves an item's display name.
---@realm client
---@param class string
---@return string
function UI.ItemName(class)
    local definition = marauth.item:Get(class)

    return marauth.language:Translate(definition and definition.name or tostring(class))
end

--- Joins words into an English list ("a", "a and b", "a, b and c").
---@realm client
---@param words table
---@return string
function UI.JoinList(words)
    if ( #words <= 1 ) then
        return words[1] or ""
    end

    return marauth.language:Get("crafting.components.and_list", table.concat(words, ", ", 1, #words - 1), words[#words])
end

--- Turns an unmapped result code such as `NO_SPACE` into "No space.".
---@realm client
---@param code any
---@return string
function UI.SentenceCase(code)
    local text = string.lower(string.Replace(tostring(code or marauth.language:Get("crafting.result.unknown")), "_", " "))

    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2) .. "."
end

--- Explains a server result code to the player.
---@realm client
---@param code any
---@return string
function UI.DescribeResult(code)
    return marauth.language:Translate(UI.RESULT_MESSAGES[code]) or UI.SentenceCase(code)
end

--- The item a recipe's preview and icons show: the recipe's own item when it makes one, otherwise its first output.
---@realm client
---@param recipe table
---@return string class
function UI.OutputClass(recipe)
    if ( recipe.outputs and recipe.outputs[recipe.id] ) then
        return recipe.id
    end

    return next(recipe.outputs or {}) or recipe.id
end

--- True when a recipe produces at least one confiscatable item.
---@realm client
---@param recipe table
---@return boolean
function UI.RecipeIsIllegal(recipe)
    for class in pairs(recipe.outputs or {}) do
        local definition = marauth.item:Get(class)

        if ( definition and definition.canConfiscate == true ) then
            return true
        end
    end

    return false
end

--- Counts usable backpack rows of a class without counting issued or permanently broken equipment.
---@realm client
---@param character table|nil
---@param class string
---@return number
function UI.AvailableItems(character, class)
    if ( !character ) then return 0 end

    local issued = marauth.crafting.issuedRows or {}
    local count = 0

    for rowID, entry in pairs(character.inventory and character.inventory.items or {}) do
        local id = tonumber(rowID)

        if ( entry.class == class and !issued[id] and (entry.data or {}).bIssued != true and !marauth.durability:IsBroken(id) ) then
            count = count + 1
        end
    end

    return count
end

--- Counts what the character's own storage holds of an item, as last reported by the server.
---@realm client
---@param class string
---@return number
function UI.StoredItems(class)
    return marauth.crafting.storedCounts[class] or 0
end

--- Short note for a stored item: the container's name when there is only one, otherwise "storage".
---@realm client
---@param class string
---@return string text Empty when nothing is stored.
function UI.StoredNote(class)
    local count = UI.StoredItems(class)
    if ( count == 0 ) then return "" end

    local holders = {}

    for _, source in ipairs(marauth.crafting.storedSources) do
        if ( source.items[class] ) then
            holders[#holders + 1] = source.name
        end
    end

    return marauth.language:Get("crafting.components.in_holder", count, #holders == 1 and holders[1] or marauth.language:Get("crafting.components.storage"))
end

--- Lists how many of an item the character carries and what each of their containers holds, one line each.
---@realm client
---@param class string
---@param carrying number
---@return string
function UI.DescribeStock(class, carrying)
    local lines = { marauth.language:Get("crafting.components.carrying", carrying) }

    for _, source in ipairs(marauth.crafting.storedSources) do
        if ( source.items[class] ) then
            lines[#lines + 1] = marauth.language:Get("crafting.components.in_your", source.items[class], source.name)
        end
    end

    return table.concat(lines, "\n")
end

--- The part of a shortage the character's storage can supply.
---@realm client
---@param missing table Map of item class to shortfall.
---@return table items Map of item class to the count storage can supply.
function UI.StoredShare(missing)
    local items = {}

    for class, count in pairs(missing) do
        local share = math.min(count, UI.StoredItems(class))

        if ( share > 0 ) then
            items[class] = share
        end
    end

    return items
end

--- True when the character's storage can supply a whole shortage.
---@realm client
---@param missing table Map of item class to shortfall.
---@return boolean
function UI.StorageCovers(missing)
    for class, count in pairs(missing) do
        if ( UI.StoredItems(class) < count ) then
            return false
        end
    end

    return !table.IsEmpty(missing)
end

--- Describes an item-count map as readable text, naming the first few entries and summarising the rest.
---@realm client
---@param items table Map of item class to count.
---@param limit? number Most entries to name before summarising.
---@return string
function UI.DescribeItems(items, limit)
    limit = limit or 3

    local classes = table.GetKeys(items)
    table.sort(classes, function(first, second)
        return UI.ItemName(first) < UI.ItemName(second)
    end)

    local words = {}

    for index, class in ipairs(classes) do
        if ( index > limit ) then
            words[#words + 1] = marauth.language:Get("crafting.components.more", #classes - limit)
            break
        end

        words[#words + 1] = items[class] .. " " .. UI.ItemName(class)
    end

    return UI.JoinList(words)
end

--- Names the containers holding any of the given items ("your Stash", "your Personal Storage and Stash").
---@realm client
---@param items table Map of item class to count.
---@return string
function UI.StorageNames(items)
    local names = {}

    for _, source in ipairs(marauth.crafting.storedSources) do
        for class in pairs(items) do
            if ( source.items[class] ) then
                names[#names + 1] = source.name
                break
            end
        end
    end

    return marauth.language:Get("crafting.components.your", UI.JoinList(names))
end

--- Sentence saying how much of a shortage is sitting in storage, or an empty string when none of it is.
---@realm client
---@param missing table Map of item class to shortfall.
---@return string
function UI.DescribeStoredShare(missing)
    local share = UI.StoredShare(missing)
    if ( table.IsEmpty(share) ) then return "" end

    return marauth.language:Get("crafting.components.have_share", UI.DescribeItems(share), UI.StorageNames(share))
end

--- Uses the registered proficiency tier and practitioner title for a numeric skill requirement.
---@realm client
---@param skillID string|nil
---@param level number
---@return string
function UI.SkillRank(skillID, level)
    local skill = marauth.progression.skill:Get(skillID)

    return marauth.language:Get("crafting.components.tier", marauth.progression:GetTierName(level), skill and skill.title or skillID or marauth.language:Get("crafting.components.crafter"))
end

--- Names every workbench a recipe can be crafted at, sorted for stable display.
---@realm client
---@param recipe table
---@return table names
function UI.StationNames(recipe)
    local names = {}

    for id in SortedPairs(recipe.workbenches or {}) do
        local definition = marauth.crafting:GetWorkbench(id)
        names[#names + 1] = marauth.language:Translate(definition and definition.name or id)
    end

    return names
end

--- Alpha a panel actually renders at once every ancestor's fade is applied. Model previews draw in 3D and ignore their parents' alpha, so their hosts copy this onto them each frame.
---@realm client
---@param panel Panel
---@return number alpha
function UI.GetEffectiveAlpha(panel)
    local alpha = 255

    while ( IsValid(panel) ) do
        alpha = alpha * panel:GetAlpha() / 255
        panel = panel:GetParent()
    end

    return alpha
end

--- Copies the host's rendered alpha onto a hosted model preview.
---@realm client
---@param host Panel
---@param model Panel|nil
function UI.SyncModelAlpha(host, model)
    if ( !IsValid(model) ) then return end

    model:SetAlpha(UI.GetEffectiveAlpha(host))
end

--- Converts a declared proxy colour (Color, `{r, g, b}` table or 0-1 Vector) into a drawable Color.
---@realm client
---@param value any
---@return Color|nil
function UI.ToColor(value)
    if ( IsColor(value) ) then return value end

    if ( isvector(value) ) then
        return Color(value.x * 255, value.y * 255, value.z * 255)
    end

    if ( istable(value) and isnumber(value.r) and isnumber(value.g) and isnumber(value.b) ) then
        return Color(value.r, value.g, value.b)
    end

    return nil
end

--- Up to two swatch colours for a recipe's output, read from its item's `proxyColors`; empty for outputs that declare none.
---@realm client
---@param recipe table
---@return table colors
function UI.GetVariantColors(recipe)
    local colors = {}
    local definition = marauth.item:Get(UI.OutputClass(recipe))

    for _, value in SortedPairs(definition and definition.proxyColors or {}) do
        local color = UI.ToColor(value)

        if ( color ) then
            colors[#colors + 1] = color
        end

        if ( #colors >= 2 ) then break end
    end

    return colors
end

--- Drops the words a variant shares with its group name, so "Copper Beanie" in group "Beanie" reads "Copper".
---@realm client
---@param name string
---@param groupName? string
---@return string
function UI.ShortVariantName(name, groupName)
    local shared = {}

    for _, word in ipairs(string.Explode(" ", string.lower(groupName or ""))) do
        shared[word] = true
    end

    local kept = {}

    for _, word in ipairs(string.Explode(" ", name)) do
        if ( !shared[string.lower(word)] ) then
            kept[#kept + 1] = word
        end
    end

    return #kept > 0 and table.concat(kept, " ") or name
end

--- Draws a five-pointed star centred on (x, y), as an outline or filled from convex pieces because `surface.DrawPoly` cannot fill a concave shape.
---@realm client
---@param x number
---@param y number
---@param radius number
---@param color Color
---@param bFilled boolean
function UI.DrawStar(x, y, radius, color, bFilled)
    local points = {}

    for index = 0, 9 do
        local angle = math.rad(-90 + index * 36)
        local distance = index % 2 == 0 and radius or radius * 0.45
        points[#points + 1] = { x = x + math.cos(angle) * distance, y = y + math.sin(angle) * distance }
    end

    surface.SetDrawColor(color)

    if ( !bFilled ) then
        for index = 1, #points do
            local following = points[index % #points + 1]
            surface.DrawLine(points[index].x, points[index].y, following.x, following.y)
        end

        return
    end

    draw.NoTexture()
    surface.DrawPoly({ points[2], points[4], points[6], points[8], points[10] })

    for index = 1, 9, 2 do
        surface.DrawPoly({ points[index], points[index % 10 + 1], points[(index - 2) % 10 + 1] })
    end
end

--- Docks a status tag on a kit row's right edge, or retints the one it already has.
---@realm client
---@param row Panel A `marauth.kit.row`.
---@param text string|nil Nil or empty hides the tag.
---@param accent? Color
function UI.SetRowTag(row, text, accent)
    if ( !isstring(text) or text == "" ) then
        if ( IsValid(row.craftingTag) and row.craftingTag:IsVisible() ) then
            row.craftingTag:SetVisible(false)
            row:InvalidateLayout()
        end

        return
    end

    if ( !IsValid(row.craftingTag) ) then
        row.craftingTag = vgui.Create("marauth.kit.tag")
        row.craftingTag:SetTag(text, accent)
        row:AddTrailing(row.craftingTag)
        row.craftingTagText = text
        row.craftingTagAccent = accent
        return
    end

    if ( row.craftingTagText == text and row.craftingTagAccent == accent and row.craftingTag:IsVisible() ) then return end

    row.craftingTagText = text
    row.craftingTagAccent = accent
    row.craftingTag:SetTag(text, accent)
    row.craftingTag:SetVisible(true)
    row:InvalidateLayout()
end

---@class marauth.crafting.item : marauth.kit.row
--- A kit row led by a live item preview sitting in a soft pool of light. It can carry a readout on the right, such as "3 / 4" in its own colours, and a fill drawn along its bottom hairline, which is how stock against a requirement and a job's progress read at a glance.
local ITEM = {}

function ITEM:Init()
    self.readout = nil
    self.readoutWide = 0
    self.controlsWide = 0
    self.fill = nil
    self.fillShown = 0
    self.storedFill = nil
    self.storedShown = 0
    self.fillColor = MARAUTH_COLOR_WHITE_60

    self.slot = self:Add("marauth.inventory.slot")
    self.slot:SetStyle("plain")
    self.slot:SetMouseInputEnabled(false)
end

--- Shows an item in the leading preview. Unchanged items keep their model.
---@realm client
---@param class string|nil
function ITEM:SetItem(class)
    self.class = class
    self.slot:SetItem(isstring(class) and class or "")
end

--- The colour of the light pooled behind the item: the slot's own glow (red for contraband), or nil for the plain wash. Subclasses replace it.
---@realm client
---@param hover number
---@return Color|nil
function ITEM:GetIconGlow(hover)
    return self.slot:GetGlowColor(hover, self.selectedFrac or 0)
end

--- Sets the right-aligned readout as coloured pieces drawn left to right, such as `{ { "3", green }, { " / 4", grey } }`. Nil clears it.
---@realm client
---@param pieces table|nil
function ITEM:SetReadout(pieces)
    local wide = 0

    for _, piece in ipairs(pieces or {}) do
        wide = wide + kit.TextSize(piece[1], "marauth.kit.body")
    end

    self.readout = pieces and #pieces > 0 and pieces or nil
    wide = math.ceil(wide)

    if ( wide == self.readoutWide ) then return end

    self.readoutWide = wide
    self:InvalidateLayout()
end

--- Sets the fill drawn along the bottom hairline. `stored` draws a fainter fill underneath, for what storage would add. Nil clears both.
---@realm client
---@param fraction number|nil In [0, 1].
---@param color? Color
---@param stored? number In [0, 1].
function ITEM:SetFill(fraction, color, stored)
    self.fill = isnumber(fraction) and math.Clamp(fraction, 0, 1) or nil
    self.storedFill = isnumber(stored) and math.Clamp(stored, 0, 1) or nil
    self.fillColor = IsColor(color) and color or MARAUTH_COLOR_WHITE_60
end

function ITEM:PerformLayout(width, height)
    local size = math.floor(height - ScreenScale(2.5))
    local wide = 0

    self.slot:SetSize(size, size)
    self.slot:SetPos(ScreenScale(2), math.floor((height - size) / 2))
    self.inset = ScreenScale(2) + size + ScreenScale(3)

    for _, child in ipairs(self:GetChildren()) do
        if ( child == self.slot or !child:IsVisible() ) then continue end

        local childTall = math.min(child.kitTrailingTall or child:GetTall(), height)
        local top = math.floor((height - childTall) / 2)
        local bottom = height - childTall - top
        local left, oldTop, oldRight, oldBottom = child:GetDockMargin()

        if ( oldTop != top or oldBottom != bottom or oldRight != 1 ) then
            child:DockMargin(left, top, 1, bottom)
        end

        wide = wide + child:GetWide() + left + 1
    end

    self.controlsWide = wide > 0 and wide + ScreenScale(2) or 0
    self.trailingWide = self.controlsWide + (self.readoutWide > 0 and self.readoutWide + ScreenScale(3) or 0)
end

function ITEM:Think()
    kit.ApplyReveal(self)
    UI.SyncModelAlpha(self, self.slot.iconPanel)
end

local RowBase = baseclass.Get("marauth.kit.row")

function ITEM:Paint(width, height)
    RowBase.Paint(self, width, height)

    local x, y = self.slot:GetPos()
    local size = self.slot:GetWide()
    local glow = self:GetIconGlow(self.kitHover or 0)
    local pool = size * 1.15

    if ( IsColor(glow) and glow.a > 0 ) then
        marauth.render.DrawMaterial(0, x + (size - pool) / 2, y + (size - pool) / 2, pool, pool, glow, MARAUTH_MATERIAL_GRADIENT_RADIAL)
        return
    end

    marauth.render().Rect(x + (size - pool) / 2, y + (size - pool) / 2, pool, pool):Material(MARAUTH_MATERIAL_GRADIENT_RADIAL):Color(255, 255, 255, 12 + 14 * (self.kitHover or 0)):Draw()
end

function ITEM:PaintOver(width, height)
    if ( self.fill ) then
        self.fillShown = kit.Damp(self.fillShown, self.fill, MARAUTH_KIT_DAMP_SMOOTH)
        self.storedShown = kit.Damp(self.storedShown, self.storedFill or 0, MARAUTH_KIT_DAMP_SMOOTH)

        local stored = math.floor(width * self.storedShown)
        if ( stored > 0 ) then
            marauth.render.Draw(0, 0, height - 1, stored, 1, ColorAlpha(MARAUTH_COLOR_WARNING, 110))
        end

        local fill = math.floor(width * self.fillShown)
        if ( fill > 0 ) then
            marauth.render.Draw(0, 0, height - 1, fill, 1, ColorAlpha(self.fillColor, 220))
        end
    end

    if ( !self.readout ) then return end

    local slide = (1 - kit.Reveal(self)) * ScreenScale(2)
    local x = width - self.controlsWide - ScreenScale(2) - self.readoutWide

    for _, piece in ipairs(self.readout) do
        draw.SimpleText(piece[1], "marauth.kit.body", x, height / 2 + slide, piece[2] or MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        x = x + kit.TextSize(piece[1], "marauth.kit.body")
    end
end

vgui.Register("marauth.crafting.item", ITEM, "marauth.kit.row")

local ItemBase = baseclass.Get("marauth.crafting.item")

---@class marauth.crafting.recipe : marauth.crafting.item
--- A recipe in the catalog list: the output's preview, glowing green when it can be made with what is carried, its name, a line about its variants and craft time, a readiness tag, and a star in the preview's corner when it is a favourite.
local RECIPE = {}

--- Binds a catalog entry and its readiness. `status` carries `text`, `color`, `detail`, `bReady` and `bNear`.
---@realm client
---@param entry table
---@param status table
function RECIPE:SetEntry(entry, status)
    local recipe = entry.recipe
    local parts = {}

    if ( #entry.variants > 1 ) then
        parts[#parts + 1] = marauth.language:GetPlural(entry.bColorway and "crafting.recipes.colours" or "crafting.recipes.options", #entry.variants)
    end

    parts[#parts + 1] = UI.FormatDuration(recipe.duration)

    local yield = recipe.outputs[UI.OutputClass(recipe)] or 1
    if ( yield > 1 ) then
        parts[#parts + 1] = marauth.language:Get("crafting.components.makes", yield)
    end

    self.entryID = entry.id
    self.recipeID = recipe.id
    self.bFavorite = entry.bFavorite == true
    self.bReady = status.bReady == true

    self:SetItem(UI.OutputClass(recipe))
    self:SetInfo(marauth.language:Translate(entry.name), table.concat(parts, "  /  "), (status.bReady or status.bNear) and MARAUTH_COLOR_WHITE or UI.DIM)
    UI.SetRowTag(self, status.text, status.color)
    kit.Tip(self, marauth.language:Translate(entry.name), status.detail)
end

--- A ready recipe pools green light behind its item; anything else keeps the slot's own glow.
---@realm client
---@param hover number
---@return Color|nil
function RECIPE:GetIconGlow(hover)
    if ( self.bReady ) then
        return ColorAlpha(MARAUTH_COLOR_SUCCESS, math.min(255, 90 + 60 * hover + 40 * (self.selectedFrac or 0)))
    end

    return ItemBase.GetIconGlow(self, hover)
end

function RECIPE:PaintOver(width, height)
    ItemBase.PaintOver(self, width, height)

    if ( !self.bFavorite ) then return end

    local x, y = self.slot:GetPos()
    UI.DrawStar(x + self.slot:GetWide() - ScreenScale(1), y + ScreenScale(1.5), ScreenScale(1.8), MARAUTH_COLOR_WHITE, true)
end

vgui.Register("marauth.crafting.recipe", RECIPE, "marauth.crafting.item")

---@class marauth.crafting.job : marauth.crafting.item
--- One queued, running, paused or finished craft: its output, what it is doing in plain words, a status tag, progress along the hairline and a cancel action while it can still be cancelled.
local JOB = {}

--- Seconds between state-text refreshes; the countdown only changes once a second.
local JOB_TEXT_INTERVAL = 0.2

--- Tag text and colour per job status.
local JOB_TAGS = {
    running = { "@crafting.tag.running", MARAUTH_COLOR_WHITE },
    paused = { "@crafting.tag.paused", MARAUTH_COLOR_WARNING },
    queued = { "@crafting.tag.queued", MARAUTH_COLOR_WHITE_60 },
    complete = { "@crafting.tag.complete", MARAUTH_COLOR_SUCCESS },
    refund = { "@crafting.tag.refund", MARAUTH_COLOR_WARNING },
}

--- Binds the row to a queue entry. `workspace` supplies progress and state text so every view of a job agrees.
---@realm client
---@param job table
---@param workspace Panel
function JOB:SetJob(job, workspace)
    local recipe = marauth.crafting:GetRecipe(job.recipeID)

    self.job = job
    self.workspace = workspace
    self.nextText = 0
    self.title = marauth.language:Translate(job.name or recipe and recipe.name or tostring(job.recipeID))

    self:SetItem(recipe and UI.OutputClass(recipe) or job.recipeID)
    self:SetInfo(self.title, " ")

    local tag = JOB_TAGS[job.status] or JOB_TAGS.queued
    UI.SetRowTag(self, marauth.language:Translate(tag[1]), tag[2])
    self:RefreshState()
end

--- Refreshes the state line and the progress fill, at most every `JOB_TEXT_INTERVAL` seconds.
---@realm client
function JOB:RefreshState()
    if ( !self.job or !IsValid(self.workspace) ) then return end
    if ( (self.nextText or 0) > RealTime() ) then return end

    self.nextText = RealTime() + JOB_TEXT_INTERVAL

    local text, color = self.workspace:GetJobStateText(self.job)
    local fraction = self.workspace:GetJobProgress(self.job)

    self:SetFill(fraction, color)

    if ( text == self.secondary ) then return end

    self.secondary = text
    kit.Tip(self, self.title, text)
end

--- Only finished work pools green light behind its item.
---@realm client
---@param hover number
---@return Color|nil
function JOB:GetIconGlow(hover)
    if ( self.job and self.job.status == "complete" ) then
        return ColorAlpha(MARAUTH_COLOR_SUCCESS, math.min(255, 90 + 60 * hover))
    end

    return ItemBase.GetIconGlow(self, hover)
end

function JOB:Think()
    ItemBase.Think(self)
    self:RefreshState()
end

vgui.Register("marauth.crafting.job", JOB, "marauth.crafting.item")

---@class marauth.crafting.star : marauth.button.base
--- Favourite toggle: a star outline that brightens on hover and fills once the recipe is a favourite.
local STAR = {}

AccessorFunc(STAR, "bActive", "Active", FORCE_BOOL)

function STAR:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetSize(ScreenScale(10), ScreenScale(10))
end

function STAR:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())
    local alpha = self:GetActive() and 255 or Lerp(frac, 110, 255)

    UI.DrawStar(width / 2, height / 2, math.min(width, height) * 0.36, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), self:GetActive())
end

function STAR:PaintOver()
end

vgui.Register("marauth.crafting.star", STAR, "marauth.button.base")

---@class marauth.crafting.stage : Panel
--- A recipe's heading: the output turning slowly on an open stage at the left, lit by a soft pool of light rather than framed, with the category eyebrow, the display title and the description beside it, and the favourite star at the far right.
local STAGE = {}

function STAGE:Init()
    self.titleLines = {}
    self.bodyLines = {}

    self.preview = self:Add("marauth.model")
    self.preview:SetMouseInputEnabled(false)

    self.preview.Think = function(this)
        UI.SyncModelAlpha(self, this)
        self:OrbitPreview(this)
    end

    self.star = self:Add("marauth.crafting.star")
end

--- Binds the eyebrow, the title and the description.
---@realm client
---@param title string
---@param eyebrow? string
---@param body? string
function STAGE:SetInfo(title, eyebrow, body)
    title = tostring(title or "")
    eyebrow = isstring(eyebrow) and eyebrow != "" and kit.Spaced(eyebrow) or nil
    body = isstring(body) and body != "" and body or nil

    if ( title == self.title and eyebrow == self.spacedEyebrow and body == self.body ) then return end

    self.title = title
    self.spacedEyebrow = eyebrow
    self.body = body
    self.layoutWide = nil
    self:InvalidateLayout(true)
end

--- Shows an item on the stage with its colours and authored camera; previews without one sway gently around the fitted shot.
---@realm client
---@param class string
function STAGE:SetItem(class)
    if ( self.itemClass == class ) then return end

    self.itemClass = class

    local definition = marauth.item:Get(class)
    local model = definition and definition.model

    self.preview:SetVisible(isstring(model) and model != "")
    if ( !self.preview:IsVisible() ) then return end

    if ( self.preview.modelPath != model ) then
        self.preview:SetModel(model, definition.skin)
        self.preview.modelPath = model
    end

    self.preview:SetProxyColors(definition.proxyColors)

    local camData = istable(definition.iconCamData) and definition.iconCamData or nil
    self.preview:SetEntAng(camData and camData.entAng)
    self.preview:FitCamera(camData)
    self.preview.orbitOrigin = nil

    if ( camData ) then return end

    self.preview.orbitOrigin = self.preview:GetLookAt()
    self.preview.orbitOffset = self.preview:GetCamPos() - self.preview.orbitOrigin
end

--- Swings a fitted preview camera slowly side to side around the model.
---@realm client
---@param preview Panel
function STAGE:OrbitPreview(preview)
    if ( !preview.orbitOrigin or !preview.orbitOffset ) then return end

    local offset = Vector(preview.orbitOffset)
    offset:Rotate(Angle(0, math.sin(RealTime() * 0.6) * 22, 0))
    preview:SetCamPos(preview.orbitOrigin + offset)
end

--- The side of the preview square for a given width.
---@realm client
---@param width number
---@return number size
function STAGE:GetPreviewSize(width)
    return math.floor(math.Clamp(width * 0.3, ScreenScale(36), ScreenScale(58)))
end

function STAGE:PerformLayout(width)
    local size = self:GetPreviewSize(width)
    local textX = size + ScreenScale(6)
    local textWide = math.max(1, width - textX - self.star:GetWide() - ScreenScale(2))

    self.preview:SetPos(0, 0)
    self.preview:SetSize(size, size)
    self.star:SetPos(width - self.star:GetWide(), 0)
    self.textX = textX

    if ( self.layoutWide == width ) then return end

    self.layoutWide = width
    self.titleLines = kit.WrapText(self.title or "", "marauth.kit.display", textWide)
    self.bodyLines = self.body and kit.WrapText(self.body, "marauth.kit.body", textWide) or {}

    local _, titleTall = kit.TextSize("A", "marauth.kit.display")
    local _, bodyTall = kit.TextSize("A", "marauth.kit.body")
    local tall = ScreenScale(2) + #self.titleLines * titleTall

    if ( self.spacedEyebrow ) then
        tall = tall + ScreenScale(8)
    end

    if ( #self.bodyLines > 0 ) then
        tall = tall + ScreenScale(3) + #self.bodyLines * bodyTall
    end

    self.titleTall = titleTall
    self.bodyTall = bodyTall
    self:SetTall(math.ceil(math.max(size, tall) + ScreenScale(2)))
end

function STAGE:Think()
    kit.ApplyReveal(self)
end

function STAGE:Paint(width, height)
    local size = self:GetPreviewSize(width)
    local glow = size * 1.3

    marauth.render.DrawMaterial(0, (size - glow) / 2, (size - glow) / 2, glow, glow, MARAUTH_COLOR_WHITE_10, MARAUTH_MATERIAL_GRADIENT_RADIAL)
    kit.Rule(0, size - 1, size, MARAUTH_COLOR_WHITE_10)

    local x = self.textX or size
    local y = ScreenScale(2) + (1 - kit.Reveal(self)) * ScreenScale(3)

    if ( self.spacedEyebrow ) then
        draw.SimpleText(self.spacedEyebrow, "marauth.kit.meta", x, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + ScreenScale(8)
    end

    for _, line in ipairs(self.titleLines) do
        draw.SimpleText(line, "marauth.kit.display", x, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + (self.titleTall or 0)
    end

    if ( #self.bodyLines == 0 ) then return end

    y = y + ScreenScale(3)

    for _, line in ipairs(self.bodyLines) do
        draw.SimpleText(line, "marauth.kit.body", x, y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + (self.bodyTall or 0)
    end
end

vgui.Register("marauth.crafting.stage", STAGE, "Panel")

---@class marauth.crafting.status : Panel
--- The one thing the player most needs to know: a letterspaced verdict in its colour over a line of explanation, held by a fading rule on the left instead of a box.
local STATUS = {}

function STATUS:Init()
    self:SetMouseInputEnabled(false)
    self.lines = {}
    self.color = MARAUTH_COLOR_WHITE
    self:SetTall(ScreenScale(16))
end

--- Sets the verdict, its explanation and its colour; unchanged values skip re-wrapping.
---@realm client
---@param title string
---@param body string
---@param color Color
function STATUS:SetStatus(title, body, color)
    if ( self.title == title and self.body == body and self.color == color ) then return end

    self.title = title
    self.spacedTitle = kit.Spaced(title)
    self.body = body
    self.color = IsColor(color) and color or MARAUTH_COLOR_WHITE
    self.layoutWide = nil
    self:InvalidateLayout(true)
end

function STATUS:PerformLayout(width)
    if ( self.layoutWide == width ) then return end

    self.layoutWide = width
    self.lines = kit.WrapText(self.body or "", "marauth.kit.body", math.max(1, width - ScreenScale(6)))

    local _, titleTall = kit.TextSize("A", "marauth.kit.section")
    local _, bodyTall = kit.TextSize("A", "marauth.kit.body")

    self.titleTall = titleTall
    self.bodyTall = bodyTall
    self:SetTall(math.ceil(ScreenScale(4) + titleTall + #self.lines * bodyTall))
end

function STATUS:Think()
    kit.ApplyReveal(self)
end

function STATUS:Paint(width, height)
    if ( !self.spacedTitle ) then return end

    local x = ScreenScale(5)
    local y = ScreenScale(1.5) + (1 - kit.Reveal(self)) * ScreenScale(2)

    kit.RuleVertical(0, 0, height, kit.Lift(self.color))
    draw.SimpleText(self.spacedTitle, "marauth.kit.section", x, y, self.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    y = y + (self.titleTall or 0) + ScreenScale(1)

    for _, line in ipairs(self.lines) do
        draw.SimpleText(line, "marauth.kit.body", x, y, MARAUTH_COLOR_WHITE_70, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + (self.bodyTall or 0)
    end
end

vgui.Register("marauth.crafting.status", STATUS, "Panel")

---@class marauth.crafting.figures : Panel
--- A strip of headline figures, each a letterspaced caption over its value, split by fading vertical rules. Each figure carries its own tooltip.
local FIGURES = {}

function FIGURES:Init()
    self.cells = {}
    self.order = {}

    local _, captionTall = kit.TextSize("A", "marauth.kit.meta")
    local _, valueTall = kit.TextSize("0", "marauth.kit.title")
    self:SetTall(math.ceil(captionTall + valueTall + ScreenScale(5)))
end

--- Adds a figure under a key, in display order.
---@realm client
---@param key string
---@param caption string
function FIGURES:AddFigure(key, caption)
    local cell = self:Add("Panel")
    cell.spacedCaption = kit.Spaced(caption)
    cell.value = ""
    cell.color = MARAUTH_COLOR_WHITE
    cell.Paint = self.PaintCell

    self.cells[key] = cell
    self.order[#self.order + 1] = cell
end

--- Sets a figure's value, colour and tooltip.
---@realm client
---@param key string
---@param value string
---@param color? Color
---@param tipTitle? string
---@param tipBody? string
function FIGURES:SetFigure(key, value, color, tipTitle, tipBody)
    local cell = self.cells[key]
    if ( !IsValid(cell) ) then return end

    cell.value = tostring(value or "")
    cell.color = IsColor(color) and color or MARAUTH_COLOR_WHITE

    if ( isstring(tipTitle) ) then
        kit.Tip(cell, tipTitle, tipBody)
    end
end

--- Paints one figure cell.
---@realm client
---@param cell Panel
---@param width number
---@param height number
function FIGURES.PaintCell(cell, width, height)
    local x = cell.bFirst and 0 or ScreenScale(4)
    local _, captionTall = kit.TextSize("A", "marauth.kit.meta")

    draw.SimpleText(cell.spacedCaption or "", "marauth.kit.meta", x, ScreenScale(1.5), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(kit.Ellipsize(cell.value, "marauth.kit.title", width - x - ScreenScale(1)), "marauth.kit.title", x, ScreenScale(3) + captionTall, cell.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

function FIGURES:PerformLayout(width, height)
    local count = #self.order
    if ( count == 0 ) then return end

    for index, cell in ipairs(self.order) do
        local x = math.floor(width * (index - 1) / count)
        local nextX = math.floor(width * index / count)

        cell.bFirst = index == 1
        cell:SetPos(x, 0)
        cell:SetSize(nextX - x, height)
    end
end

function FIGURES:Think()
    kit.ApplyReveal(self)
end

function FIGURES:Paint(width, height)
    local count = #self.order

    for index = 2, count do
        kit.RuleVertical(math.floor(width * (index - 1) / count), 0, height, MARAUTH_COLOR_WHITE_20)
    end
end

vgui.Register("marauth.crafting.figures", FIGURES, "Panel")

---@class marauth.crafting.swatch : marauth.button.base
--- One colourway as a round swatch: its first colour as the disc, its second as a smaller disc inside, ringed while chosen or hovered.
local SWATCH = {}

function SWATCH:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetSize(ScreenScale(10), ScreenScale(10))
end

--- Binds the swatch to a recipe and its colours.
---@realm client
---@param recipe table
---@param colors table
function SWATCH:SetVariant(recipe, colors)
    self.recipe = recipe
    self.colors = colors
    kit.Tip(self, marauth.language:Translate(recipe.name))
end

function SWATCH:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())
    local selected = kit.Damp(self.selectedFrac or 0, self:GetSelected() and 1 or 0)
    local cx, cy = width / 2, height / 2
    local radius = math.min(width, height) / 2
    local disc = (radius - ScreenScale(1.6)) * 2

    self.selectedFrac = selected

    marauth.render.DrawCircle(cx, cy, disc, self.colors and self.colors[1] or MARAUTH_COLOR_WHITE_40)

    if ( self.colors and self.colors[2] ) then
        marauth.render.DrawCircle(cx, cy, disc * 0.45, self.colors[2])
    end

    kit.Ring(cx, cy, radius, math.max(1, ScreenScale(0.5)), ColorAlpha(MARAUTH_COLOR_WHITE, math.max(240 * selected, 110 * frac)))
end

function SWATCH:PaintOver()
end

vgui.Register("marauth.crafting.swatch", SWATCH, "marauth.button.base")

---@class marauth.crafting.variants : Panel
--- The variant picker of a recipe group: a letterspaced caption naming the hovered or chosen variant, over round colour swatches when every variant declares colours and kit chips otherwise. Wraps onto more lines as needed.
local VARIANTS = {}

function VARIANTS:Init()
    self.buttons = {}
    self.ordered = {}
    self:SetTall(ScreenScale(20))
end

--- Builds one control per eligible variant.
---@realm client
---@param variants table Concrete recipes in display order.
---@param selectedID string
---@param groupName string
function VARIANTS:SetVariants(variants, selectedID, groupName)
    for _, button in ipairs(self.ordered) do
        button:Remove()
    end

    self.buttons, self.ordered = {}, {}
    self.bColor = #variants > 0

    local palettes = {}

    for index, recipe in ipairs(variants) do
        palettes[index] = UI.GetVariantColors(recipe)
        self.bColor = self.bColor and #palettes[index] > 0
    end

    self.spacedCaption = kit.Spaced(self.bColor and marauth.language:Get("crafting.components.colour") or marauth.language:Get("crafting.components.option"))

    for index, recipe in ipairs(variants) do
        local button

        if ( self.bColor ) then
            button = self:Add("marauth.crafting.swatch")
            button:SetVariant(recipe, palettes[index])
        else
            button = self:Add("marauth.kit.choice")
            button:SetChoice(UI.ShortVariantName(recipe.name, groupName))
            kit.Tip(button, marauth.language:Translate(recipe.name))
        end

        button.recipe = recipe

        button.DoClick = function()
            self:Select(recipe.id, true)
        end

        self.buttons[recipe.id] = button
        self.ordered[#self.ordered + 1] = button
    end

    self:Select(selectedID)
    self:InvalidateLayout()
end

--- Marks a variant as chosen; `bUser` also reports the choice through `OnVariantSelected`.
---@realm client
---@param id string
---@param bUser? boolean
function VARIANTS:Select(id, bUser)
    self.selectedID = id

    for recipeID, button in pairs(self.buttons) do
        button:SetSelected(recipeID == id)
    end

    if ( bUser ) then
        self:OnVariantSelected(id)
    end
end

--- Called when the player picks a variant. Override it.
---@realm client
---@param id string
function VARIANTS:OnVariantSelected(id)
end

--- Name shown beside the caption: the hovered variant while pointing, otherwise the chosen one.
---@realm client
---@return string
function VARIANTS:GetCaptionName()
    for _, button in ipairs(self.ordered) do
        if ( button:IsHovered() ) then
            return marauth.language:Translate(button.recipe.name)
        end
    end

    local selected = self.buttons[self.selectedID]

    return selected and marauth.language:Translate(selected.recipe.name) or ""
end

function VARIANTS:PerformLayout(width)
    local gap = ScreenScale(2)
    local x, y, rowHeight = 0, ScreenScale(9), 0

    for _, button in ipairs(self.ordered) do
        if ( x > 0 and x + button:GetWide() > width ) then
            x = 0
            y = y + rowHeight + gap
            rowHeight = 0
        end

        button:SetPos(x, y)
        x = x + button:GetWide() + gap
        rowHeight = math.max(rowHeight, button:GetTall())
    end

    local height = y + rowHeight + ScreenScale(2)

    if ( self:GetTall() != height ) then
        self:SetTall(height)
    end
end

function VARIANTS:Think()
    kit.ApplyReveal(self)
end

function VARIANTS:Paint(width)
    if ( !isstring(self.spacedCaption) ) then return end

    local captionWide = kit.TextSize(self.spacedCaption, "marauth.kit.meta")
    local name = kit.Ellipsize(self:GetCaptionName(), "marauth.kit.small", width - captionWide - ScreenScale(4))

    draw.SimpleText(self.spacedCaption, "marauth.kit.meta", 0, ScreenScale(3.5), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(name, "marauth.kit.small", captionWide + ScreenScale(3), ScreenScale(3.5), MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.crafting.variants", VARIANTS, "Panel")

---@class marauth.crafting.feedback : Panel
--- One line that shows the tab's latest result message in its colour, holds it for a few seconds and fades it out. It reads the message from the tab, so every page that docks one shows the same reply.
local FEEDBACK = {}

function FEEDBACK:Init()
    self:SetMouseInputEnabled(false)

    local _, tall = kit.TextSize("Ag", "marauth.kit.small")
    self:SetTall(math.ceil(tall + ScreenScale(2)))
end

--- Sets the tab the message is read from.
---@realm client
---@param workspace Panel
function FEEDBACK:SetWorkspace(workspace)
    self.workspace = workspace
end

function FEEDBACK:Think()
    kit.ApplyReveal(self)
end

function FEEDBACK:Paint(width, height)
    if ( !IsValid(self.workspace) ) then return end

    local text, color = self.workspace:GetFeedback()
    if ( !text ) then return end

    draw.SimpleText(kit.Ellipsize(text, "marauth.kit.small", width), "marauth.kit.small", 0, height / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.crafting.feedback", FEEDBACK, "Panel")

--- Docks a feedback line reading the tab's result messages.
---@realm client
---@param parent Panel
---@param workspace Panel
---@return Panel feedback
function UI.Feedback(parent, workspace)
    local feedback = parent:Add("marauth.crafting.feedback")
    feedback:Dock(TOP)
    feedback:DockMargin(0, 0, 0, ScreenScale(2))
    feedback:SetWorkspace(workspace)
    kit.Stamp(parent, feedback)

    return feedback
end

--- Docks a row of toggle chips that wraps onto more lines. Each entry is `{ id, name, description?, get(), toggle() }`; a chip stays inverted while its `get` returns true.
---@realm client
---@param parent Panel
---@param entries table
---@return Panel row A `DIconLayout`.
function UI.ToggleRow(parent, entries)
    local row = parent:Add("DIconLayout")
    row:Dock(TOP)
    row:DockMargin(0, ScreenScale(1), 0, ScreenScale(3))
    row:SetSpaceX(ScreenScale(2))
    row:SetSpaceY(ScreenScale(2))
    row:SetTall(ScreenScale(10))
    row.Think = kit.ApplyReveal
    row.chips = {}
    kit.Stamp(parent, row)

    for _, entry in ipairs(entries) do
        local chip = row:Add("marauth.kit.choice")
        chip:SetChoice(marauth.language:Translate(entry.name))

        chip.Think = function(this)
            this:SetSelected(entry.get() == true)
        end

        chip.DoClick = function()
            entry.toggle()
        end

        if ( isstring(entry.description) ) then
            kit.Tip(chip, marauth.language:Translate(entry.name), marauth.language:Translate(entry.description))
        end

        row.chips[entry.id] = chip
    end

    return row
end
