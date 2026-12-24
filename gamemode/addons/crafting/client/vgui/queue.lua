marauth.addon:Require("vgui/components")

local UI = marauth.crafting.ui
local kit = marauth.kit

---@class marauth.crafting.queue : marauth.kit.page
--- The Queue page: how full the queue is, the claim action, the work still in progress and the work waiting to be claimed. It rebuilds only when jobs come, go or change state; between those, each row follows its own job's progress.
local PAGE = {}

--- Binds the page to its tab and builds it.
---@realm client
---@param workspace Panel The `marauth.tab.crafting` panel.
function PAGE:Setup(workspace)
    self.workspace = workspace
    self.rows = {}
    self:SetColumn(false)
    self:Refresh()
end

--- What the page's structure depends on: every job's identity, state and whether it can be cancelled, and whether the player stands at the bench.
---@realm client
---@param queue table
---@return string
function PAGE:GetSignature(queue)
    local parts = { tostring(self.workspace.bStationContext) }

    for _, job in ipairs(queue) do
        parts[#parts + 1] = tostring(job.id) .. ":" .. tostring(job.status) .. ":" .. tostring(job.bCanCancel)
    end

    return table.concat(parts, ",")
end

--- Rebuilds the page when its structure changed, and otherwise hands each row its job's newest state.
---@realm client
function PAGE:Refresh()
    local queue = self.workspace.snapshot.queue or {}
    local signature = self:GetSignature(queue)

    if ( signature == self.signature ) then
        for _, job in ipairs(queue) do
            local row = self.rows[job.id]

            if ( IsValid(row) ) then
                row.job = job
                row.nextText = 0
            end
        end

        return
    end

    self.signature = signature
    self:Reset(self.bBuilt == true)
    self.bBuilt = true
    self.rows = {}
    self:Build(queue)
end

--- Builds the summary, the claim action and the two lists of work.
---@realm client
---@param queue table
function PAGE:Build(queue)
    local workspace = self.workspace
    local bStation = workspace.bStationContext
    local working, finished = {}, {}

    for _, job in ipairs(queue) do
        if ( job.status == "complete" or job.status == "refund" ) then
            finished[#finished + 1] = job
        else
            working[#working + 1] = job
        end
    end

    self:Section(marauth.language:Get("crafting.queue.title"), { trailing = marauth.language:Get("crafting.queue.count", #queue, UI.QUEUE_LIMIT) })
    self:Body(marauth.language:Get("crafting.queue.body"))

    if ( #queue == 0 ) then
        UI.Feedback(self, workspace)
        self:Empty(marauth.language:Get("crafting.queue.empty.title"), marauth.language:Get("crafting.queue.empty.body"))
        return
    end

    local bCanClaim = #finished > 0 and bStation
    local label = #finished > 0 and marauth.language:Get("crafting.queue.claim_count", #finished) or marauth.language:Get("crafting.common.claim")
    local tip = bCanClaim and marauth.language:Get("crafting.queue.claim.tip") or #finished > 0 and marauth.language:Get("crafting.queue.claim.return") or marauth.language:Get("crafting.queue.claim.none")
    local actions = self:Actions()

    kit.Action(actions, label, function()
        workspace:Claim()
    end, { bPrimary = bCanClaim, bLocked = !bCanClaim, tip = marauth.language:Get("crafting.common.claim"), tipBody = tip, wide = ScreenScale(48) })

    UI.Feedback(self, workspace)

    if ( #working > 0 ) then
        self:Section(marauth.language:Get("crafting.queue.in_progress"), { trailing = tostring(#working) })

        for _, job in ipairs(working) do
            self:AddJob(job, bStation)
        end
    end

    if ( #finished > 0 ) then
        self:Section(marauth.language:Get("crafting.queue.finished"), { trailing = tostring(#finished) })

        for _, job in ipairs(finished) do
            self:AddJob(job, bStation)
        end
    end
end

--- Docks one job row, with a cancel action while the job can still be cancelled.
---@realm client
---@param job table
---@param bStation boolean
function PAGE:AddJob(job, bStation)
    local workspace = self.workspace

    local row = self:Add("marauth.crafting.job")
    row:Dock(TOP)
    row:SetJob(job, workspace)
    kit.Stamp(self, row)

    self.rows[job.id] = row

    if ( job.status != "queued" and job.status != "running" and job.status != "paused" ) then return end

    local bCanCancel = job.bCanCancel == true and bStation
    local cancel = vgui.Create("marauth.kit.inline")
    cancel:SetAction(marauth.language:Get("crafting.common.cancel"), bCanCancel and MARAUTH_COLOR_ERROR or UI.DIM)

    cancel:SetCallback(function()
        if ( !bCanCancel ) then
            workspace:ShowFeedback(marauth.language:Get("crafting.queue.cancel.return"), MARAUTH_COLOR_WARNING)
            return
        end

        workspace:CancelJob(row.job)
    end)

    kit.Tip(cancel, marauth.language:Get("crafting.common.cancel"), bCanCancel and marauth.language:Get("crafting.queue.cancel.tip") or marauth.language:Get("crafting.queue.cancel.return"))
    row:AddTrailing(cancel)
end

vgui.Register("marauth.crafting.queue", PAGE, "marauth.kit.page")
