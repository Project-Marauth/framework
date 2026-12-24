-- Bytes after which a transfer continues in another message. One label adds little more than `MARAUTH_EDITOR_TEXT_MAX_LENGTH` past it, which stays well below the 64 KB limit.
local PAGE_BYTES = 30000

-- When each player may request the labels again. Weak keys drop players who left.
marauth.editorText.nextRequest = marauth.editorText.nextRequest or setmetatable({}, { __mode = "k" })

--- Reads one color channel, refusing anything outside 0 to 255.
---@realm server
---@param value string|nil
---@return number|nil channel
local function parseChannel(value)
    local channel = tonumber(value)
    if ( !channel or !( channel >= 0 and channel <= 255 ) ) then return nil end

    return math.floor(channel)
end

--- Reads an "R G B" value, white when it is missing or malformed.
---@realm server
---@param value string|nil
---@return Color color
local function parseColor(value)
    local r, g, b = string.match(value or "", "^%s*(%S+)%s+(%S+)%s+(%S+)%s*$")
    r, g, b = parseChannel(r), parseChannel(g), parseChannel(b)
    if ( !r or !g or !b ) then return Color(255, 255, 255) end

    return Color(r, g, b)
end

--- Adds a label from the keyvalues of an `editor_text` entity. Labels without text, and sizes that are zero, negative, not a number or infinite, are skipped.
---@realm server
---@param keys table<string, string> Raw keyvalues by lower-case key.
---@param position Vector Where the baseline of the first line starts.
---@param angles Angle How the text is turned.
---@return boolean bAdded
function marauth.editorText:AddLabel(keys, position, angles)
    local text = string.gsub(keys.message or "", "\\n", "\n")
    if ( string.Trim(text) == "" ) then return false end

    local size = tonumber(keys.textsize) or MARAUTH_EDITOR_TEXT_DEFAULT_SIZE
    if ( !( size > 0 and size <= MARAUTH_EDITOR_TEXT_MAX_SIZE ) ) then return false end

    self.labels[#self.labels + 1] = {
        text = string.sub(text, 1, MARAUTH_EDITOR_TEXT_MAX_LENGTH),
        size = size,
        color = parseColor(keys.color),
        position = position,
        angles = angles,
    }

    return true
end

--- Forgets every label. Runs before a map cleanup, which spawns the map's labels again.
---@realm server
function marauth.editorText:ClearLabels()
    self.labels = {}
end

--- Writes one label into the current message. Positions and angles go as floats, because `net.WriteVector` rounds them and wraps past 16384 units.
---@realm server
---@param label table
local function writeLabel(label)
    local position = label.position
    local angles = label.angles
    local color = label.color

    net.WriteString(label.text)
    net.WriteFloat(label.size)
    net.WriteUInt(color.r, 8)
    net.WriteUInt(color.g, 8)
    net.WriteUInt(color.b, 8)
    net.WriteFloat(position.x)
    net.WriteFloat(position.y)
    net.WriteFloat(position.z)
    net.WriteFloat(angles.p)
    net.WriteFloat(angles.y)
    net.WriteFloat(angles.r)
end

--- Sends every label to a player, over as many messages as they need. Each message says whether it starts the transfer and whether it ends it, and a map without labels still sends one.
---@realm server
---@param client Player
function marauth.editorText:SendLabels(client)
    local labels = self.labels
    local count = #labels
    local index = 1

    repeat
        net.Start("marauth.editorText.labels")
            net.WriteBool(index == 1)

            while ( index <= count and net.BytesWritten() < PAGE_BYTES ) do
                net.WriteBool(true)
                writeLabel(labels[index])
                index = index + 1
            end

            net.WriteBool(false)
            net.WriteBool(index > count)
        net.Send(client)
    until ( index > count )
end

--- Answers a player's request for the labels. The privilege is checked every time, since a request can be sent without the command.
---@realm server
---@param client Player
---@return boolean bSent
function marauth.editorText:HandleRequest(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( !client:HasPrivilege(MARAUTH_PRIV_EDITOR_TEXT) ) then return false end

    local now = CurTime()
    if ( now < ( self.nextRequest[client] or 0 ) ) then return false end

    self.nextRequest[client] = now + MARAUTH_EDITOR_TEXT_REQUEST_COOLDOWN
    self:SendLabels(client)

    return true
end
