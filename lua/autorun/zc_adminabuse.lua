-- zc_adminabuse
-- Admin-only fun/troll tools. All state and every decision live on the SERVER:
-- the menu is a remote control that sends an action id and a target, and the
-- server re-checks admin rights and the convar before doing anything. Client
-- code here only draws the effects the server tells it to draw.
--
-- zc_adminabuse 0/1     server gate, default off
-- zc_menu               opens the menu (admins only)

local CVAR = "zc_adminabuse"

if SERVER then
	util.AddNetworkString("zc_adminabuse_action")
	util.AddNetworkString("zc_adminabuse_request")
	util.AddNetworkString("zc_adminabuse_meta")
	util.AddNetworkString("zc_adminabuse_fx")

	local cv = ConVarExists(CVAR) and GetConVar(CVAR) or CreateConVar(CVAR, "0",
		bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Admin tools: 0 off, 1 on", 0, 1)

	local function IsAdmin(ply)
		return IsValid(ply) and ply:IsPlayer() and (ply:IsAdmin() or ply:IsSuperAdmin())
	end

	local function ByUserID(userid)
		for _, target in ipairs(player.GetAll()) do
			if target:UserID() == userid then return target end
		end
	end

	local function Flash(target)
		net.Start("zc_adminabuse_fx")
			net.WriteString("flash")
		net.Send(target)
	end

	local ACTIONS = {
		{ id = "god", label = "God", desc = "toggle invulnerability on target",
			fn = function(caller, target)
				target.zcGod = not target.zcGod
				if target.zcGod then target:GodEnable() else target:GodDisable() end
				return "god " .. (target.zcGod and "on " or "off ") .. target:Nick()
			end },

		{ id = "teleport", label = "Teleport", desc = "you move to target",
			fn = function(caller, target)
				caller:SetPos(target:GetPos())
				return "teleported to " .. target:Nick()
			end },

		{ id = "bring", label = "Bring", desc = "target moves to you",
			fn = function(caller, target)
				target:SetPos(caller:GetPos())
				return "brought " .. target:Nick()
			end },

		{ id = "fling", label = "Fling", desc = "launch target upward",
			fn = function(caller, target)
				target:SetVelocity(Vector(math.random(-300, 300), math.random(-300, 300), 600))
				return "flung " .. target:Nick()
			end },

		{ id = "respawn", label = "Respawn", desc = "respawn target",
			fn = function(caller, target)
				target:Spawn()
				return "respawned " .. target:Nick()
			end },

		{ id = "slap", label = "Slap", desc = "10 damage, credited to you",
			fn = function(caller, target)
				target:TakeDamage(10, caller, caller)
				return "slapped " .. target:Nick()
			end },

		{ id = "scale", label = "Grow", desc = "target to 150% size",
			fn = function(caller, target)
				target:SetModelScale(1.5, 0)
				return "enlarged " .. target:Nick()
			end },

		{ id = "shrink", label = "Shrink", desc = "target to 60% size",
			fn = function(caller, target)
				target:SetModelScale(0.6, 0)
				return "shrunk " .. target:Nick()
			end },

		{ id = "normal", label = "Normal size", desc = "reset target model scale",
			fn = function(caller, target)
				target:SetModelScale(1, 0)
				return "reset size of " .. target:Nick()
			end },

		{ id = "freeze", label = "Freeze", desc = "toggle target movement lock",
			fn = function(caller, target)
				target.zcFrozen = not target.zcFrozen
				target:Freeze(target.zcFrozen)
				return (target.zcFrozen and "froze " or "unfroze ") .. target:Nick()
			end },

		{ id = "ghost", label = "Ghost", desc = "toggle target invisibility",
			fn = function(caller, target)
				target.zcGhost = not target.zcGhost
				target:SetNoDraw(target.zcGhost)
				target:SetNotSolid(target.zcGhost)
				return (target.zcGhost and "hid " or "revealed ") .. target:Nick()
			end },

		{ id = "ignite", label = "Ignite", desc = "set target on fire",
			fn = function(caller, target)
				target:Ignite(10)
				return "ignited " .. target:Nick()
			end },

		{ id = "strip", label = "Strip", desc = "remove target weapons",
			fn = function(caller, target)
				target:StripWeapons()
				return "stripped " .. target:Nick()
			end },

		{ id = "noclip", label = "Noclip (you)", desc = "toggle your noclip",
			fn = function(caller)
				caller.zcNoclip = not caller.zcNoclip
				caller:SetMoveType(caller.zcNoclip and MOVETYPE_NOCLIP or MOVETYPE_WALK)
				return "noclip " .. (caller.zcNoclip and "on" or "off")
			end },

		{ id = "speed", label = "Speed (you)", desc = "set your speed to 900",
			fn = function(caller)
				caller.zcSpeed = not caller.zcSpeed
				local speed = caller.zcSpeed and 900 or 400
				caller:SetRunSpeed(speed)
				caller:SetWalkSpeed(speed)
				return "speed " .. speed
			end },

		{ id = "shake", label = "Shake", desc = "screen shake around target",
			fn = function(caller, target)
				util.ScreenShake(target:GetPos(), 16, 100, 1.5, 500)
				return "shook " .. target:Nick()
			end },

		{ id = "flash", label = "Flash", desc = "red flash + boom, target only",
			fn = function(caller, target)
				Flash(target)
				return "flashed " .. target:Nick()
			end },
	}

	local BY_ID = {}
	local META = {}
	for _, action in ipairs(ACTIONS) do
		BY_ID[action.id] = action.fn
		META[#META + 1] = { id = action.id, label = action.label, desc = action.desc }
	end

	net.Receive("zc_adminabuse_request", function(_, ply)
		if not IsAdmin(ply) then return end

		net.Start("zc_adminabuse_meta")
			net.WriteTable(META)
		net.Send(ply)
	end)

	net.Receive("zc_adminabuse_action", function(_, ply)
		if not cv:GetBool() or not IsAdmin(ply) then return end

		local action = BY_ID[net.ReadString()]
		local target = ByUserID(net.ReadUInt(32))
		if not action or not IsValid(target) or not target:IsPlayer() then return end

		local text = action(ply, target)
		if text then ply:ChatPrint("[zc_adminabuse] " .. text) end
	end)

	hook.Add("PlayerDeath", "zc_adminabuse_cleanup", function(ply)
		ply.zcGod = nil
		ply:GodDisable()
		ply.zcFrozen = nil
		ply:Freeze(false)
		ply.zcGhost = nil
		ply:SetNoDraw(false)
		ply:SetNotSolid(false)
	end)

	return
end

local frame
local metaList

local function Act(action, userid)
	net.Start("zc_adminabuse_action")
		net.WriteString(action)
		net.WriteUInt(userid, 32)
	net.SendToServer()
end

-- The only client-side cheat-shaped thing here: a screen flash the server asked
-- for. It draws nothing that reveals game state, so it is not an ESP.
local flashUntil = 0

net.Receive("zc_adminabuse_fx", function()
	if net.ReadString() ~= "flash" then return end

	flashUntil = CurTime() + 1.2
	LocalPlayer():EmitSound("ambient/explosions/explode_4.wav", 75, 100)
end)

hook.Add("HUDPaint", "zc_adminabuse_fx", function()
	local left = flashUntil - CurTime()
	if left <= 0 then return end

	surface.SetDrawColor(255, 0, 0, math.Clamp(left, 0, 1) * 180)
	surface.DrawRect(0, 0, ScrW(), ScrH())
end)

net.Receive("zc_adminabuse_meta", function()
	local list = net.ReadTable()
	if not istable(list) then return end

	metaList = list
	if IsValid(frame) and frame.FillActions then frame.FillActions(metaList) end
end)

local function Open()
	if IsValid(frame) then frame:Remove() return end

	local ply = LocalPlayer()
	if not (ply:IsAdmin() or ply:IsSuperAdmin()) then
		chat.AddText(Color(255, 80, 80), "[zc_adminabuse] admins only")
		return
	end

	frame = vgui.Create("DFrame")
	frame:SetSize(840, 480)
	frame:Center()
	frame:SetTitle("zc_adminabuse")
	frame:MakePopup()

	-- Docked children claim space in creation order, so the bar has to be
	-- created before the lists or it gets no space left.
	local bar = vgui.Create("DPanel", frame)
	bar:Dock(BOTTOM)
	bar:SetHeight(34)

	local players = vgui.Create("DListView", frame)
	players:Dock(LEFT)
	players:SetWidth(360)
	players:DockMargin(0, 24, 4, 0)
	players:AddColumn("Player"):SetWidth(220)
	players:AddColumn("SteamID"):SetWidth(110)

	local actions = vgui.Create("DListView", frame)
	actions:Dock(FILL)
	actions:DockMargin(0, 24, 0, 0)
	actions:AddColumn("Action"):SetWidth(160)
	actions:AddColumn("What it does")

	local function FillPlayers()
		players:Clear()

		for _, target in ipairs(player.GetAll()) do
			local row = players:AddLine(target:Nick(), target:SteamID())
			row.userid = target:UserID()
		end
	end

	function frame:FillActions(list)
		actions:Clear()

		for _, action in ipairs(list) do
			local row = actions:AddLine(tostring(action.label), tostring(action.desc))
			row.action = action.id
		end
	end

	FillPlayers()

	if metaList then
		frame:FillActions(metaList)
	else
		net.Start("zc_adminabuse_request")
		net.SendToServer()
	end

	local run = vgui.Create("DButton", bar)
	run:Dock(LEFT)
	run:SetWidth(120)
	run:SetText("Run")
	run.DoClick = function()
		local pIndex = players:GetSelectedLine()
		local aIndex = actions:GetSelectedLine()
		local pRow = pIndex and players:GetLine(pIndex)
		local aRow = aIndex and actions:GetLine(aIndex)
		if pRow and pRow.userid and aRow and aRow.action then Act(aRow.action, pRow.userid) end
	end

	local refresh = vgui.Create("DButton", bar)
	refresh:Dock(LEFT)
	refresh:SetWidth(120)
	refresh:SetText("Refresh")
	refresh.DoClick = FillPlayers

	local status = vgui.Create("DLabel", bar)
	status:Dock(FILL)
	status:DockMargin(8, 6, 0, 0)
	status:SetTextColor(Color(180, 180, 180))

	local cvar = GetConVar(CVAR)
	status:SetText(cvar and cvar:GetBool() and "server switch: on"
		or "server switch: off (zc_adminabuse 1)")
end

concommand.Add("zc_menu", Open)
