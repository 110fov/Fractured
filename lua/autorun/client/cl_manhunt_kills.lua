if !CLIENT then return end

local IsValid, CurTime = IsValid, CurTime

local tpik = CreateClientConVar("mh_tpik", "1", true, false,
	"Hide Z-City hands (TPIK) while a kill plays")

local fov = CreateClientConVar("mh_fov", "100", true, false,
	"FoV while your own execution plays (0 = leave it alone)")

local myfov

net.Receive("mh_close_sound", function()
	local snd = net.ReadString()
	local pitch = net.ReadUInt(8)

	if not isstring(snd) or snd == "" then return end

	-- This is the "right next to your ear" layer. surface.PlaySound ignored
	-- volume and was the source of the painfully loud kill/impact sounds.
	local lp = LocalPlayer()
	if IsValid(lp) then
		lp:EmitSound(snd, 62, pitch, 0.45, CHAN_AUTO)
	end
end)

-- who one of the Damned could execute now, and what is missing (server/manhunt_kills.lua). Drawn by
-- the prompt of the seekers (modes/hideandseek/cl_hideandseek.lua)
net.Receive("mh_damned", function()
	local state = net.ReadUInt(3)
	hg = hg or {}
	hg.DamnedExec = state > 0 and { state = state, victim = net.ReadEntity(), title = net.ReadString() } or nil
end)

local black = 0
local blackfor = 0

net.Receive("mh_black", function()
	blackfor = math.Clamp(net.ReadFloat(), 0.5, 20)
	black = CurTime() + blackfor
end)

hook.Add("HUDPaint", "manhunt_kills_black", function()
	local left = black - CurTime()
	if left <= 0 then return end

	local a = math.min((blackfor - left) / 0.15, 1) * 255
	if left < 0.5 then a = a * (left / 0.5) end

	surface.SetDrawColor(0, 0, 0, a)
	surface.DrawRect(0, 0, ScrW(), ScrH())
end)

hook.Add("CreateMove", "manhunt_kills_lock", function(cmd)
	local ply = LocalPlayer()
	if !IsValid(ply) or ply:GetNWFloat("MH_Kill", 0) < CurTime() then return end

	cmd:ClearButtons()
	cmd:ClearMovement()
end)

hook.Add("InitPostEntity", "manhunt_kills_tpik", function()
	if !istable(hg) or !isfunction(hg.ShouldTPIK) or hg.MH_TPIK then return end
	hg.MH_TPIK = hg.ShouldTPIK

	function hg.ShouldTPIK(ply)
		if tpik:GetBool() and IsValid(ply) and ply:GetNWFloat("MH_Kill", 0) > CurTime() then
			ply.cachedval = false
			ply.cachedtpik = CurTime() + 0.1
			ply.MH_WasOff = true
			return false
		end

		if ply.MH_WasOff then
			ply.MH_WasOff = nil
			ply.cachedtpik = 0
		end

		return hg.MH_TPIK(ply)
	end
end)

local function gripOf(wep)
	if !IsValid(wep) or !istable(MH) then return end
	local class = wep:GetClass()
	local own = MH.GripClass and MH.GripClass[class]

	local fams = MH.ByWeapon and MH.ByWeapon[class]
	local fam = fams and fams[1]

	if !fam then
		local only = MH.KillsFor and MH.KillsFor[class]
		fam = only and only[1] and string.match(only[1], "^(%a+)_")
	end

	return own or (fam and MH.Grip and MH.Grip[fam]), fam
end

function MH.HoldGrip(wep, g)
	wep.MH_Saved = wep.MH_Saved or
		{ wep.WorldPos, wep.WorldAng, wep.weaponPos, wep.weaponAng, wep.WorldModelExchange }
	wep.MH_Gripped = true

	if g.pos then wep.WorldPos, wep.WorldAng = g.pos, g.ang end
	if !g.pos2 then return end

	wep.weaponPos, wep.weaponAng = g.pos2, g.ang2

	if !wep.WorldModelExchange then wep.WorldModelExchange = wep.WorldModel end
end

-- The newer executions were made with their own weapons in mind: ours goes into
-- the hand the same way round theirs did, and turns in the hand when theirs does.
local function hold2(wep, ply)
	local name = ply:GetNWString("MH_Name", "")
	local grips, how = MH.Grips and MH.Grips[name], MH.Align and MH.Align[wep:GetClass()]
	if !grips or !how then return false end

	local mdl = ClientsideModel(how[1])
	if !IsValid(mdl) then return false end
	mdl:SetNoDraw(true)
	local from = CurTime()
	local mine, off = Matrix(), Matrix()
	mine:SetTranslation(how[2])
	mine:SetAngles(how[3])
	wep.MH_Model = mdl
	-- (a weapon carries its class' functions itself: this one has to be put back later)
	if !wep.MH_Draw then wep.MH_Draw = {wep.DrawWorldModel2} end
	wep.DrawWorldModel2 = function(self)
		local owner = self:GetOwner()
		local body = IsValid(owner) and hg.GetCurrentCharacter and hg.GetCurrentCharacter(owner) or owner
		if !IsValid(body) or !IsValid(mdl) then return end
		local b = body:LookupBone("ValveBiped.Bip01_R_Hand")
		local m = b and body:GetBoneMatrix(b)
		if !m then return end
		local t, a, c = CurTime() - from, grips[1], nil
		for i = 2, #grips do
			if grips[i][1] > t then c = grips[i] break end
			a = grips[i]
		end
		local pos, ang = a[2], a[3]
		-- turning over in the hand takes a fifth of a second
		if c and c[1] - t < 0.2 then
			local f = 1 - (c[1] - t) / 0.2
			pos, ang = LerpVector(f, pos, c[2]), LerpAngle(f, ang, c[3])
		end
		off:SetTranslation(pos)
		off:SetAngles(ang)
		local w = m * off * mine
		mdl:SetRenderOrigin(w:GetTranslation())
		mdl:SetRenderAngles(w:GetAngles())
		mdl:SetupBones()
		mdl:DrawModel()
	end
	return true
end

local function letgo2(wep)
	if wep.MH_Draw then wep.DrawWorldModel2 = wep.MH_Draw[1] wep.MH_Draw = nil end
	if IsValid(wep.MH_Model) then wep.MH_Model:Remove() end
	wep.MH_Model = nil
end
hook.Add("EntityRemoved", "manhunt_kills_grip", function(ent)
	if IsValid(ent.MH_Model) then ent.MH_Model:Remove() end
end)

local function back(was, i, def, name)
	local v = was and was[i]
	if v == nil then v = def and def[name] end
	return v
end

function MH.DropGrip(wep)
	local was, def = wep.MH_Saved, weapons.Get(wep:GetClass())
	wep.WorldPos = back(was, 1, def, "WorldPos")
	wep.WorldAng = back(was, 2, def, "WorldAng")
	wep.weaponPos = back(was, 3, def, "weaponPos")
	wep.weaponAng = back(was, 4, def, "weaponAng")
	wep.WorldModelExchange = back(was, 5, def, "WorldModelExchange")
	wep.MH_Saved, wep.MH_Gripped = nil, nil
end

hook.Add("Think", "manhunt_kills_fov", function()
	local ply = LocalPlayer()
	if !IsValid(ply) then return end

	local hg_fov = GetConVar("hg_fov")
	if !hg_fov or fov:GetInt() <= 0 then return end

	local on = ply:GetNWFloat("MH_Kill", 0) > CurTime()

	if on and !myfov then
		myfov = hg_fov:GetInt()
		RunConsoleCommand("hg_fov", math.Clamp(fov:GetInt(), 75, 130))
	elseif !on and myfov then
		RunConsoleCommand("hg_fov", myfov)
		myfov = nil
	end
end)

hook.Add("Think", "manhunt_kills_grip", function()
	for _, ply in ipairs(player.GetAll()) do
		local wep = ply:GetActiveWeapon()
		if !IsValid(wep) then continue end

		local on = ply:GetNWFloat("MH_Kill", 0) > CurTime()
		if on and !wep.MH_Gripped and !wep.MH_Model then
			local g = !hold2(wep, ply) and gripOf(wep)
			if g then MH.HoldGrip(wep, g) end
		elseif !on then
			if wep.MH_Model then letgo2(wep) end
			if wep.MH_Gripped then MH.DropGrip(wep) end
		end
	end
end)
