

properties.Add( "marauth.property.player", {
	MenuLabel = "[Marauth]", -- Name to display on the context menu
	Order = 9999, -- The order to display this property relative to other properties
	MenuIcon = "marauth/ui/logo.png", -- The icon to display next to the property

	Filter = function( self, entity, client ) -- A function that determines whether an entity is valid for this property
        -- TODO: Replace with CAMI
        if ( !client:IsAdmin() ) then return end
		if ( !IsValid( entity ) or !entity:IsPlayer() ) then return false end
		if ( !gamemode.Call( "CanProperty", client, "marauth.property.player", entity ) ) then return false end

		return true
	end,
	Action = function(self, entity) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( entity )
		self:MsgEnd()
	end,
	Receive = function( self, length, client ) -- The action to perform upon using the property ( Serverside )
		local entity = net.ReadEntity()

		if ( !properties.CanBeTargeted( entity, client ) ) then return end
		if ( !self:Filter( entity, client ) ) then return end
	end,
    MenuOpen = function(self, option, entity, trace)
        option.m_Image:SetImageColor(MARAUTH_COLOR_COMBINE_RED)

        local subMenu = option:AddSubMenu()

        local optionStats = subMenu:AddOption(marauth.language:Get("admin.shared.property.stats"))
        local statsSubMenu = optionStats:AddSubMenu()

        statsSubMenu:AddOption(marauth.language:Get("admin.shared.property.stat.health.option"), function()
            Derma_StringRequest(marauth.language:Get("admin.shared.property.stat.health.title"), marauth.language:Get("admin.shared.property.stat.health.prompt"), "100", function(value)
                marauth.command:Send("/sethealth \"" .. (entity:IsBot() and entity:SteamName() or entity:SteamID64() ) .. "\" " .. value)
            end, _, marauth.language:Get("admin.shared.property.apply"), marauth.language:Get("admin.shared.property.cancel"))
        end)

        statsSubMenu:AddOption(marauth.language:Get("admin.shared.property.stat.armor.option"), function()
            Derma_StringRequest(marauth.language:Get("admin.shared.property.stat.armor.title"), marauth.language:Get("admin.shared.property.stat.armor.prompt"), "100", function(value)
                marauth.command:Send("/setarmor \"" .. (entity:IsBot() and entity:SteamName() or entity:SteamID64() ) .. "\" " .. value)
            end, _, marauth.language:Get("admin.shared.property.apply"), marauth.language:Get("admin.shared.property.cancel"))
        end)

        statsSubMenu:AddOption(marauth.language:Get("admin.shared.property.stat.hunger.option"), function()
            Derma_StringRequest(marauth.language:Get("admin.shared.property.stat.hunger.title"), marauth.language:Get("admin.shared.property.stat.hunger.prompt"), "100", function(value)
                marauth.command:Send("/sethunger \"" .. (entity:IsBot() and entity:SteamName() or entity:SteamID64() ) .. "\" " .. value)
            end, _, marauth.language:Get("admin.shared.property.apply"), marauth.language:Get("admin.shared.property.cancel"))
        end)

        statsSubMenu:AddOption(marauth.language:Get("admin.shared.property.stat.thirst.option"), function()
            Derma_StringRequest(marauth.language:Get("admin.shared.property.stat.thirst.title"), marauth.language:Get("admin.shared.property.stat.thirst.prompt"), "100", function(value)
                marauth.command:Send("/setthirst \"" .. (entity:IsBot() and entity:SteamName() or entity:SteamID64() ) .. "\" " .. value)
            end, _, marauth.language:Get("admin.shared.property.apply"), marauth.language:Get("admin.shared.property.cancel"))
        end)

        statsSubMenu:AddOption(marauth.language:Get("admin.shared.property.stat.energy.option"), function()
            Derma_StringRequest(marauth.language:Get("admin.shared.property.stat.energy.title"), marauth.language:Get("admin.shared.property.stat.energy.prompt"), "100", function(value)
                marauth.command:Send("/setenergy \"" .. (entity:IsBot() and entity:SteamName() or entity:SteamID64() ) .. "\" " .. value)
            end, _, marauth.language:Get("admin.shared.property.apply"), marauth.language:Get("admin.shared.property.cancel"))
        end)

        local optionCharacter = subMenu:AddOption(marauth.language:Get("admin.shared.property.character"))


        local charSubMenu = optionCharacter:AddSubMenu()

        local setFactions = charSubMenu:AddOption(marauth.language:Get("admin.shared.property.set_faction"))
        local factionSubMenu = setFactions:AddSubMenu()

        for k, v in ipairs(marauth.faction.indices) do
            factionSubMenu:AddOption(marauth.language:Translate(v.name), function()
                marauth.command:Send("/setcharfaction \"" .. (entity:IsBot() and entity:SteamName() or entity:SteamID64() ) .. "\" " .. v.name)
            end)
        end

        local setClass = charSubMenu:AddOption(marauth.language:Get("admin.shared.property.set_class"))
        local classSubMenu = setClass:AddSubMenu()

        local localTeam = entity:Team()
        for k, v in ipairs(marauth.class.indices) do
            if ( v.faction == localTeam ) then
                classSubMenu:AddOption(marauth.language:Translate(v.name), function()
                    marauth.command:Send("/setcharclass \"" .. (entity:IsBot() and entity:SteamName() or entity:SteamID64() ) .. "\" " .. v.name)
                end)
            end
        end

        local moderation = marauth.admin.moderation
        if ( !istable(moderation) or entity:IsBot() or !marauth.admin:CanAccessSection(LocalPlayer(), "records") ) then return end

        subMenu:AddSpacer()
        subMenu:AddOption(marauth.language:Get("admin.shared.property.records"), function()
            moderation:OpenRecords(entity:SteamID64())
        end)

        local moderateMenu = subMenu:AddSubMenu(marauth.language:Get("admin.shared.property.moderate"))
        local person = { steamID64 = entity:SteamID64(), name = entity:SteamName() }

        for _, item in ipairs(moderation:GetKinds()) do
            if ( !moderation:CanIssue(LocalPlayer(), item.id) ) then continue end

            moderateMenu:AddOption(marauth.language:Translate(item.def.name), function()
                moderation:OpenIssueDialog(person, item.id)
            end)
        end
    end
} )
