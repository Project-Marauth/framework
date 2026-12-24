marauth.gathering.stock = marauth.gathering.stock or {}

net.Receive("marauth.gathering.stock", function()
    local node = net.ReadEntity()
    local amount = net.ReadUInt(32)
    local maximum = net.ReadUInt(32)

    if ( !IsValid(node) or !isnumber(amount) or !isnumber(maximum) ) then
        return
    end

    marauth.gathering.stock[node] = {amount = amount, maximum = maximum}
    hook.Run("OnGatheringStockChanged", node, amount, maximum)
end)

net.Receive("marauth.ecosystem.repairQuote", function()
    local station = net.ReadEntity()
    local bAllowed = net.ReadBool()

    local quote
    if ( net.ReadBool() ) then
        quote = net.ReadTable()
    end

    local code
    if ( net.ReadBool() ) then
        code = net.ReadString()
    end

    hook.Run("OnCraftingRepairQuoted", station, bAllowed, quote, code)
end)
