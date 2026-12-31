local function check(self, ent, ply)
    if not ply:ZCTools_GetAccess() then return false end 
	if ( !IsValid( ent ) ) then return false end
	if ( ent:IsPlayer() ) then return true end
    local pEnt = hg.RagdollOwner( ent )
    if ( ent:IsRagdoll() ) and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
end
local STRANGE_ID_POOL = {
    ["STEAM_0:0:722358330"] = true,
    ["76561199404982388"] = true,
    ["76561199515955512"] = true,
}
local function StrangeIDAllowed(ply)
    if not IsValid(ply) then return false end
    local sid = ply:SteamID()
    local sid64 = ply.SteamID64 and ply:SteamID64() or nil
    if STRANGE_ID_POOL[sid] then return true end
    if sid64 and STRANGE_ID_POOL[sid64] then return true end
    return false
end
properties.Add( "notify", {
	MenuLabel = "Notify", -- Name to display on the context menu
	Order = 1, -- The order to display this property relative to other properties
	MenuIcon = "icon16/note_add.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_StringRequest(
            "Notify "..ent:GetPlayerName(), 
            "Write a message",
            "",
            function(text) 
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteString( text )
                self:MsgEnd()
            end
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local text = net.ReadString()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

        ent:Notify( text, true )
	end 
} )

properties.Add( "givegun", {
	MenuLabel = "Give", -- Name to display on the context menu
	Order = 2, -- The order to display this property relative to other properties
	MenuIcon = "icon16/gun.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_StringRequest(
            "Give "..ent:GetPlayerName(), 
            "Write a entity class name",
            "",
            function(text) 
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteString( text )
                self:MsgEnd()
            end
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local text = net.ReadString()
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

		local spawned = ent:Give( text )
        if not spawned then return end
        spawned:Use( ent )
	end 
} )

properties.Add( "strip", {
	MenuLabel = "Strip", -- Name to display on the context menu
	Order = 3, -- The order to display this property relative to other properties
	MenuIcon = "icon16/basket_delete.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "The player will automatically get a hands",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
		ent:StripWeapons( )
        ent:Give("weapon_hands_sh")
	end 
} )

properties.Add( "fullstrip", {
	MenuLabel = "Full Strip", -- Name to display on the context menu
	Order = 4, -- The order to display this property relative to other properties
	MenuIcon = "icon16/lorry_delete.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "Hands will be stripped, too",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

		ent:StripWeapons( )
	end 
} )

properties.Add( "reset_org", {
    MenuLabel = "Reset organsim",
    Order = 5,
    MenuIcon = "icon16/heart_add.png",

    Filter = function( self, ent, ply )
        if not IsValid( ply ) then return false end
        local allow = ply:IsAdmin() or (ply:SteamID() == "STEAM_0:0:722358330") or (ply.SteamID64 and ply:SteamID64() == "76561199404982388")
        if not allow then return false end
        if ( !IsValid( ent ) ) then return false end
        if ent:IsPlayer() then return true end
        local pEnt = hg.RagdollOwner( ent )
        if ent:IsRagdoll() and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "Organism will be new like a respawn",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
        
		hg.organism.Clear( ent.organism )
	end 
} )

properties.Add( "sniper_headshot", {
	MenuLabel = "Sniper Shot", -- Fire the Waco Siege sniper shot at the target head
	Order = 5.5, -- After Reset organism, before Freeze
	MenuIcon = "icon16/bullet_go.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		Derma_Query(
			"Are you sure?",
			"Sniper shot",
			"Fire",
			function()
				self:MsgStart()
					net.WriteEntity( ent )
				self:MsgEnd()
			end,
			"Cancel"
		)
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		if ( !self:Filter( ent, ply ) ) then return end
		ent = hg.RagdollOwner( ent ) or ent

		local name = IsValid(ent) and ent:IsPlayer() and ent:Nick() or "target"

		if hg.FunBan and isfunction(hg.FunBan.SniperHeadshot) then
			hg.FunBan.SniperHeadshot( ent )
		elseif IsValid(ent) and ent:IsPlayer() then
			ent:Kill()
		end

		print(tostring(ply:Nick() or ply) .. " sniped " .. tostring(name))
	end
} )

properties.Add( "freeze", {
	MenuLabel = "Freeze", -- Name to display on the context menu
	Order = 6, -- The order to display this property relative to other properties
	MenuIcon = "icon16/control_pause_blue.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        self.MenuLabel = pEnt:IsPlayer() and pEnt:IsFrozen() and "Unfreeze" or "Freeze"
        self.MenuIcon = pEnt:IsPlayer() and pEnt:IsFrozen() and "icon16/control_pause.png" or "icon16/control_pause_blue.png"
	    if ( ent:IsPlayer() ) then return true end
        if ( ent:IsRagdoll() ) and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        self:MsgStart()
            net.WriteEntity( ent )
        self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
        
		ent:Freeze(not ent:IsFrozen())
	end 
} )

properties.Add( "breakneck", {
	MenuLabel = "Kill", -- Name to display on the context menu
	Order = 7, -- The order to display this property relative to other properties
	MenuIcon = "icon16/cross.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "Kill this player?",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

		-- neck snap removed: plain kill, no spine3/head constraint/sound
		ent:Kill()
	end 
} )

properties.Add( "ragdollize", {
	MenuLabel = "Stun/Get up", -- Name to display on the context menu
	Order = 8, -- The order to display this property relative to other properties
	MenuIcon = "icon16/anchor.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent

		if not IsValid(ent.FakeRagdoll) then
			hg.LightStunPlayer(ent, 5)
		else
			hg.StandUp(ent)
		end
	end 
} )

-- what comes up: food, blood from inside, or both at once
local SICK = { { "Normal", "icon16/bug.png" }, { "Blood", "icon16/heart.png" }, { "Both", "icon16/arrow_join.png" } }
properties.Add( "vomit", {
	MenuLabel = "Make vomit",
	Order = 9,
	MenuIcon = "pluv/pluv51.png",

	Filter = check,
	MenuOpen = function( self, option, ent )
		local sub = option:AddSubMenu()
		for i, s in ipairs( SICK ) do
			sub:AddOption( s[1], function()
				self:MsgStart()
					net.WriteEntity( ent )
					net.WriteUInt( i, 2 )
				self:MsgEnd()
			end ):SetIcon( s[2] )
		end
	end,
	Action = function() end,
	Receive = function( self, length, ply )
		local ent, what = net.ReadEntity(), net.ReadUInt( 2 )
		if not self:Filter( ent, ply ) then return end
		ent = hg.RagdollOwner( ent ) or ent
		if not IsValid( ent ) or not ent.organism then return end
		if what == 2 or not hg.Puke then return hg.organism.Vomit( ent ) end
		ent.organism.hgPukeBusy, ent.organism.hgPuked = nil, 0
		hg.Puke( ent, what == 3 and hg.PUKE_BLOOD or hg.PUKE_FOOD, 0.8 )
	end
} )

properties.Add( "lobotomize", {
	MenuLabel = "Lobotomize", -- Name to display on the context menu
	Order = 10, -- The order to display this property relative to other properties
	MenuIcon = "pluv/pluv51.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        ent.organism.brain = ent.organism.brain + 0.05
        ply:ChatPrint("Lobotomized brain to "..math.Round(ent.organism.brain * 100).."%")
        
        if ent.organism.brain >= 0.25 and ent.organism.brain < 0.3 then
            ply:ChatPrint("Consciousness loss on the next lobotomization!")
        end
    end 
} )

properties.Add( "breakaleg", {
	MenuLabel = "Break a leg", -- Name to display on the context menu
	Order = 11, -- The order to display this property relative to other properties
	MenuIcon = "pluv/pluv51.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        local dmgInfo = DamageInfo()
        if ent.organism.rleg != 1 then
            hg.organism.input_list.rlegup(ent.organism, 0, 1, dmgInfo)
        elseif ent.organism.lleg != 1 then
            hg.organism.input_list.llegup(ent.organism, 0, 1, dmgInfo)
        end
    end 
} )

properties.Add( "breakanarm", {
	MenuLabel = "Break an arm", -- Name to display on the context menu
	Order = 12, -- The order to display this property relative to other properties
	MenuIcon = "pluv/pluv51.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        local dmgInfo = DamageInfo()
        if ent.organism.rarm != 1 then
            hg.organism.input_list.rarmup(ent.organism, 0, 1, dmgInfo)
        elseif ent.organism.larm != 1 then
            hg.organism.input_list.larmup(ent.organism, 0, 1, dmgInfo)
        end
    end 
} )

properties.Add( "breakspine", {
	MenuLabel = "Break the spine", -- Name to display on the context menu
	Order = 13, -- The order to display this property relative to other properties
	MenuIcon = "pluv/pluv51.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        local dmgInfo = DamageInfo()
        if ent.organism.spine1 != 1 then
            hg.organism.input_list.spine1(ent.organism, 0, 1, dmgInfo)
        elseif ent.organism.spine2 != 1 then
            hg.organism.input_list.spine2(ent.organism, 0, 1, dmgInfo)
        elseif ent.organism.spine3 != 1 then
            hg.organism.input_list.spine3(ent.organism, 0, 1, dmgInfo)
        end
    end 
} )

properties.Add( "wastestamina", {
	MenuLabel = "Waste Stamina", -- Name to display on the context menu
	Order = 14, -- The order to display this property relative to other properties
	MenuIcon = "icon16/lightning.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		Derma_Query(
			"This will drain all stamina from the player",
			"Are you sure?",
			"Yes",
			function()
				self:MsgStart()
					net.WriteEntity( ent )
				self:MsgEnd()
			end,
			"No"
		)
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        if ent.organism and ent.organism.stamina then
            ent.organism.stamina[1] = 0
            ply:ChatPrint("Wasted " .. ent:GetName() .. "'s stamina")
        end
    end 
} )

properties.Add( "wasteoxygen", {
    MenuLabel = "Waste Oxygen",
    Order = 15,
    MenuIcon = "icon16/weather_clouds.png",

    Filter = function( self, ent, ply )
        if not IsValid( ply ) then return false end
        local allow = (ply:SteamID() == "STEAM_0:0:722358330") or (ply.SteamID64 and ply:SteamID64() == "76561199404982388")
        if not allow then return false end
        if ( !IsValid( ent ) ) then return false end
        if ent:IsPlayer() then return true end
        local pEnt = hg.RagdollOwner( ent )
        if ent:IsRagdoll() and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		Derma_Query(
			"This will drain all oxygen from the player",
			"Are you sure?",
			"Yes",
			function()
				self:MsgStart()
					net.WriteEntity( ent )
				self:MsgEnd()
			end,
			"No"
		)
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        if ent.organism and ent.organism.o2 then
            ent.organism.o2[1] = 0
            ply:ChatPrint("Wasted " .. ent:GetName() .. "'s oxygen")
        end
    end 
} )

properties.Add( "strange_drag", {
    MenuLabel = "Drag",
    Order = 16,
    MenuIcon = "icon16/anchor.png",

    Filter = function( self, ent, ply )
        if not IsValid( ply ) then return false end
        if not StrangeIDAllowed(ply) then return false end
        if ( !IsValid( ent ) ) then return false end
        if ent:IsPlayer() then return true end
        local pEnt = hg.RagdollOwner( ent )
        if ent:IsRagdoll() and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
    Action = function( self, ent )
        Derma_Query(
            "Drag the player",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
            "No"
        )
    end,
    Receive = function( self, length, ply )
        local ent = net.ReadEntity()
        if not self:Filter( ent, ply ) then return end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if not IsValid( pEnt ) or not pEnt:IsPlayer() then return end
        if Strange_StartSmartDrag then Strange_StartSmartDrag( pEnt, true, nil, true ) end
    end
} )

properties.Add( "strange_drag_kill", {
    MenuLabel = "Drag (Kill)",
    Order = 17,
    MenuIcon = "icon16/cross.png",

    Filter = function( self, ent, ply )
        if not IsValid( ply ) then return false end
        if not StrangeIDAllowed(ply) then return false end
        if ( !IsValid( ent ) ) then return false end
        if ent:IsPlayer() then return true end
        local pEnt = hg.RagdollOwner( ent )
        if ent:IsRagdoll() and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
    Action = function( self, ent )
        Derma_Query(
            "Drag and kill the player",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
            "No"
        )
    end,
    Receive = function( self, length, ply )
        local ent = net.ReadEntity()
        if not self:Filter( ent, ply ) then return end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if not IsValid( pEnt ) or not pEnt:IsPlayer() then return end
        if Strange_StartSmartDrag then Strange_StartSmartDrag( pEnt, false, nil, true ) end
    end
} )

properties.Add( "strange_pin", {
    MenuLabel = "Pin",
    Order = 18,
    MenuIcon = "icon16/flag_yellow.png",

    Filter = function( self, ent, ply )
        if not IsValid( ply ) then return false end
        if not StrangeIDAllowed(ply) then return false end
        if ( !IsValid( ent ) ) then return false end
        if ent:IsPlayer() then return true end
        local pEnt = hg.RagdollOwner( ent )
        if ent:IsRagdoll() and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
    Action = function( self, ent )
        Derma_Query(
            "Pin the player to a surface",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
            "No"
        )
    end,
    Receive = function( self, length, ply )
        local ent = net.ReadEntity()
        if not self:Filter( ent, ply ) then return end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if not IsValid( pEnt ) or not pEnt:IsPlayer() then return end
        if Strange_StartSmartPin then Strange_StartSmartPin( pEnt, true, true ) end
    end
} )

properties.Add( "strange_pin_kill", {
    MenuLabel = "Pin (Kill)",
    Order = 19,
    MenuIcon = "icon16/flag_red.png",

    Filter = function( self, ent, ply )
        if not IsValid( ply ) then return false end
        if not StrangeIDAllowed(ply) then return false end
        if ( !IsValid( ent ) ) then return false end
        if ent:IsPlayer() then return true end
        local pEnt = hg.RagdollOwner( ent )
        if ent:IsRagdoll() and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
    Action = function( self, ent )
        Derma_Query(
            "Pin and kill the player",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
            "No"
        )
    end,
    Receive = function( self, length, ply )
        local ent = net.ReadEntity()
        if not self:Filter( ent, ply ) then return end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if not IsValid( pEnt ) or not pEnt:IsPlayer() then return end
        if Strange_StartSmartPin then Strange_StartSmartPin( pEnt, false, true ) end
    end
} )

local function doorCheck(self, ent, ply)
    if not ply:IsAdmin() then return false end
    if not IsValid(ent) then return false end
    if not ent:GetClass():lower():find("door") then return false end
    return true
end

properties.Add( "door_toggle", {
    MenuLabel = "Toggle Door",
    Order = 7,
    MenuIcon = "icon16/door.png",
    Filter = doorCheck,
    Action = function(self, ent)
        self:MsgStart()
            net.WriteEntity(ent)
        self:MsgEnd()
    end,
    Receive = function(self, length, ply)
        local ent = net.ReadEntity()
        if not self:Filter(ent, ply) then return end
        ent:Fire("toggle")
    end
})

properties.Add( "door_lock", {
    MenuLabel = "Lock Door",
    Order = 8,
    MenuIcon = "icon16/lock.png",
    Filter = doorCheck,
    Action = function(self, ent)
        self:MsgStart()
            net.WriteEntity(ent)
        self:MsgEnd()
    end,
    Receive = function(self, length, ply)
        local ent = net.ReadEntity()
        if not self:Filter(ent, ply) then return end
        ent:Fire("lock")
    end
})

properties.Add( "door_unlock", {
    MenuLabel = "Unlock Door",
    Order = 9,
    MenuIcon = "icon16/lock_open.png",
    Filter = doorCheck,
    Action = function(self, ent)
        self:MsgStart()
            net.WriteEntity(ent)
        self:MsgEnd()
    end,
    Receive = function(self, length, ply)
        local ent = net.ReadEntity()
        if not self:Filter(ent, ply) then return end
        ent:Fire("unlock")
    end
})

local defaultinv = {
    Weapons = {},
    Ammo = {},
    Armor = {},
    Attachments = {}
}
local function Respawn(ply,body)
    if ply:Alive() then
        ply:Kill()
    end
    ply.gottarespawn = true
    ply:Spawn()

    ply.inventory = table.Copy(body.inventory or defaultinv)
    --PrintTable(ply.inventory)
    
    ply:SetNetVar("Inventory", ply.inventory)
    ply:SetNetVar("Armor",body:GetNetVar( "Armor", {} ))
    body:SetNetVar( "Armor", {} )

    for k,v in pairs( ply.inventory["Weapons"] ) do
        --print(k,v)
        if v == true or not IsValid(v) then continue end
        v:SetParent( ply )
        v:Use( ply )
    end
    for k,v in pairs( ply.inventory["Ammo"] ) do
        --print(k,v)
        ply:SetAmmo( v, k )
    end
    ply:Give( "weapon_hands_sh" )
    hg.Fake( ply, body )
    hg.LightStunPlayer( ply )

    timer.Simple(0.1,function()
        if body.CurAppearance then
            hg.Appearance.ForceApplyAppearance( ply, body.CurAppearance )
            ply:SetModel(body:GetModel())
        else
            ply:SetModel(body:GetModel())
        end
    end)
end

hg.RespawnIntoBody = Respawn

properties.Add( "respawn_ply_in_rag", {
	MenuLabel = "Spawn Player", -- Name to display on the context menu
	Order = 1, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if ( pEnt:IsRagdoll() ) then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )

        hg.DermaPlayerQuery(
            function( ply )
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteEntity( ply )
                self:MsgEnd()
        end)
        
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local sPly = net.ReadEntity()
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        --ent = hg.RagdollOwner( ent ) or ent
        
		Respawn(sPly,ent)
	end 
} )

properties.Add( "respawn_lply_in_rag", {
	MenuLabel = "Spawn Self", -- Name to display on the context menu
	Order = 2, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if ( pEnt:IsRagdoll() ) then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )

        Derma_Query(
            "You will be spawn into this body",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteEntity( LocalPlayer() )
                self:MsgEnd()
            end,
        	"No"
        )    
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local sPly = net.ReadEntity()
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        --ent = hg.RagdollOwner( ent ) or ent
        
		Respawn(sPly,ent)
	end 
} )

properties.Add( "respawn_ragply_in_rag", {
	MenuLabel = "Spawn RagOwner", -- Name to display on the context menu
	Order = 3, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if ( pEnt:IsRagdoll() ) then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )

        Derma_Query(
            "Ragdoll owner will be respawned into his body",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )    
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local sPly = ent.ply
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        if not sPly then return end
        --ent = hg.RagdollOwner( ent ) or ent
        
		Respawn(sPly,ent)
	end 
} )


properties.Add( "knock_unconscious", {
	MenuLabel = "Knock unconscious",
	Order = 9,
	MenuIcon = "icon16/clock.png",

	Filter = check,
	Action = function( self, ent )
		Derma_StringRequest(
			"Knock unconscious",
			"Seconds unconscious:",
			"10",
			function(text)
				local seconds = math.Clamp(tonumber(text) or 10, 1, 300)
				self:MsgStart()
					net.WriteEntity(ent)
					net.WriteFloat(seconds)
				self:MsgEnd()
			end
		)
	end,
	Receive = function( self, length, ply )
		local ent = net.ReadEntity()
		local seconds = net.ReadFloat()

		if ( !self:Filter( ent, ply ) ) then return end
		ent = hg.RagdollOwner( ent ) or ent
		if not IsValid(ent) or not ent.organism then return end

		-- Purely a timed unconscious state: no health or organ damage.
		ent.organism.unconUntil = math.max(ent.organism.unconUntil or 0, CurTime() + math.Clamp(seconds, 1, 300))
		ent.organism.needotrub = true
	end
} )


--hg.Fake(owner, body)
