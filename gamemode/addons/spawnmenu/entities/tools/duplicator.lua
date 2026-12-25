--- Duplicator stool ported from `sandbox/entities/weapons/gmod_tool/stools/duplicator.lua` (+ the duplicator/{arming,transport,icon}.lua siblings). Three messages, registered in the addon's `server/network_strings.lua`: `duplicator.copied` (server -> client, dupe metadata after Copy), `duplicator.transport` (server -> client, dupe blob chunks for saving), `duplicator.arm` (client -> server, arming a saved dupe via multi-chunk upload).
---@realm shared

TOOL.Category = "Construction"
TOOL.Name     = "#tool.duplicator.name"

TOOL.Information = {
    { name = "left" },
    { name = "right" },
}

cleanup.Register( "duplicates" )

local DUPE_SEND_SIZE = 60000

-- Bounds on a client-driven arming upload. `DUPE_MAX_TOTAL_SIZE` matches the 5 MiB ceiling the decompressor is already given, so a transfer that could never decompress anyway is refused before the server has to hold it; `DUPE_MAX_PARTS` is the chunk count that ceiling implies, rounded up.
local DUPE_MAX_TOTAL_SIZE = 5242880
local DUPE_MAX_PARTS = math.ceil( DUPE_MAX_TOTAL_SIZE / DUPE_SEND_SIZE )

-- ---------------------------------------------------------------------------
-- Position fixup (paste flush against surfaces, similar to sandbox/commands.lua)
-- ---------------------------------------------------------------------------
local function fixupDupePos( pos, ang, ply, mins, maxs )
    local endposD = LocalToWorld( mins, Angle( 0, 0, 0 ), pos, ang )
    local tr_down = util.TraceLine( {
        start = pos,
        endpos = endposD,
        filter = ply,
    } )

    local endposU = LocalToWorld( maxs, Angle( 0, 0, 0 ), pos, ang )
    local tr_up = util.TraceLine( {
        start = pos,
        endpos = endposU,
        filter = ply,
    } )

    if ( tr_up.Hit and tr_down.Hit ) then return pos end
    if ( tr_down.Hit ) then return pos + ( tr_down.HitPos - endposD ) end
    if ( tr_up.Hit ) then return pos + ( tr_up.HitPos - endposU ) end

    return pos
end

local function TryFixDupePosition( pos, ang, ply, mins, maxs )
    pos = fixupDupePos( pos, ang, ply, Vector( mins.x, 0, 0 ), Vector( maxs.x, 0, 0 ) )
    pos = fixupDupePos( pos, ang, ply, Vector( 0, mins.y, 0 ), Vector( 0, maxs.y, 0 ) )
    pos = fixupDupePos( pos, ang, ply, Vector( mins.x, mins.y, 0 ), Vector( maxs.x, maxs.y, 0 ) )
    pos = fixupDupePos( pos, ang, ply, Vector( maxs.x, mins.y, 0 ), Vector( mins.x, maxs.y, 0 ) )

    return pos
end

--- Computes the world position to paste a dupe at, dropping it to the traced surface and flushing it against nearby geometry.
---@realm server
---@param ply Player Player performing the paste.
---@param trace table Tool trace result the paste is anchored to.
---@param mins Vector Local mins of the dupe bounding box.
---@param maxs Vector Local maxs of the dupe bounding box.
---@param ang Angle Spawn angle applied to the dupe.
---@return Vector position World position to spawn the dupe at.
function TOOL:GeneratePastePosition( ply, trace, mins, maxs, ang )
    local SpawnCenter = trace.HitPos

    if ( trace.HitNormal:Dot( -vector_up ) > 0.7 ) then
        SpawnCenter.z = SpawnCenter.z - maxs.z
    else
        SpawnCenter.z = SpawnCenter.z - mins.z
    end

    SpawnCenter = TryFixDupePosition( SpawnCenter, ang, ply, mins, maxs )

    return SpawnCenter
end

-- ---------------------------------------------------------------------------
-- PASTE (left click)
-- ---------------------------------------------------------------------------
--- Pastes the owner's currently armed/copied dupe into the world at the trace position.
---@realm shared
---@param trace table Tool trace result.
---@return boolean success True if the paste was performed (or, clientside, a dupe is selected).
---@return Entity? entity Unused.
function TOOL:LeftClick( trace )
    if ( CLIENT ) then return self.CurrentDupeName != nil end

    local dupe = self:GetOwner().CurrentDupe
    if ( !dupe ) then return false end

    local SpawnAngle = self:GetOwner():EyeAngles()
    SpawnAngle.pitch = 0
    SpawnAngle.roll = 0

    local SpawnCenter = self:GeneratePastePosition( self:GetOwner(), trace, dupe.Mins, dupe.Maxs, SpawnAngle )

    duplicator.SetLocalPos( SpawnCenter )
    duplicator.SetLocalAng( SpawnAngle )

    DisablePropCreateEffect = true
        local Ents = duplicator.Paste( self:GetOwner(), dupe.Entities, dupe.Constraints )
    DisablePropCreateEffect = nil

    duplicator.SetLocalPos( vector_origin )
    duplicator.SetLocalAng( angle_zero )

    undo.Create( "Duplicator" )

        for _, ent in pairs( Ents ) do
            undo.AddEntity( ent )
        end

        for _, ent in pairs( Ents ) do
            self:GetOwner():AddCleanup( "duplicates", ent )
        end

        undo.SetPlayer( self:GetOwner() )
        undo.SetCustomUndoText( "Undone #undo.duplication" )
    undo.Finish( "#undo.duplication (" .. tostring( table.Count( Ents ) ) ..  ")" )

    return true
end

-- ---------------------------------------------------------------------------
-- COPY (right click) — sends the dupe metadata to the client.
-- ---------------------------------------------------------------------------
--- Copies the traced entity (and its constraints) into the owner's current dupe and sends the metadata to the client.
---@realm shared
---@param trace table Tool trace result; the entity under the trace is copied.
---@return boolean success True if a dupe was copied (or, clientside, the click is accepted).
function TOOL:RightClick( trace )
    if ( !IsValid( trace.Entity ) ) then return false end
    if ( CLIENT ) then return true end

    duplicator.SetLocalPos( trace.HitPos )
    duplicator.SetLocalAng( Angle( 0, self:GetOwner():EyeAngles().yaw, 0 ) )

    local Dupe = duplicator.Copy( trace.Entity )

    duplicator.SetLocalPos( vector_origin )
    duplicator.SetLocalAng( angle_zero )

    if ( !Dupe ) then return false end

    local addons = Dupe.RequiredAddons or {}

    local recipients = self:GetOwner()

    local mins = -- bCanSave
        Dupe.Mins

    local entCount = table.Count( Dupe.Entities )
    local conCount = table.Count( Dupe.Constraints )

    net.Start("marauth.duplicator.copied")
        net.WriteBool(true)
        net.WriteVector(mins)
        net.WriteVector(Dupe.Maxs)
        net.WriteString("#duplicator.dupe_unsaved")
        net.WriteUInt(entCount, 32)
        net.WriteType(addons)
        net.WriteUInt(conCount, 32)
    net.Send(recipients)

    self:GetOwner().CurrentDupeArmed = false
    self:GetOwner().CurrentDupe = Dupe

    return true
end

-- ---------------------------------------------------------------------------
-- ARMING (client uploads a saved dupe to the server)
-- ---------------------------------------------------------------------------
if ( CLIENT ) then
    local LastDupeArm = 0
    concommand.Add( "dupe_arm", function( ply, cmd, arg )
        if ( !arg[ 1 ] ) then return end

        local dupeName = tostring( arg[ 1 ] )

        if ( LastDupeArm > CurTime() and !game.SinglePlayer() ) then ply:ChatAddText( "@spawnmenu.dupe.wait" ) return end

        LastDupeArm = CurTime() + 1

        local res, msg = hook.Run( "CanArmDupe", ply )
        if ( res == false ) then ply:ChatAddText( msg or "@spawnmenu.dupe.refused_load" ) return end

        local dupe = engine.OpenDupe( dupeName )
        if ( !dupe ) then ply:ChatAddText( marauth.language:Pack("spawnmenu.dupe.load_error", dupeName) ) return end

        local uncompressed = util.Decompress( dupe.data, 5242880 )
        if ( !uncompressed ) then ply:ChatAddText( "@spawnmenu.dupe.corrupt" ) return end

        local length = dupe.data:len()
        local parts = math.ceil( length / DUPE_SEND_SIZE )

        local start = 0
        for i = 1, parts do
            local endbyte = math.min( start + DUPE_SEND_SIZE, length )
            local size = endbyte - start
            local chunk = dupe.data:sub( start + 1, endbyte + 1 )
            local finalName = ( i == parts ) and dupeName:sub( 1, 128 ) or ""

            net.Start("marauth.duplicator.arm")
                net.WriteUInt(i, 16)
                net.WriteUInt(parts, 16)
                net.WriteUInt(size, 16)
                net.WriteUInt(#chunk, 16)
                net.WriteData(chunk, #chunk)
                net.WriteString(finalName)
            net.SendToServer()

            start = endbyte
        end
    end, nil, "Arm a dupe", { FCVAR_DONTRECORD } )
end

if ( SERVER ) then
    -- bNoDelay: chunked transfer needs to flow at full speed; the per-(steamID64, message) cooldown would throttle it.
    --- Receives a chunk of an arming dupe upload from a client, reassembling and validating the dupe once the final chunk arrives.
    ---@realm server
    ---@param client Player Player uploading the dupe.
    ---@param part number Index of this chunk (1-based).
    ---@param total number Total number of chunks in the upload.
    ---@param size number Byte length of this chunk.
    ---@param chunk string Raw chunk payload.
    ---@param finalName string Dupe name, only present on the final chunk.
    net.Receive("marauth.duplicator.arm", function(len, client)
        local part = net.ReadUInt(16)
        local total = net.ReadUInt(16)
        local size = net.ReadUInt(16)
        local chunk = net.ReadData(net.ReadUInt(16))
        local finalName = net.ReadString()

        if ( !marauth.util:IsValidPlayer( client ) or !client:HasPrivilege( MARAUTH_PRIV_TOOLGUN ) ) then return end
        if ( !isnumber( part ) or !isnumber( total ) or !isnumber( size ) ) then return end
        if ( !isstring( chunk ) or size > DUPE_SEND_SIZE ) then return end

        -- The upload is reassembled into a table keyed by the client's own chunk index, so `part` and `total` are the only things standing between a normal transfer and one that never ends. Without these tests a client could stream chunks forever under ever-rising indices, never send the `part == total` that closes the transfer, and grow a server-side buffer without limit - the rate limit below never fires, because it only ever guarded the final chunk. Whole numbers inside the declared run, a plausible `total`, and a ceiling on the reassembled size together bound what one player can make the server hold.
        if ( part != math.floor( part ) or total != math.floor( total ) ) then return end
        if ( part < 1 or total < 1 or part > total or total > DUPE_MAX_PARTS ) then return end

        local res, msg = hook.Run( "CanArmDupe", client )
        if ( res == false ) then client:ChatAddText( msg or "@spawnmenu.dupe.blocked" ) return end

        -- Armed on the first chunk rather than the last, so a client that deliberately never finishes a transfer still cannot immediately start another one.
        if ( ( client.LastDupeArm or 0 ) > CurTime() and !game.SinglePlayer() ) then
            ServerLog( tostring( client ) .. " tried to arm a dupe too quickly!\n" )
            client.CurrentDupeBuffer = nil
            client.CurrentDupeBufferSize = nil
            return
        end

        client.CurrentDupeBuffer = client.CurrentDupeBuffer or {}
        client.CurrentDupeBufferSize = ( client.CurrentDupeBufferSize or 0 ) - #( client.CurrentDupeBuffer[ part ] or "" ) + #chunk

        if ( client.CurrentDupeBufferSize > DUPE_MAX_TOTAL_SIZE ) then
            ServerLog( tostring( client ) .. " sent an oversized dupe upload, dropping it.\n" )
            client.CurrentDupeBuffer = nil
            client.CurrentDupeBufferSize = nil
            client:ChatAddText( "@spawnmenu.dupe.too_large" )
            return
        end

        client.CurrentDupeBuffer[ part ] = chunk

        if ( part != total ) then return end

        local buffer = client.CurrentDupeBuffer
        client.CurrentDupeBuffer = nil
        client.CurrentDupeBufferSize = nil

        for i = 1, total do
            if ( !buffer[ i ] ) then return end
        end

        local data = table.concat( buffer, "", 1, total )

        client.LastDupeArm = CurTime() + 1

        ServerLog( tostring( client ) .. " is arming a dupe, size: " .. data:len() .. "\n" )

        local uncompressed = util.Decompress( data, 5242880 )
        if ( !uncompressed ) then
            client:ChatAddText( "@spawnmenu.dupe.decompress_failed" )
            return
        end

        local Dupe = util.JSONToTable( uncompressed )
        if ( !istable( Dupe ) ) then return end
        if ( !istable( Dupe.Constraints ) ) then return end
        if ( !istable( Dupe.Entities ) ) then return end
        if ( !isvector( Dupe.Mins ) ) then return end
        if ( !isvector( Dupe.Maxs ) ) then return end

        client.CurrentDupeArmed = true
        client.CurrentDupe = Dupe

        client:ConCommand( "gmod_tool duplicator" )

        local mins = -- bCanSave
            Dupe.Mins

        local entCount = table.Count( Dupe.Entities )
        local conCount = table.Count( Dupe.Constraints )

        net.Start("marauth.duplicator.copied")
            net.WriteBool(false)
            net.WriteVector(mins)
            net.WriteVector(Dupe.Maxs)
            net.WriteString(isstring( finalName ) and finalName or "")
            net.WriteUInt(entCount, 32)
            net.WriteType(Dupe.RequiredAddons or {})
            net.WriteUInt(conCount, 32)
        net.Send(client)
    end)
end

-- ---------------------------------------------------------------------------
-- TRANSPORT (server streams a saved dupe down for the client to write to disk)
-- ---------------------------------------------------------------------------
if ( SERVER ) then
    concommand.Add( "dupe_save", function( ply, cmd, arg )
        if ( !IsValid( ply ) ) then return end
        if ( !ply.CurrentDupe ) then return end
        if ( ply.CurrentDupeArmed ) then return end

        if ( ply.m_NextDupeSave and ply.m_NextDupeSave > CurTime() and !game.SinglePlayer() ) then
            ServerLog( tostring( ply ) .. " tried to save a dupe too quickly!\n" )
            return
        end

        ply.m_NextDupeSave = CurTime() + 1

        local json = util.TableToJSON( ply.CurrentDupe )
        local compressed = util.Compress( json )
        local length = compressed:len()
        local parts = math.ceil( length / DUPE_SEND_SIZE )

        ServerLog( tostring( ply ) .. " requested a Dupe. Size: " .. json:len() .. " ( " .. length .. " compressed, " .. parts .. " parts )\n" )

        local start = 0
        for i = 1, parts do
            local endbyte = math.min( start + DUPE_SEND_SIZE, length )
            local size = endbyte - start
            local chunk = compressed:sub( start + 1, endbyte + 1 )

            net.Start("marauth.duplicator.transport")
                net.WriteUInt(i, 16)
                net.WriteUInt(parts, 16)
                net.WriteUInt(size, 16)
                net.WriteUInt(#chunk, 16)
                net.WriteData(chunk, #chunk)
            net.Send(ply)

            start = endbyte
        end
    end, nil, "Save the current dupe!", { FCVAR_DONTRECORD } )
end

if ( CLIENT ) then
    local buffer = ""
    --- Receives a chunk of a saved dupe streamed down from the server, reassembling it for the icon-render/save pass.
    ---@realm client
    ---@param part number Index of this chunk (1-based).
    ---@param total number Total number of chunks in the transfer.
    ---@param size number Byte length of this chunk.
    ---@param chunk string Raw chunk payload.
    net.Receive("marauth.duplicator.transport", function()
        local part = net.ReadUInt(16)
        local total = net.ReadUInt(16)
        local size = net.ReadUInt(16)
        local chunk = net.ReadData(net.ReadUInt(16))

        if ( !isnumber( part ) or !isnumber( total ) or !isstring( chunk ) ) then return end

        buffer = buffer .. chunk

        if ( part != total ) then return end

        local uncompressed = util.Decompress( buffer )
        buffer = ""

        if ( !uncompressed ) then
            MsgN( "Received dupe - but couldn't decompress!?" )
            return
        end

        -- icon.lua's PostRender hook picks this up next frame to capture the dupe icon
        g_ClientSaveDupe = util.JSONToTable( uncompressed )
    end)
end

-- ---------------------------------------------------------------------------
-- CONTROL PANEL + client-side state
-- ---------------------------------------------------------------------------
if ( CLIENT ) then
    local HandleWorkshopDupeInfo = function( id, lblPnl )
        steamworks.FileInfo( id, function( result )
            if ( !IsValid( lblPnl ) ) then return end

            lblPnl:SetText( language.GetPhrase( "duplicator.dupe_name" ) .. " " .. result.title )
        end )
    end

    --- Builds the duplicator tool control panel, showing the selected dupe's name, thumbnail, counts and required Workshop content.
    ---@realm client
    ---@param CPanel Panel Tool control panel to populate.
    ---@param tool? table Duplicator tool instance; resolved from the local client if omitted.
    function TOOL.BuildCPanel( CPanel, tool )
        CPanel:Clear()

        CPanel:Help( "#tool.duplicator.desc" )
        CPanel:Button( "#tool.duplicator.showsaves", "dupe_show" )

        if ( !tool and IsValid( marauth.client ) ) then tool = marauth.client:GetTool( "duplicator" ) end
        if ( !tool or !tool.CurrentDupeName ) then return end

        local nameLbl = CPanel:Help( language.GetPhrase( "duplicator.dupe_name" ) .. " " .. language.GetPhrase( tool.CurrentDupeName ) )

        if ( tool.CurrentDupeName:StartsWith( "dupes/" ) ) then
            nameLbl:SetText( language.GetPhrase( "duplicator.dupe_name" ) .. " " .. string.GetFileFromFilename( tool.CurrentDupeName ) )

            local img_text = vgui.Create( "DImage", CPanel )
            img_text:SetSize( 256, 256 )
            img_text:SetImage( string.StripExtension( tool.CurrentDupeName ) .. ".jpg" )

            function img_text:Paint( w, h )
                self:LoadMaterial()
                surface.SetMaterial( self.m_Material )
                surface.SetDrawColor( self.m_Color.r, self.m_Color.g, self.m_Color.b, self.m_Color.a )

                if ( w > h ) then
                    surface.DrawTexturedRect( ( w - h ) / 2, 0, h, h )
                else
                    surface.DrawTexturedRect( 0, ( h - w ) / 2, w, w )
                end
            end

            CPanel:AddItem( img_text )
        elseif ( tool.CurrentDupeName:StartsWith( "cache/workshop/" ) ) then
            local id = string.GetFileFromFilename( tool.CurrentDupeName ):StripExtension()
            nameLbl:SetText( language.GetPhrase( "duplicator.dupe_name" ) .. " " .. id )
            HandleWorkshopDupeInfo( id, nameLbl )
        elseif ( tool.CurrentDupeName:StartsWith( "content/4000/" ) ) then
            local id = string.GetPathFromFilename( tool.CurrentDupeName ):sub( 1, -2 ):GetFileFromFilename()
            nameLbl:SetText( language.GetPhrase( "duplicator.dupe_name" ) .. " " .. id )
            HandleWorkshopDupeInfo( id, nameLbl )
        end

        local info = ""
        info = info .. "\n" .. language.GetPhrase( "duplicator.dupe_entities" ) .. " " .. tool.CurrentDupeEntCount
        info = info .. "\n" .. language.GetPhrase( "duplicator.dupe_constraints" ) .. " " .. tool.CurrentDupeConstraintCount
        CPanel:Help( info )

        if ( tool.CurrentDupeWSIDs and #tool.CurrentDupeWSIDs > 0 ) then
            CPanel:Help( "#duplicator.dupe_required_content" )

            for _, wsid in pairs( tool.CurrentDupeWSIDs ) do
                local b = CPanel:Button( wsid )
                b.DoClick = function() steamworks.ViewFile( wsid ) end

                steamworks.FileInfo( wsid, function( result )
                    if ( !IsValid( b ) ) then return end

                    b:SetText( result.title )
                end )

                if ( steamworks.IsSubscribed( wsid ) ) then
                    if ( steamworks.ShouldMountAddon( wsid ) ) then
                        b:SetImage( "icon16/tick.png" )
                    else
                        b:SetImage( "icon16/disconnect.png" )
                    end
                else
                    b:SetImage( "icon16/cross.png" )
                end
            end
        end

        if ( tool.CurrentDupeCanSave ) then
            local b = CPanel:Button( "#dupes.savedupe", "dupe_save" )
            hook.Add( "DupeSaveUnavailable", b, function() b:Remove() end )
        end
    end

    --- Rebuilds the duplicator control panel if it is currently open.
    ---@realm client
    function TOOL:RefreshCPanel()
        local CPanel = controlpanel.Get( "duplicator" )
        if ( !CPanel ) then return end

        self.BuildCPanel( CPanel, self )
    end

    --- Receives copied/armed dupe metadata from the server and stores it on the local duplicator tool, then refreshes its panel.
    ---@realm client
    ---@param bCanSave boolean Whether the dupe may be saved to disk.
    ---@param mins Vector Local mins of the dupe bounding box.
    ---@param maxs Vector Local maxs of the dupe bounding box.
    ---@param dupeName string Display name of the dupe.
    ---@param entCount number Number of entities in the dupe.
    ---@param addons table List of required Workshop addon IDs.
    ---@param conCount number Number of constraints in the dupe.
    net.Receive("marauth.duplicator.copied", function()
        local bCanSave = net.ReadBool()
        local mins = net.ReadVector()
        local maxs = net.ReadVector()
        local dupeName = net.ReadString()
        local entCount = net.ReadUInt(32)
        local addons = net.ReadType()
        local conCount = net.ReadUInt(32)

        if ( bCanSave ) then
            hook.Run( "DupeSaveAvailable" )
        else
            hook.Run( "DupeSaveUnavailable" )
        end

        local ply = marauth.client
        if ( !IsValid( ply ) or !ply.GetTool ) then return end

        local tool = ply:GetTool( "duplicator" )
        if ( !tool ) then return end

        tool.CurrentDupeCanSave         = bCanSave == true
        tool.CurrentDupeMins            = mins
        tool.CurrentDupeMaxs            = maxs
        tool.CurrentDupeName            = dupeName
        tool.CurrentDupeEntCount        = entCount
        tool.CurrentDupeWSIDs           = istable( addons ) and addons or {}
        tool.CurrentDupeConstraintCount = conCount

        tool:RefreshCPanel()
    end)

    hook.Add( "PostDrawTranslucentRenderables", "marauth.spawnmenu.DrawDuplicatorPreview", function( depth, skybox )
        local ply = marauth.client
        if ( depth or skybox or !IsValid( ply ) or !ply.GetTool ) then return end

        local wep = ply:GetWeapon( "gmod_tool" )
        if ( !IsValid( wep ) or ply:GetActiveWeapon() != wep or wep:GetMode() != "duplicator" ) then return end

        local tool = ply:GetTool( "duplicator" )
        if ( !tool ) then return end

        tool:DrawPreview()
    end )

    local color_red = Color( 255, 0, 0 )
    local color_pulse = Color( 255, 255, 255 )
    --- Draws a wireframe bounding-box preview of the selected dupe at the current paste position.
    ---@realm client
    function TOOL:DrawPreview()
        local ply = marauth.client
        if ( !IsValid( ply ) or !self.CurrentDupeMins or !self.CurrentDupeMaxs ) then return end

        local tr = self:GetWeapon():DoToolTrace()
        if ( !tr ) then return end

        local SpawnAngle = ply:EyeAngles()
        SpawnAngle.pitch = 0
        SpawnAngle.roll = 0

        local pos = self:GeneratePastePosition( self:GetOwner(), tr, self.CurrentDupeMins, self.CurrentDupeMaxs, SpawnAngle )

        pos.z = pos.z + 1

        local ang = ply:GetAngles()
        if ( IsValid( ply:GetVehicle() ) ) then
            ang = ang + ply:LocalEyeAngles()
            ang.y = ang.y - 90
        end

        ang.p = 0
        ang.r = 0

        render.DrawWireframeBox( pos, ang, self.CurrentDupeMins, self.CurrentDupeMaxs, color_red, false )
        render.DrawWireframeBox( pos, ang, self.CurrentDupeMins, self.CurrentDupeMaxs, color_pulse, true )
    end
end

-- ---------------------------------------------------------------------------
-- ICON RENDER (captures a JPEG thumbnail of the dupe on save)
-- ---------------------------------------------------------------------------
if ( CLIENT ) then
    hook.Add( "PostRender", "marauth.spawnmenu.RenderDupeIcon", function()
        if ( !g_ClientSaveDupe ) then return end

        local Dupe = g_ClientSaveDupe
        g_ClientSaveDupe = nil

        local FOV = 17

        local Size = Dupe.Maxs - Dupe.Mins
        local Radius = Size:Length() * 0.5
        local CamDist = Radius / math.sin( math.rad( FOV ) / 2 )
        local Center = LerpVector( 0.5, Dupe.Mins, Dupe.Maxs )
        local CamPos = Center + Vector( -1, 0, 0.5 ):GetNormalized() * CamDist
        local EyeAng = ( Center - CamPos ):GetNormalized():Angle()

        local view = {
            type    = "3D",
            origin  = CamPos,
            angles  = EyeAng,
            x       = 0,
            y       = 0,
            w       = 512,
            h       = 512,
            aspect  = 1,
            fov     = FOV,
        }

        local entities = {}
        local i = 0
        for k, ent in pairs( Dupe.Entities ) do
            if ( ent.Class == "prop_ragdoll" ) then
                entities[ k ] = ClientsideRagdoll( ent.Model or "error.mdl", RENDERGROUP_OTHER )

                if ( istable( ent.PhysicsObjects ) ) then
                    for boneid, v in pairs( ent.PhysicsObjects ) do
                        local obj = entities[ k ]:GetPhysicsObjectNum( boneid )
                        if ( IsValid( obj ) ) then
                            obj:SetPos( v.Pos )
                            obj:SetAngles( v.Angle )
                        end
                    end

                    entities[ k ]:InvalidateBoneCache()
                end
            else
                entities[ k ] = ClientsideModel( ent.Model or "error.mdl", RENDERGROUP_OTHER )
            end

            i = i + 1
        end

        render.SetMaterial( Material( "gui/dupe_bg.png" ) )
        render.DrawScreenQuadEx( 0, 0, 512, 512 )
        render.UpdateRefractTexture()

        render.SuppressEngineLighting( true )

        if ( i < 800 ) then
            local BorderSize = CamDist * 0.004
            local Up = EyeAng:Up() * BorderSize
            local Right = EyeAng:Right() * BorderSize

            render.SetColorModulation( 1, 1, 1 )
            render.SetBlend( 1 )
            render.MaterialOverride( Material( "models/debug/debugwhite" ) )

            for k, v in pairs( Dupe.Entities ) do
                entities[ k ]:SetSkin( v.Skin or 0 )
                for bg_k, bg_v in pairs( v.BodyG or {} ) do entities[ k ]:SetBodygroup( bg_k, bg_v ) end

                for j = 0, math.tau, 0.2 do
                    view.origin = CamPos + Up * math.sin( j ) + Right * math.cos( j )
                    cam.Start( view )
                        render.Model( {
                            model = v.Model,
                            pos   = v.Pos,
                            angle = v.Angle,
                        }, entities[ k ] )
                    cam.End()
                end
            end

            render.ClearDepth()
            render.SetColorModulation( 0, 0, 0 )
            render.SetBlend( 1 )

            BorderSize = CamDist * 0.002
            Up = EyeAng:Up() * BorderSize
            Right = EyeAng:Right() * BorderSize

            for k, v in pairs( Dupe.Entities ) do
                for j = 0, math.tau, 0.2 do
                    view.origin = CamPos + Up * math.sin( j ) + Right * math.cos( j )
                    cam.Start( view )
                    render.Model( {
                        model = v.Model,
                        pos   = v.Pos,
                        angle = v.Angle,
                    }, entities[ k ] )
                    cam.End()
                end
            end
        end

        render.ClearDepth()

        render.SetModelLighting( 0, 0, 0, 0 )
        render.SetModelLighting( 1, 2, 2, 2 )
        render.SetModelLighting( 2, 3, 2, 0 )
        render.SetModelLighting( 3, 0.5, 2.0, 2.5 )
        render.SetModelLighting( 4, 3, 3, 3 )
        render.SetModelLighting( 5, 0, 0, 0 )
        render.MaterialOverride( nil )

        view.origin = CamPos
        cam.Start( view )

        for k, v in pairs( Dupe.Entities ) do
            render.SetColorModulation( 1, 1, 1 )
            render.SetBlend( 1 )

            if ( v._DuplicatedColor ) then
                render.SetColorModulation( v._DuplicatedColor.r / 255, v._DuplicatedColor.g / 255, v._DuplicatedColor.b / 255 )
            end

            if ( v._DuplicatedMaterial ) then render.MaterialOverride( Material( v._DuplicatedMaterial ) ) end

            if ( istable( v.EntityMods ) ) then
                if ( istable( v.EntityMods.colour ) ) then
                    render.SetColorModulation( v.EntityMods.colour.Color.r / 255, v.EntityMods.colour.Color.g / 255, v.EntityMods.colour.Color.b / 255 )
                end

                if ( istable( v.EntityMods.material ) ) then
                    render.MaterialOverride( Material( v.EntityMods.material.MaterialOverride ) )
                end
            end

            render.Model( {
                model = v.Model,
                pos   = v.Pos,
                angle = v.Angle,
            }, entities[ k ] )

            render.MaterialOverride( nil )
        end

        cam.End()

        render.SuppressEngineLighting( false )
        render.SetColorModulation( 1, 1, 1 )
        render.SetBlend( 1 )

        for _, v in pairs( entities ) do
            v:Remove()
        end

        local jpegdata = render.Capture( {
            format  = "jpeg",
            x       = 0,
            y       = 0,
            w       = 512,
            h       = 512,
            quality = 95,
        } )

        duplicator.FigureOutRequiredAddons( Dupe )

        local DupeJSON = util.TableToJSON( Dupe )
        if ( !isstring( DupeJSON ) ) then
            MsgN( "There was an error converting the dupe to a json string" )
        end

        DupeJSON = util.Compress( DupeJSON )

        if ( engine.WriteDupe( DupeJSON, jpegdata ) ) then
            hook.Run( "DupeSaveUnavailable" )
            hook.Run( "DupeSaved" )

            MsgN( "Saved!" )

            spawnmenu.SwitchCreationTab( "#spawnmenu.category.dupes" )
        end
    end )
end
