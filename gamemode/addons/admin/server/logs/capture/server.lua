--- Records the server itself: what it loaded, what failed and when it stops. These are the records staff most need when something has gone wrong, so none of them depends on a player being around.
---@realm server

local logs = marauth.admin.logs

local SCHEMA_THROTTLE = 60
local FAILURE_THROTTLE = 60

--- Records the schema finishing its load. Autorefresh runs this again, so one load is only recorded once a minute.
---@realm server
function logs:OnSchemaLoadedLogged()
    if ( !self:Throttle("schema_loaded", SCHEMA_THROTTLE) ) then return end

    self:Add("schema_loaded", { schema = tostring(SCHEMA and SCHEMA.name or engine.ActiveGamemode()) })
end

--- Records a server-wide setting changing.
---@realm server
---@param key string
---@param value any
---@param previous any
---@param staff Player|nil
function logs:OnSettingChangedLogged(key, value, previous, staff)
    local payload = self:StaffRecord(staff)
    payload.key = tostring(key)
    payload.from = tostring(previous)
    payload.to = tostring(value)
    self:Add("config_changed", payload)
end

--- Records a database failure. Only the stage is kept: the driver's own text can name the host and account, and a failed write can quote what it was writing.
---@realm server
---@param stage string
function logs:RecordDatabaseFailure(stage)
    if ( !self:Throttle("database_failed:" .. stage, FAILURE_THROTTLE) ) then return end

    self:Add("database_failed", { stage = stage })
end

--- Records the server stopping, which also happens on every map change, then writes it and everything still collecting before the timers stop. Whichever of this and the storage's own shutdown runs first, the second finds nothing left to write.
---@realm server
function logs:OnShutdownLogged()
    self:Add("server_shutdown", { map = game.GetMap(), players = #player.GetHumans() })
    self:FinishPending()
end

logs:Listen("InitPostEntity", "server.map", function()
    logs:Add("map_loaded", { map = game.GetMap() })
end)

logs:Listen("OnSchemaLoaded", "server.schema", function()
    logs:OnSchemaLoadedLogged()
end)

logs:Listen("OnServerSettingChanged", "server.setting", function(key, value, previous, staff)
    logs:OnSettingChangedLogged(key, value, previous, staff)
end)

logs:Listen("DatabaseConnectionFailed", "server.database.connection", function()
    logs:RecordDatabaseFailure("connection")
end)

logs:Listen("OnDatabaseTablesFailed", "server.database.tables", function()
    logs:RecordDatabaseFailure("tables")
end)

logs:Listen("OnDatabaseBatchFailed", "server.database.save", function()
    logs:RecordDatabaseFailure("save")
end)

logs:Listen("ShutDown", "server.shutdown", function()
    logs:OnShutdownLogged()
end)
