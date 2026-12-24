net.Receive("marauth.ecosystem.repair", function(len, client)
    local station
    if ( net.ReadBool() ) then
        station = net.ReadEntity()
    end

    local rowID = net.ReadUInt(32)

    if ( !isnumber(rowID) ) then
        return
    end

    marauth.crafting.repair:Begin(client, rowID, station)
end)

net.Receive("marauth.ecosystem.prepare", function(len, client)
    local station
    if ( net.ReadBool() ) then
        station = net.ReadEntity()
    end

    local preparationID = net.ReadString()
    local rowID = net.ReadUInt(32)

    if ( !isstring(preparationID) or !isnumber(rowID) ) then
        return
    end

    marauth.crafting.cooking:Prepare(client, station, preparationID, rowID)
end)

net.Receive("marauth.ecosystem.meal", function(len, client)
    local station
    if ( net.ReadBool() ) then
        station = net.ReadEntity()
    end

    local foodRowID = net.ReadUInt(32)

    local drinkRowID
    if ( net.ReadBool() ) then
        drinkRowID = net.ReadUInt(32)
    end

    local title = net.ReadString()

    local extraRowID
    if ( net.ReadBool() ) then
        extraRowID = net.ReadUInt(32)
    end

    if ( !isnumber(foodRowID) or (drinkRowID != nil and !isnumber(drinkRowID)) or (extraRowID != nil and !isnumber(extraRowID)) ) then
        return
    end

    marauth.crafting.cooking:ComposeMeal(client, station, foodRowID, drinkRowID, title, extraRowID)
end)

net.Receive("marauth.ecosystem.repairQuote", function(len, client)
    local station = net.ReadEntity()
    local rowID = net.ReadUInt(32)

    if ( !isnumber(rowID) ) then
        return
    end

    local bAllowed, quote, code = marauth.crafting.repair:Quote(client, rowID, station)

    net.Start("marauth.ecosystem.repairQuote")
        net.WriteEntity(station)
        net.WriteBool(bAllowed)
        net.WriteBool(quote != nil)
        if ( quote != nil ) then
            net.WriteTable(quote)
        end
        net.WriteBool(code != nil)
        if ( code != nil ) then
            net.WriteString(code)
        end
    net.Send(client)
end)
