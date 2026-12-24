---@class marauth.command
--- Command registry + strongly-typed arg parsing + access control. Commands register through `marauth.command:Add`; the chatbox sends raw `/foo bar` lines through `chat.send`, which `marauth.chat:HandleSay` routes here when the first character matches a prefix.
marauth.command          = marauth.command or {}
marauth.command.registry = marauth.command.registry or {}
marauth.command.prefixes = marauth.command.prefixes or { "/", "!" }

MARAUTH_TYPE = MARAUTH_TYPE or {
    player    = 1,
    character = 2,
    number    = 3,
    text      = 4,
    string    = 5,
    bool      = 6,
}

marauth.type = MARAUTH_TYPE

-- Splits `raw` into argv-style tokens, honoring double-quoted strings so `/cmd "two words" 3` yields `{ "two words", "3" }`.
local function TokenizeString(raw)
    if ( !isstring(raw) or raw == "" ) then return {} end

    local tokens   = {}
    local current  = ""
    local quoted   = false

    for i = 1, #raw do
        local ch = string.sub(raw, i, i)
        if ( ch == "\"" ) then
            quoted = !quoted
        elseif ( ch == " " and !quoted ) then
            if ( current != "" ) then
                tokens[#tokens + 1] = current
                current = ""
            end
        else
            current = current .. ch
        end
    end

    if ( current != "" ) then
        tokens[#tokens + 1] = current
    end

    return tokens
end

-- Resolves a needle to a single player. Delegates to the boot-level resolver so every command matches people the same way the access and usergroup layers do: any SteamID spelling, the character name, or the Steam name. Matching only `PLAYER:Nick` used to mean Steam names never resolved at all, because marauth overrides `Nick` to return the character name.
local function FindPlayer(needle)
    return marauth.util:FindPlayer(needle)
end

-- Resolves a needle to a single loaded character via the speaker's `:GetCharacter():GetName()`. Offline-character search is left to a schema-layer extension.
local function FindCharacter(needle)
    if ( !isstring(needle) or needle == "" ) then return nil, {} end

    local lower   = string.lower(needle)
    local matches = {}
    for _, client in player.Iterator() do
        if ( !IsValid(client) ) then continue end

        local character = client:GetCharacter()
        if ( !istable(character) or !isfunction(character.GetName) ) then continue end

        local name = character:GetName() or ""
        if ( string.lower(name) == lower ) then
            return character, { name }
        end

        if ( string.find(string.lower(name), lower, 1, true) ) then
            matches[#matches + 1] = character
        end
    end

    if ( #matches == 1 ) then
        return matches[1], { matches[1]:GetName() }
    end

    if ( #matches == 0 ) then
        local found = marauth.util:FindPlayer(needle)
        if ( IsValid(found) ) then
            local character = found:GetCharacter()
            if ( istable(character) ) then return character, { character:GetName() or "<unnamed>" } end
        end
    end

    local names = {}
    for i = 1, #matches do
        names[i] = matches[i]:GetName() or "<unnamed>"
    end

    return nil, names
end

-- Resolves a coerced argument value to the player an action on it would land on. A `MARAUTH_TYPE.player` value is already the answer; a `MARAUTH_TYPE.character` one is only a target while its owner is connected, since an offline character cannot be acted on in the first place.
local function ResolveArgumentPlayer(value)
    if ( isentity(value) and IsValid(value) and value:IsPlayer() ) then return value end

    if ( istable(value) and isfunction(value.GetPlayer) ) then
        local owner = value:GetPlayer()
        if ( IsValid(owner) and owner:IsPlayer() ) then return owner end
    end

    return nil
end

--- Resolves the privilege id a command answers to, the tier it should be registered at, and whether this command is the one that owns the definition.
---
--- A command that names an existing privilege does not own it - the service that declared it does - so `bOwned` comes back false and `:Add` leaves that definition alone. Without this, `marauth.command:Add` re-registered the named privilege from the command's own `bAdminOnly`/`bSuperAdminOnly` flags, and a command that named a shared admin privilege without also repeating those flags silently rewrote it to `minAccess = "user"`, handing it to every player. Naming a privilege nothing has registered yet still registers one, never below `admin`, so a typo or a load-order slip fails closed instead of open.
---@realm shared
---@param def table Command definition.
---@param name string Canonical command name.
---@return string privilege
---@return string minAccess One of `user`, `admin`, `superadmin`.
---@return boolean bOwned Whether this command may write the privilege's definition.
local function ResolvePrivilege(def, name)
    local minAccess = def.bSuperAdminOnly and "superadmin" or ( def.bAdminOnly and "admin" or "user" )

    if ( !isstring(def.privilege) or def.privilege == "" ) then
        return MARAUTH_PRIV_PREFIX_COMMAND .. name, minAccess, true
    end

    local bDeclared = istable(marauth.usergroup) and isfunction(marauth.usergroup.GetPrivilege) and marauth.usergroup:GetPrivilege(def.privilege) != nil

    return def.privilege, minAccess == "user" and "admin" or minAccess, !bDeclared
end

--- Registers a command. Aliases are stored as additional registry pointers to the same definition so lookups stay O(1).
---@realm shared
---@param name string Command identifier (lower-cased internally).
---@param def table Definition. Supported fields: `displayName`, `description`, `aliases`, `arguments`, `bAllowConsole`, `bAdminOnly`, `bSuperAdminOnly`, `bManagementOnly` (superadmin tier, filed under `MARAUTH_PRIV_MANAGEMENT`, for anything that changes what a character owns, earns or may play), `bIgnoreImmunity`, `privilege`, `category`, `chatClass`, `OnRun`, `OnConsole`, `CanRun`.
function marauth.command:Add(name, def)
    if ( !isstring(name) or name == "" ) then
        marauth.util:PrintError("marauth.command:Add - Invalid command name")
        return
    end

    if ( !istable(def) ) then
        marauth.util:PrintError("marauth.command:Add - Invalid definition for \"" .. name .. "\"")
        return
    end

    name = string.lower(name)

    def.name             = name
    def.displayName      = def.displayName or name
    def.description      = def.description or "@command.description.none"
    def.arguments        = def.arguments or {}
    def.bAllowConsole    = def.bAllowConsole != false
    def.bAdminOnly       = def.bAdminOnly == true
    def.bManagementOnly  = def.bManagementOnly == true
    def.bSuperAdminOnly  = def.bSuperAdminOnly == true or def.bManagementOnly
    def.bIgnoreImmunity  = def.bIgnoreImmunity == true
    def.category         = def.category or "@command.category.general"

    local privilege, minAccess, bOwnsPrivilege = ResolvePrivilege(def, name)
    def.privilege = privilege
    def.minAccess = minAccess

    if ( bOwnsPrivilege ) then
        if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
            marauth.usergroup:RegisterPrivilege(privilege, {
                name        = def.displayName,
                description = def.description,
                category    = MARAUTH_PRIV_CATEGORY_COMMAND,
                minAccess   = minAccess,
                parent      = def.bManagementOnly and MARAUTH_PRIV_MANAGEMENT or nil,
            })
        elseif ( istable(CAMI) ) then
            CAMI.RegisterPrivilege({
                Name        = privilege,
                MinAccess   = minAccess,
                Description = marauth.language:Translate(def.description),
            })
        end
    end

    self.registry[name] = def

    if ( istable(def.aliases) ) then
        for i = 1, #def.aliases do
            local alias = def.aliases[i]
            if ( !isstring(alias) or alias == "" ) then continue end

            local firstChar = string.sub(alias, 1, 1)
            for _, prefix in ipairs(self.prefixes) do
                if ( firstChar == prefix ) then
                    alias = string.sub(alias, 2)
                    break
                end
            end

            if ( alias != "" ) then
                self.registry[string.lower(alias)] = def
            end
        end
    end

    hook.Run("OnCommandRegistered", name, def)
end

--- Returns the full registry table.
---@realm shared
---@return table registry Map of name/alias to command definition.
function marauth.command:GetAll()
    return self.registry
end

--- Returns the canonical-only subset of commands non-admins are allowed to see.
---@realm shared
---@return table Map of canonical command name to command definition.
function marauth.command:GetPublic()
    local out = {}
    for canonical, def in pairs(self.registry) do
        if ( !istable(def) or def.name != canonical ) then continue end
        if ( def.bAdminOnly or def.bSuperAdminOnly ) then continue end

        out[canonical] = def
    end

    return out
end

--- Finds a command by name or alias. `bExact` forces an exact (case-insensitive) match.
---@realm shared
---@param needle string Command name or alias to look up.
---@param bExact? boolean When true, only an exact (case-insensitive) match is returned.
---@return table|nil The matching command definition, or nil when none matched.
function marauth.command:Find(needle, bExact)
    if ( !isstring(needle) or needle == "" ) then return nil end

    local lower = string.lower(needle)
    local exact = self.registry[lower]
    if ( exact ) then return exact end
    if ( bExact ) then return nil end

    for key, def in pairs(self.registry) do
        if ( string.find(key, lower, 1, true) ) then return def end
    end

    return nil
end

--- Returns every command whose canonical name starts with `partial`.
---@realm shared
---@param partial string Prefix to match canonical command names against.
---@return table Map of canonical command name to command definition.
function marauth.command:FindAll(partial)
    if ( !isstring(partial) or partial == "" ) then return {} end

    local out = {}
    partial = string.lower(partial)
    for key, def in pairs(self.registry) do
        if ( def.name != key ) then continue end

        if ( string.StartWith(key, partial) ) then
            out[key] = def
        end
    end

    return out
end

--- Returns the longest-named command matching `partial`.
---@realm shared
---@param partial string Prefix to match canonical command names against.
---@return table|nil The longest-named matching command definition, or nil when none matched.
function marauth.command:FindClosest(partial)
    local best, bestLen = nil, 0
    for key, def in pairs(self:FindAll(partial)) do
        local len = #key
        if ( len > bestLen ) then
            best, bestLen = def, len
        end
    end

    return best
end

--- Whether a caller holds a command's privilege. Console always passes - it is the recovery path when a permission edit locks everyone out. Answers through `marauth.usergroup` when it is present and through CAMI otherwise, so the check keeps working on a server running someone else's admin mod.
---@realm shared
---@param caller Player|nil The caller, or nil/invalid for console.
---@param def table Command definition.
---@return boolean bAllowed
---@return string|nil reason
function marauth.command:HasPrivilege(caller, def)
    if ( !IsValid(caller) ) then return true end

    local privilege = isstring(def.privilege) and def.privilege or ( MARAUTH_PRIV_PREFIX_COMMAND .. tostring(def.name) )

    if ( istable(marauth.usergroup) and isfunction(caller.HasPrivilege) ) then
        if ( caller:HasPrivilege(privilege) ) then return true end

        return false, "@command.error.privilege"
    end

    if ( !istable(CAMI) ) then return true end

    local bAllowed, denyReason = true, nil
    CAMI.PlayerHasAccess(caller, privilege, function(hasAccess, reason)
        bAllowed, denyReason = hasAccess, reason
    end)

    if ( bAllowed == false ) then
        return false, denyReason or "@command.error.privilege"
    end

    return true
end

--- Permission check for a caller against a command definition. Runs in order: console gate → privilege → custom `CanRun` → `CanPlayerRunCommand` hook.
---
--- `bAdminOnly` and `bSuperAdminOnly` are deliberately *not* checked here any more. They set the privilege's default tier at registration instead, so a usergroup can be granted a command that ships as admin-only. A command that must never be delegated should declare a `CanRun`, which is still an absolute veto.
---@realm shared
---@param caller Player|nil The caller, or nil/invalid for console.
---@param def table Command definition.
---@return boolean Allowed True when the caller may run the command.
---@return string|nil Reason on denial.
function marauth.command:HasAccess(caller, def)
    if ( !istable(def) ) then return false, "@command.error.definition" end

    if ( !IsValid(caller) and !def.bAllowConsole ) then
        return false, "@command.error.console"
    end

    local bAllowed, reason = self:HasPrivilege(caller, def)
    if ( !bAllowed ) then return false, reason end

    if ( isfunction(def.CanRun) ) then
        local ok, canRunReason = def:CanRun(caller)
        if ( ok == false ) then
            return false, canRunReason or "@command.error.privilege"
        end
    end

    local hookOk, hookReason = hook.Run("CanPlayerRunCommand", caller, def)
    if ( hookOk == false ) then
        return false, hookReason or "@command.error.privilege"
    end

    return true
end

--- Whether a command's targets are gated by immunity. Every admin-tier command is, by default: a command that reaches another player is assumed to act on them until it says otherwise, so a new one that forgets to think about immunity fails closed rather than handing a Moderator a lever on the owner.
---
--- `bIgnoreImmunity` is the opt-out, and it is for the commands that either only move the caller or only read state - `goto`, `bring`, `charinfo`. Anything that changes the target, however mildly, keeps the gate.
---
--- User-tier commands are never gated, because immunity answers "may I act on this person" and a public command like `/pm` is not acting on anyone. Gating those would block a plain user from messaging staff, since equal-immunity comparisons refuse.
---@realm shared
---@param def table Command definition.
---@return boolean bGated
function marauth.command:UsesImmunity(def)
    if ( !istable(def) ) then return false end
    if ( def.bIgnoreImmunity ) then return false end

    return isstring(def.minAccess) and def.minAccess != "user"
end

--- Runs the immunity gate across a command's coerced arguments, refusing when the caller does not outrank a player one of them names. Console is never gated - it is the recovery path when a permission edit locks everyone out - and neither is a caller naming themselves.
---
--- Placed here rather than in each handler so a command earns the check by declaring a `MARAUTH_TYPE.player` or `MARAUTH_TYPE.character` argument, instead of by remembering to write one.
---@realm shared
---@param caller Player|nil The caller, or nil/invalid for console.
---@param def table Command definition.
---@param values table Coerced argument values, keyed by argument index.
---@return boolean bAllowed
---@return string|nil reason
function marauth.command:CanTargetArguments(caller, def, values)
    if ( !IsValid(caller) or !caller:IsPlayer() or !isfunction(caller.CanTarget) ) then return true end
    if ( !istable(values) or !istable(def) or !istable(def.arguments) ) then return true end
    if ( !self:UsesImmunity(def) ) then return true end

    for i = 1, #def.arguments do
        local argDef = def.arguments[i]
        if ( !istable(argDef) ) then continue end
        if ( argDef.type != MARAUTH_TYPE.player and argDef.type != MARAUTH_TYPE.character ) then continue end

        local target = ResolveArgumentPlayer(values[i])
        if ( !IsValid(target) or target == caller ) then continue end
        if ( caller:CanTarget(target) ) then continue end

        return false, marauth.language:Pack("command.error.outranks", target:Nick())
    end

    return true
end

--- Validates and coerces a single argument string into its declared type. On failure returns `nil` plus a friendly error message.
---@realm shared
---@param value string Raw input token.
---@param argDef table Argument definition.
---@param label string Argument label shown in the error, its display name or position.
---@return any|nil Coerced value, or nil on validation failure.
---@return string|nil Packed error phrase when coercion failed.
function marauth.command:ConvertArgument(value, argDef, label)
    if ( !istable(argDef) ) then return nil, marauth.language:Pack("command.argument.definition", label) end

    local kind = argDef.type
    if ( kind == MARAUTH_TYPE.string or kind == MARAUTH_TYPE.text ) then
        if ( argDef.choices ) then
            local lower = string.lower(value)
            local matched = false
            for _, choice in ipairs(argDef.choices) do
                if ( string.lower(tostring(choice)) == lower ) then
                    matched = true
                    break
                end
            end

            if ( !matched ) then
                return nil, marauth.language:Pack("command.argument.choice", label, table.concat(argDef.choices, ", "))
            end
        end

        return value
    elseif ( kind == MARAUTH_TYPE.number ) then
        local num = tonumber(value)
        if ( !num ) then return nil, marauth.language:Pack("command.argument.number", label) end

        if ( argDef.min and num < argDef.min ) then return nil, marauth.language:Pack("command.argument.min", label, argDef.min) end
        if ( argDef.max and num > argDef.max ) then return nil, marauth.language:Pack("command.argument.max", label, argDef.max) end

        if ( argDef.decimals ) then
            num = math.Round(num, argDef.decimals)
        end

        return num
    elseif ( kind == MARAUTH_TYPE.bool ) then
        local lower = string.lower(value)
        if ( lower == "true" or lower == "1" or lower == "yes" or lower == "y" or lower == "on" ) then return true end
        if ( lower == "false" or lower == "0" or lower == "no" or lower == "n" or lower == "off" ) then return false end

        return nil, marauth.language:Pack("command.argument.bool", label)
    elseif ( kind == MARAUTH_TYPE.player ) then
        local found, candidates = FindPlayer(value)
        if ( !IsValid(found) ) then
            if ( #candidates > 0 ) then
                return nil, marauth.language:Pack("command.argument.ambiguous", label, table.concat(candidates, ", "))
            end

            return nil, marauth.language:Pack("command.argument.player", label)
        end

        return found
    elseif ( kind == MARAUTH_TYPE.character ) then
        local found, candidates = FindCharacter(value)
        if ( !istable(found) ) then
            if ( #candidates > 0 ) then
                return nil, marauth.language:Pack("command.argument.ambiguous", label, table.concat(candidates, ", "))
            end

            return nil, marauth.language:Pack("command.argument.character", label)
        end

        return found
    end

    return nil, marauth.language:Pack("command.argument.type", label, tostring(kind))
end

--- Tokenizes `raw` and runs every value through `:ConvertArgument`. The last argument with type `MARAUTH_TYPE.text` consumes the rest of the input. Missing required arguments return an error.
---@realm shared
---@param def table Command definition whose `arguments` drive parsing.
---@param raw string Raw argument tail to tokenize and coerce.
---@return table|nil values Coerced argument values keyed by argument index, or nil on failure.
---@return string|nil Error message when validation failed.
function marauth.command:ExtractArgs(def, raw)
    raw = raw or ""

    local tokens = TokenizeString(raw)
    local values = {}
    local tokenIndex = 1

    for i = 1, #def.arguments do
        local argDef   = def.arguments[i]
        local hasValue = tokenIndex <= #tokens
        local value    = nil

        if ( !hasValue ) then
            if ( !argDef.optional ) then
                return nil, marauth.language:Pack("command.error.missing", argDef.name or i)
            end

            if ( argDef.default != nil ) then
                values[i] = argDef.default
            end

            break
        end

        if ( argDef.type == MARAUTH_TYPE.text ) then
            local remaining = {}
            for j = tokenIndex, #tokens do
                remaining[#remaining + 1] = tokens[j]
            end

            value = table.concat(remaining, " ")
            tokenIndex = #tokens + 1
        else
            value = tokens[tokenIndex]
            tokenIndex = tokenIndex + 1
        end

        local converted, err = self:ConvertArgument(value, argDef, argDef.name or i)
        if ( err ) then
            return nil, err
        end

        values[i] = converted
    end

    return values
end

--- Splits a `/cmd arg arg ...` line into the canonical command name and the raw argument tail. Returns `nil` when the line doesn't start with a registered prefix or the command is unknown.
---@realm shared
---@param text string Raw chat/console line to parse.
---@return string|nil name Canonical command name, or nil when not a recognized command.
---@return string Raw argument tail (empty string when there are no arguments).
function marauth.command:Parse(text)
    if ( !isstring(text) or text == "" ) then return nil, "" end

    text = string.Trim(text)
    local firstChar = string.sub(text, 1, 1)

    local recognized = false
    for i = 1, #self.prefixes do
        if ( firstChar == self.prefixes[i] ) then
            recognized = true
            break
        end
    end

    if ( !recognized ) then return nil, "" end

    local body = string.sub(text, 2)
    local tokens = string.Explode(" ", body)
    local name = string.lower(tokens[1] or "")
    if ( name == "" ) then return nil, "" end

    if ( !self.registry[name] ) then return nil, "" end

    table.remove(tokens, 1)

    return self.registry[name].name, table.concat(tokens, " ")
end

if ( SERVER ) then
    -- ChatAddText rides a net message, so the length cap applies only to keep long results readable. A phrase reference is sent whole, because cutting it would leave the client with a broken key.
    local CHAT_LINE_LIMIT = 200

    --- Prints a command result to its caller, splitting it on newlines and wrapping over-long plain lines. Phrase references are resolved by the caller's client in its own language. Console callers get the text on the server console instead, resolved in the server's language.
    ---@realm server
    ---@param caller Player|nil The caller, or nil/invalid for console.
    ---@param text string Result text, which may span several lines.
    function marauth.command:PrintResult(caller, text)
        if ( !isstring(text) or text == "" ) then return end

        local lines = string.Explode("\n", text)

        if ( !IsValid(caller) or !caller:IsPlayer() ) then
            for i = 1, #lines do
                marauth.util:Print(marauth.language:Translate(lines[i]))
            end

            return
        end

        for i = 1, #lines do
            local line = lines[i]

            if ( marauth.language:IsPhrase(line) ) then
                caller:ChatAddText(line)
                continue
            end

            while ( #line > CHAT_LINE_LIMIT ) do
                local space = string.find(string.reverse(string.sub(line, 1, CHAT_LINE_LIMIT)), " ", 1, true)
                local cut = space and ( CHAT_LINE_LIMIT - space + 1 ) or CHAT_LINE_LIMIT

                caller:ChatAddText(string.sub(line, 1, cut))
                line = string.sub(line, cut + 1)
            end

            caller:ChatAddText(line)
        end
    end

    --- Runs a command. Handler errors return `(false, "@command.error.execution")`; an optional second handler return supplies an actor-relative activity sentence (or `true` to use the feedback) to `PostPlayerRunCommand` without changing caller feedback.
    ---@realm server
    ---@param caller Player|nil The caller, or nil/invalid for console.
    ---@param name string Command name to run.
    ---@param rawArgs string Raw argument tail.
    ---@return boolean ok True when the command ran successfully.
    ---@return any result Handler return value on success, or an error/denial message on failure.
    function marauth.command:Run(caller, name, rawArgs)
        if ( !isstring(name) or name == "" ) then
            return false, "@command.error.name"
        end

        local def = self.registry[string.lower(name)]
        if ( !def ) then
            return false, marauth.language:Pack("command.error.unknown", name)
        end

        local allowed, reason = self:HasAccess(caller, def)
        if ( !allowed ) then
            return false, reason
        end

        local values, err = self:ExtractArgs(def, rawArgs)
        if ( err ) then
            return false, err
        end

        local bTargetable, immunityReason = self:CanTargetArguments(caller, def, values)
        if ( !bTargetable ) then
            return false, immunityReason
        end

        local handler = nil
        if ( !IsValid(caller) and isfunction(def.OnConsole) ) then
            handler = def.OnConsole
        elseif ( isfunction(def.OnRun) ) then
            handler = def.OnRun
        elseif ( isstring(def.chatClass) and marauth.chat ) then
            handler = function(this, client, message)
                marauth.chat:Send(client, this.chatClass, message)
            end
        else
            return false, "@command.error.handler"
        end

        local ok, result, activityText = pcall(handler, def, caller, unpack(values or {}))
        if ( !ok ) then
            marauth.util:PrintError("marauth.command:Run - Error in \"" .. name .. "\": " .. tostring(result))
            return false, "@command.error.execution"
        end

        hook.Run("PostPlayerRunCommand", caller, def, values, result, activityText)

        return true, result
    end
end

if ( CLIENT ) then
    --- Sends a raw `/cmd ...` line to the server for execution.
    ---@realm client
    ---@param text string Raw `/cmd ...` line to send.
    function marauth.command:Send(text)
        local name, rawArgs = self:Parse(text)
        if ( !name or name == "" ) then
            marauth.util:PrintError("marauth.command:Send - Invalid command format")
            return
        end

        if ( !self.registry[name] ) then
            marauth.util:PrintError("marauth.command:Send - Unknown command: " .. name)
            return
        end

        net.Start("marauth.command.run")
            net.WriteString(name)
            net.WriteString(rawArgs)
        net.SendToServer()
    end
end

local TYPE_NAMES = {
    [MARAUTH_TYPE.player]    = "command.type.player",
    [MARAUTH_TYPE.character] = "command.type.character",
    [MARAUTH_TYPE.number]    = "command.type.number",
    [MARAUTH_TYPE.text]      = "command.type.text",
    [MARAUTH_TYPE.string]    = "command.type.string",
    [MARAUTH_TYPE.bool]      = "command.type.bool",
}

--- Returns a human-readable name for a `MARAUTH_TYPE.*` argument kind (e.g. `"player"`, `"text"`), or `"?"` when unknown. The name is resolved in the active language, so call it on the client.
---@realm shared
---@param kind number A `MARAUTH_TYPE.*` constant.
---@return string name Readable type name.
function marauth.command:GetTypeName(kind)
    local key = TYPE_NAMES[kind]
    if ( !key ) then return "?" end

    return marauth.language:Get(key)
end

--- Whether `caller` is allowed to *see* `def` in a listing (autocomplete, help). Runs the same privilege check `:HasAccess` does, rather than the old admin-flag shortcut: with privileges delegable, a flag-only test would hide commands a group had been granted and show ones it had been denied. A nil/invalid caller (console / client without admin context) sees everything.
---@realm shared
---@param caller Player|nil The viewer.
---@param def table Command definition.
---@return boolean bVisible True when the caller may see the command.
function marauth.command:CanCallerSee(caller, def)
    if ( !istable(def) ) then return false end

    if ( IsValid(caller) and !self:HasPrivilege(caller, def) ) then return false end

    return true
end

--- Returns the 1-based index of the argument the caret is currently sitting on, given the raw argument tail typed after the command word. Used to highlight the active argument in autocomplete previews. Returns 0 when the command takes no arguments.
---@realm shared
---@param def table Command definition.
---@param argTail string Raw text typed after the command word (may be empty).
---@return number index Active argument index, or 0 when the command has no arguments.
function marauth.command:GetActiveArgIndex(def, argTail)
    if ( !istable(def) or !istable(def.arguments) or #def.arguments == 0 ) then return 0 end

    argTail = isstring(argTail) and argTail or ""

    local tokens = string.Explode(" ", argTail, false)
    local index = math.Clamp(#tokens, 1, #def.arguments)

    local last = def.arguments[#def.arguments]
    if ( last and last.type == MARAUTH_TYPE.text and #tokens >= #def.arguments ) then
        index = #def.arguments
    end

    return index
end

--- Resolves a raw input line (including the leading prefix) into a ranked autocomplete result. While the command word is still being typed, returns every visible command fuzzy-ranked against it; once a space follows the word it locks onto the single matching command and reports which argument the caret is on. Drives the chatbox command preview but is generic enough for any command picker.
---@realm shared
---@param input string Raw line beginning with a command prefix (e.g. `"/char"`).
---@param caller Player|nil Viewer used for visibility filtering.
---@param limit? number Maximum number of suggestions to return while picking a command. Defaults to 8.
---@return table result `{ prefix, query, bCommitted, argIndex, suggestions }`: `suggestions` is an ordered list of command definitions.
function marauth.command:GetSuggestions(input, caller, limit)
    local result = {
        prefix      = "",
        query       = "",
        bCommitted  = false,
        argIndex    = 0,
        suggestions = {},
    }

    if ( !isstring(input) or input == "" ) then return result end

    local firstChar = string.sub(input, 1, 1)
    local bPrefix = false
    for i = 1, #self.prefixes do
        if ( firstChar == self.prefixes[i] ) then
            bPrefix = true
            break
        end
    end

    if ( !bPrefix ) then return result end

    result.prefix = firstChar

    local body = string.sub(input, 2)
    local spacePos = string.find(body, " ", 1, true)

    if ( spacePos ) then
        local word = string.sub(body, 1, spacePos - 1)
        result.query = word
        result.bCommitted = true

        local def = self:Find(word, true)
        if ( istable(def) and self:CanCallerSee(caller, def) ) then
            result.suggestions[1] = def
            result.argIndex = self:GetActiveArgIndex(def, string.sub(body, spacePos + 1))
        end

        return result
    end

    result.query = body

    local scored = {}
    for canonical, def in pairs(self.registry) do
        if ( def.name != canonical ) then continue end
        if ( !self:CanCallerSee(caller, def) ) then continue end

        local score = marauth.util:FuzzyMatch(body, canonical)
        if ( score == nil ) then continue end

        scored[#scored + 1] = { def = def, score = score }
    end

    table.sort(scored, function(a, b)
        if ( a.score == b.score ) then return a.def.name < b.def.name end

        return a.score > b.score
    end)

    limit = isnumber(limit) and limit or 8
    for i = 1, math.min(limit, #scored) do
        result.suggestions[i] = scored[i].def
    end

    return result
end

--- Produces a `/cmd <required> [optional]` usage string for a command.
---@realm shared
---@param name string Command name to build a usage string for.
---@return string Usage string, or a packed "Unknown command" phrase when not found.
function marauth.command:Help(name)
    local def = self:Find(name, true)
    if ( !istable(def) ) then return marauth.language:Pack("command.error.unknown", tostring(name)) end

    local parts = { "/" .. def.name }
    for i = 1, #def.arguments do
        local argDef = def.arguments[i]
        if ( !istable(argDef) ) then continue end

        local argName = marauth.language:Translate(argDef.name or ("arg" .. i))
        if ( argDef.optional ) then
            parts[#parts + 1] = "[" .. argName .. "]"
        else
            parts[#parts + 1] = "<" .. argName .. ">"
        end
    end

    return table.concat(parts, " ")
end
