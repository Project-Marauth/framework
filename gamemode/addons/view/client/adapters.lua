marauth.view.weaponAdapters = marauth.view.weaponAdapters or {}
marauth.view.weaponEvents = marauth.view.weaponEvents or {}

local CYCLE_EPSILON = 0.02

local ATTACK_PRIORITY = {
    fire = 4,
    swing = 3,
    impact = 2,
    attack = 1,
}

local ACTIVITY_NAMES = {
    { "ACT_VM_PRIMARYATTACK", "attack" },
    { "ACT_VM_SECONDARYATTACK", "attack" },
    { "ACT_VM_DRYFIRE", "dryfire" },
    { "ACT_VM_MISSCENTER", "swing" },
    { "ACT_VM_MISSLEFT", "swing" },
    { "ACT_VM_MISSRIGHT", "swing" },
    { "ACT_VM_MISSCENTER2", "swing" },
    { "ACT_VM_MISSLEFT2", "swing" },
    { "ACT_VM_MISSRIGHT2", "swing" },
    { "ACT_VM_HITCENTER", "impact" },
    { "ACT_VM_HITLEFT", "impact" },
    { "ACT_VM_HITRIGHT", "impact" },
    { "ACT_VM_HITCENTER2", "impact" },
    { "ACT_VM_HITLEFT2", "impact" },
    { "ACT_VM_HITRIGHT2", "impact" },
    { "ACT_VM_HITDIRT", "impact" },
    { "ACT_VM_HITWORLD", "impact" },
    { "ACT_VM_RELOAD", "reload" },
    { "ACT_VM_RELOAD_EMPTY", "reload" },
    { "ACT_SHOTGUN_RELOAD_START", "reload" },
    { "ACT_SHOTGUN_RELOAD_FINISH", "reload" },
    { "ACT_SHOTGUN_PUMP", "pump" },
    { "ACT_VM_DRAW", "draw" },
    { "ACT_VM_DRAW_EMPTY", "draw" },
    { "ACT_VM_HOLSTER", "holster" },
    { "ACT_VM_PULLPIN", "wind" },
    { "ACT_VM_HAULBACK", "wind" },
    { "ACT_VM_THROW", "throw" },
}

local NAME_PATTERNS = {
    { "reload", "reload" },
    { "holster", "holster" },
    { "draw", "draw" },
    { "deploy", "draw" },
    { "pump", "pump" },
    { "miss", "swing" },
    { "swing", "swing" },
    { "hit", "impact" },
    { "dryfire", "dryfire" },
    { "dry_fire", "dryfire" },
    { "shoot", "attack" },
    { "fire", "attack" },
    { "attack", "attack" },
}

local IDLE_NAMES = {
    "ACT_VM_IDLE",
    "ACT_VM_IDLE_EMPTY",
    "ACT_VM_IDLE_TO_LOWERED",
    "ACT_VM_LOWERED_TO_IDLE",
}

local ACTIVITIES = {}
local IDLE_ACTIVITIES = {}

for i = 1, #ACTIVITY_NAMES do
    local value = _G[ACTIVITY_NAMES[i][1]]

    if ( isnumber(value) ) then
        ACTIVITIES[value] = ACTIVITY_NAMES[i][2]
    end
end

for i = 1, #IDLE_NAMES do
    local value = _G[IDLE_NAMES[i]]

    if ( isnumber(value) ) then
        IDLE_ACTIVITIES[value] = true
    end
end

marauth.view.weaponState = {
    weapon = NULL,
    model = "",
    sequence = -1,
    cycle = 0,
    clip = -1,
}

local activeAdapter = nil

--- Registers a weapon adapter. The first to detect wins, highest priority first, and the generic one sits at the bottom and always matches, so a base this addon has never heard of is supported by one file that touches no motion code at all.
---@realm client
---@param name string Adapter name, shown by `marauth_view`.
---@param priority number Higher is tried first.
---@param adapter table `Detect(client, weapon)`, and optionally `Read(client, weapon, vm, state)`, `GetSights(client, weapon)`, `bDrivesCamera` and `DrivesCamera(weapon)`.
function marauth.view:RegisterWeaponAdapter(name, priority, adapter)
    if ( !isstring(name) or !isnumber(priority) or !istable(adapter) or !isfunction(adapter.Detect) ) then
        marauth.util:PrintError("A view weapon adapter needs a name, a priority and a Detect function.")
        return
    end

    adapter.name = name
    adapter.priority = priority

    for i = 1, #self.weaponAdapters do
        if ( self.weaponAdapters[i].name == name ) then
            self.weaponAdapters[i] = adapter
            activeAdapter = nil

            return
        end
    end

    self.weaponAdapters[#self.weaponAdapters + 1] = adapter
    activeAdapter = nil

    table.sort(self.weaponAdapters, function(a, b)
        return a.priority > b.priority
    end)
end

--- Returns the adapter in use, detecting one when the cache has been cleared by a weapon change or a registration. Detection is handed the viewer and the weapon in hand, so an adapter can claim one weapon base without claiming every weapon on an install that also has another base loaded. An adapter whose detection errors is skipped rather than retried, so a broken third party costs one line in the console instead of one a frame.
---@realm client
---@return table adapter
function marauth.view:GetWeaponAdapter()
    if ( istable(activeAdapter) ) then return activeAdapter end

    local client = LocalPlayer()
    local weapon = IsValid(client) and client:GetActiveWeapon() or NULL

    for i = 1, #self.weaponAdapters do
        local adapter = self.weaponAdapters[i]
        local bOk, bDetected = pcall(adapter.Detect, client, weapon)

        if ( !bOk ) then
            marauth.util:PrintError("View weapon adapter \"" .. adapter.name .. "\" failed to detect and was skipped.")
        elseif ( bDetected ) then
            activeAdapter = adapter

            return adapter
        end
    end

    activeAdapter = self.weaponAdapters[#self.weaponAdapters]

    return activeAdapter
end

--- Calls one optional adapter entry point behind a `pcall`, dropping the adapter back to the generic one if it throws. Every read of a third party's state goes through here, because an adapter is the one part of this addon written against an API nobody in this repository controls.
---@realm client
---@param key string Adapter member to call.
---@param fallback any What to return when the adapter has no such member or it errored.
---@param ... any Arguments passed through.
---@return any value
---@return any extra The adapter's second return, for the entry points that have one.
function marauth.view:ReadAdapter(key, fallback, ...)
    local adapter = self:GetWeaponAdapter()
    local callback = adapter[key]

    if ( !isfunction(callback) ) then return fallback end

    local bOk, value, extra = pcall(callback, ...)

    if ( !bOk ) then
        marauth.util:PrintError("View weapon adapter \"" .. adapter.name .. "\" errored in " .. key .. " and was dropped.")

        activeAdapter = self.weaponAdapters[#self.weaponAdapters]

        return fallback
    end

    return value, extra
end

--- Queues one weapon event for the frame, collapsing everything that is really the same attack down to the loudest reading of it.
---@realm client
---@param event string Event name.
---@param strength? number How hard, 1 being ordinary.
function marauth.view:QueueWeaponEvent(event, strength)
    if ( !isstring(event) ) then return end

    local priority = ATTACK_PRIORITY[event]

    if ( priority ) then
        local current = self.weaponAttack

        if ( istable(current) and ATTACK_PRIORITY[current.event] >= priority ) then return end

        self.weaponAttack = { event = event, strength = strength or 1 }

        return
    end

    local queue = self.weaponEvents

    queue[#queue + 1] = { event = event, strength = strength or 1 }
end

--- Empties the queue once the frame has answered it.
---@realm client
function marauth.view:ClearWeaponEvents()
    local queue = self.weaponEvents

    for i = #queue, 1, -1 do
        queue[i] = nil
    end

    self.weaponAttack = nil
end

--- Returns what kind of thing a viewmodel sequence is, by its activity where the model declares one and by its name where it does not. Nil for anything that is the weapon sitting still, and for anything unrecognised.
---@realm client
---@param vm Entity The viewmodel.
---@param sequence number Sequence index.
---@return string|nil kind
function marauth.view:ClassifySequence(vm, sequence)
    local activity = vm:GetSequenceActivity(sequence)

    if ( isnumber(activity) and activity >= 0 ) then
        if ( IDLE_ACTIVITIES[activity] ) then return nil end

        local kind = ACTIVITIES[activity]
        if ( isstring(kind) ) then return kind end
    end

    local name = string.lower(vm:GetSequenceName(sequence) or "")
    if ( name == "" or string.find(name, "idle", 1, true) ) then return nil end

    for i = 1, #NAME_PATTERNS do
        if ( string.find(name, NAME_PATTERNS[i][1], 1, true) ) then return NAME_PATTERNS[i][2] end
    end

    return nil
end

--- True only when a sequence is *known* to be the weapon sitting still. Deliberately not the inverse of `ClassifySequence`, which returns nil both for an idle and for a sequence it does not recognise: a custom viewmodel whose reload is named something nobody anticipated must not be treated as an idle, because the camera layer that reads this would then go silent on exactly the weapons that need it most. Unknown reads as "doing something", which is the permissive answer and the right one. `ACT_VM_FIDGET` is not on the idle list either, because it is the inspect animation and is the move this layer most needs to follow.
---@realm client
---@param vm Entity The viewmodel.
---@param sequence number Sequence index.
---@return boolean bIdle
function marauth.view:IsIdleSequence(vm, sequence)
    local activity = vm:GetSequenceActivity(sequence)

    if ( isnumber(activity) and activity >= 0 and IDLE_ACTIVITIES[activity] ) then return true end

    local name = string.lower(vm:GetSequenceName(sequence) or "")

    return name != "" and string.find(name, "idle", 1, true) != nil
end

--- Queues weapon changes, reload completion and classified animation events; firing cooldown changes alone do not identify a shot.
---@realm client
---@param client Player The viewer.
function marauth.view:PollWeapon(client)
    local state = self.weaponState
    local weapon = client:GetActiveWeapon()

    if ( weapon != state.weapon ) then
        state.weapon = weapon
        state.model = ""
        state.sequence = -1
        state.cycle = 0
        state.clip = IsValid(weapon) and weapon:Clip1() or -1
        activeAdapter = nil

        if ( IsValid(weapon) ) then
            self:QueueWeaponEvent("draw", 1)
        end

        return
    end

    if ( !IsValid(weapon) ) then return end

    local clip = weapon:Clip1()

    if ( clip > state.clip and state.clip >= 0 ) then
        self:QueueWeaponEvent("reloaded", 1)
    end

    state.clip = clip

    local vm = client:GetViewModel()
    if ( !IsValid(vm) ) then return end

    local model = vm:GetModel() or ""

    if ( model != state.model ) then
        state.model = model
        state.sequence = vm:GetSequence()
        state.cycle = vm:GetCycle()

        return
    end

    local sequence = vm:GetSequence()
    local cycle = vm:GetCycle()

    if ( sequence != state.sequence or cycle < state.cycle - CYCLE_EPSILON ) then
        local kind = self:ClassifySequence(vm, sequence)

        if ( isstring(kind) ) then
            self:QueueWeaponEvent(kind, 1)
        end
    end

    state.sequence = sequence
    state.cycle = cycle

    local event, strength = self:ReadAdapter("Read", nil, client, weapon, vm, state)

    if ( isstring(event) ) then
        self:QueueWeaponEvent(event, isnumber(strength) and strength or 1)
    end
end

--- Returns how far the player is down their sights, 0 when they are not and 1 when they fully are. Stock weapons have no such state, so this is 0 unless an adapter knows better.
---@realm client
---@param client Player The viewer.
---@return number fraction
function marauth.view:GetSightFraction(client)
    local fraction = self:ReadAdapter("GetSights", 0, client, client:GetActiveWeapon())
    if ( !isnumber(fraction) ) then return 0 end

    return math.Clamp(fraction, 0, 1)
end

--- True when the weapon in hand animates the camera itself, either because its whole base does or because the adapter says this particular weapon does. The muzzle layer reads this to stand down to a fraction of itself rather than laying its own kick on top of one that is already there.
---@realm client
---@return boolean bDriven
function marauth.view:IsCameraDriven()
    local adapter = self:GetWeaponAdapter()
    if ( adapter.bDrivesCamera == true ) then return true end
    if ( !isfunction(adapter.DrivesCamera) ) then return false end

    local client = LocalPlayer()
    if ( !IsValid(client) ) then return false end

    return self:ReadAdapter("DrivesCamera", false, client:GetActiveWeapon()) == true
end

--- Lets the active movement controller refine the measured body state before camera, weapon and exertion responses advance.
---@realm client
---@param client Player The viewer.
---@param body MarauthViewBody This frame's body, edited in place by any listener.
function marauth.view:BridgeMovement(client, body)
    hook.Run("MarauthViewMovementState", client, body)
end

--- Returns the weapon layer's state as one readable line, for the console report.
---@realm client
---@return string handling
function marauth.view:DescribeWeapon()
    local adapter = self:GetWeaponAdapter()
    local attack = self.weaponAttack
    local queue = self.weaponEvents
    local names = {}

    if ( istable(attack) ) then
        names[#names + 1] = attack.event .. string.format(" x%.2f", attack.strength)
    end

    for i = 1, #queue do
        names[#names + 1] = queue[i].event
    end

    return string.format("adapter %s%s  sights %.2f  events %s",
        istable(adapter) and adapter.name or "none",
        self:IsCameraDriven() and " (drives camera)" or "",
        self.body.sights,
        #names > 0 and table.concat(names, ", ") or "none")
end

marauth.view:RegisterWeaponAdapter("generic", 0, {
    Detect = function()
        return true
    end,
})

marauth.view:RegisterWeaponAdapter("longsword", 40, {
    Detect = function(client, weapon)
        return IsValid(weapon) and weapon.IsLongsword == true
    end,

    DrivesCamera = function(weapon)
        return IsValid(weapon) and weapon.CameraAttachment != nil
    end,

    GetSights = function(client, weapon)
        if ( !IsValid(weapon) ) then return 0 end
        if ( isnumber(weapon.IronsightsFrac) ) then return weapon.IronsightsFrac end
        if ( isfunction(weapon.GetIronsights) ) then return weapon:GetIronsights() and 1 or 0 end

        return 0
    end,
})

marauth.view:RegisterWeaponAdapter("tfa", 10, {
    Detect = function()
        return istable(_G.TFA)
    end,

    GetSights = function(client, weapon)
        if ( !IsValid(weapon) ) then return 0 end

        if ( isfunction(weapon.GetIronSightsProgress) ) then return weapon:GetIronSightsProgress() end
        if ( isnumber(weapon.IronSightsProgress) ) then return weapon.IronSightsProgress end
        if ( isfunction(weapon.GetIronSights) ) then return weapon:GetIronSights() and 1 or 0 end

        return 0
    end,
})

marauth.view:RegisterWeaponAdapter("arc9", 30, {
    Detect = function()
        return istable(_G.ARC9)
    end,

    bDrivesCamera = true,

    GetSights = function(client, weapon)
        if ( !IsValid(weapon) or !isfunction(weapon.GetSightAmount) ) then return 0 end

        return weapon:GetSightAmount()
    end,
})

marauth.view:RegisterWeaponAdapter("arccw", 20, {
    Detect = function()
        return istable(_G.ArcCW)
    end,

    GetSights = function(client, weapon)
        if ( !IsValid(weapon) ) then return 0 end

        if ( isnumber(weapon.SightDelta) ) then return 1 - weapon.SightDelta end
        if ( isfunction(weapon.GetInSights) ) then return weapon:GetInSights() and 1 or 0 end
        if ( isbool(weapon.Sighted) ) then return weapon.Sighted and 1 or 0 end

        return 0
    end,
})

marauth.view:RegisterWeaponAdapter("tacrp", 25, {
    Detect = function()
        return istable(_G.TacRP)
    end,

    bDrivesCamera = true,

    GetSights = function(client, weapon)
        if ( !IsValid(weapon) or !isfunction(weapon.GetSightDelta) ) then return 0 end

        return 1 - weapon:GetSightDelta()
    end,
})

marauth.view:RegisterWeaponAdapter("mwbase", 15, {
    Detect = function()
        return istable(_G.MW_BASE) or istable(_G.MWBase)
    end,

    bDrivesCamera = true,

    GetSights = function(client, weapon)
        if ( !IsValid(weapon) ) then return 0 end

        if ( isfunction(weapon.GetInSights) ) then return weapon:GetInSights() and 1 or 0 end
        if ( isnumber(weapon.SightsFraction) ) then return weapon.SightsFraction end

        return 0
    end,
})
