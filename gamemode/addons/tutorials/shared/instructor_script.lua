local INSTRUCTOR = marauth.tutorial.instructor

local ACTION_NAMES = {
    "scope in", "scope out", "close", "success", "lock", "present complete", "present start", "present end",
    "reference open", "set", "add", "subtract", "multiply", "is", "less than", "has prefix", "has bit",
    "bit count is", "bit count less than", "get distance", "get angular distance", "get player display name",
    "classname is", "modelname is", "team is", "health less than", "health percentage less than",
    "get active weapon", "weapon is", "weapon has", "get active weapon slot", "get weapon slot",
    "get weapon in slot", "clip percentage less than", "weapon ammo low", "weapon ammo full",
    "weapon ammo empty", "weapon can use", "use target is", "get use target", "get potential use target",
}

local ACTIONS = {}

for _, name in ipairs(ACTION_NAMES) do
    ACTIONS[name] = true
end

INSTRUCTOR.actions = ACTIONS

local TYPES = {
    void = true,
    float = true,
    int = true,
    integer = true,
    short = true,
    long = true,
    bool = true,
    string = true,
    player = true,
    entity = true,
    convar = true,
}

--- Compiles and checks a Source instruction without executing arbitrary Lua.
---@param element table
---@return boolean success
---@return string|nil error
function INSTRUCTOR:ValidateElement(element)
    if ( !istable(element) or !isstring(element.key) or !isstring(element.value) ) then
        return false, "invalid instruction"
    end

    local variable, action = element.key:match("^(%S+)%s+(.+)$")

    if ( !variable or ( variable != "void" and variable != "local_player" and self.defaults[variable] == nil ) ) then
        return false, "unknown variable in " .. element.key
    end

    element.variable = variable
    element.bOptional = action:sub(1, 1) == "?"

    if ( element.bOptional ) then
        action = action:sub(2)
    end

    element.bNegate = action:sub(1, 1) == "!"

    if ( element.bNegate ) then
        action = action:sub(2)
    end

    if ( !ACTIONS[action] ) then
        return false, "unsupported action " .. action
    end

    local kind, parameter = element.value:match("^(%S+)%s*(.*)$")

    if ( !TYPES[kind] ) then
        return false, "unsupported parameter type " .. tostring(kind)
    end

    element.action = action
    element.kind = kind
    element.parameter = parameter

    return true
end

--- Resolves typed event arguments, script variables, literals and convars in Source precedence order.
function INSTRUCTOR:ResolveParameter(instance, element, event)
    local name, kind = element.parameter, element.kind

    if ( kind == "void" ) then
        return nil, true
    end

    local value = instance.vars[name]

    if ( value == nil ) then
        value = event[name]
    end

    if ( value == nil and element.bOptional ) then
        return nil, false
    end

    if ( (kind == "entity" or kind == "player") and name:lower() == "null" ) then
        return NULL, true
    end

    if ( kind == "convar" ) then
        local convar = GetConVar(name)
        local raw = convar and convar:GetString() or (instance.session.convars or {})[name]

        if ( isstring(self.defaults[element.variable]) ) then
            return raw, raw != nil
        end

        return tonumber(raw), tonumber(raw) != nil
    end

    if ( value == nil ) then
        value = name
    end

    if ( kind == "string" ) then
        return tostring(value), true
    end

    if ( kind == "player" ) then
        if ( isentity(value) and IsValid(value) and value:IsPlayer() ) then
            return value, true
        end

        value = tonumber(value)

        if ( value ) then
            for _, client in player.Iterator() do
                if ( client:UserID() == value ) then
                    return client, true
                end
            end
        end

        return NULL, false
    end

    if ( kind == "entity" ) then
        if ( isentity(value) and IsValid(value) ) then
            return value, true
        end

        value = tonumber(value)

        local entity = value and Entity(value) or NULL

        return entity, IsValid(entity)
    end

    if ( kind == "bool" ) then
        if ( isbool(value) ) then
            return value, true
        end

        local number = tonumber(value)

        return number != nil and number != 0, number != nil
    end

    if ( isbool(value) ) then
        value = value and 1 or 0
    end

    value = tonumber(value)

    if ( !value or value != value or math.abs(value) == math.huge ) then
        return nil, false
    end

    if ( kind != "float" ) then
        value = math.modf(value)
    end

    return value, true
end

--- Assigns a typed lesson variable, retaining integer and boolean semantics.
function INSTRUCTOR:SetVariable(instance, name, value)
    local default = self.defaults[name]

    if ( isbool(default) ) then
        value = value == true or ( tonumber(value) != nil and tonumber(value) != 0 )
    elseif ( isnumber(default) ) then
        if ( isbool(value) ) then
            value = value and 1 or 0
        end

        value = tonumber(value)

        if ( !value or value != value or math.abs(value) == math.huge ) then
            return false
        end

        if ( name == "integer1" or name == "integer2" or name == "flags" or name == "priority" ) then
            value = math.modf(value)
        end
    elseif ( isstring(default) ) then
        value = tostring(value or ""):sub(1, 4096)
    elseif ( isentity(default) and !isentity(value) ) then
        return false
    end

    instance.vars[name] = value

    return true
end

--- Finds the first carried weapon in a Source weapon slot.
local function GetSlotWeapon(client, slot)
    if ( !IsValid(client) or !client:IsPlayer() ) then
        return NULL
    end

    for _, weapon in ipairs(client:GetWeapons()) do
        if ( weapon:GetSlot() == tonumber(slot) ) then
            return weapon
        end
    end

    return NULL
end

--- Evaluates the reference's entity actions through public GMod APIs.
function INSTRUCTOR:EntityAction(instance, action, value, parameter)
    if ( !isentity(value) or !IsValid(value) ) then
        return false
    end

    local vars = instance.vars

    if ( action == "classname is" ) then
        return value:GetClass() == parameter
    end

    if ( action == "weapon is" ) then
        local weapon = value:IsPlayer() and value:GetActiveWeapon() or value

        return IsValid(weapon) and weapon:GetClass() == parameter
    end

    if ( action == "modelname is" ) then
        return string.lower(value:GetModel() or "") == string.lower(tostring(parameter))
    end

    if ( action == "team is" ) then
        return value:IsPlayer() and value:Team() == tonumber(parameter)
    end

    if ( action == "health less than" ) then
        return value:Health() < (tonumber(parameter) or 0)
    end

    if ( action == "health percentage less than" ) then
        return value:Health() / math.max(value:GetMaxHealth(), 1) < (tonumber(parameter) or 0)
    end

    if ( action == "get distance" ) then
        if ( !isentity(parameter) or !IsValid(parameter) ) then
            return false
        end

        local origin = value:IsPlayer() and value:EyePos() or value:WorldSpaceCenter()
        local target = parameter:IsPlayer() and parameter:EyePos() or parameter:WorldSpaceCenter()

        vars.output = origin:Distance(target)

        return true
    end

    if ( action == "get angular distance" ) then
        if ( !isentity(parameter) or !IsValid(parameter) ) then
            return false
        end

        local origin = value:IsPlayer() and value:EyePos() or value:WorldSpaceCenter()
        local target = parameter:IsPlayer() and parameter:EyePos() or parameter:WorldSpaceCenter()
        local direction = (target - origin):GetNormalized()
        local forward = value:IsPlayer() and value:EyeAngles():Forward() or value:GetForward()

        vars.output = (forward:Dot(direction) - 1) * -90

        return true
    end

    if ( action == "get player display name" ) then
        if ( parameter != 1 and parameter != 2 ) then
            return false
        end

        vars["string" .. parameter] = value:IsPlayer() and value:Nick() or ""

        return true
    end

    if ( action == "get active weapon" ) then
        if ( parameter != 1 and parameter != 2 ) then
            return false
        end

        vars["entity" .. parameter] = value:IsPlayer() and value:GetActiveWeapon() or NULL

        return IsValid(vars["entity" .. parameter])
    end

    if ( action == "weapon has" ) then
        return value:IsPlayer() and value:HasWeapon(tostring(parameter))
    end

    if ( action == "get active weapon slot" ) then
        local weapon = value:IsPlayer() and value:GetActiveWeapon() or NULL

        if ( !IsValid(weapon) ) then
            return false
        end

        vars.output = weapon:GetSlot()

        return true
    end

    if ( action == "get weapon slot" ) then
        local weapon = value:IsPlayer() and value:GetWeapon(tostring(parameter)) or value

        if ( !IsValid(weapon) or !weapon:IsWeapon() ) then
            return false
        end

        vars.output = weapon:GetSlot()

        return true
    end

    if ( action == "get weapon in slot" ) then
        vars.entity1 = value:IsPlayer() and (value:GetWeapons()[(tonumber(parameter) or 0) + 1] or NULL) or NULL

        return IsValid(vars.entity1)
    end

    if ( action == "clip percentage less than" ) then
        local weapon = value:IsPlayer() and value:GetActiveWeapon() or value

        if ( !IsValid(weapon) or !weapon:IsWeapon() ) then
            return false
        end

        local percentage = weapon:GetMaxClip1() > 0 and 100 * weapon:Clip1() / weapon:GetMaxClip1() or 100

        return percentage < (tonumber(parameter) or 0)
    end

    if ( action == "weapon ammo low" or action == "weapon ammo full" or action == "weapon ammo empty" ) then
        local weapon = GetSlotWeapon(value, parameter)

        if ( !IsValid(weapon) ) then
            return false
        end

        local ammo = value:GetAmmoCount(weapon:GetPrimaryAmmoType())
        local maximum = game.GetAmmoMax(weapon:GetPrimaryAmmoType())

        if ( action == "weapon ammo empty" ) then
            return ammo <= 0
        end

        if ( action == "weapon ammo full" ) then
            return maximum > 0 and ammo >= maximum
        end

        return maximum > 0 and ammo < math.floor(maximum / 3)
    end

    if ( action == "weapon can use" ) then
        return value:IsPlayer() and isentity(parameter) and IsValid(parameter) and parameter:IsWeapon() and hook.Run("PlayerCanPickupWeapon", value, parameter) != false
    end

    if ( action == "get use target" or action == "get potential use target" or action == "use target is" ) then
        if ( !value:IsPlayer() ) then
            return false
        end

        local target = value:GetEyeTrace().Entity

        if ( IsValid(target) and value:GetShootPos():DistToSqr(value:GetEyeTrace().HitPos) > 128 * 128 ) then
            target = NULL
        end

        if ( action == "use target is" ) then
            return target == parameter
        end

        if ( parameter != 1 and parameter != 2 ) then
            return false
        end

        vars["entity" .. parameter] = target

        return IsValid(target)
    end

    return false
end

--- Executes one compiled action; setters are distinct from negatable predicates.
function INSTRUCTOR:ExecuteElement(instance, element, event)
    local action, name = element.action, element.variable
    local parameter, bFound = self:ResolveParameter(instance, element, event)

    if ( !bFound ) then
        return element.bOptional
    end

    local value = instance.vars[name]

    if ( action == "close" ) then
        instance.bClosed = true

        return true
    end

    if ( action == "success" ) then
        self:MarkSucceeded(instance)

        return true
    end

    if ( action == "lock" ) then
        instance.lockAt = CurTime()

        return true
    end

    if ( action == "present start" ) then
        instance.presentAt = CurTime()
        instance.bPresenting = true

        return true
    end

    if ( action == "present end" ) then
        instance.bPresenting = false

        return true
    end

    if ( action == "present complete" ) then
        if ( element.bNegate ) then
            return instance.bPresenting == true
        end

        return !instance.bPresenting
    end

    if ( action == "reference open" ) then
        for _, other in ipairs(instance.session.instances) do
            if ( other.lesson.name == tostring(parameter) and !other.bClosed and other.bActive ) then
                return !element.bNegate
            end
        end

        return element.bNegate
    end

    if ( action == "set" ) then
        return self:SetVariable(instance, name, parameter)
    end

    if ( action == "add" or action == "subtract" or action == "multiply" ) then
        if ( action == "add" and isstring(value) ) then
            return self:SetVariable(instance, name, value .. tostring(parameter))
        end

        local number = isbool(value) and (value and 1 or 0) or tonumber(value)
        local operand = isbool(parameter) and (parameter and 1 or 0) or tonumber(parameter)

        if ( !number or !operand ) then
            return false
        end

        if ( action == "add" ) then
            number = number + operand
        end

        if ( action == "subtract" ) then
            number = number - operand
        end

        if ( action == "multiply" ) then
            number = number * operand
        end

        return self:SetVariable(instance, name, number)
    end

    local bResult

    if ( action == "is" ) then
        bResult = value == parameter
    elseif ( action == "less than" ) then
        bResult = tonumber(value) != nil and tonumber(parameter) != nil and tonumber(value) < tonumber(parameter)
    elseif ( action == "has prefix" ) then
        bResult = string.sub(tostring(value), 1, #tostring(parameter)) == tostring(parameter)
    elseif ( action == "has bit" ) then
        bResult = bit.band(tonumber(value) or 0, bit.lshift(1, tonumber(parameter) or 0)) != 0
    elseif ( action == "bit count is" or action == "bit count less than" ) then
        local count = 0

        for index = 0, 31 do
            if ( bit.band(tonumber(value) or 0, bit.lshift(1, index)) != 0 ) then
                count = count + 1
            end
        end

        bResult = action == "bit count is" and count == parameter or action == "bit count less than" and count < (tonumber(parameter) or 0)
    else
        bResult = self:EntityAction(instance, action, value, parameter)
    end

    if ( element.bNegate ) then
        return !bResult
    end

    return bResult
end

--- Runs ordered instructions with Source's failed-inner-scope continuation behavior.
function INSTRUCTOR:ProcessElements(instance, elements, event)
    instance.vars.local_player = instance.session.client
    instance.vars.void = instance.session.client

    local depth, failedDepth = 0, nil

    for _, element in ipairs(elements) do
        if ( element.action == "scope in" ) then
            depth = depth + 1
        elseif ( element.action == "scope out" ) then
            depth = depth - 1

            if ( depth < 0 ) then
                return false
            end

            if ( failedDepth and depth < failedDepth ) then
                failedDepth = nil
            end
        elseif ( !failedDepth ) then
            if ( !self:ExecuteElement(instance, element, event or {}) ) then
                if ( depth == 0 ) then
                    return false
                end

                failedDepth = depth
            end
        end
    end

    return depth == 0
end
