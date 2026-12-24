--- Baseline commands registered against `marauth.command`. Schemas extend via additional `:Add` calls.
---@realm shared

-- ---------------------------------------------------------------------------
-- /help
-- ---------------------------------------------------------------------------
marauth.command:Add("help", {
    displayName   = "@chat.command.help.name",
    description   = "@chat.command.help.description",
    category      = "@chat.category.general",
    bAllowConsole = true,
    arguments     = {
        { name = "command", type = MARAUTH_TYPE.string, optional = true },
    },
    OnRun = function(def, caller, commandName)
        if ( isstring(commandName) and commandName != "" ) then
            local target = marauth.command:Find(commandName, true)
            if ( !istable(target) ) then return marauth.language:Pack("chat.command.unknown", commandName) end

            local usage = marauth.command:Help(target.name)
            local lines = { usage }
            if ( target.description and target.description != "" ) then
                lines[#lines + 1] = target.description
            end

            return table.concat(lines, "\n")
        end

        local categories = {}
        for canonical, command in pairs(marauth.command.registry) do
            if ( command.name != canonical ) then continue end
            if ( !marauth.command:CanCallerSee(caller, command) ) then continue end

            local category = command.category or "@chat.category.general"
            local bucketKey = marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, category)
            local bucket = categories[bucketKey]
            if ( !bucket ) then
                bucket = { label = category, names = {} }
                categories[bucketKey] = bucket
            end

            bucket.names[#bucket.names + 1] = "/" .. command.name
        end

        local lines = {}
        for _, bucket in SortedPairs(categories) do
            table.sort(bucket.names)
            lines[#lines + 1] = marauth.language:Pack("chat.help.category", bucket.label, table.concat(bucket.names, ", "))
        end

        return table.concat(lines, "\n")
    end,
})

-- Delivers a private message from `caller` to `target`, or answers the sender with the target's voicemail when one is set. Messages from the console always get through.
local function deliverPrivateMessage(caller, target, message)
    local formatted = marauth.chat:Format(message)
    local voicemail = target.marauthVoicemail

    if ( IsValid(caller) and caller != target and isstring(voicemail) ) then
        caller:ChatAddText(marauth.language:Pack("chat.pm.voicemail", target:Nick(), voicemail))
        caller.marauthLastPmTarget = target

        return
    end

    local senderName = IsValid(caller) and caller:Nick() or "[SERVER]"
    local senderLabel = IsValid(caller) and senderName or "@chat.server.name"
    target:ChatAddText(marauth.language:Pack("chat.pm.received", senderLabel, formatted))

    if ( IsValid(caller) and caller != target ) then
        caller:ChatAddText(marauth.language:Pack("chat.pm.sent", target:Nick(), formatted))
        caller.marauthLastPmTarget = target
    end

    target.marauthLastPmTarget = caller

    marauth.util:PrintDebug("[CHAT] PM " .. senderName .. " -> " .. target:Nick())
end

-- ---------------------------------------------------------------------------
-- /voicemail
-- ---------------------------------------------------------------------------
marauth.command:Add("voicemail", {
    displayName   = "@chat.command.voicemail.name",
    description   = "@chat.command.voicemail.description",
    aliases       = { "away" },
    category      = "@chat.category.communication",
    bAllowConsole = false,
    arguments     = {
        { name = "message", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, message)
        if ( !IsValid(caller) ) then return "@chat.voicemail.console" end

        message = isstring(message) and string.Trim(message) or ""

        if ( message == "" ) then
            if ( !isstring(caller.marauthVoicemail) ) then return "@chat.voicemail.none" end

            caller.marauthVoicemail = nil

            return "@chat.voicemail.cleared"
        end

        caller.marauthVoicemail = marauth.chat:Format(message)

        return marauth.language:Pack("chat.voicemail.set", caller.marauthVoicemail)
    end,
})

-- ---------------------------------------------------------------------------
-- /pm
-- ---------------------------------------------------------------------------
marauth.command:Add("pm", {
    displayName = "@chat.command.pm.name",
    description = "@chat.command.pm.description",
    aliases     = { "tell", "msg" },
    category    = "@chat.category.communication",
    arguments   = {
        { name = "target",  type = MARAUTH_TYPE.player },
        { name = "message", type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, message)
        if ( !IsValid(target) ) then return "@chat.target.missing" end
        if ( !isstring(message) or message == "" ) then return "@chat.message.empty" end

        deliverPrivateMessage(caller, target, message)
    end,
})

-- ---------------------------------------------------------------------------
-- /reply
-- ---------------------------------------------------------------------------
marauth.command:Add("reply", {
    displayName = "@chat.command.reply.name",
    description = "@chat.command.reply.description",
    category    = "@chat.category.communication",
    arguments   = {
        { name = "message", type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, message)
        if ( !IsValid(caller) ) then return "@chat.reply.console" end

        local target = caller.marauthLastPmTarget
        if ( !IsValid(target) ) then return "@chat.reply.none" end

        deliverPrivateMessage(caller, target, message)
    end,
})

-- ---------------------------------------------------------------------------
-- /toggleooc (admin)
-- ---------------------------------------------------------------------------
--- Opens or closes global OOC chat. Fires `OnOOCToggled(enabled, caller)` after the switch and its announcement; `caller` is nil for the console.
---@realm server
marauth.command:Add("toggleooc", {
    displayName   = "@chat.command.toggleooc.name",
    description   = "@chat.command.toggleooc.description",
    category      = "@chat.category.admin",
    bAdminOnly    = true,
    bAllowConsole = true,
    arguments     = {
        { name = "enabled", type = MARAUTH_TYPE.bool, optional = true },
    },
    OnRun = function(def, caller, enabled)
        if ( enabled == nil ) then
            enabled = MARAUTH_CONFIG_CHAT_OOC_ENABLED == false
        end

        MARAUTH_CONFIG_CHAT_OOC_ENABLED = enabled

        local who = IsValid(caller) and caller:Nick() or "@chat.console.name"

        local state = enabled and "@chat.ooc.state.enabled" or "@chat.ooc.state.disabled"
        for _, client in player.Iterator() do
            client:ChatAddText(marauth.language:Pack("chat.ooc.toggled", state, who))
        end

        hook.Run("OnOOCToggled", enabled, IsValid(caller) and caller or nil)

        return enabled and "@chat.ooc.toggle.enabled" or "@chat.ooc.toggle.disabled"
    end,
})

-- ---------------------------------------------------------------------------
-- /setvoicemode
-- ---------------------------------------------------------------------------
marauth.command:Add("setvoicemode", {
    displayName = "@chat.command.setvoicemode.name",
    description = "@chat.command.setvoicemode.description",
    category    = "@chat.category.communication",
    arguments   = {
        { name = "mode", type = MARAUTH_TYPE.number, min = 1, max = 3, decimals = 0 },
    },
    OnRun = function(def, caller, mode)
        if ( !IsValid(caller) ) then return "@chat.voicemode.console" end

        mode = marauth.voice:ValidateMode(mode)
        if ( mode == nil ) then return "@chat.voicemode.unknown" end

        marauth.voice:SetMode(caller, mode)
        caller:ChatAddText(marauth.language:Pack("chat.voicemode.set", "@voice.mode." .. marauth.voice:GetModeData(mode).name))
    end,
})

-- ---------------------------------------------------------------------------
-- /charsetname (admin)
-- ---------------------------------------------------------------------------
marauth.command:Add("charsetname", {
    displayName   = "@chat.command.charsetname.name",
    description   = "@chat.command.charsetname.description",
    category      = "@chat.category.admin",
    bAdminOnly    = true,
    arguments     = {
        { name = "target", type = MARAUTH_TYPE.player },
        { name = "name",   type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, name)
        if ( !IsValid(target) ) then return "@chat.target.missing" end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return "@chat.character.none" end

        name = string.Trim(marauth.character:StripUnsafeNameCharacters(name))
        if ( name == "" ) then return "@chat.charsetname.empty" end

        if ( SERVER ) then
            character:SetName(name, caller)
            character:Sync()
            marauth.character:Save(character)
        end

        local who = IsValid(caller) and caller:Nick() or "@chat.console.name"
        target:ChatAddText(marauth.language:Pack("chat.charsetname.target", name, who))

        return marauth.language:Pack("chat.charsetname.done", name)
    end,
})

-- ---------------------------------------------------------------------------
-- /setchargender (admin)
-- ---------------------------------------------------------------------------

-- Normalizes a raw gender token to the canonical `"male"` / `"female"`, or nil when it matches neither. Accepts the short forms `m` / `f`.
local function resolveGenderToken(raw)
    local lower = string.lower(string.Trim(tostring(raw)))
    if ( lower == "male"   or lower == "m" ) then return "male"   end
    if ( lower == "female" or lower == "f" ) then return "female" end

    return nil
end

-- Picks a model from `faction`'s pool matching `gender`. Prefers the same slot the character currently occupies in its own gender list so a swap keeps the character's model index; falls back to the first model of the target gender. Returns nil when the faction exposes no models for that gender, which is not a failure: a flat pool has nothing to swap to, and the caller commits the gender anyway. `currentModel` is the character's present model, used only to preserve the index.
local function resolveGenderModel(faction, gender, currentModel)
    if ( !istable(faction) ) then return nil end

    local models = isfunction(faction.GetModels) and faction:GetModels() or faction.models
    if ( !istable(models) ) then return nil end

    if ( istable(models.male) or istable(models.female) ) then
        local target = models[gender]
        if ( !istable(target) or target[1] == nil ) then return nil end

        local other = ( gender == "female" ) and models.male or models.female
        if ( istable(other) ) then
            for i = 1, #other do
                if ( other[i] == currentModel and target[i] != nil ) then return target[i] end
            end
        end

        return target[1]
    end

    if ( gender == "male" ) then return models[1] end

    return nil
end

marauth.command:Add("setchargender", {
    displayName   = "@chat.command.setchargender.name",
    description   = "@chat.command.setchargender.description",
    aliases       = { "charsetgender" },
    category      = "@chat.category.admin",
    bAdminOnly    = true,
    arguments     = {
        { name = "target", type = MARAUTH_TYPE.player },
        { name = "gender", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, gender)
        if ( !IsValid(target) ) then return "@chat.target.missing" end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return "@chat.character.none" end

        local resolved = resolveGenderToken(gender)
        if ( !resolved ) then return "@chat.gender.invalid" end

        if ( character:GetGender() == resolved ) then
            return marauth.language:Pack("chat.gender.already", target:Nick(), "@chat.gender." .. resolved)
        end

        local faction = marauth.faction:GetByIndex(character:GetFaction())
        if ( istable(faction) and faction.bGenderless ) then
            return "@chat.gender.genderless"
        end

        local model = resolveGenderModel(faction, resolved, character:GetModel())

        if ( SERVER ) then
            character:SetGender(resolved)

            if ( isstring(model) ) then
                character:SetModel(model)
                character.activeModel = character:GetModel()
            end

            if ( isfunction(character.ApplyApparel) ) then
                character:ApplyApparel()
            end

            character:Sync()

            if ( marauth.character and isfunction(marauth.character.Save) ) then
                marauth.character:Save(character)
            end
        end

        local who = IsValid(caller) and caller:Nick() or "@chat.console.name"
        target:ChatAddText(marauth.language:Pack("chat.gender.target", "@chat.gender." .. resolved, who))

        return marauth.language:Pack("chat.gender.done", target:Nick(), "@chat.gender." .. resolved)
    end,
})

-- ---------------------------------------------------------------------------
-- /charkick (admin)
-- ---------------------------------------------------------------------------
marauth.command:Add("charkick", {
    displayName   = "@chat.command.charkick.name",
    description   = "@chat.command.charkick.description",
    category      = "@chat.category.admin",
    bAdminOnly    = true,
    arguments     = {
        { name = "target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return "@chat.target.missing" end
        if ( !SERVER ) then return end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("chat.charkick.none", target:Nick()) end

        if ( !marauth.character:Unload(target) ) then
            return marauth.language:Pack("chat.charkick.failed", target:Nick())
        end

        local who = IsValid(caller) and caller:Nick() or "@chat.console.name"
        target:ChatAddText(marauth.language:Pack("chat.charkick.target", who))

        return marauth.language:Pack("chat.charkick.done", target:Nick())
    end,
})

-- ---------------------------------------------------------------------------
-- /toggleraise
-- ---------------------------------------------------------------------------
marauth.command:Add("toggleraise", {
    displayName = "@chat.command.toggleraise.name",
    description = "@chat.command.toggleraise.description",
    category    = "@chat.category.general",
    OnRun = function(def, caller)
        if ( !IsValid(caller) ) then return "@chat.toggleraise.console" end
        if ( !caller:Alive() ) then return "@chat.toggleraise.dead" end
        if ( caller:IsWeaponRaiseForced() ) then return "@chat.toggleraise.forced" end
        if ( !caller:RequestRaiseToggle() ) then return end
    end,
})
