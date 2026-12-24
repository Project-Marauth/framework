local PANEL = {}

local HOLD     = 4.5
local FADE_OUT = 1.5

local function formatHour(hour)
    if ( !isnumber(hour) ) then return nil end

    local minute = math.floor(( hour % 24 ) * 60) % 1440

    return string.format("%02d:%02d", math.floor(minute / 60), minute % 60)
end

-- Time-of-day providers in priority order; gmod_environment owns the preferred clock while StormFox2, SimpleWeather, and the host clock remain fallbacks.
local TIME_PROVIDERS = {
    function()
        if ( !istable(ENV) or !istable(ENV.timeofday) or !isfunction(ENV.timeofday.GetTime) ) then return nil end

        return formatHour(ENV.timeofday.GetTime())
    end,
    function()
        if ( !istable(StormFox2) or !istable(StormFox2.Time) or !isfunction(StormFox2.Time.Get) ) then return nil end

        local minute = StormFox2.Time.Get()

        return isnumber(minute) and formatHour(minute / 60) or nil
    end,
    function()
        if ( !istable(SW) or !isnumber(SW.Time) ) then return nil end

        return formatHour(SW.Time)
    end,
}

local function resolveTime()
    for i = 1, #TIME_PROVIDERS do
        local displayTime = TIME_PROVIDERS[i]()
        if ( isstring(displayTime) ) then return displayTime end
    end

    return os.date("%H:%M")
end

function PANEL:Init()
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:SetZPos(30000)

    self.activeTimers = {}
    self.startAt      = CurTime()
end

--- Spawn a panel-scoped timer that auto-cleans on remove.
---@realm client
---@param delay number Seconds before fire.
---@param reps number Repetitions; 1 for one-shot, 0 for infinite.
---@param cb function Called with the panel as its sole argument.
function PANEL:CreateTimer(delay, reps, cb)
    local id = "marauth.zone.label." .. tostring(self) .. "." .. tostring(#self.activeTimers + 1)
    self.activeTimers[#self.activeTimers + 1] = id

    timer.Create(id, delay, reps, function()
        if ( !IsValid(self) ) then
            timer.Remove(id)
            return
        end

        cb(self)
    end)
end

function PANEL:OnRemove()
    for i = 1, #self.activeTimers do
        timer.Remove(self.activeTimers[i])
    end

    if ( self.onFinished ) then self.onFinished() end
end

--- Registers a callback invoked once when the label panel is removed.
---@realm client
---@param cb function Callback run on panel removal.
function PANEL:SetOnFinished(cb)
    self.onFinished = cb
end

local LEFT_MARGIN = ScreenScaleH(12)

--- Constructs the title and time text children, positioned above the chatbox and initially hidden.
---@realm client
function PANEL:Build()
    local zone = self.zone

    local _, chatY = chat.GetChatBoxPos()

    local x    = LEFT_MARGIN
    local y    = chatY - draw.GetFontHeight(self.titleFont or "marauth.zone.title") - draw.GetFontHeight("marauth.zone.time") - ScreenScale(1)

    self.title = self:Add("marauth.text")
    self.title:SetFont(self.titleFont or "marauth.zone.title")
    self.title:SetText(hook.Run("GetZoneTitle", self, zone) or zone.name or "")
    self.title:SetTextColor(zone.color or self.titleColor or MARAUTH_COLOR_WHITE)
    self.title:SetExpensiveShadow(1, MARAUTH_COLOR_BLACK_70)
    self.title:SetPos(x, y)
    self.title:SetAlpha(0)

    self.time = self:Add("marauth.text")
    self.time:SetFont("marauth.zone.time")
    self.displayTime = tostring(hook.Run("GetZoneTime", self, zone) or resolveTime())
    self.time:SetText(self.displayTime)
    self.time:SetTextColor(self.timeColor or MARAUTH_COLOR_WHITE_60)
    self.time:SetExpensiveShadow(1, MARAUTH_COLOR_BLACK_70)
    self.time:SetPos(x, y + self.title:GetTall() + ScreenScale(1))
    self.time:SetAlpha(0)
end

local CHAR_INTERVAL = 0.08

--- Plays the select sound and types out the zone name then the time character-by-character, scheduling the fade-out after the hold delay.
---@realm client
function PANEL:SchedulePlayback()
    if ( marauth.option:Get("zones.ui.sound", true) ) then
        surface.PlaySound("marauth/ui/pano_select_01.ogg")
    end

    local fullName = self.zone.name or ""
    local charCount = #fullName

    if ( IsValid(self.title) ) then
        self.title:SetText("")
        self.title:SetAlpha(255)
        self.title:SizeToContents()
    end

    if ( IsValid(self.time) ) then
        self.time:SetText("")
        self.time:SetAlpha(255)
        self.time:SizeToContents()
    end

    local fullTime  = self.displayTime or resolveTime()
    local nameDelay = charCount * CHAR_INTERVAL
    local timeDelay = nameDelay + #fullTime * CHAR_INTERVAL

    self:CreateTimer(CHAR_INTERVAL, charCount, function(panel)
        if ( !marauth.client or !IsValid(panel.title) ) then return end

        local idx = #panel.title:GetText() + 1
        panel.title:SetText(fullName:sub(1, idx))
        panel.title:SizeToContents()

        marauth.client:EmitSound(MARAUTH_SOUNDS_DOSSIER_TEXT[math.random(#MARAUTH_SOUNDS_DOSSIER_TEXT)], 75, 100, 0.5, CHAN_STATIC)

        if ( idx == charCount ) then
            panel:CreateTimer(CHAR_INTERVAL, #fullTime, function(p)
                if ( !IsValid(p.time) ) then return end

                local tidx = #p.time:GetText() + 1
                p.time:SetText(fullTime:sub(1, tidx))
                p.time:SizeToContents()

                marauth.client:EmitSound(MARAUTH_SOUNDS_DOSSIER_TEXT[math.random(#MARAUTH_SOUNDS_DOSSIER_TEXT)], 75, 100, 0.5, CHAN_STATIC)
            end)
        end
    end)

    self:CreateTimer(timeDelay + HOLD, 1, function(panel)
        panel:BeginFadeOut()
    end)
end

--- Fades the title and time text out and removes the panel once the fade completes.
---@realm client
function PANEL:BeginFadeOut()
    if ( IsValid(self.title) ) then self.title:AlphaTo(0, FADE_OUT, 0) end
    if ( IsValid(self.time) ) then self.time:AlphaTo(0, FADE_OUT, 0) end

    self:CreateTimer(FADE_OUT + 0.05, 1, function(panel)
        panel:Remove()
    end)
end

--- Assigns the zone and options, builds the panel, runs the style hook, and starts the playback animation.
---@realm client
---@param zone table Zone data to display.
---@param opts? table Optional display options.
function PANEL:SetZoneData(zone, opts)
    self.zone = zone
    self.opts = opts or {}
    self:Build()

    hook.Run("marauth.zone.LabelStyle", self, zone)

    self:SchedulePlayback()
end

vgui.Register("marauth.zone.label", PANEL, "EditablePanel")
