--- `/offduty` and `/onduty`. User-tier on purpose: an off-duty member of staff resolves as a plain user, so a staff-tier command could never bring them back. `CanRun` reads the assigned group instead, which keeps both commands closed to ordinary players.
---@realm shared

--- Refuses anyone whose assigned group carries no staff authority.
---@realm shared
---@param def table
---@param caller Player
---@return boolean|nil bAllowed
---@return string|nil reason
local function CanRunDuty(def, caller)
    if ( !IsValid(caller) ) then return end
    if ( marauth.admin.duty:IsDutyEligible(caller) ) then return end

    return false, marauth.language:Pack("admin.commands.duty.refused")
end

marauth.command:Add("offduty", {
    displayName = "@admin.commands.offduty.name",
    description = "@admin.commands.offduty.description",
    category    = "@admin.shared.category.duty",
    CanRun      = CanRunDuty,
    OnRun = function(def, caller)
        if ( !IsValid(caller) ) then return marauth.language:Pack("admin.commands.duty.console") end

        local bChanged, reason = marauth.admin.duty:SetOffDuty(caller, true)
        if ( !bChanged ) then return reason end

        return marauth.language:Pack("admin.commands.offduty.set")
    end,
})

marauth.command:Add("onduty", {
    displayName = "@admin.commands.onduty.name",
    description = "@admin.commands.onduty.description",
    category    = "@admin.shared.category.duty",
    CanRun      = CanRunDuty,
    OnRun = function(def, caller)
        if ( !IsValid(caller) ) then return marauth.language:Pack("admin.commands.duty.console") end

        local bChanged, reason = marauth.admin.duty:SetOffDuty(caller, false)
        if ( !bChanged ) then return reason end

        return marauth.language:Pack("admin.commands.onduty.set")
    end,
})
