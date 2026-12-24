--- How the Funnels section talks to the server. Three network strings carry it: a report request, a milestone request, and the two answers. The cohort filter is written field by field, so the server never reads a table a client made up. Reports go back packed with sfs and are compressed only when they would not fit in one message otherwise.
---@realm shared

local funnels = marauth.funnels

MARAUTH_FUNNELS_NET_REQUEST = "marauth.funnels.request"
MARAUTH_FUNNELS_NET_REPORT = "marauth.funnels.report"
MARAUTH_FUNNELS_NET_MILESTONE = "marauth.funnels.milestone"

-- The most a packed answer may take, kept under the engine's 64 KB limit on one message.
local PACKED_LIMIT = 60000

if ( SERVER ) then
    util.AddNetworkString(MARAUTH_FUNNELS_NET_REQUEST)
    util.AddNetworkString(MARAUTH_FUNNELS_NET_REPORT)
    util.AddNetworkString(MARAUTH_FUNNELS_NET_MILESTONE)
end

--- Writes a cohort filter into the message being built.
---@realm shared
---@param filter table `{ version?, faction?, bStaff?, bEarlier? }`
function funnels:WriteFilter(filter)
    filter = istable(filter) and filter or {}

    net.WriteString(isstring(filter.version) and filter.version or "")
    net.WriteString(isstring(filter.faction) and filter.faction or "")
    net.WriteBool(filter.bStaff == true)
    net.WriteBool(filter.bEarlier == true)
end

--- Reads a cohort filter written by `WriteFilter` and normalizes it, so anything a client sends is checked before it reaches a query.
---@realm shared
---@return table filter A normalized filter.
function funnels:ReadFilter()
    local version = net.ReadString()
    local faction = net.ReadString()
    local bStaff = net.ReadBool()
    local bEarlier = net.ReadBool()

    return self:NormalizeFilter({ version = version, faction = faction, bStaff = bStaff, bEarlier = bEarlier })
end

--- Packs a table for sending: sfs, compressed when it would not fit otherwise.
---@realm shared
---@param data table
---@return string|nil packed Nil when it cannot be packed or is too large even compressed.
---@return boolean bCompressed
function funnels:Pack(data)
    local packed = sfs.encode(data)
    if ( !isstring(packed) ) then return nil, false end

    if ( #packed <= PACKED_LIMIT ) then return packed, false end

    packed = util.Compress(packed)
    if ( !isstring(packed) or #packed > PACKED_LIMIT ) then return nil, true end

    return packed, true
end

--- Writes an answer packed by `Pack` into the message being built.
---@realm shared
---@param packed string
---@param bCompressed boolean
function funnels:WritePacked(packed, bCompressed)
    net.WriteBool(bCompressed == true)
    net.WriteUInt(#packed, 16)
    net.WriteData(packed, #packed)
end

--- Reads an answer written by `WritePacked`.
---@realm shared
---@return table|nil data Nil when it does not decode to a table.
function funnels:ReadPacked()
    local bCompressed = net.ReadBool()
    local packed = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        packed = util.Decompress(packed)
    end

    if ( !isstring(packed) ) then return nil end

    local data = sfs.decode(packed)

    return istable(data) and data or nil
end
