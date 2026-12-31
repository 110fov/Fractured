-- Mines (entities/ent_frac_mine.lua; weapon_hg_landmine, weapon_hg_pfm1).
--   the landmine: a step on it clicks and holds. Nothing happens while the foot stays there. Off it,
--     and the leg is gone. Scissors and E: whoever has them can cut the fuse, the one on it or a friend.
--     The first try to walk away is only a thought ("I'm not sure I should do that."), whoever goes on
--     trying walks off it.
--   the PFM-1: a green plastic wing, laid in the grass by hand. It takes what is on it and nothing much
--     else: a foot, but a hand, an arm or a head as well, and its shell is thrown up and turns over.
hg = hg or {}
hg.Mines = hg.Mines or {}
local M = hg.Mines
M.CUT = 5.5 -- seconds to cut the fuse
M.REACH = 94
M.TRY = 2.4 -- seconds of trying to walk off it before they really do
M.DEEP = 1.7 -- how deep it lies: only the plate looks out

-- how it lies in the ground (the pin side of it is to the right of whoever looks along yaw)
function M.Lay(spot, up, yaw, deep)
	local f = Angle(0, yaw - 90, 0):Forward()
	f = (f - up * f:Dot(up)):GetNormalized()
	return spot - up * (deep or M.DEEP), f:AngleEx(up)
end

function M.On(ply)
	if not IsValid(ply) then return end -- (shot or blown up: nobody was standing on it)
	local e = ply:GetNWEntity("hgMine")
	return IsValid(e) and e:GetClass() == "ent_frac_mine" and e or nil
end

-- the live landmine somebody is bending over with E held
function M.Aimed(ply)
	local eye, aim = ply:EyePos(), ply:GetAimVector()
	for _, e in ipairs(ents.FindByClass("ent_frac_mine")) do
		if e.GetPfm and not e:GetPfm() and not e:GetCut() then
			local at = e:GetPos() + vector_up * 2
			if at:Distance(eye) < M.REACH and util.DistanceToLine(eye, eye + aim * 110, at) < 12 then return e end
		end
	end
end

-- down on one knee the same look points somewhere else: while cutting only turning away counts
function M.Still(ply, e)
	if not IsValid(e) or e:GetCut() then return end
	local to = e:GetPos() - ply:GetPos()
	to.z = 0
	return to:Length() < 74 and (to:Length() < 14 or ply:GetAimVector():Dot((e:GetPos() - ply:EyePos()):GetNormalized()) > 0.4) and e or nil
end

function M.CanCut(ply)
	return ply:HasWeapon("weapon_hg_scissors") and hg.CanUseRightHand(ply) and not IsValid(ply:GetNWEntity("FakeRagdoll"))
end

local WALK = bit.bor(IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT, IN_JUMP)
hook.Add("SetupMove", "hg_mines", function(ply, mv, cmd)
	local e = M.On(ply)
	if e then
		if SERVER then M.Try(ply, bit.band(mv:GetButtons(), WALK) ~= 0) end
		local stiff = ply:GetNWFloat("hgMineStiff", 0) - CurTime()
		if stiff <= 0 and ply:GetNWBool("hgMineGo", false) then
			mv:SetMaxClientSpeed(42) mv:SetMaxSpeed(42) -- they mean it
		else
			mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(WALK)))
			mv:SetForwardSpeed(0) mv:SetSideSpeed(0)
			mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1)
			local v = mv:GetVelocity()
			local to = ply:GetNWVector("hgMineTo", mv:GetOrigin()) - mv:GetOrigin()
			to.z = 0
			-- the step they were in is finished on it, and there they stay
			if stiff > 0.2 and to:Length() < 24 then to:Mul(9) else to = Vector(0, 0, 0) end
			to.z = math.min(v.z, 0)
			mv:SetVelocity(to)
		end
	end
	if ply:GetNWFloat("hgMineCut", 0) > 0 then mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1) end
end)
hook.Add("StartCommand", "hg_mines", function(ply, cmd)
	if ply:GetNWFloat("hgMineCut", 0) > 0 then cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK)) end
end)

if SERVER then
	util.AddNetworkString("hg_mine")

	local function Fx(pos, big, ang)
		net.Start("hg_mine") net.WriteVector(pos) net.WriteBool(big) net.WriteAngle(ang or angle_zero) net.SendPVS(pos)
		sound.Play("weapons/explode" .. math.random(3, 5) .. ".wav", pos, big and 95 or 88, big and math.random(112, 122) or math.random(138, 152), big and 1 or 0.9)
		sound.Play("physics/concrete/concrete_break" .. math.random(2, 3) .. ".wav", pos, 80, 90)
		util.Decal("Scorch", pos + vector_up * 6, pos - vector_up * 12)
		util.ScreenShake(pos, big and 12 or 7, 30, 0.6, big and 420 or 240)
	end

	local function Hit(org, what)
		local list = hg.organism.input_list
		if list and list[what] then pcall(list[what], org, 0, 1, DamageInfo()) end
	end

	-- nobody stands on it any more
	function M.Free(ply)
		ply:SetNWEntity("hgMine", NULL)
		ply:SetNWBool("hgMineGo", false)
		ply:SetNWFloat("hgMineTry", 0)
		ply.hgMineTry, ply.hgMineFresh, ply.hgMineSaid = nil, nil, nil
	end

	-- the end that was on it is gone: a head, a hand, an arm, a foot, a leg
	local function Pop(body, org, what)
		if what == "head" then
			if IsValid(body) and hg.ExplodeHead then hg.ExplodeHead(body, vector_up) end
		elseif org then
			local ok, err = pcall(hg.organism.AmputateLimb, org, what, "blast")
			if not ok then ErrorNoHalt("[mines] " .. tostring(err) .. "\n") end
		end
	end

	-- the body is thrown up from where it went off, that part of it the most
	local function Throw(rag, pos, up)
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local o = rag:GetPhysicsObjectNum(i)
			if IsValid(o) then
				local k = 1 - math.Clamp(o:GetPos():Distance(pos) / 60, 0, 0.75)
				o:AddVelocity((vector_up * up + (o:GetPos() - pos):GetNormalized() * up * 0.5) * k + VectorRand(-30, 30))
			end
		end
	end

	-- ply: who had it under them, limb: which end of them ("body": none that comes off), rag: a body
	function M.Boom(e, ply, limb, rag)
		if e.gone then return end
		e.gone = true
		local pfm, pos, by = e:GetPfm(), e:GetPos() + e:GetUp() * 2, e.by
		if not (IsValid(ply) and ply:IsPlayer()) then ply = nil end
		for _, p in player.Iterator() do if p:GetNWEntity("hgMine") == e then M.Free(p) end end
		Fx(pos, not pfm, e:GetAngles())
		if hg.ExplosionEffect then hg.ExplosionEffect(pos, pfm and 260 or 340, pfm and 40 or 60) end
		local far = pfm and 27 or 80
		local list = {}
		for _, p in player.Iterator() do
			local body = p:Alive() and hg.GetCurrentCharacter(p)
			local d = IsValid(body) and (body == p and p:GetPos() or body:NearestPoint(pos)):Distance(pos)
			if d and (p == ply or d < far) then list[#list + 1] = { p, d } end
		end
		e:Remove()
		-- somebody dead lay on it
		if IsValid(rag) and not ply then
			if limb and limb ~= "body" then Pop(rag, rag.organism, limb) end
			timer.Simple(0, function() if IsValid(rag) then Throw(rag, pos, pfm and 150 or 300) end end)
		end
		for _, v in ipairs(list) do
			local p, d = v[1], v[2]
			local org = p.organism
			local dmg = DamageInfo()
			dmg:SetDamage(p == ply and 12 or 6) dmg:SetDamageType(DMG_BLAST) dmg:SetDamagePosition(pos)
			dmg:SetAttacker(IsValid(by) and by or game.GetWorld()) dmg:SetInflictor(game.GetWorld()) dmg:SetDamageForce(vector_up)
			hook.Run("HomigradDamage", p, dmg, p == ply and limb == "head" and HITGROUP_HEAD or HITGROUP_LEFTLEG, hg.GetCurrentCharacter(p), 0.5)
			if not org or org.godmode then continue end
			local k = 1 - math.Clamp(d / far, 0, 1)
			org.disorientation = math.min((org.disorientation or 0) + (pfm and 1.5 or 4) * (p == ply and 1 or k), 8)
			if p == ply then
				local side = limb and limb:match("^[lr]") or math.random(2) == 1 and "l" or "r"
				local what = limb or side .. "foot"
				local other = side == "l" and "r" or "l"
				org.painadd = (org.painadd or 0) + (pfm and 45 or 70)
				org.shock = (org.shock or 0) + (pfm and 8 or 22)
				if not IsValid(p.FakeRagdoll) then hg.Fake(p, nil, nil, true) end
				-- the big one mostly takes it at the knee and breaks what stood next to it
				if not pfm and not limb and math.random() < 0.6 then what = side .. "leg" end
				timer.Simple(0.03, function()
					if not IsValid(p) or not p.organism then return end
					local body = p.FakeRagdoll
					if what == "body" then
						-- lying on it with the chest: nothing to come off, a hole instead
						if hg.organism.AddWoundManual then for i = 1, pfm and 2 or 4 do pcall(hg.organism.AddWoundManual, p, pfm and 30 or 45, VectorRand(-3, 3), AngleRand(), "ValveBiped.Bip01_Spine2", CurTime()) end end
						Hit(p.organism, "chest")
					else Pop(IsValid(body) and body or p, p.organism, what) end
					if not pfm and not limb then Hit(p.organism, other .. "leglow") if math.random() < 0.5 then Hit(p.organism, other .. "legup") end end
					if IsValid(body) then Throw(body, pos, pfm and 150 or 330) end
				end)
				if hg.BloodMist then hg.BloodMist(p, pos, vector_up, pfm and 6 or 11) end
			else
				org.painadd = (org.painadd or 0) + (pfm and 22 or 34) * k
				if k > (pfm and 0.25 or 0.5) then
					Hit(org, (math.random(2) == 1 and "l" or "r") .. "leglow")
					if not IsValid(p.FakeRagdoll) then hg.Fake(p) end
				elseif not pfm and k > 0.2 and hg.LightStunPlayer then hg.LightStunPlayer(p, 1.5) end
			end
		end
	end

	function M.Step(e, ply)
		local now = CurTime()
		M.Free(ply)
		e:SetOn(ply)
		-- the right foot is the one that is on it: the last few inches they glide there with the step
		-- they were taking (SetupMove above)
		local yaw = Angle(0, ply:EyeAngles().y, 0)
		local to = e:GetPos() - yaw:Right() * 3.6 - yaw:Forward() * 0.5
		to.z = ply:GetPos().z
		if util.TraceHull({ start = to + vector_up, endpos = to + vector_up, mins = ply:OBBMins(), maxs = ply:OBBMaxs(), filter = { ply, e }, mask = MASK_PLAYERSOLID }).Hit then to = ply:GetPos() end
		ply:SetNWVector("hgMineTo", to)
		ply:SetNWFloat("hgMineStiff", now + 0.9)
		ply:SetNWEntity("hgMine", e)
		e.at, e.settle = to, now + 0.6
		sound.Play("weapons/slam/mine_mode.wav", e:GetPos(), 62, 62)
		sound.Play("buttons/lever7.wav", e:GetPos(), 58, 145, 0.8)
		ply:ViewPunch(Angle(2.2, 0, 0.8))
		ply:Notify("Click. It's under my right foot. If I lift it, I'm dead.", true, "hgmine", 5)
		timer.Simple(4, function() if IsValid(e) and IsValid(ply) and e:GetOn() == ply then ply:Notify(ply:HasWeapon("weapon_hg_scissors") and "The scissors. Look down, hold E, cut the fuse." or "Somebody with scissors could cut the fuse. Don't move.", true, "hgmine2", 5) end end)
	end

	-- wanting to walk off: the first try is only a thought. Whoever keeps at it gets to
	function M.Try(ply, want)
		local now, dt = CurTime(), FrameTime()
		local try = ply.hgMineTry or 0
		-- (the key that brought them onto it does not count)
		if not want then ply.hgMineFresh = true end
		if want and ply.hgMineFresh and now > ply:GetNWFloat("hgMineStiff", 0) and ply:GetNWFloat("hgMineCut", 0) <= 0 then
			if try <= 0 and now > (ply.hgMineSaid or 0) then
				ply.hgMineSaid = now + 5
				ply:Notify("I'm not sure I should do that.", 1, "hgmine3", 0)
				local e = M.On(ply)
				if e then sound.Play("physics/metal/metal_solid_strain" .. math.random(3, 4) .. ".wav", e:GetPos(), 52, 175, 0.35) end
			end
			try = math.min(try + dt, M.TRY)
		else try = math.max(try - dt * 0.4, 0) end
		ply.hgMineTry = try
		if try >= M.TRY then ply:SetNWBool("hgMineGo", true) elseif try <= 0 and ply:GetNWBool("hgMineGo", false) then ply:SetNWBool("hgMineGo", false) end
		local shown = math.Round(try / M.TRY, 1)
		if ply:GetNWFloat("hgMineTry", 0) ~= shown then ply:SetNWFloat("hgMineTry", shown) end
	end

	-- cutting
	timer.Create("hg_mines", 0.1, 0, function()
		for _, ply in player.Iterator() do
			local at = ply:GetNWFloat("hgMineCut", 0)
			local e = ply:Alive() and ply:KeyDown(IN_USE) and M.CanCut(ply) and not (ply.organism and ply.organism.otrub) and (at > 0 and M.Still(ply, ply.hgMineCutting) or at <= 0 and M.Aimed(ply)) or nil
			if at > 0 and (not e or e ~= ply.hgMineCutting) then
				ply:SetNWFloat("hgMineCut", 0)
				-- pulling the hand away in a hurry
				local was = ply.hgMineCutting
				if IsValid(was) and CurTime() - at > 2 and math.random(8) == 1 then M.Boom(was, IsValid(was:GetOn()) and was:GetOn() or ply, not IsValid(was:GetOn()) and "rhand" or nil) end
			elseif e and at <= 0 then
				ply.hgMineCutting = e
				ply:SetNWFloat("hgMineCut", CurTime())
				ply:SetNWEntity("hgMineCutE", e)
				ply:SelectWeapon("weapon_hg_scissors")
				ply.hgSnip = CurTime() + 1.4
			elseif e then
				-- shuffle up until the hands reach
				local to = e:GetPos() - ply:GetPos()
				to.z = 0
				if to:Length() > 31 and M.On(ply) ~= e and ply:IsOnGround() then ply:SetVelocity(to:GetNormalized() * 70) end
				if CurTime() > (ply.hgSnip or 0) then ply.hgSnip = CurTime() + math.Rand(0.9, 1.4) sound.Play("weapons/knife/knife_deploy1.wav", e:GetPos(), 52, math.random(135, 160), 0.6) end
				if CurTime() - at > M.CUT then
					ply:SetNWFloat("hgMineCut", 0)
					e:SetCut(true)
					e:SetOn(NULL)
					for _, p in player.Iterator() do if p:GetNWEntity("hgMine") == e then M.Free(p) p:Notify("It's cut. I can move. I can move.", true, "hgmine", 4) end end
					sound.Play("physics/metal/metal_solid_strain4.wav", e:GetPos(), 60, 170, 0.7)
					SafeRemoveEntityDelayed(e, 60)
				end
			end
		end
	end)

	hook.Add("PlayerSpawn", "hg_mines", function(ply) M.Free(ply) ply:SetNWFloat("hgMineCut", 0) end)
	return
end

---------------------------------------------------------------------------
-- how it looks
---------------------------------------------------------------------------
-- the chest's frame with the shoulders where the bent back has them (hgKneel: cl_item_hands.lua)
function M.Bent(ply, fr)
	local by = ply.hgBentBy
	if not by or CurTime() - by.at > 0.2 then return fr end
	return { mid = fr.mid, fwd = fr.fwd, right = fr.right, up = fr.up, R = fr.R + by.R, L = fr.L + by.L }
end

-- the plate (0 up .. 1 stepped on) and the pin: true = pulled and gone, or how far it is out
local BONES = {}
function M.Dress(mdl, down, out, gone)
	local name = mdl:GetModel()
	local ids = BONES[name]
	if not ids then
		ids = { mdl:LookupBone("plate"), mdl:LookupBone("pin") }
		if not ids[1] or not ids[2] then return end
		BONES[name] = ids
	end
	mdl:ManipulateBonePosition(ids[1], Vector(0, 0, -0.32 * (down or 0)))
	mdl:ManipulateBonePosition(ids[2], out or vector_origin)
	mdl:ManipulateBoneScale(ids[2], gone and vector_origin or Vector(1, 1, 1))
	mdl:SetupBones()
end

-- the earth round it, in the colour of the ground it was dug out of
local earth
function M.Earth(who, spot, ang, k)
	if k <= 0.02 then return end
	if not IsValid(earth) then
		earth = ClientsideModel("models/fractured/landmine_earth.mdl")
		if not IsValid(earth) then return end
		earth:SetNoDraw(true)
	end
	local c = who.hgSoil
	if not c then
		local s = render.GetSurfaceColor(spot + ang:Up() * 12, spot - ang:Up() * 12)
		if not s or s.x + s.y + s.z < 0.02 or s.x < 0 then s = Vector(0.33, 0.27, 0.2) end
		-- (turned over it is a little browner and darker than what lay on top)
		c = { math.min(s.x * 0.78 + 0.07, 1), math.min(s.y * 0.76 + 0.055, 1), math.min(s.z * 0.7 + 0.03, 1) }
		who.hgSoil = c
	end
	earth:SetPos(spot - ang:Up() * (0.9 * (1 - k)))
	earth:SetAngles(ang)
	earth:SetModelScale(0.55 + 0.45 * k, 0)
	earth:SetupBones()
	render.SetColorModulation(c[1], c[2], c[3])
	earth:DrawModel()
	render.SetColorModulation(1, 1, 1)
end

-- what is left of a PFM-1: thrown up, turning over and over, and down again somewhere
local shells = {}
function M.Shell(pos, ang)
	local e = ClientsideModel("models/fractured/pfm1.mdl")
	if not IsValid(e) then return end
	e:SetPos(pos) e:SetAngles(ang) e:SetColor(Color(74, 70, 60))
	local v = VectorRand() * 55
	v.z = math.Rand(250, 320)
	shells[#shells + 1] = { e = e, v = v, a = ang, axis = Vector(math.Rand(-1, 1), math.Rand(-1, 1), 0.2):GetNormalized(), spin = math.Rand(900, 1300), at = CurTime(), em = ParticleEmitter(pos), smoke = 0 }
	if #shells > 12 then local o = table.remove(shells, 1) if IsValid(o.e) then o.e:Remove() end if o.em then o.em:Finish() end end
end
hook.Add("Think", "hg_mine_shells", function()
	if not shells[1] then return end
	local now, dt = CurTime(), math.min(FrameTime(), 0.05)
	for i = #shells, 1, -1 do
		local s = shells[i]
		local age = now - s.at
		if not IsValid(s.e) or age > 14 then
			if IsValid(s.e) then s.e:Remove() end
			if s.em then s.em:Finish() end
			table.remove(shells, i)
			continue
		end
		if age > 12 then s.e:SetRenderMode(RENDERMODE_TRANSCOLOR) s.e:SetColor(Color(74, 70, 60, 255 * (1 - (age - 12) / 2))) end
		if not s.still then
			local from = s.e:GetPos()
			s.v.z = s.v.z - 600 * dt
			local to = from + s.v * dt
			local tr = util.TraceLine({ start = from, endpos = to - vector_up * 0.6, mask = MASK_SOLID_BRUSHONLY })
			s.a:RotateAroundAxis(s.axis, s.spin * dt)
			if tr.Hit and not tr.StartSolid then
				to = tr.HitPos + tr.HitNormal * 0.6
				local into = s.v:Dot(tr.HitNormal)
				if into < 0 then s.v = (s.v - tr.HitNormal * (1.36 * into)) * 0.6 end
				s.spin = s.spin * 0.45
				if math.abs(into) > 60 then sound.Play("physics/plastic/plastic_box_impact_soft" .. math.random(4) .. ".wav", to, 58, math.random(125, 145), 0.6) end
				if tr.HitNormal.z > 0.6 and s.v:Length() < 45 then
					s.still = true
					local f = s.a:Forward()
					f = (f - tr.HitNormal * f:Dot(tr.HitNormal)):GetNormalized()
					if f:LengthSqr() < 0.5 then f = tr.HitNormal:Angle():Up() end
					s.a = f:AngleEx(tr.HitNormal)
				end
			elseif tr.StartSolid then s.still = true end
			s.e:SetPos(to) s.e:SetAngles(s.a)
		end
		if s.em and age < 3.5 and now > s.smoke then
			s.smoke = now + (s.still and 0.09 or 0.02)
			local p = s.em:Add("particle/smokesprites_000" .. math.random(9), s.e:GetPos())
			if p then p:SetVelocity(VectorRand() * 5 + vector_up * 12) p:SetDieTime(math.Rand(0.5, 1.1)) p:SetStartAlpha(90 * (1 - age / 3.5)) p:SetEndAlpha(0) p:SetStartSize(1) p:SetEndSize(math.Rand(5, 9)) p:SetRoll(math.Rand(0, 360)) p:SetColor(88, 84, 78) end
		end
	end
end)

net.Receive("hg_mine", function()
	local pos, big, lay = net.ReadVector(), net.ReadBool(), net.ReadAngle()
	if not big then M.Shell(pos, lay) end
	local em = ParticleEmitter(pos)
	if not em then return end
	local k = big and 1 or 0.62
	-- sparks and bits of plastic, flat and fast
	for i = 1, big and 26 or 20 do
		local p = em:Add("effects/spark", pos)
		if p then
			local v = VectorRand() * (big and 460 or 330) v.z = math.abs(v.z) * 0.8 + 40
			p:SetVelocity(v) p:SetGravity(Vector(0, 0, -520)) p:SetAirResistance(60) p:SetDieTime(math.Rand(0.12, 0.45)) p:SetStartAlpha(255) p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.7, 1.5)) p:SetEndSize(0) p:SetStartLength(math.Rand(4, 10)) p:SetEndLength(1) p:SetColor(255, 196, 120) p:SetCollide(true) p:SetBounce(0.3)
		end
	end
	-- dust pushed out along the ground
	for i = 1, big and 22 or 14 do
		local p = em:Add("particle/smokesprites_000" .. math.random(9), pos)
		if p then
			local a = math.rad(360 / (big and 22 or 14) * i + math.Rand(-8, 8))
			p:SetVelocity(Vector(math.cos(a), math.sin(a), 0.08) * math.Rand(190, 260) * k) p:SetAirResistance(190) p:SetDieTime(math.Rand(0.5, 1.1)) p:SetStartAlpha(120) p:SetEndAlpha(0)
			p:SetStartSize(4 * k) p:SetEndSize(26 * k) p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-1, 1)) p:SetColor(96, 86, 72)
		end
	end
	local l = render.GetLightColor(pos + vector_up * 10) * 255
	for i = 1, big and 34 or 16 do
		local p = em:Add("particle/smokesprites_000" .. math.random(9), pos)
		if p then
			local v = VectorRand() * 130 * k v.z = math.Rand(90, 420) * k
			local c = math.Rand(0.7, 1)
			p:SetVelocity(v) p:SetAirResistance(140) p:SetGravity(Vector(0, 0, -120)) p:SetDieTime(math.Rand(0.9, 2.4)) p:SetStartAlpha(210) p:SetEndAlpha(0)
			p:SetStartSize(5 * k) p:SetEndSize(math.Rand(26, 52) * k) p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-1, 1)) p:SetColor((40 + l.x * 0.35) * c, (34 + l.y * 0.3) * c, (27 + l.z * 0.24) * c)
		end
	end
	for i = 1, big and 46 or 22 do
		local p = em:Add("effects/fleck_cement" .. math.random(2), pos)
		if p then
			local v = VectorRand() * 170 * k v.z = math.Rand(140, 520) * k
			p:SetVelocity(v) p:SetGravity(Vector(0, 0, -600)) p:SetDieTime(math.Rand(0.8, 1.9)) p:SetStartAlpha(255) p:SetEndAlpha(255) p:SetStartSize(math.Rand(0.6, 2.2)) p:SetEndSize(0.4) p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-9, 9)) p:SetColor(52, 44, 34) p:SetCollide(true) p:SetBounce(0.2)
		end
	end
	for i = 1, 5 do
		local p = em:Add("effects/fire_cloud" .. math.random(2), pos + vector_up * 4)
		if p then p:SetVelocity(VectorRand() * 60 * k + vector_up * 90 * k) p:SetDieTime(math.Rand(0.09, 0.17)) p:SetStartAlpha(255) p:SetEndAlpha(0) p:SetStartSize(9 * k) p:SetEndSize(44 * k) p:SetRoll(math.Rand(0, 360)) p:SetColor(255, 210, 150) end
	end
	em:Finish()
	local d = DynamicLight(math.random(4000, 4090))
	if d then d.pos = pos + vector_up * 12 d.r, d.g, d.b = 255, 170, 80 d.brightness = 4 d.decay = 2600 d.size = 380 * k d.dietime = CurTime() + 0.2 end
	local far = EyePos():Distance(pos)
	if far < 260 * k + 60 then LocalPlayer():SetDSP(far < 120 and 35 or 32, false) end
end)

-- standing on it: every muscle tight, the arms out. Cutting it: both hands down there
function M.Arms(ent, ply, wep)
	if ent ~= ply then return end
	local on, cut = M.On(ply), ply:GetNWFloat("hgMineCut", 0)
	local st = ply.hgMineSt
	if not on and cut <= 0 and not st then return end
	st = st or { on = 0, cut = 0, try = 0, stand = 0, at = CurTime() }
	ply.hgMineSt = st
	local now, H = CurTime(), hg.FracHands
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at = now
	local free = not IsValid(wep) or H and H.EMPTY[wep:GetClass()]
	st.on = math.Approach(st.on, on and free and cut <= 0 and 1 or 0, dt / 0.35)
	st.cut = math.Approach(st.cut, cut > 0 and 1 or 0, dt / 0.4)
	st.stand = math.Approach(st.stand, on and cut <= 0 and 1 or 0, dt / 0.4)
	st.try = Lerp(1 - math.exp(-dt * 7), st.try, on and ply:GetNWFloat("hgMineTry", 0) or 0)
	-- (not on the very first frame, where nothing has moved yet)
	if not on and cut <= 0 and st.on <= 0 and st.cut <= 0 and st.stand <= 0 then ply.hgMineSt = nil return end
	local fr = H and H.Frame(ply)
	if not fr or not hg.LimpKit then return end
	local f, r, z = fr.fwd, fr.right, fr.up
	local function S(n) return math.sin(now * (31 + n * 7) + n * 2) * (0.16 + 0.22 * st.try) + math.sin(now * 2.1 + n) * 0.5 end
	if st.on > 0 then
		local w = H.Ease(st.on)
		for i, side in ipairs({ "L", "R" }) do
			local d = side == "L" and -1 or 1
			-- (about to lift the foot: the arms go wider and up, like on a rope)
			local pos = fr.mid + r * d * (16 + 3.5 * st.try + S(i)) + f * (6 + S(i + 2)) - z * (9 - 6 * st.try - d * 2.5 * st.try * math.sin(now * 3.1) + S(i + 4))
			local ang = H.PalmAngle((f * 0.7 + r * d * 0.6 + z * 0.15):GetNormalized(), -z)
			hg.LimpKit.PutArm(ent, side, H.Reach(fr, side, pos, 22), ang, r * d * 0.7 - z * 0.6 - f * 0.4, w)
			H.Curl(ent, side, { 0, 0, 0, w = w, each = { { 2, -4, -4 }, { 0, -6, -6 }, { 0, -8, -6 }, { 4, -8, -8 } } })
		end
	end
	if st.cut > 0 then
		local e = ply:GetNWEntity("hgMineCutE")
		if not IsValid(e) then return end
		local w, t = H.Ease(st.cut), now - cut
		local fuse = e:GetPos() + z * 3.4 - f * 2.5
		local snip = math.max(math.sin(t * 5.2), 0) ^ 3
		local ra = H.PalmAngle((f * 0.55 - z * 0.75 - r * 0.2):GetNormalized(), -r)
		local la = H.PalmAngle((f * 0.5 - z * 0.7 + r * 0.45):GetNormalized(), r)
		hg.LimpKit.PutArm(ent, "R", H.Reach(fr, "R", fuse - f * 6.5 + z * (6 - snip) + r * 2.4, 24.5), ra, r * 0.8 - z * 0.5, w)
		hg.LimpKit.PutArm(ent, "L", H.Reach(fr, "L", fuse - f * 4 + z * 3.4 - r * 3, 24.5), la, -r * 0.8 - z * 0.5, w)
		H.Curl(ent, "L", { -22, -40, -26, w = w })
	end
end

-- the rest of them (hg.BodyDip in cl_item_hands.lua): the weight on the one foot, the knees soft, the
-- eyes on the ground, and when they try to walk the whole body goes ahead of the foot that stays
function M.Body(ply)
	local st = ply.hgMineSt
	if not st or st.stand <= 0 then return end
	local w, k, now = hg.FracHands.Ease(st.stand), st.try, CurTime()
	local shake = math.sin(now * 29) * (0.35 + 0.9 * k)
	return (5 + 9 * k + shake + 1.2 * math.sin(now * 1.7)) * w, (4 - 9 * k + 2 * math.sin(now * 0.9)) * w, (2.2 + 1.8 * k + 0.3 * math.sin(now * 2.3)) * w,
		(3 + 5 * k * math.sin(now * 3.1) + 0.6 * shake) * w, -4 * w, (17 - 5 * k + 2 * math.sin(now * 1.1)) * w
end

hook.Add("PostHGCalcView", "hg_mines", function(ply, view)
	if not view or ply ~= LocalPlayer() or not M.On(ply) then return end
	local n = CurTime()
	local k = ply.hgMineSt and ply.hgMineSt.try or 0
	local a = 0.09 + 0.16 * k
	view.angles = view.angles + Angle(math.sin(n * 33) * a + 1.6 * k, math.sin(n * 27) * a, math.sin(n * 1.6) * 0.7 + 2.2 * k * math.sin(n * 3.1))
end)

local mine = {}
hook.Add("HUDPaint", "hg_mines", function()
	local ply, K = LocalPlayer(), hg.Kit
	if not K or not ply:Alive() then return end
	local on, cut = M.On(ply), ply:GetNWFloat("hgMineCut", 0)
	local e = (on or (mine.next or 0) < CurTime()) and (on and M.Still(ply, mine.e) or M.Aimed(ply)) or mine.e
	if (mine.next or 0) < CurTime() then mine.next = CurTime() + 0.2 end
	mine.e = IsValid(e) and not e:GetCut() and e:GetPos():Distance(ply:EyePos()) < M.REACH + 8 and e or nil
	mine.a = math.Approach(mine.a or 0, (mine.e and hg.Tip("mines") or cut > 0) and 1 or 0, FrameTime() * 5)
	if mine.a <= 0 then return end
	local U, a = K.U, mine.a * 255
	local x, y = ScrW() / 2, ScrH() / 2 + U(92)
	local has = M.CanCut(ply)
	K.Text(cut > 0 and "Cutting the fuse. Hold still" or has and "Hold E: cut the fuse" or "Landmine. Scissors would cut the fuse", "FracK_Small", x, y, Color(232, 224, 210, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, true)
	if cut > 0 then
		local k, w = math.Clamp((CurTime() - cut) / M.CUT, 0, 1), U(190)
		surface.SetDrawColor(14, 12, 10, a * 0.8) surface.DrawRect(x - w / 2, y + U(24), w, U(4))
		surface.SetDrawColor(204, 70, 48, a) surface.DrawRect(x - w / 2, y + U(24), w * k, U(4))
	end
end)