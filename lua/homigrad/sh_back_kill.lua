-- From behind.
--   The infiltrator (Alt+E held at somebody's back who stands there):
--     bare hands: the neck is snapped.  A blade: the throat is cut.  Something blunt: one blow on the head.
--   Anybody who has somebody in a chokehold and a blade on them: R takes it out and puts it to the
--     throat, R again pulls it across. They stay in the arm while it runs, and are laid down.
hg = hg or {}
hg.BackKill = hg.BackKill or {}
local B = hg.BackKill
B.SNAP, B.SLIT, B.SMASH, B.HELD = 1, 2, 3, 4
B.LEN = { 1.25, 1.7, 1.45, 1.3 }
B.HIT = { 0.62, 0.86, 0.74, 0.5 }
B.WORD = { "Snap the neck", "Slit the throat", "Smash the head" }
local REACH, HOLD = 66, 0.35

local BLADES = { "knife", "razor", "scalpel", "cutter", "machete", "cleaver", "kabar", "dagger", "bayonet", "sickle", "katana", "shard", "bottlebroken", "scissors", "kukri", "taiga", "karambit", "balisong", "stiletto" }
function B.IsBlade(wep)
	if not IsValid(wep) then return false end
	local c = wep:GetClass():lower()
	if c == "weapon_hg_throwingknife" then return false end
	for i = 1, #BLADES do if c:find(BLADES[i], 1, true) then return true end end
	return wep.ismelee == true and wep.DamageType == DMG_SLASH and (wep.AttackLen1 or 99) < 58
end
function B.Blade(ply)
	local best
	for _, w in ipairs(ply:GetWeapons()) do if B.IsBlade(w) and (not best or (w.AttackLen1 or 60) < (best.AttackLen1 or 60)) then best = w end end
	return best
end

function B.KindFor(ply)
	local w = ply:GetActiveWeapon()
	if not IsValid(w) or w.GetFists then return not (IsValid(w) and w:GetFists()) and B.SNAP or B.SNAP end
	if B.IsBlade(w) then return B.SLIT end
	if (w.ismelee or w.Base == "weapon_melee") and w.DamageType ~= DMG_SLASH and (w.DamagePrimary or 0) > 4 then return B.SMASH end
end

-- somebody on their feet with their back to you
function B.Target(ply)
	local eye, aim = ply:EyePos(), ply:GetAimVector()
	local tr = util.TraceHull({ start = eye, endpos = eye + aim * REACH, filter = ply, mins = Vector(-6, -6, -6), maxs = Vector(6, 6, 6), mask = MASK_SHOT })
	local v = tr.Entity
	if not IsValid(v) or not v:IsPlayer() or not v:Alive() or IsValid(v:GetNWEntity("FakeRagdoll")) or v:InVehicle() then return end
	if v:GetNWBool("hgSteady", false) then return end -- (the slasher)
	local to = v:GetPos() - ply:GetPos()
	if math.abs(to.z) > 24 then return end
	to.z = 0
	to:Normalize()
	if Angle(0, v:EyeAngles().y, 0):Forward():Dot(to) < 0.4 then return end
	return v
end

function B.Of(ply)
	local at = ply:GetNWFloat("hgBK", 0)
	if at <= 0 then return end
	return ply:GetNWInt("hgBKKind", 0), CurTime() - at, ply:GetNWEntity("hgBKVic"), at
end

hook.Add("SetupMove", "hg_back_kill", function(ply, mv)
	if ply:GetNWFloat("hgBK", 0) > 0 and ply:GetNWInt("hgBKKind", 0) ~= B.HELD or ply:GetNWFloat("hgBKHeld", 0) > CurTime() then mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1) end
end)
hook.Add("StartCommand", "hg_back_kill", function(ply, cmd)
	if ply:GetNWFloat("hgBK", 0) > 0 and ply:GetNWInt("hgBKKind", 0) ~= B.HELD then cmd:RemoveKey(IN_ATTACK) cmd:RemoveKey(IN_ATTACK2) cmd:RemoveKey(IN_JUMP) end
end)

if SERVER then
	local function End(ply)
		ply:SetNWFloat("hgBK", 0)
		ply.hgBK = nil
	end
	B.End = End

	local function Harm(ply, v, amount, dtype, group)
		local w = ply:GetActiveWeapon()
		local d = DamageInfo()
		d:SetDamage(amount) d:SetDamageType(dtype) d:SetAttacker(ply) d:SetInflictor(IsValid(w) and w or ply)
		d:SetDamagePosition(v:EyePos()) d:SetDamageForce(ply:GetAimVector())
		hook.Run("HomigradDamage", v, d, group, hg.GetCurrentCharacter(v), 3)
	end

	function B.Start(ply, v, kind)
		if ply.hgBK then return false end
		ply.hgBK = { v = v, kind = kind, at = CurTime() }
		ply:SetNWInt("hgBKKind", kind)
		ply:SetNWEntity("hgBKVic", v)
		ply:SetNWFloat("hgBK", CurTime())
		local w = ply:GetActiveWeapon()
		if kind == B.HELD then w = B.Blade(ply) end
		ply:SetNWEntity("hgBKWep", IsValid(w) and w or NULL)
		ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 50, 100)
		if kind ~= B.HELD then
			v:SetNWFloat("hgBKHeld", CurTime() + B.HIT[kind] + 0.1)
			-- right up against them
			local d = v:GetPos() - ply:GetPos()
			local z = ply:GetPos().z
			d.z = 0
			local to = v:GetPos() - d:GetNormalized() * (kind == B.SMASH and 34 or 25)
			to.z = z
			if not util.TraceHull({ start = to, endpos = to, mins = ply:OBBMins(), maxs = ply:OBBMaxs(), filter = { ply, v }, mask = MASK_PLAYERSOLID }).Hit then ply:SetPos(to) end
			ply:SetVelocity(-ply:GetVelocity()) v:SetVelocity(-v:GetVelocity())
			ply:SetEyeAngles(Angle(4, d:Angle().y, 0))
		end
		return true
	end

	local DO = {}
	DO[B.SNAP] = function(ply, v)
		v:EmitSound("neck_snap_01.wav", 66, 96)
		Harm(ply, v, 60, DMG_CRUSH, HITGROUP_HEAD)
		if v.organism and v.organism.godmode then hg.Fake(v) return end
		if hg.BreakNeck then hg.BreakNeck(v) end
		timer.Simple(0.1, function() if IsValid(v) and v:Alive() and v.organism and not v.organism.godmode then v:Kill() end end)
	end
	DO[B.SLIT] = function(ply, v)
		sound.Play("cleaver/hit" .. math.random(3) .. ".mp3", v:EyePos() - vector_up * 6, 66, math.random(96, 106))
		Harm(ply, v, 45, DMG_SLASH, HITGROUP_HEAD)
		if ZC_NeckSlash then ZC_NeckSlash(v, IsValid(ply:GetActiveWeapon()) and ply:GetActiveWeapon():GetClass() or "weapon_kitchenknife", false, 0.85) end
	end
	DO[B.SMASH] = function(ply, v)
		local org = v.organism
		local dir = ply:GetAimVector()
		v:EmitSound("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav", 72, 84)
		sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", v:EyePos(), 72, 90)
		util.ScreenShake(v:EyePos(), 6, 20, 0.35, 120)
		Harm(ply, v, 70, DMG_CLUB, HITGROUP_HEAD)
		if hg.BloodMist then hg.BloodMist(v, v:EyePos(), dir, 9) end
		if hg.Hitstop then hg.Hitstop(ply, v, 0.12, v:EyePos()) end
		if not IsValid(v.FakeRagdoll) then hg.Fake(v, nil, nil, true) end
		if not org or org.godmode then return end
		org.skull = 1
		org.brain = math.min((org.brain or 0) + math.Rand(0.4, 0.55), 0.95)
		org.disorientation, org.needotrub = 8, true
		org.unconUntil = math.max(org.unconUntil or 0, CurTime() + math.Rand(25, 45))
		org.painadd, org.shock = (org.painadd or 0) + 60, (org.shock or 0) + 20
	end

	hook.Add("Think", "hg_back_kill", function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local S = ply.hgBK
			if S then
				local v, t = S.v, now - S.at
				local bad = not ply:Alive() or IsValid(ply.FakeRagdoll) or ply.organism and ply.organism.otrub or not IsValid(v)
				if S.kind == B.HELD then
					local rag, H = nil, nil
					if not bad then rag, H = hg.Choke.Holding(ply) end
					if not S.cut then
						if bad or not H then End(ply) end
					elseif not bad then
						local c = now - S.cut
						if c > B.HIT[4] and not S.done then
							S.done = true
							S.lay = now + 1.7
							local at = IsValid(rag) and rag:GetPos() or ply:GetPos()
							sound.Play("cleaver/hit" .. math.random(3) .. ".mp3", at, 70, math.random(94, 104))
							Harm(ply, v, 45, DMG_SLASH, HITGROUP_HEAD)
							local w = ply:GetNWEntity("hgBKWep")
							if v:Alive() and ZC_NeckSlash then ZC_NeckSlash(v, IsValid(w) and w:GetClass() or "weapon_kitchenknife", false, 0.8) end
						end
						if S.done and H and IsValid(rag) then
							-- held a moment longer, then down with them, slowly
							local k = math.Clamp((now - S.lay) / 1.4, 0, 1)
							if k > 0 then
								if not S.told then S.told = true ply:SetNWFloat("hgBKLay", now) end
								for i = 0, rag:GetPhysicsObjectCount() - 1 do
									local p = rag:GetPhysicsObjectNum(i)
									local vel = p:GetVelocity()
									p:SetVelocity(Vector(vel.x * 0.92, vel.y * 0.92, math.min(vel.z, 0) * 0.9 - 30 * k))
								end
							end
							if k >= 1 then
								local hands = ply:GetActiveWeapon()
								if IsValid(hands) and hands.StopChoke then hands:StopChoke() end
								for i = 0, rag:GetPhysicsObjectCount() - 1 do rag:GetPhysicsObjectNum(i):SetVelocity(rag:GetPhysicsObjectNum(i):GetVelocity() * 0.2) end
								End(ply)
							end
						elseif c > 3.4 then End(ply) end
					else End(ply) end
				elseif bad or not S.done and not v:Alive() then End(ply)
				else
					if t >= B.HIT[S.kind] and not S.done then
						S.done = true
						v:SetNWFloat("hgBKHeld", 0)
						DO[S.kind](ply, v)
					end
					if t >= B.LEN[S.kind] then End(ply) end
				end
			else
				-- the infiltrator with both keys down
				local want = ply.SubRole == "traitor_infiltrator" and ply:Alive() and ply:KeyDown(IN_WALK) and ply:KeyDown(IN_USE) and not IsValid(ply.FakeRagdoll) and hg.CanUseRightHand(ply)
				local kind = want and B.KindFor(ply)
				local v = kind and B.Target(ply)
				if v then
					if ply.hgBKAim ~= v then ply.hgBKAim, ply.hgBKAimAt = v, now ply:SetNWFloat("hgBKAim", now)
					elseif now - ply.hgBKAimAt > HOLD then ply.hgBKAim = nil ply:SetNWFloat("hgBKAim", 0) B.Start(ply, v, kind) end
				elseif ply.hgBKAim then ply.hgBKAim = nil ply:SetNWFloat("hgBKAim", 0) end
			end
		end
	end)
	timer.Create("hg_back_kill_role", 0.5, 0, function()
		for _, ply in player.Iterator() do
			local is = ply.SubRole == "traitor_infiltrator"
			if ply:GetNWBool("hgInfil", false) ~= is then ply:SetNWBool("hgInfil", is) end
		end
	end)

	hook.Add("KeyPress", "hg_back_kill", function(ply, key)
		if key ~= IN_RELOAD or not hg.Choke then return end
		local rag, H = hg.Choke.Holding(ply)
		if not H or H.kind ~= "arm" or not IsValid(H.ply) then return end
		local S = ply.hgBK
		if not S then
			if B.Blade(ply) and hg.CanUseRightHand(ply) then
				B.Start(ply, H.ply, B.HELD)
				ply:SetNWFloat("hgBKCut", 0) ply:SetNWFloat("hgBKLay", 0)
				ply:EmitSound("weapons/knife/knife_deploy1.wav", 55, 110, 0.7)
				H.ply:Notify("There's a blade on my throat.", true, "hgbk", 3)
			end
		elseif S.kind == B.HELD and not S.cut and CurTime() - S.at > 0.5 then
			S.cut = CurTime()
			ply:SetNWFloat("hgBKCut", CurTime())
		end
	end)
	hook.Add("PlayerDeath", "hg_back_kill", function(ply) if ply.hgBK then End(ply) end end)
	hook.Add("PlayerSpawn", "hg_back_kill", function(ply) End(ply) ply:SetNWFloat("hgBKHeld", 0) end)
	return
end

---------------------------------------------------------------------------
-- how it looks
---------------------------------------------------------------------------
local function At(ent, name)
	local b = IsValid(ent) and ent:LookupBone("ValveBiped.Bip01_" .. name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation(), m
end

-- which way a model points, from where it is held
local axes = {}
local function Axis(mdl)
	local a = axes[mdl]
	if a then return a end
	local e = ClientsideModel(mdl)
	if not IsValid(e) then return end
	local lo, hi = e:GetModelBounds()
	e:Remove()
	local mid, size = (lo + hi) / 2, hi - lo
	local i = size.x >= size.y and size.x >= size.z and 1 or size.y >= size.z and 2 or 3
	local dir = Vector()
	dir[i] = mid[i] >= 0 and 1 or -1
	-- the edge: the wider of the other two
	local j, k = i % 3 + 1, (i + 1) % 3 + 1
	local flat = Vector()
	flat[size[j] >= size[k] and j or k] = 1
	local butt = Vector(mid)
	butt[i] = dir[i] > 0 and lo[i] or hi[i]
	a = { dir = dir, flat = flat, butt = butt, len = size[i] }
	axes[mdl] = a
	return a
end

local function DrawHeld(st, wep, grip, dir, edge)
	local mdl = wep.WorldModelExchange or wep.WorldModel
	if not isstring(mdl) or mdl == "" then return end
	local a = Axis(mdl)
	if not a then return end
	if not IsValid(st.mdl) or st.mdl:GetModel() ~= mdl then
		if IsValid(st.mdl) then st.mdl:Remove() end
		st.mdl = ClientsideModel(mdl)
		st.mdl:SetNoDraw(true)
	end
	local s = wep.modelscale2 or wep.modelscale or 1
	-- model axes -> world: dir, edge and what is left
	edge = (edge - dir * edge:Dot(dir)):GetNormalized()
	local m3, w3 = a.dir:Cross(a.flat), dir:Cross(edge)
	local function To(v) return dir * v:Dot(a.dir) + edge * v:Dot(a.flat) + w3 * v:Dot(m3) end
	local ang = To(Vector(1, 0, 0)):AngleEx(To(Vector(0, 0, 1)))
	st.mdl:SetModelScale(s)
	st.mdl:SetPos(grip - To(a.butt) * s - dir * math.min(a.len * s * 0.18, 2.2))
	st.mdl:SetAngles(ang)
	st.mdl:SetSkin(wep:GetSkin() or 0)
	st.mdl:SetupBones()
	st.mdl:DrawModel()
	return a.len * s
end

local function E(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function Stop(ply)
	local st = ply.hgBKst
	if not st then return end
	if IsValid(st.mdl) then st.mdl:Remove() end
	if IsValid(st.wep) then st.wep.hgDrawHide = nil if st.wep.FracBody == st.body then st.wep.FracBody = st.was end end
	ply.hgBKst = nil
end

function B.Arms(ent, ply)
	local kind, t, v, at = B.Of(ply)
	if not kind or ent ~= ply then if ply.hgBKst then Stop(ply) end return end
	local H = hg.FracHands
	local fr = H and H.Frame(ply)
	local body = IsValid(v) and hg.GetCurrentCharacter(v)
	if not fr or not IsValid(body) or not hg.LimpKit then return end
	local st = ply.hgBKst
	if not st or st.at ~= at then
		Stop(ply)
		local act = ply:GetActiveWeapon()
		st = { at = at, b = { 0, 0, 0, 0, 0, 0 }, wep = act }
		ply.hgBKst = st
		if IsValid(act) then
			st.was = act.FracBody
			st.body = function() local b = st.b return b[1], b[2], b[3], b[4], b[5], b[6] end
			act.FracBody = st.body
			if kind == B.SLIT or kind == B.SMASH then act.hgDrawHide = true end
		end
	end
	local f, r, z = fr.fwd, fr.right, fr.up
	local head, hm = At(body, "Head1")
	local neck = At(body, "Neck1")
	if not head or not neck then return end
	local face = body == v and Angle(0, v:EyeAngles().y, 0):Forward() or hm:GetAngles():Right()
	local side = face:Cross(vector_up) -- their right
	if side:LengthSqr() < 0.05 then side = r end
	side:Normalize()
	local crown = (head - neck):GetNormalized()
	local Put, hit, len = hg.LimpKit.PutArm, B.HIT[kind], B.LEN[kind]
	local on, off = E(t / 0.3), 1 - E((t - len + 0.35) / 0.35)
	local wep = ply:GetNWEntity("hgBKWep")

	if kind == B.SNAP then
		-- one hand on the chin, the other behind the crown; a breath, and round
		local wind, go = E((t - 0.28) / 0.2), E((t - hit + 0.07) / 0.11)
		local turn = -0.35 * wind + 2.1 * go
		local c = head + crown * 2.5
		local fx, sx = face * math.cos(turn) + side * math.sin(turn), side * math.cos(turn) - face * math.sin(turn)
		local w = on * off
		local chin, back = c + fx * 4.6 - crown * 3.4 + sx * 1, c - fx * 4 + crown * 2.6 - sx * 1.5
		local ra = H.PalmAngle((-sx * 0.95 + crown * 0.15):GetNormalized(), -fx)
		local la = H.PalmAngle((sx * 0.6 + crown * 0.7):GetNormalized(), fx)
		Put(ent, "R", H.Reach(fr, "R", H.WristFor(chin, ra), 24.8), ra, r * 0.9 - z * 0.4, w)
		Put(ent, "L", H.Reach(fr, "L", H.WristFor(back, la), 24.8), la, -r * 0.9 - z * 0.2, w)
		H.Curl(ent, "R", { -22, -34, -22, w = w }) H.Curl(ent, "L", { -16, -26, -18, w = w })
		st.b = { 5 * on * off, (12 * wind - 42 * go) * off, 0, 3 * go * off, 0, 0 }
	elseif kind == B.SLIT or kind == B.HELD then
		local cutAt = kind == B.HELD and ply:GetNWFloat("hgBKCut", 0) or at
		local c = kind == B.HELD and (cutAt > 0 and CurTime() - cutAt or -1) or t
		local pull = kind == B.HELD and E((c - 0.24) / 0.3) or E((t - 0.6) / 0.3)
		local jerk = kind == B.HELD and E(c / 0.2) * (1 - pull) or E((t - 0.45) / 0.12) * (1 - pull)
		local over = kind == B.HELD and (cutAt > 0 and E((c - 0.95) / 0.4) or 0) or 1 - off
		local throat = LerpVector(0.35, neck, head) + face * 3.1
		-- from under their left ear to the right, with the whole arm
		local edgeAt = throat - side * Lerp(pull, 3.6 + 1.2 * jerk, -6.5) + face * (1.4 * math.sin(pull * math.pi) + 5 * E(pull * 3 - 2) - 0.4) + crown * (0.6 * math.sin(pull * math.pi))
		if kind == B.HELD and cutAt <= 0 then edgeAt = edgeAt + side * (0.35 * math.sin(CurTime() * 2.4)) end
		local dir = (-side * 0.86 - face * (0.25 - 0.9 * pull) + crown * 0.22):GetNormalized()
		local grip = edgeAt - dir * 5.2
		local w = on * (1 - over)
		local fingers = (-face * 0.2 - side * 0.35 + crown * 0.1):GetNormalized()
		local cup = dir
		local nose = (-face - cup * (-face):Dot(cup)):GetNormalized()
		local ra = H.PalmAngle(nose:Cross(cup), nose)
		Put(ent, "R", H.Reach(fr, "R", grip - ra:Forward() * 3.4 - ra:Right() * 1.2, 24.8), ra, r * 0.95 + z * 0.1, w)
		H.Curl(ent, "R", { -42, -62, -40, w = w })
		local rh = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_R_Hand"))
		st.held = rh and { rh:GetTranslation() + ra:Forward() * 3.4 + ra:Right() * 1.2, dir, -face, wep } or nil
		if over >= 1 and kind == B.HELD then st.held = nil end
		if kind == B.SLIT then
			-- the other hand shuts the mouth and drags the head back
			local mouth = head + face * 4.8 + crown * (0.4 + 1.2 * jerk)
			local la = H.PalmAngle((side * 0.95 + crown * 0.2):GetNormalized(), -face)
			local lw = on * (1 - E((t - 0.98) / 0.25))
			Put(ent, "L", H.Reach(fr, "L", H.WristFor(mouth, la), 24.8), la, -r * 0.9 - z * 0.3, lw)
			H.Curl(ent, "L", { -14, -24, -16, w = lw })
			st.b = { (7 * on - 9 * jerk - 4 * pull) * off, (-10 * jerk + 30 * pull) * off, 0, 0, 0, 3 * off }
		else
			local lay = ply:GetNWFloat("hgBKLay", 0)
			local d = lay > 0 and E((CurTime() - lay) / 1.4) or 0
			st.b = { -5 * jerk + 26 * d, 16 * pull * (1 - over), 12 * d, 0, 0, 5 * d }
		end
	elseif kind == B.SMASH then
		-- the left hand has the collar; up over the shoulder with it, and down
		local up, go = E((t - 0.08) / 0.42), E((t - hit + 0.12) / 0.12)
		local w = on * off
		local top = head + crown * 5.5
		local high = fr.mid + z * 17 - f * 3 + r * 9
		local low = top - f * 7.5 + r * 2.5 + z * 1
		local grip = LerpVector(go, LerpVector(up, fr.mid + f * 10 + r * 9 - z * 6, high), low - z * (3 * E((t - hit) / 0.2)))
		local dir = LerpVector(go, LerpVector(up, z * 0.7 + f * 0.6, -f * 0.75 + z * 0.6), f * 0.92 - z * 0.3):GetNormalized()
		local nose = (-r - dir * (-r):Dot(dir)):GetNormalized()
		local ra = H.PalmAngle(nose:Cross(dir), nose)
		Put(ent, "R", H.Reach(fr, "R", grip - ra:Forward() * 3.4 - ra:Right() * 1.2, 24.8), ra, r * 0.9 - z * 0.2 - f * 0.3, w)
		H.Curl(ent, "R", { -42, -62, -40, w = w })
		local rh = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_R_Hand"))
		st.held = rh and { rh:GetTranslation() + ra:Forward() * 3.4 + ra:Right() * 1.2, dir, LerpVector(go, f, -z), wep } or nil
		local sh = At(body, "L_UpperArm") or neck
		local la = H.PalmAngle((f * 0.8 - z * 0.4):GetNormalized(), -z)
		local lw = on * (1 - E((t - hit - 0.05) / 0.2))
		Put(ent, "L", H.Reach(fr, "L", H.WristFor(sh + z * 2.4 - f, la), 24.8), la, -r * 0.9 - z * 0.4, lw)
		H.Curl(ent, "L", { -26, -42, -30, w = lw })
		st.b = { (-13 * up + 40 * go) * off, (-16 * up + 34 * go) * off, 3 * go * off, 0, 0, 6 * go * off }
	end
end

-- (called with the weapons: fake/sh_render.lua)
function B.Draw(ply)
	local st = ply.hgBKst
	local h = st and st.held
	if h and IsValid(h[4]) and B.Of(ply) then DrawHeld(st, h[4], h[1], h[2], h[3]) end
end

local look = {}
hook.Add("HUDPaint", "hg_back_kill", function()
	local ply, K = LocalPlayer(), hg.Kit
	if not K or not ply:Alive() then return end
	local text, key, part
	local kind = B.Of(ply)
	local w = ply:GetActiveWeapon()
	if IsValid(w) and w.GetIsChoking and w:GetIsChoking() then
		if (look.next or 0) < CurTime() then look.next = CurTime() + 0.3 look.blade = B.Blade(ply) end
		if kind == B.HELD then if ply:GetNWFloat("hgBKCut", 0) <= 0 then text, key = "Slit their neck", "R" end
		elseif IsValid(look.blade) then text, key = "Pull out the " .. string.lower(look.blade.PrintName or "knife"), "R" end
	elseif ply:GetNWBool("hgInfil", false) and not kind then
		if (look.next or 0) < CurTime() then look.next = CurTime() + 0.12 look.kind = B.KindFor(ply) look.v = look.kind and B.Target(ply) or nil end
		if IsValid(look.v) and look.kind then
			text, key = B.WORD[look.kind], "ALT+E"
			local a = ply:GetNWFloat("hgBKAim", 0)
			part = a > 0 and math.Clamp((CurTime() - a) / HOLD, 0, 1) or nil
		end
	end
	if text and not hg.Tip("people") then text = nil end
	if text then look.text, look.key = text, key end
	look.a = math.Approach(look.a or 0, text and 1 or 0, FrameTime() * 6)
	if look.a <= 0 or not look.text then return end
	local U, a = K.U, look.a * 255
	local tw = K.TextW(look.text, "FracK_Text")
	local kw = K.TextW(look.key, "FracK_Text")
	local x, y = ScrW() / 2 - (tw + kw + U(12)) / 2, ScrH() * 0.8 + U(10) * (1 - look.a)
	K.Text(look.key, "FracK_Text", x, y, Color(204, 66, 50, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, true)
	K.Text(look.text, "FracK_Text", x + kw + U(12), y, Color(234, 226, 212, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, true)
	if part then surface.SetDrawColor(204, 66, 50, a) surface.DrawRect(x, y + U(30), (tw + kw + U(12)) * part, U(3)) end
end)