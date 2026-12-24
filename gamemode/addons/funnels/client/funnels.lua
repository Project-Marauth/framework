--- Client half of the reports: the filter the Funnels section is looking through, the last report and milestone details the server sent for it, and the requests that fetch them. Panels listen for `OnFunnelsReport` and `OnFunnelsMilestone` rather than holding the data themselves, so a panel rebuilt mid-request still gets the answer.
---@realm client

local funnels = marauth.funnels

funnels.filter = funnels.filter or { bStaff = false, bEarlier = false }
funnels.details = funnels.details or {}

--- Asks for the report for the current filter.
---@realm client
---@param bFresh? boolean Skip the server's cache, for the refresh action.
function funnels:RequestReport(bFresh)
    self.bLoading = true

    net.Start(MARAUTH_FUNNELS_NET_REQUEST)
        self:WriteFilter(self.filter)
        net.WriteBool(bFresh == true)
    net.SendToServer()
end

--- Asks for one milestone in full, unless it is already here for the current filter.
---@realm client
---@param subject string
---@param id string
---@param bForce? boolean Ask again even when it is here.
function funnels:RequestMilestone(subject, id, bForce)
    local key = subject .. "|" .. id
    if ( !bForce and self.details[key] ) then return end

    net.Start(MARAUTH_FUNNELS_NET_MILESTONE)
        net.WriteString(subject)
        net.WriteString(id)
        self:WriteFilter(self.filter)
    net.SendToServer()
end

--- One milestone's detail for the current filter, when it has arrived.
---@realm client
---@param subject string
---@param id string
---@return table|nil detail
function funnels:GetMilestoneDetail(subject, id)
    return self.details[subject .. "|" .. id]
end

--- Changes one part of the filter and asks for the matching report. Details from the old filter no longer apply and are dropped.
---@realm client
---@param key string `version`, `faction`, `bStaff` or `bEarlier`.
---@param value any
function funnels:SetFilter(key, value)
    if ( value == "" ) then value = nil end
    if ( self.filter[key] == value ) then return end

    self.filter[key] = value
    self.details = {}
    self:RequestReport()
end

--- The report's line for one milestone, when the report has it.
---@realm client
---@param subject string
---@param id string
---@return table|nil entry
function funnels:FindReportMilestone(subject, id)
    local report = self.report
    if ( !istable(report) ) then return nil end

    for i = 1, #report.milestones do
        local entry = report.milestones[i]
        if ( entry.subject == subject and entry.id == id ) then return entry end
    end
end

--- Writes the report as a spreadsheet file in the player's own data folder: one line per milestone, then one per funnel step.
---@realm client
---@return string|nil path The file written, relative to `data/`.
function funnels:Export()
    local report = self.report
    if ( !istable(report) ) then return nil end

    local function cell(value)
        value = tostring(value == nil and "" or value)
        if ( string.find(value, "[,\"\n]") ) then
            value = "\"" .. string.gsub(value, "\"", "\"\"") .. "\""
        end

        return value
    end

    local function hours(seconds)
        return seconds and string.format("%.2f", seconds / 3600) or ""
    end

    local lines = { "kind,subject,id,name,step,reached,reached_any,cohort,median_hours,p25_hours,p75_hours,mean_hours,target_hours" }

    for i = 1, #report.milestones do
        local entry = report.milestones[i]
        local name = self:DescribeMilestone(entry.id)

        lines[#lines + 1] = table.concat({ "milestone", entry.subject, cell(entry.id), cell(name), "", entry.n, entry.n, report.totals[entry.subject] or 0, "", "", "", hours(entry.mean), "" }, ",")
    end

    for _, def in ipairs(self:GetFunnels()) do
        local result = report.funnels[def.id]
        if ( !result ) then continue end

        for i = 1, #def.steps do
            local step, stats = def.steps[i], result.steps[i]
            if ( !stats ) then continue end

            lines[#lines + 1] = table.concat({ "funnel:" .. cell(def.id), def.subject, cell(step.milestone), cell(self:DescribeStep(step)), i, stats.reached, stats.any, result.total, hours(stats.time.median), hours(stats.time.p25), hours(stats.time.p75), hours(stats.time.mean), step.target or "" }, ",")
        end
    end

    local path = "marauth/funnels/" .. os.date("%Y-%m-%d_%H-%M-%S", report.generatedAt) .. ".csv"
    if ( !marauth.util:WriteText(path, table.concat(lines, "\n")) ) then return nil end

    return path
end

net.Receive(MARAUTH_FUNNELS_NET_REPORT, function()
    local report = funnels:ReadPacked()
    if ( !istable(report) ) then return end

    funnels.report = report
    funnels.bLoading = false

    hook.Run("OnFunnelsReport", report)
end)

net.Receive(MARAUTH_FUNNELS_NET_MILESTONE, function()
    local detail = funnels:ReadPacked()
    if ( !istable(detail) or !isstring(detail.subject) or !isstring(detail.id) ) then return end
    if ( detail.key != funnels:GetFilterKey(funnels:NormalizeFilter(funnels.filter)) ) then return end

    funnels.details[detail.subject .. "|" .. detail.id] = detail

    hook.Run("OnFunnelsMilestone", detail.subject, detail.id)
end)
