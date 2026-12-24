--- The class picker opened by a `class_picker` type NPC, framed like the F1 menu: the character preview dressed for the chosen role on the left under its identity block, and on the right a header naming the NPC over a kit list of roles beside the chosen role's details, requirements and actions. Every movement is damped per frame, as in the F1 shell.
---@realm client

local kit = marauth.kit

--- Damping rate of the menu opening and closing.
local OPEN_RATE = 11

--- Seconds between two reads of the occupancy figures the header, the identity block and the role rows show.
local FIGURES_INTERVAL = 0.5

---@class marauth.npc.class_picker.menu : EditablePanel
---@field classIndex number Index of the currently selected class, or 0 when none.
---@field npc Entity|nil The `marauth_npc` entity this menu is bound to.
---@field record table|nil The NPC record table backing the menu.
---@field faction table|nil The faction whose classes are being browsed.
---@field classes table List of class definitions available for the faction.
local PANEL = {}

--- Claims the NPC menu slot, builds the frame and starts the opening motion.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.npcMenu) ) then
        marauth.ui.npcMenu:Close()
    end

    marauth.ui.npcMenu = self

    self.bClassPicker = true
    self.classIndex = 0
    self.npc = nil
    self.record = nil
    self.faction = nil
    self.classes = {}
    self.rows = {}
    self.openFrac = 0
    self.nextFigures = 0
    self.figures = { eyebrow = "", name = "", facts = {}, meta = "", accent = MARAUTH_COLOR_WHITE }

    self:SetSize(ScrW(), ScrH())
    self:Center()
    self:MakePopup()
    self:SetAlpha(0)

    self:BuildLayout()
    self:LayoutShell()
    self:Open()
end

--- Builds the preview, the close action, the header container and the role split.
---@realm client
function PANEL:BuildLayout()
    self.eyebrowText = kit.Spaced(marauth.language:Get("npcs.picker.eyebrow"))
    self.headerTitle = ""

    self.model = self:Add("marauth.model")
    self.model:SetSize(self:GetTall(), self:GetTall())
    self.model:SetFOV(20)
    self.model:SetZPos(-32768)

    self.model.Think = function(this)
        local entity = this.Entity
        if ( !IsValid(entity) ) then return end

        entity:SetPos(LerpVector(kit.Ease(self.openFrac), Vector(-16, -32, 0), Vector(-32, 6, 0)))
    end

    self.model.PaintOver = function(this, width, height)
        marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_50, MARAUTH_MATERIAL_GRADIENT_LEFT)
        self:PaintIdentity()
    end

    self.container = self:Add("EditablePanel")
    self.container.Paint = function(_, width, height)
        self:PaintHeader(width, height)
    end

    self.split = self.container:Add("marauth.kit.split")
    self.split:SetListWidth(0.45, 130, 190)
    self.split:SetEmptyText(marauth.language:Get("npcs.picker.empty.title"), marauth.language:Get("npcs.picker.empty.body"))

    self.close = self:Add("marauth.tab.close")
    self.close:SetZPos(32767)

    self.close.DoClick = function()
        self:Close()
    end
end

--- Width of the preview side on the left, the same share of the screen the F1 menu's character side takes.
---@realm client
---@return number wide
function PANEL:GetSideWide()
    return math.floor(math.min(self:GetWide() / 3, self:GetTall() * 0.62))
end

--- Height of the header over the role split.
---@realm client
---@return number tall
function PANEL:GetHeaderTall()
    return math.floor(ScreenScale(30))
end

--- Moves and sizes the frame for the current open fraction: the content column centred in the space right of the preview, at most a kit column wide. Positions only, nothing is rebuilt.
---@realm client
function PANEL:LayoutShell()
    local width, height = self:GetWide(), self:GetTall()
    local open = kit.Ease(self.openFrac)

    local closeX = width - self.close:GetWide() - ScreenScale(6) + ( 1 - open ) * ScreenScale(12)
    self.close:SetPos(math.floor(closeX), math.floor(ScreenScale(7)))

    local left = self:GetSideWide() + ScreenScale(16)
    local right = width - ScreenScale(24)
    local spare = math.max(1, right - left)
    local wide = math.floor(math.min(spare, ScreenScale(MARAUTH_KIT_COLUMN_WIDTH)))
    local x = left + ( spare - wide ) / 2 + ( 1 - open ) * ScreenScale(24)
    local tall = height - math.floor(ScreenScale(16))

    self.container:SetPos(math.floor(x), math.floor(ScreenScale(8)))
    self.container:SetSize(wide, tall)

    self.split:SetPos(0, self:GetHeaderTall())
    self.split:SetSize(wide, tall - self:GetHeaderTall())
end

--- Starts the opening motion with the F1 menu's sound.
---@realm client
function PANEL:Open()
    self.bClosing = false

    marauth.client:EmitSound("marauth/ui/woosh_effect_8.wav", 75, 120, 1, CHAN_STATIC)
end

--- Closes the menu: input stops at once and the frame eases away, removing itself when it has. Safe to call more than once.
---@realm client
function PANEL:Close()
    if ( self.bClosing ) then return end

    self.bClosing = true
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)

    marauth.client:EmitSound("marauth/ui/woosh_effect_8.wav", 75, 80, 1, CHAN_STATIC)
end

--- Associates the panel with an `marauth_npc` entity (class_picker type).
---@realm client
---@param npc Entity The `marauth_npc` entity to bind this menu to.
function PANEL:SetNpc(npc)
    if ( !IsValid(npc) ) then self:Close() return end

    self.npc = npc
    self.record = npc:GetRecord()

    if ( !istable(self.record) or self.record.type != "class_picker" ) then
        marauth.util:PrintWarning("[npc.classPicker] menu opened for wrong NPC type")
        self:Close()
        return
    end

    local factionId = self.record.data and self.record.data.faction or ""
    self.faction = marauth.faction:Get(factionId)

    if ( !istable(self.faction) ) then
        marauth.util:PrintWarning("[npc.classPicker] menu opened for unregistered faction \"" .. tostring(factionId) .. "\"")
        self:Close()
        return
    end

    self.headerTitle = kit.Spaced(marauth.language:Translate(marauth.npc:GetDisplayName(self.record)))
    self.classes = marauth.class:GetByFaction(self.faction.index)
    self:RefreshRoles()

    for i = 1, #self.classes do
        local class = self.classes[i]

        if ( class.joinable != false ) then
            self:SelectClass(class.index)
            break
        end
    end

    self:RefreshFigures(true)
end

--- Returns the occupancy line of a class, its players against its cap.
---@realm client
---@param class table
---@return string
local function formatOccupancy(class)
    local count = marauth.npc.classPicker:GetClassPlayerCount(class.index)
    local cap = class.max and tostring(marauth.class:GetMaxPlayerCount(class)) or "\xE2\x88\x9E"

    return marauth.language:Get("npcs.occupancy", count, cap)
end

--- Rebuilds the role list from the faction's joinable classes, one role card each, numbered in roster order and glowing in the faction's colour.
---@realm client
function PANEL:RefreshRoles()
    local list = self.split:GetList()
    list:Reset()
    self.rows = {}

    local accent = kit.Lift(self.faction.color or MARAUTH_COLOR_GRAY_LIGHT, 1.25)
    local classes = self.classes or {}

    for i = 1, #classes do
        local class = classes[i]
        if ( class.joinable == false ) then continue end

        local row = list:Add("marauth.npc.class_picker.role")
        row:SetRole(i, marauth.language:Translate(class.name or class.id or "?"), accent)
        row:SetSelected(class.index == self.classIndex)
        kit.Stamp(list, row)

        row.DoClick = function()
            self:SelectClass(class.index)
        end

        self.rows[class.index] = row
    end
end

--- Selects a class by index: marks its row, shows its details and dresses the preview for it.
---@realm client
---@param classIndex number Index of the class to select.
function PANEL:SelectClass(classIndex)
    if ( self.classIndex == classIndex ) then return end

    self.classIndex = classIndex

    for index, row in pairs(self.rows) do
        row:SetSelected(index == classIndex)
    end

    self:ShowDetails()
    self:RefreshModel()
    self:RefreshFigures(true)
end

--- Builds the detail pane for the selected class: a hero with its name and description, its live requirements, and its actions with Join first.
---@realm client
function PANEL:ShowDetails()
    local class = marauth.class:GetByIndex(self.classIndex)
    if ( !istable(class) ) then
        self.split:ClearDetail()
        return
    end

    self.split:ShowDetail(function(detail)
        detail:Hero(marauth.language:Translate(tostring(class.name or class.id or "")), marauth.language:Translate(self.faction.name), isstring(class.description) and class.description != "" and marauth.language:Translate(class.description) or nil)
        self:BuildRequirements(detail, class)
        self:BuildActions(detail, class)
    end)
end

--- Adds the requirements section: one live row per requirement that applies to the class, or a note that it has none.
---@realm client
---@param detail Panel The detail page.
---@param class table Selected class definition.
function PANEL:BuildRequirements(detail, class)
    detail:Section(marauth.language:Get("npcs.section.requirements"))

    local client = marauth.client
    local character = client:GetCharacter()
    local requirements = marauth.npc.classPicker:GetRequirements(self.faction, class)
    local rendered = 0

    for i = 1, #requirements do
        local definition = requirements[i]
        local bOk, current = pcall(definition.evaluate, client, character, class)
        if ( bOk and current == nil ) then continue end

        local row = detail:Add("marauth.npc.class_picker.requirement")
        row:SetRequirement(definition, class)
        kit.Stamp(detail, row)
        rendered = rendered + 1
    end

    if ( rendered == 0 ) then
        detail:Body(marauth.language:Get("npcs.requirements.none"), MARAUTH_COLOR_WHITE_40)
    end
end

--- Adds the action row: Join as the primary action, then every registered action whose gate shows it for this class.
---@realm client
---@param detail Panel The detail page.
---@param class table Selected class definition.
function PANEL:BuildActions(detail, class)
    detail:Section(marauth.language:Get("npcs.section.actions"))

    local row = detail:Actions()
    local client = marauth.client
    local character = client:GetCharacter()

    kit.Action(row, marauth.language:Get("npcs.action.join"), function()
        self:OnJoinClicked()
    end, { bPrimary = true })

    local actions = marauth.npc.classPicker:GetActions()
    for i = 1, #actions do
        local def = actions[i]

        if ( isfunction(def.shouldShow) ) then
            local bOk, bShow = pcall(def.shouldShow, client, character, class)
            if ( !bOk or !bShow ) then continue end
        end

        kit.Action(row, marauth.language:Translate(def.label or "@npcs.action.default"), function()
            def.doClick(self.npc, class)
        end)
    end
end

-- Drawn for a faction that sets no icon.
local DEFAULT_EMBLEM = Material("marauth/ui/faction_default.png", "smooth mips")

--- Resolves a faction's emblem to a material, whatever form the faction declared it in.
---@realm client
---@param faction table
---@return IMaterial
local function resolveEmblem(faction)
    return marauth.faction:GetIconMaterial(faction) or DEFAULT_EMBLEM
end

--- Re-reads the figures the frame shows, a couple of times a second: the faction's head count for the header, the player and chosen role for the identity block, and each role row's occupancy.
---@realm client
---@param bForce? boolean Read now rather than on the next interval.
function PANEL:RefreshFigures(bForce)
    if ( !bForce and RealTime() < self.nextFigures ) then return end

    self.nextFigures = RealTime() + FIGURES_INTERVAL

    local faction = self.faction
    if ( !istable(faction) ) then return end

    local online = team.NumPlayers(faction.index)
    local cap = istable(self.record) and self.record.max or faction.max
    local class = marauth.class:GetByIndex(self.classIndex)
    local figures = {
        eyebrow = kit.Spaced(marauth.language:Translate(faction.name or "@npcs.unknown")),
        name = marauth.client:GetDisplayName(marauth.client) or marauth.language:Get("npcs.unknown"),
        accent = kit.Lift(faction.color or MARAUTH_COLOR_GRAY_LIGHT, 1.25),
        emblem = resolveEmblem(faction),
        meta = cap and online .. " / " .. tostring(cap) or tostring(online),
        facts = {},
    }

    if ( istable(class) ) then
        figures.facts[1] = { glyph = "id-card", text = marauth.language:Translate(tostring(class.name or class.id or "")) }
        figures.facts[2] = { glyph = "users-round", text = formatOccupancy(class) }
    end

    self.figures = figures

    local character = marauth.client:GetCharacter()
    local currentClass = istable(character) and character:GetClass() or 0

    for index, row in pairs(self.rows) do
        local rowClass = marauth.class:GetByIndex(index)

        if ( IsValid(row) and istable(rowClass) ) then
            local seats = rowClass.max and marauth.class:GetMaxPlayerCount(rowClass) or nil
            row:SetOccupancy(marauth.npc.classPicker:GetClassPlayerCount(index), seats, index == currentClass)
        end
    end
end

--- Draws text with a soft drop shadow, so it stays readable over the character preview.
---@realm client
---@param text string
---@param font string
---@param x number
---@param y number
---@param color Color
local function drawShadowed(text, font, x, y, color)
    draw.SimpleText(text, font, x + 1, y + 1, ColorAlpha(MARAUTH_COLOR_BLACK, color.a * 0.7), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(text, font, x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

--- Paints the identity block over the preview the way the F1 menu's character side does: the faction emblem inside a ring in the faction's colour, the faction letterspaced above the player's name, and the chosen role and its occupancy under it.
---@realm client
function PANEL:PaintIdentity()
    local identity = self.figures
    local margin = math.floor(ScreenScale(9))
    local ring = math.floor(ScreenScale(22))
    local top = math.floor(ScreenScale(10))
    local cx, cy = margin + ring / 2, top + ring / 2
    local accent = identity.accent

    marauth.render.DrawCircle(cx, cy, ring, ColorAlpha(MARAUTH_COLOR_BLACK, 90))
    kit.Ring(cx, cy, ring / 2, math.max(1, ScreenScale(0.45)), ColorAlpha(accent, 170))

    if ( identity.emblem ) then
        local size = math.floor(ring * 0.56)

        surface.SetDrawColor(255, 255, 255, 235)
        surface.SetMaterial(identity.emblem)
        surface.DrawTexturedRect(cx - size / 2, cy - size / 2, size, size)
    end

    local x = margin + ring + math.floor(ScreenScale(5))
    local maxWide = self:GetSideWide() - x - margin

    if ( identity.fittedWide != maxWide ) then
        identity.fittedWide = maxWide
        identity.fittedName = kit.Ellipsize(identity.name, "marauth.tab.name", maxWide)
    end

    local nameY = top + ScreenScale(3.5)
    local _, nameTall = kit.TextSize("A", "marauth.tab.name")

    drawShadowed(identity.eyebrow, "marauth.kit.meta", x, top - ScreenScale(0.5), ColorAlpha(accent, 235))
    drawShadowed(identity.fittedName, "marauth.tab.name", x, nameY, MARAUTH_COLOR_WHITE)

    local subY = math.max(top + ScreenScale(17.5), nameY + nameTall)
    local glyph = math.floor(ScreenScale(4))

    for i = 1, #identity.facts do
        local fact = identity.facts[i]

        if ( fact.glyph and marauth.glyph:Draw(fact.glyph, x, subY + ScreenScale(0.5), glyph, MARAUTH_COLOR_WHITE_40) ) then
            x = x + glyph + ScreenScale(1.5)
        end

        drawShadowed(fact.text, "marauth.kit.small", x, subY, MARAUTH_COLOR_WHITE_60)
        x = x + kit.TextSize(fact.text, "marauth.kit.small") + ScreenScale(6)
    end
end

--- Paints the header over the role split as the F1 menu does: a small caption, the NPC's name letterspaced, the faction's head count on the right, and a hairline under them that fades out at both ends.
---@realm client
---@param width number
---@param height number
function PANEL:PaintHeader(width, height)
    local tall = self:GetHeaderTall()
    local meta = self.figures.meta or ""
    local y = ScreenScale(15)
    local glyph = math.floor(ScreenScale(4.5))

    draw.SimpleText(self.eyebrowText, "marauth.kit.meta", 0, ScreenScale(2), MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(self.headerTitle, "marauth.tab.heading", 0, ScreenScale(8), MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    if ( meta != "" ) then
        local textWide = kit.TextSize(meta, "marauth.kit.body")

        draw.SimpleText(meta, "marauth.kit.body", width, y, MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        marauth.glyph:Draw("users-round", width - textWide - ScreenScale(1.5) - glyph, y - glyph / 2, glyph, MARAUTH_COLOR_WHITE_40)
    end

    kit.Rule(0, tall - ScreenScale(5), width, MARAUTH_COLOR_WHITE_10)
end

--- Returns whether a model path appears in a flat list of models.
---@realm client
---@param list table|nil The list of model paths.
---@param model string|nil The model path to search for.
---@return boolean bContains True if the model is present.
local function modelListContains(list, model)
    if ( !istable(list) or !isstring(model) ) then return false end

    for i = 1, #list do
        if ( list[i] == model ) then return true end
    end

    return false
end

--- Bones the preview frames on, most specific first: the ValveBiped head, a bone named just `head` (Half-Life: Alyx skeletons), then the first bone whose name holds `head` but is not a headcrab's.
local HEAD_BONES = { "ValveBiped.Bip01_Head1", "head" }

--- Returns the bone index of a model's head, or nil when it has none.
---@realm client
---@param entity Entity
---@return number|nil
local function findHeadBone(entity)
    for _, name in ipairs(HEAD_BONES) do
        local bone = entity:LookupBone(name)
        if ( bone ) then return bone end
    end

    for i = 0, entity:GetBoneCount() - 1 do
        local name = string.lower(entity:GetBoneName(i) or "")
        if ( string.find(name, "head", 1, true) and !string.find(name, "crab", 1, true) ) then
            return i
        end
    end
end

--- Picks a preview model from a `{male=..., female=...}` or flat-array model table, preferring the given gender and falling back to whichever sub-array has entries. When `prefer` (the player's saved model) appears anywhere in the table it wins outright, so the preview can't reroll the player off the identity they created.
---@realm client
---@param models table|nil Model table keyed by gender or a flat array of model paths.
---@param gender? string Preferred gender ("male" or "female"); defaults to "male".
---@param prefer? string Saved model to force when present in the table.
---@return string|nil model A model path, or nil when the table is empty or invalid.
local function pickFromModelTable(models, gender, prefer)
    if ( !istable(models) ) then return nil end

    if ( istable(models.male) or istable(models.female) ) then
        if ( modelListContains(models.male, prefer) or modelListContains(models.female, prefer) ) then
            return prefer
        end

        local preferred = models[gender or "male"]
        if ( istable(preferred) and #preferred > 0 ) then
            return preferred[math.random(#preferred)]
        end

        if ( istable(models.male) and #models.male > 0 ) then
            return models.male[math.random(#models.male)]
        end

        if ( istable(models.female) and #models.female > 0 ) then
            return models.female[math.random(#models.female)]
        end

        return nil
    end

    if ( #models > 0 ) then
        if ( modelListContains(models, prefer) ) then return prefer end

        return models[math.random(#models)]
    end

    return nil
end

--- Builds an isolated character appearance with the selected role's issued apparel layered over the personal attire that role keeps.
---@realm client
---@param character Character
---@return Character preview
function PANEL:BuildPreviewCharacter(character)
    local preview = setmetatable({
        faction = self.faction.index,
        class = self.classIndex,
        apparel = {},
        itemClasses = {},
    }, { __index = character })
    local keepSlots = self.faction.issuedApparelKeepSlots or {}

    for slotKey, definition, rowID in character:IterApparel() do
        if ( istable(definition) and (!self.faction.bStowApparel or keepSlots[slotKey]) ) then
            preview.apparel[slotKey] = rowID
            preview.itemClasses[rowID] = definition.id
        end
    end

    local rowID = 1000000000
    for class in pairs(marauth.item.issued:Resolve(preview)) do
        local definition = marauth.item:Get(class)
        if ( istable(definition) and isstring(definition.apparelSlot) ) then
            rowID = rowID + 1
            preview.apparel[definition.apparelSlot] = rowID
            preview.itemClasses[rowID] = class
        end
    end

    return preview
end

--- Dresses the selected role preview with the character's identity, retained attire, and issued garment colours.
---@realm client
---@param character Character
---@param class table Selected class definition.
function PANEL:DressPreviewCharacter(character, class)
    local entity = self.model.Entity
    if ( !IsValid(entity) or !istable(character) ) then return end

    local preview = self:BuildPreviewCharacter(character)
    local colors = {}
    marauth.util:ApplyBodygroups(entity, self.faction.bodygroups, preview)
    marauth.util:ApplyBodygroups(entity, class.bodygroups, preview)

    for _, definition in preview:IterApparel() do
        if ( istable(definition) ) then
            marauth.util:ApplyBodygroups(entity, definition.playerBodygroups, preview)

            for name, color in pairs(definition.proxyColors or {}) do
                colors[name] = color
            end
        end
    end

    colors[MARAUTH_APPEARANCE_PROXY_HAIR] = marauth.appearance:ToColor(character:GetHairColor())
    marauth.appearance:ApplyHair(entity, preview)
    self.model:SetProxyColors(colors)

    hook.Run("OnCharacterPreviewDressed", entity, preview, class, self.faction)
end

--- Points the camera at the preview's head the way the F1 menu does: the camera keeps one fixed offset and only follows the head's height, measured in the same frame the model is set, so switching roles never slides the body sideways or renders a frame on the old framing. The height is read from the bone matrix: `GetBonePosition` returns the origin for a `$bonemerge` helper such as the native Alyx models' `ValveBiped.Bip01_Head1`, which framed their boots.
---@realm client
function PANEL:FrameOnHead()
    local camZ = 56
    local entity = self.model.Entity
    local head = IsValid(entity) and findHeadBone(entity) or nil

    if ( head ) then
        entity:InvalidateBoneCache()
        entity:SetupBones()

        local matrix = entity:GetBoneMatrix(head)
        if ( matrix ) then
            camZ = matrix:GetTranslation().z - entity:GetPos().z - 8
        end
    end

    self.model:SetCamPos(Vector(60, -20, camZ))
    self.model:SetLookAt(Vector(0, 0, camZ))
end

--- Resolves and applies the character's preview model, issued attire, camera and lighting for the selected class.
---@realm client
function PANEL:RefreshModel()
    local class = marauth.class:GetByIndex(self.classIndex)
    if ( !istable(class) ) then return end

    local client = marauth.client
    local character = IsValid(client) and client:GetCharacter() or nil
    local gender = istable(character) and isfunction(character.GetGender) and character:GetGender() or "male"
    local savedModel = istable(character) and isfunction(character.GetModel) and character:GetModel() or nil

    local modelPath = isstring(class and class.model) and class.model != "" and class.model or nil

    if ( !modelPath ) then
        modelPath = pickFromModelTable(class and class.models, gender, savedModel)
    end

    if ( !modelPath ) then
        modelPath = pickFromModelTable(self.faction and self.faction.models, gender, savedModel)
    end

    if ( !isstring(modelPath) or modelPath == "" ) then
        modelPath = "models/humans/group01/male_07.mdl"
    end

    local skin = marauth.class:ResolveSkin(class, client)
    if ( isstring(savedModel) and modelPath == savedModel and istable(character) and isfunction(character.GetSkin) ) then
        skin = character:GetSkin()
    end

    self.model:SetProxyColors(nil)
    self.model:SetModel(modelPath, skin, nil, class.previewAnim)
    self:DressPreviewCharacter(character, class)

    self:FrameOnHead()

    self.model:SetAmbientLight(Color(70, 72, 82))
end

--- Advances the frame's motion, closes on Escape, keeps the figures fresh and removes the menu once it has eased away.
---@realm client
function PANEL:Think()
    local target = self.bClosing and 0 or 1
    local bMoving = self.openFrac != target

    self.openFrac = kit.Damp(self.openFrac, target, OPEN_RATE)
    self:SetAlpha(255 * kit.Ease(self.openFrac))

    if ( self.bClosing and self.openFrac <= 0.02 ) then
        self:Remove()
        return
    end

    if ( !self.bClosing and kit.TakeEscape() ) then
        self:Close()
    end

    self:RefreshFigures()

    if ( bMoving or self.layoutWidth != self:GetWide() or self.layoutHeight != self:GetTall() ) then
        self.layoutWidth = self:GetWide()
        self.layoutHeight = self:GetTall()
        self:LayoutShell()
    end
end

--- Sends a "become" request to the server for the selected class when Join is clicked.
---@realm client
function PANEL:OnJoinClicked()
    if ( marauth.npc:IsResultPending() ) then return end
    if ( !IsValid(self.npc) ) then return end
    if ( self.classIndex <= 0 ) then return end

    marauth.npc:SetResultPending()
    marauth.npc:RequestAction(self.npc, "become", self.classIndex)
end

--- Handles the server's response to a request, closing the menu on success and refreshing the details otherwise.
---@realm client
---@param bSuccess boolean Whether the requested action succeeded.
---@param reason string|nil Optional failure reason supplied by the server.
function PANEL:OnResult(bSuccess, reason)
    marauth.npc.resultPending = false

    if ( bSuccess ) then
        self:Close()
        return
    end

    self.split:RefreshDetail()
end

--- Closes the menu when Escape reaches it.
---@realm client
---@param code number The pressed key code (a `KEY_*` enum).
function PANEL:OnKeyCodePressed(code)
    if ( code == KEY_ESCAPE ) then
        self:Close()
    end
end

--- Paints the blurred, textured backdrop the F1 menu uses.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    marauth.render.DrawBlur(0, 0, width, height)
    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_WHITE_70, marauth.ui.backdrops.background)
    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_WHITE_10, marauth.ui.backdrops.backgroundDetailed)
end

vgui.Register("marauth.npc.class_picker.menu", PANEL, "EditablePanel")

if ( IsValid(marauth.ui.npcMenu) and marauth.ui.npcMenu.bClassPicker ) then
    local npc = marauth.ui.npcMenu.npc
    marauth.ui.npcMenu:Remove()
    if ( !IsValid(npc) ) then return end

    timer.Simple(0.1, function()
        local panel = vgui.Create("marauth.npc.class_picker.menu")
        if ( !IsValid(panel) ) then return end

        panel:SetNpc(npc)
    end)
end
