--- The numbers behind the Funnels section. A report covers one cohort, picked by balance version, faction and whether to include staff and those tracked from partway through, and holds three things: every milestone with how many reached it and the average play time it took, read as totals straight from SQL; every registered funnel worked through step by step; and, on request, one milestone in full, with its median, spread, play time brackets and how each balance version compares. Every value a filter carries reaches SQL as a bound parameter.
---@realm server

local funnels = marauth.funnels

local CACHE_SECONDS = 30
local MILESTONE_LIMIT = 3000

-- Upper edges, in hours, of the play time brackets in a milestone's detail. The last bracket is open.
local BRACKETS = { 1, 2, 5, 10, 25, 50, 100 }

-- The tables, columns and joins for each subject.
local SUBJECTS = {
    [MARAUTH_FUNNELS_SUBJECT_CHARACTER] = {
        subjects = "funnels_characters",
        milestones = "funnels_character_milestones",
        key = "id",
        foreign = "charID",
        bFaction = true,
    },
    [MARAUTH_FUNNELS_SUBJECT_ACCOUNT] = {
        subjects = "funnels_accounts",
        milestones = "funnels_account_milestones",
        key = "steamID64",
        foreign = "steamID64",
        bFaction = false,
    },
}

funnels.reportCache = funnels.reportCache or {}
funnels.reportWaiting = funnels.reportWaiting or {}

--- The WHERE conditions that pick a cohort out of a subject table.
---@realm server
---@param subject string
---@param filter table
---@param alias string Table alias, with its dot.
---@param bAllVersions? boolean Leave the version out, to compare versions.
---@return table clauses
---@return table parameters
local function cohortClauses(subject, filter, alias, bAllVersions)
    local clauses, parameters = {}, {}

    if ( !filter.bStaff ) then
        clauses[#clauses + 1] = alias .. "bStaff = 0"
    end

    if ( !filter.bEarlier ) then
        clauses[#clauses + 1] = alias .. "bFromStart = 1"
    end

    if ( filter.version and !bAllVersions ) then
        clauses[#clauses + 1] = alias .. "version = ?"
        parameters[#parameters + 1] = filter.version
    end

    if ( filter.faction and SUBJECTS[subject].bFaction ) then
        clauses[#clauses + 1] = alias .. "faction = ?"
        parameters[#parameters + 1] = filter.faction
    end

    return clauses, parameters
end

--- Joins WHERE conditions, with the word when there are any.
---@realm server
---@param clauses table
---@return string where
local function where(clauses)
    if ( #clauses == 0 ) then return "" end

    return " WHERE " .. table.concat(clauses, " AND ")
end

--- Appends one list of parameters to another.
---@realm server
---@param into table
---@param from table
---@return table into
local function append(into, from)
    for i = 1, #from do
        into[#into + 1] = from[i]
    end

    return into
end

--- A value at a fraction of a sorted list, between the two nearest entries.
---@realm server
---@param sorted table Ascending numbers.
---@param fraction number In [0, 1].
---@return number|nil value
local function quantile(sorted, fraction)
    local count = #sorted
    if ( count == 0 ) then return nil end
    if ( count == 1 ) then return sorted[1] end

    local position = 1 + ( count - 1 ) * fraction
    local low = math.floor(position)
    local high = math.min(low + 1, count)

    return sorted[low] + ( sorted[high] - sorted[low] ) * ( position - low )
end

--- How a list of play times spreads: count, median, the middle half, fastest, slowest and average. The median and middle half lead because a few slow players drag an average far from what most of them saw.
---@realm server
---@param values table Seconds, any order.
---@param bKeepSorted? boolean Also keep the sorted values as `sorted`, for a caller that draws a curve from them. Never send them on as they are.
---@return table summary `{ n, median?, p25?, p75?, min?, max?, mean?, sorted? }`
function funnels:Summarise(values, bKeepSorted)
    local sorted = {}
    local total = 0

    for i = 1, #values do
        local value = tonumber(values[i])
        if ( value ) then
            sorted[#sorted + 1] = value
            total = total + value
        end
    end

    table.sort(sorted)

    local count = #sorted
    if ( count == 0 ) then return { n = 0 } end

    return {
        n = count,
        sorted = bKeepSorted and sorted or nil,
        median = math.floor(quantile(sorted, 0.5)),
        p25 = math.floor(quantile(sorted, 0.25)),
        p75 = math.floor(quantile(sorted, 0.75)),
        min = sorted[1],
        max = sorted[count],
        mean = math.floor(total / count),
    }
end

--- The play times at each twentieth of a sorted list, from fastest to slowest: the shape of a cumulative curve, in 21 points however many people there are.
---@realm server
---@param sorted? table Ascending seconds, as `Summarise` keeps them.
---@return table points
function funnels:GetCurve(sorted)
    local points = {}
    if ( !istable(sorted) or #sorted < 2 ) then return points end

    for i = 0, 20 do
        points[#points + 1] = math.floor(quantile(sorted, i / 20))
    end

    return points
end

--- Runs several reads at once and hands back all their rows together.
---@realm server
---@param reads table `{ [name] = { sql, parameters } }`
---@param callback fun(results: table<string, table>)
local function selectAll(reads, callback)
    local results = {}
    local remaining = table.Count(reads)

    if ( remaining == 0 ) then
        callback(results)
        return
    end

    for name, read in pairs(reads) do
        funnels:Select(read[1], read[2], function(rows)
            results[name] = rows
            remaining = remaining - 1

            if ( remaining == 0 ) then
                callback(results)
            end
        end)
    end
end

--- The reads one subject's part of a report needs: its cohort, its milestone totals and the rows of the milestones its funnels follow.
---@realm server
---@param subject string
---@param filter table
---@param followed table `{ [milestoneID] = true }`
---@param reads table Filled in place, under names prefixed with the subject.
function funnels:AddReportReads(subject, filter, followed, reads)
    local info = SUBJECTS[subject]
    local subjects = self:Table(info.subjects)
    local milestones = self:Table(info.milestones)
    local join = " FROM " .. milestones .. " m INNER JOIN " .. subjects .. " s ON s." .. info.key .. " = m." .. info.foreign

    local clauses, parameters = cohortClauses(subject, filter, "s.")
    reads[subject .. ".cohort"] = {
        "SELECT s." .. info.key .. " AS sid, s.lastSeen AS lastSeen" .. ( info.bFaction and ", s.bGone AS bGone" or "" ) .. " FROM " .. subjects .. " s" .. where(clauses),
        parameters,
    }

    local totalClauses, totalParameters = cohortClauses(subject, filter, "s.")
    table.insert(totalClauses, 1, "m.bExcluded = 0")
    reads[subject .. ".totals"] = {
        "SELECT m.milestone AS milestone, COUNT(*) AS n, AVG(m.playTime) AS mean, MIN(m.playTime) AS lo, MAX(m.playTime) AS hi" .. join .. where(totalClauses) .. " GROUP BY m.milestone ORDER BY n DESC LIMIT " .. MILESTONE_LIMIT,
        totalParameters,
    }

    local ids = table.GetKeys(followed)
    if ( #ids == 0 ) then return end

    table.sort(ids)

    local marks = {}
    for i = 1, #ids do
        marks[i] = "?"
    end

    local stepClauses, stepParameters = cohortClauses(subject, filter, "s.")
    table.insert(stepClauses, 1, "m.milestone IN (" .. table.concat(marks, ", ") .. ")")
    table.insert(stepClauses, 1, "m.bExcluded = 0")

    reads[subject .. ".steps"] = {
        "SELECT m." .. info.foreign .. " AS sid, m.milestone AS milestone, m.playTime AS playTime" .. join .. where(stepClauses),
        append(table.Copy(ids), stepParameters),
    }
end

--- Works one funnel through its cohort. Each step keeps those who reached it and every step before it, in any order, and sorts the rest of the previous step's survivors into still playing, stalled and gone.
---@realm server
---@param def table Registered funnel.
---@param cohort table Rows with `sid`, `lastSeen` and maybe `bGone`.
---@param times table `{ [sid] = { [milestone] = seconds } }`
---@return table result `{ total, steps = { { reached, any, time, gap, waiting } } }`
function funnels:BuildFunnel(def, cohort, times)
    local stalledBefore = os.time() - ( tonumber(MARAUTH_CONFIG_FUNNELS_STALLED_DAYS) or 14 ) * 86400
    local remaining = cohort
    local steps = {}

    for i = 1, #def.steps do
        local milestone = def.steps[i].milestone
        local previous = i > 1 and def.steps[i - 1].milestone or nil
        local survivors, stepTimes, gaps = {}, {}, {}
        local waiting = { active = 0, stalled = 0, gone = 0 }
        local any = 0

        for j = 1, #cohort do
            local reached = times[cohort[j].sid]
            if ( reached and reached[milestone] ) then
                any = any + 1
            end
        end

        for j = 1, #remaining do
            local subject = remaining[j]
            local reached = times[subject.sid] or {}
            local time = reached[milestone]

            if ( time ) then
                survivors[#survivors + 1] = subject
                stepTimes[#stepTimes + 1] = time

                if ( previous and reached[previous] ) then
                    gaps[#gaps + 1] = math.max(0, time - reached[previous])
                end
            elseif ( tonumber(subject.bGone) == 1 ) then
                waiting.gone = waiting.gone + 1
            elseif ( ( tonumber(subject.lastSeen) or 0 ) < stalledBefore ) then
                waiting.stalled = waiting.stalled + 1
            else
                waiting.active = waiting.active + 1
            end
        end

        steps[i] = {
            reached = #survivors,
            any = any,
            time = self:Summarise(stepTimes),
            gap = previous and self:Summarise(gaps) or nil,
            waiting = waiting,
        }

        remaining = survivors
    end

    return { total = #cohort, steps = steps }
end

--- Sorts the distinct values of one column into a list, skipping empties.
---@realm server
---@param rows table
---@param column string
---@param into table `{ [value] = true }`, filled in place.
local function collectDistinct(rows, column, into)
    for i = 1, #rows do
        local value = rows[i][column]
        if ( isstring(value) and value != "" ) then
            into[value] = true
        end
    end
end

--- Builds the report for a filter from the database. Use `GetReport`, which caches.
---@realm server
---@param filter table A normalized filter.
---@param callback fun(report: table)
function funnels:BuildReport(filter, callback)
    local followed = self:GetFunnelMilestones()
    local reads = {
        ["versions.character"] = { "SELECT DISTINCT version FROM " .. self:Table("funnels_characters"), {} },
        ["versions.account"] = { "SELECT DISTINCT version FROM " .. self:Table("funnels_accounts"), {} },
        ["factions"] = { "SELECT DISTINCT faction FROM " .. self:Table("funnels_characters"), {} },
    }

    for subject in pairs(SUBJECTS) do
        self:AddReportReads(subject, filter, followed[subject], reads)
    end

    selectAll(reads, function(results)
        local versionSet, factionSet = {}, {}
        collectDistinct(results["versions.character"], "version", versionSet)
        collectDistinct(results["versions.account"], "version", versionSet)
        collectDistinct(results["factions"], "faction", factionSet)

        versionSet[funnels:GetVersion()] = true

        local versions, factions = table.GetKeys(versionSet), table.GetKeys(factionSet)
        table.sort(versions)
        table.sort(factions)

        local bSimulated = false
        for i = 1, #versions do
            if ( funnels:IsSimulatedVersion(versions[i]) and ( !filter.version or filter.version == versions[i] ) ) then
                bSimulated = true
            end
        end

        local report = {
            key = funnels:GetFilterKey(filter),
            bSimulated = bSimulated,
            filter = filter,
            generatedAt = os.time(),
            version = funnels:GetVersion(),
            versions = versions,
            factions = factions,
            totals = {},
            milestones = {},
            funnels = {},
            smallSample = tonumber(MARAUTH_CONFIG_FUNNELS_SMALL_SAMPLE) or 5,
            stalledDays = tonumber(MARAUTH_CONFIG_FUNNELS_STALLED_DAYS) or 14,
        }

        local cohorts, times = {}, {}

        for subject in pairs(SUBJECTS) do
            local cohort = results[subject .. ".cohort"] or {}
            for i = 1, #cohort do
                cohort[i].sid = tostring(cohort[i].sid)
            end

            cohorts[subject] = cohort
            report.totals[subject] = #cohort

            local totals = results[subject .. ".totals"] or {}
            for i = 1, #totals do
                local row = totals[i]
                report.milestones[#report.milestones + 1] = {
                    subject = subject,
                    id = row.milestone,
                    n = tonumber(row.n) or 0,
                    mean = math.floor(tonumber(row.mean) or 0),
                    min = tonumber(row.lo) or 0,
                    max = tonumber(row.hi) or 0,
                }
            end

            local subjectTimes = {}
            local stepRows = results[subject .. ".steps"] or {}

            for i = 1, #stepRows do
                local row = stepRows[i]
                local sid = tostring(row.sid)
                local seconds = tonumber(row.playTime) or 0
                local reached = subjectTimes[sid] or {}

                reached[row.milestone] = math.min(reached[row.milestone] or seconds, seconds)
                subjectTimes[sid] = reached
            end

            times[subject] = subjectTimes
        end

        for _, def in ipairs(funnels:GetFunnels()) do
            report.funnels[def.id] = funnels:BuildFunnel(def, cohorts[def.subject] or {}, times[def.subject] or {})
        end

        callback(report)
    end)
end

--- The report for a filter, from the cache when it is fresh. Requests for the same filter while it is being built all get that one build.
---@realm server
---@param filter table A normalized filter.
---@param callback fun(report: table)
function funnels:GetReport(filter, callback)
    local key = self:GetFilterKey(filter)
    local cached = self.reportCache[key]

    if ( cached and cached.expires > CurTime() ) then
        callback(cached.report)
        return
    end

    local waiting = self.reportWaiting[key]
    if ( waiting ) then
        waiting[#waiting + 1] = callback
        return
    end

    self.reportWaiting[key] = { callback }
    self:Flush()

    self:BuildReport(filter, function(report)
        funnels.reportCache[key] = { report = report, expires = CurTime() + CACHE_SECONDS }

        local callbacks = funnels.reportWaiting[key] or {}
        funnels.reportWaiting[key] = nil

        for i = 1, #callbacks do
            callbacks[i](report)
        end
    end)
end

--- Forgets every cached report, so the next request reads the database again.
---@realm server
function funnels:ClearReportCache()
    self.reportCache = {}
end

--- The full picture of one milestone for a cohort: how its play times spread, how many fall in each bracket, how often it repeats, how each balance version compares and how many records are held back as staff-given or already held when tracking began.
---@realm server
---@param subject string
---@param id string Milestone id.
---@param filter table A normalized filter.
---@param callback fun(detail: table)
function funnels:BuildMilestoneDetail(subject, id, filter, callback)
    local info = SUBJECTS[subject]
    local subjects = self:Table(info.subjects)
    local milestones = self:Table(info.milestones)
    local join = " FROM " .. milestones .. " m INNER JOIN " .. subjects .. " s ON s." .. info.key .. " = m." .. info.foreign

    local clauses, parameters = cohortClauses(subject, filter, "s.", true)
    table.insert(clauses, 1, "m.milestone = ?")
    table.insert(parameters, 1, id)

    local reads = {
        rows = {
            "SELECT m.playTime AS playTime, m.count AS count, s.version AS version" .. join .. where({ "m.bExcluded = 0", unpack(clauses) }),
            parameters,
        },
        held = {
            "SELECT COUNT(*) AS n FROM " .. milestones .. " WHERE milestone = ? AND bExcluded = 1",
            { id },
        },
    }

    self:Flush()

    selectAll(reads, function(results)
        local rows = results.rows or {}
        local times, repeats = {}, 0
        local byVersion = {}

        for i = 1, #rows do
            local row = rows[i]
            local seconds = tonumber(row.playTime) or 0
            local version = tostring(row.version or "")

            byVersion[version] = byVersion[version] or {}
            table.insert(byVersion[version], seconds)

            if ( !filter.version or version == filter.version ) then
                times[#times + 1] = seconds
                repeats = repeats + ( tonumber(row.count) or 1 )
            end
        end

        local brackets = {}
        for i = 1, #BRACKETS + 1 do
            brackets[i] = 0
        end

        for i = 1, #times do
            local hours = times[i] / 3600
            local index = #BRACKETS + 1

            for j = 1, #BRACKETS do
                if ( hours < BRACKETS[j] ) then
                    index = j
                    break
                end
            end

            brackets[index] = brackets[index] + 1
        end

        local versions = {}
        for version, values in pairs(byVersion) do
            local summary = funnels:Summarise(values)
            summary.version = version
            versions[#versions + 1] = summary
        end

        table.sort(versions, function(a, b) return a.version < b.version end)

        local held = results.held and results.held[1]
        local time = funnels:Summarise(times, true)
        local curve = funnels:GetCurve(time.sorted)
        time.sorted = nil

        callback({
            subject = subject,
            id = id,
            key = funnels:GetFilterKey(filter),
            time = time,
            curve = curve,
            brackets = brackets,
            bracketEdges = BRACKETS,
            repeats = #times > 0 and ( repeats / #times ) or 0,
            versions = versions,
            held = held and tonumber(held.n) or 0,
        })
    end)
end
