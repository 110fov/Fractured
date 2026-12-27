-- Mines (entities/ent_frac_mine.lua; weapon_hg_landmine, weapon_hg_pfm1).
--   the landmine: a step on it clicks and holds. Nothing happens while the foot stays there. Off it,
--     and the leg is gone. Scissors and E: whoever has them can cut the fuse, the one on it or a friend.
--   the PFM-1: a green plastic wing out of a handful, flutters down and lies there. It takes the foot
--     (or the hand) that is on it and nothing much else.
hg = hg or {}
hg.Mines = hg.Mines or {}
local M = hg.Mines
M.CUT = 5.5 -- seconds to cut the fuse
M.REACH = 94

function M.On(ply)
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

hook.Add("SetupMove", "hg_mines", function(ply, mv, cmd)
	local e = M.On(ply)
	if e then
		-- nobody runs with that under their foot; the first second nobody moves at all
		mv:SetMaxClientSpeed(CurTime() < ply:GetNWFloat("hgMineStiff", 0) and 1 or 42)
		mv:SetMaxSpeed(mv:GetMaxClientSpeed())
	end
	if ply:GetNWFloat("hgMineCut", 0) > 0 then mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1) end
end)
hook.Add("StartCommand", "hg_mines", function(ply, cmd)
	if ply:GetNWFloat("hgMineCut", 0) > 0 then cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK)) end
end)

if SERVER then
	util.AddNetworkString("hg_mine")

	local function Fx(pos, big)
		net.Start("hg_mine") net.WriteVector(pos) net.WriteBool(big) net.SendPVS(pos)
		sound.Play("weapons/explode" .. math.random(3, 5) .. ".wav", pos, big and 95 or 84, big and math.random(112, 122) or math.random(142, 158), big and 1 or 0.75)
		sound.Play("physics/concrete/concrete_break" .. math.random(2, 3) .. ".wav", pos, 80, 90)
		util.Decal("Scorch", pos + vector_up * 6, pos - vector_up * 12)
		util.ScreenShake(pos, big and 12 or 6, 30, 0.6, big and 420 or 200)
	end

	local function Hit(org, what)
		local list = hg.organism.input_list
		if list and list[what] then pcall(list[what], org, 0, 1, DamageInfo()) end
	end

	-- ply: whose foot (hand) it was, limb: the end that was on it
	function M.Boom(e, ply, limb)
		if e.gone then return end
		e.gone = true
		local pfm, pos, by = e:GetPfm(), e:GetPos() + vector_up * 2, e.by
		local on = M.On(IsValid(ply) and ply or NULL)
		for _, p in player.Iterator() do if p:GetNWEntity("hgMine") == e then p:SetNWEntity("hgMine", NULL) end end
		Fx(pos, not pfm)
		if hg.ExplosionEffect then hg.ExplosionEffect(pos, 200, 30) end
		local far = pfm and 27 or 80
		local list = {}
		for _, p in player.Iterator() do
			local body = p:Alive() and hg.GetCurrentCharacter(p)
			local d = IsValid(body) and (body == p and p:GetPos() or body:NearestPoint(pos)):Distance(pos)
			if d and (p == ply or d < far) then list[#list + 1] = { p, d } end
		end
		e:Remove()
		for _, v in ipairs(list) do
			local p, d = v[1], v[2]
			local org = p.organism
			local dmg = DamageInfo()
			dmg:SetDamage(p == ply and 12 or 6) dmg:SetDamageType(DMG_BLAST) dmg:SetDamagePosition(pos)
			dmg:SetAttacker(IsValid(by) and by or game.GetWorld()) dmg:SetInflictor(game.GetWorld()) dmg:SetDamageForce(vector_up)
			hook.Run("HomigradDamage", p, dmg, HITGROUP_LEFTLEG, hg.GetCurrentCharacter(p), 0.5)
			if not org or org.godmode then continue end
			local k = 1 - math.Clamp(d / far, 0, 1)
			org.disorientation = math.min((org.disorientation or 0) + (pfm and 1.5 or 4) * (p == ply and 1 or k), 8)
			if p == ply then
				local side = limb and limb:sub(1, 1) or math.random(2) == 1 and "l" or "r"
				local what = limb or side .. "foot"
				local other = side == "l" and "r" or "l"
				org.painadd = (org.painadd or 0) + (pfm and 45 or 70)
				org.shock = (org.shock or 0) + (pfm and 8 or 22)
				if not IsValid(p.FakeRagdoll) then hg.Fake(p, nil, nil, true) end
				-- the big one mostly takes it at the knee and breaks what stood next to it
				if not pfm and not limb and math.random() < 0.6 then what = side .. "leg" end
				timer.Simple(0.03, function()
					if not IsValid(p) or not p.organism then return end
					pcall(hg.organism.AmputateLimb, p.organism, what)
					if not pfm then Hit(p.organism, other .. "leglow") if math.random() < 0.5 then Hit(p.organism, other .. "legup") end end
					local rag = p.FakeRagdoll
					if IsValid(rag) then
						for i = 0, rag:GetPhysicsObjectCount() - 1 do
							local o = rag:GetPhysicsObjectNum(i)
							o:AddVelocity(vector_up * (pfm and 90 or 230) + VectorRand(-40, 40))
						end
					end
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
		e:SetOn(ply)
		ply:SetNWEntity("hgMine", e)
		ply:SetNWFloat("hgMineStiff", CurTime() + 1.1)
		-- the right foot is the one that is on it
		local yaw = Angle(0, ply:EyeAngles().y, 0)
		local to = e:GetPos() - yaw:Right() * 3.6 - yaw:Forward() * 0.5
		to.z = ply:GetPos().z
		if not util.TraceHull({ start = to, endpos = to, mins = ply:OBBMins(), maxs = ply:OBBMaxs(), filter = { ply, e }, mask = MASK_PLAYERSOLID }).Hit then ply:SetPos(to) end
		ply:SetVelocity(-ply:GetVelocity())
		e.at = ply:GetPos()
		sound.Play("weapons/slam/mine_mode.wav", e:GetPos(), 62, 62)
		sound.Play("buttons/lever7.wav", e:GetPos(), 58, 145, 0.8)
		ply:Notify("Click. It's under my right foot. If I lift it, I'm dead.", true, "hgmine", 5)
		timer.Simple(4, function() if IsValid(e) and IsValid(ply) and e:GetOn() == ply then ply:Notify(ply:HasWeapon("weapon_hg_scissors") and "The scissors. Look down, hold E, cut the fuse." or "Somebody with scissors could cut the fuse. Don't move.", true, "hgmine2", 5) end end)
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
					for _, p in player.Iterator() do if p:GetNWEntity("hgMine") == e then p:SetNWEntity("hgMine", NULL) p:Notify("It's cut. I can move. I can move.", true, "hgmine", 4) end end
					sound.Play("physics/metal/metal_solid_strain4.wav", e:GetPos(), 60, 170, 0.7)
					SafeRemoveEntityDelayed(e, 60)
				end
			end
		end
	end)

	hook.Add("PlayerSpawn", "hg_mines", function(ply) ply:SetNWEntity("hgMine", NULL) ply:SetNWFloat("hgMineCut", 0) end)
	return
end

---------------------------------------------------------------------------
-- how it looks
---------------------------------------------------------------------------
net.Receive("hg_mine", function()
	local pos, big = net.ReadVector(), net.ReadBool()
	local em = ParticleEmitter(pos)
	if not em then return end
	local k = big and 1 or 0.5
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
	st = st or { on = 0, cut = 0, at = CurTime() }
	ply.hgMineSt = st
	local now, H = CurTime(), hg.FracHands
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at = now
	local free = not IsValid(wep) or H and H.EMPTY[wep:GetClass()]
	st.on = math.Approach(st.on, on and free and cut <= 0 and 1 or 0, dt / 0.35)
	st.cut = math.Approach(st.cut, cut > 0 and 1 or 0, dt / 0.4)
	if st.on <= 0 and st.cut <= 0 then ply.hgMineSt = nil return end
	local fr = H and H.Frame(ply)
	if not fr or not hg.LimpKit then return end
	local f, r, z = fr.fwd, fr.right, fr.up
	local function S(n) return math.sin(now * (31 + n * 7) + n * 2) * 0.16 + math.sin(now * 2.1 + n) * 0.5 end
	if st.on > 0 then
		local w = H.Ease(st.on)
		for i, side in ipairs({ "L", "R" }) do
			local d = side == "L" and -1 or 1
			local pos = fr.mid + r * d * (16 + S(i)) + f * (6 + S(i + 2)) - z * (9 + S(i + 4))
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

hook.Add("PostHGCalcView", "hg_mines", function(ply, view)
	if not view or ply ~= LocalPlayer() or not M.On(ply) then return end
	local n = CurTime()
	view.angles = view.angles + Angle(math.sin(n * 33) * 0.09, math.sin(n * 27) * 0.09, math.sin(n * 1.6) * 0.7)
end)

local mine = {}
hook.Add("HUDPaint", "hg_mines", function()
	local ply, K = LocalPlayer(), hg.Kit
	if not K or not ply:Alive() then return end
	local on, cut = M.On(ply), ply:GetNWFloat("hgMineCut", 0)
	local e = (on or (mine.next or 0) < CurTime()) and (on and M.Still(ply, mine.e) or M.Aimed(ply)) or mine.e
	if (mine.next or 0) < CurTime() then mine.next = CurTime() + 0.2 end
	mine.e = IsValid(e) and not e:GetCut() and e:GetPos():Distance(ply:EyePos()) < M.REACH + 8 and e or nil
	mine.a = math.Approach(mine.a or 0, (mine.e or cut > 0) and 1 or 0, FrameTime() * 5)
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