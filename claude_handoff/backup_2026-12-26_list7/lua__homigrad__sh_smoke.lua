-- A lit cigarette (out of weapon_hg_cigs). It is not a weapon: it burns between two fingers of the
-- left hand for as long as that hand is free, with a pistol in the other or with nothing, and in the
-- corner of the mouth when both hands are needed. Every few seconds it is drawn on.
-- org.hgNic: each drag puts a little in. Some of it calms and steadies the aim, one cigarette
-- after the other makes them cough and shake

hg = hg or {}
hg.Smoke = hg.Smoke or {}
local S = hg.Smoke
S.LEN, S.CYC = 84, 12
local clamp, min, max, sin = math.Clamp, math.min, math.max, math.sin
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

function S.Of(ply)
	local at = ply:GetNWFloat("hgCigAt", 0)
	if at <= 0 or CurTime() - at > S.LEN then return end
	return CurTime() - at
end
-- seconds into this drag; the first comes at once
function S.Phase(t) return (t + S.CYC - 1.2) % S.CYC end

if SERVER then
	local GOOD = { "That's better.", "Breathe. Just breathe.", "My hands stopped shaking.", "I needed that." }
	local BAD = { "I've had enough of these.", "My chest is burning.", "I can't stop coughing.", "I feel sick." }
	local function Say(ply, l, id) if ply.Notify and not ply.organism.otrub then ply:Notify(l[math.random(#l)], 6, id, 0) end end

	function S.Light(ply, from)
		ply:SetNWFloat("hgCigAt", CurTime())
		ply.hgCigDrag, ply.hgCigFrom = -1, { hgLaced = from.hgLaced and table.Copy(from.hgLaced), ConsumePoisoned_KCN = from.ConsumePoisoned_KCN, PoisonKCNOrganism = from.PoisonKCNOrganism, IsValid = function() return true end }
	end
	function S.Stop(ply, thrown)
		if ply:GetNWFloat("hgCigAt", 0) <= 0 then return end
		local t = S.Of(ply)
		ply:SetNWFloat("hgCigAt", 0)
		if t and thrown then
			local p = ents.Create("prop_physics")
			if IsValid(p) then
				p:SetModel("models/fractured/cigarette.mdl") p:SetPos(ply:EyePos() + ply:GetForward() * 9 - Vector(0, 0, 6)) p:SetAngles(AngleRand()) p:Spawn()
				p:SetCollisionGroup(COLLISION_GROUP_WEAPON)
				local o = p:GetPhysicsObject()
				if IsValid(o) then o:SetVelocity(ply:GetVelocity() + ply:GetAimVector() * 130 + Vector(0, 0, 50)) o:AddAngleVelocity(VectorRand(-500, 500)) end
				SafeRemoveEntityDelayed(p, 25)
			end
		end
	end
	timer.Create("hg_smoke", 0.2, 0, function()
		for _, ply in player.Iterator() do
			if ply:GetNWFloat("hgCigAt", 0) <= 0 then continue end
			local t, org = S.Of(ply), ply.organism
			if not t or not org or not ply:Alive() or org.otrub or ply:WaterLevel() > 2 then S.Stop(ply, t and true) continue end
			local n = math.floor((t + S.CYC - 1.2) / S.CYC)
			if S.Phase(t) < 1.6 or n == ply.hgCigDrag then continue end
			ply.hgCigDrag = n
			hg.Drugs.Pass(ply.hgCigFrom, ply, 1 / 7)
			local nic = (org.hgNic or 0) + 0.11
			org.hgNic = nic
			local body = hg.GetCurrentCharacter(ply)
			body:EmitSound("fractured/tzp/inhale.wav", 48, 88, 0.35)
			timer.Simple(1, function() if IsValid(ply) and ply:Alive() then ply:EmitSound("fractured/tzp/exhale.wav", 50, 84, 0.45) end end)
			if nic < 1 then
				for _, k in ipairs({ "fear", "anxiety", "anger", "despair" }) do if org[k] then org[k] = max(org[k] - 0.14, 0) end end
				if org.adrenaline then org.adrenaline = max(org.adrenaline - 0.3, 0) end
				if n == 2 then Say(ply, GOOD, "smoke") end
			else
				timer.Simple(math.Rand(0.8, 1.6), function()
					if not IsValid(ply) or not ply:Alive() then return end
					local f = ThatPlyIsFemale and ThatPlyIsFemale(ply)
					hg.GetCurrentCharacter(ply):EmitSound("ambient/voices/cough" .. math.random(4) .. ".wav", 70, (f and 126 or 98) + math.random(-4, 4), 0.85)
					ply:ViewPunch(Angle(5, math.Rand(-2, 2), 0))
					if org.stamina then org.stamina[1] = max(org.stamina[1] - 12, 0) end
					if math.random(3) == 1 then Say(ply, BAD, "smoke_bad") end
				end)
			end
		end
	end)
	for _, n in ipairs({ "PlayerSpawn", "PlayerDeath" }) do hook.Add(n, "hg_smoke", function(ply) if not OverrideSpawn then ply:SetNWFloat("hgCigAt", 0) end end) end
	return
end

-- how much the view shakes (cl_camera.lua)
function hg.NicotineSway()
	local n = LocalPlayer():GetNWFloat("hgNic", 0)
	if n <= 0 then return 1 end
	return n < 1 and 1 - 0.3 * min(n * 2.5, 1) or 1 + 0.9 * min(n - 0.9, 1)
end

function S.Mouth(ply, ent)
	ent = ent or ply
	if hg.InOwnEyes and hg.InOwnEyes(ply) then
		local e = EyeAngles()
		return EyePos() + e:Forward() * 5 - e:Up() * 3.2 + e:Right() * 0.4, true
	end
	local b = ent:LookupBone("ValveBiped.Bip01_Head1")
	local m = b and ent:GetBoneMatrix(b)
	if not m then return ply:EyePos() end
	return m:GetTranslation() + m:GetAngles():Right() * 4.7 + m:GetAngles():Forward() * 0.7
end

local cig
local GLOW = Material("sprites/light_glow02_add")
-- dir: from the filter to the tip. burnt 0..1, hot 0..1
function S.DrawCig(pos, dir, burnt, hot)
	if not IsValid(cig) then
		cig = ClientsideModel("models/fractured/cigarette.mdl")
		if not IsValid(cig) then return end
		cig:SetNoDraw(true)
	end
	local a = dir:Angle()
	a:RotateAroundAxis(a:Right(), -90)
	cig:SetPos(pos + dir * 0.9) cig:SetAngles(a)
	local k = 1 - 0.82 * burnt
	cig:ManipulateBoneScale(1, Vector(1, 1, k))
	cig:ManipulateBonePosition(2, Vector(0, 0, -3.2 * (1 - k)))
	cig:SetupBones()
	cig:DrawModel()
	local tip = pos + dir * (0.9 + 3.3 * k)
	if hot > 0 then
		render.SetMaterial(GLOW)
		render.DrawSprite(tip, 1.2 + 2.4 * hot, 1.2 + 2.4 * hot, Color(255, 96, 30, 90 + 160 * hot))
	end
	return tip
end

local function Free(ply, wep)
	if ply.fracItem or ply.hgCraft or ply.hgDress or ply.hgPull or IsValid(ply.FakeRagdoll) or not hg.CanUseLeftHand(ply) then return false end
	if IsValid(ply:GetNetVar("carryent")) or IsValid(ply:GetNetVar("carryent2")) or ply:InVehicle() then return false end
	if not IsValid(wep) then return true end
	if hg.FracHands.EMPTY[wep:GetClass()] then return not (wep.GetFists and wep:GetFists()) end
	if wep:GetClass() == "weapon_hg_cigs" then return CurTime() - wep:GetLightAt() > 2.7 end
	if wep.IsPistolHoldType then return wep:IsPistolHoldType() and not wep.reload and not (hg.Dual and hg.Dual.Of and hg.Dual.Of(ply)) end
	return false
end

local function Puff(st, pos, vel, a, s0, s1, life)
	st.em = st.em or ParticleEmitter(pos)
	local p = st.em and st.em:Add("particle/smokesprites_000" .. math.random(9), pos)
	if not p then return end
	p:SetVelocity(vel) p:SetGravity(Vector(math.Rand(-3, 3), math.Rand(-3, 3), 9)) p:SetDieTime(life) p:SetAirResistance(60)
	p:SetStartAlpha(a) p:SetEndAlpha(0) p:SetStartSize(s0) p:SetEndSize(s1) p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-0.6, 0.6)) p:SetColor(206, 208, 214)
end

-- after everything else has had the arms (hg.MoveArms, cl_move_pose.lua)
function S.Arms(ent, ply, wep)
	local t = S.Of(ply)
	local st = ply.hgSmoke
	if not t then
		if st and st.em then st.em:Finish() end
		ply.hgSmoke = nil
		return
	end
	local H, now = hg.FracHands, CurTime()
	if not st then st = { at = now, hand = 0 } ply.hgSmoke = st end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	local p = S.Phase(t)
	local up = E(p / 0.65) * (1 - E((p - 2) / 0.75))
	st.pull = E((p - 0.6) / 0.3) * (1 - E((p - 1.8) / 0.3))
	local mouth, own = S.Mouth(ply, ent)
	local e = own and EyeAngles() or ply:EyeAngles()
	local look = e:Forward()
	local fr = ent == ply and H and H.Frame(ply)
	st.hand = math.Approach(st.hand, fr and Free(ply, wep) and 1 or 0, dt / 0.45)
	local w = E(st.hand)
	local pos, dir = mouth, (look - e:Up() * 0.22 + e:Right() * 0.15):GetNormalized()
	if w > 0 and fr and hg.LimpKit then
		local f, r, z = fr.fwd, fr.right, fr.up
		local gun = IsValid(wep) and not H.EMPTY[wep:GetClass()]
		-- low in front of the belly, the wrist loose; up to the lips and away again
		local flick = max(sin((p - 6.5) * 9), 0) * (p > 6.5 and p < 7.2 and 1 or 0)
		local fingers = LerpVector(up, f * 0.75 + r * 0.45 - z * (0.15 + 0.3 * flick), (z * 0.72 + r * 0.66 + look * 0.1))
		local normal = LerpVector(up, r * 0.6 - z * 0.55 - f * 0.2, -look)
		local ang = H.PalmAngle(fingers, normal)
		local low = fr.mid + f * (gun and 8 or 10) - r * (gun and 9 or 7.5) - z * ((gun and 13 or 11) + 0.4 * sin(now * 1.3))
		local wrist = LerpVector(up, low, mouth + look * 1.7 - ang:Forward() * 6.4 - ang:Right() * 0.4) + f * (3 * sin(up * math.pi))
		wrist = H.Reach(fr, "L", wrist, 23)
		hg.LimpKit.PutArm(ent, "L", wrist, ang, -r * 0.8 - z * (0.8 - 0.3 * up) - f * 0.3, w)
		H.Curl(ent, "L", { 0, 0, 0, w = w, each = { { -6, -12, -8 }, { -9, -14, -10 }, { -34, -44, -26 }, { -40, -50, -30 } } })
		local a, b = ent:LookupBone("ValveBiped.Bip01_L_Finger12"), ent:LookupBone("ValveBiped.Bip01_L_Finger22")
		local ma, mb = a and ent:GetBoneMatrix(a), b and ent:GetBoneMatrix(b)
		local hm = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_L_Hand"))
		if ma and mb and hm then
			local ha = hm:GetAngles()
			local hd = (-ha:Right() * 0.95 + ha:Forward() * 0.25):GetNormalized()
			local hp = (ma:GetTranslation() + mb:GetTranslation()) / 2 - hd * 1.4
			pos, dir = LerpVector(w, pos, hp), LerpVector(w, dir, hd):GetNormalized()
		end
	end
	st.pos, st.dir, st.t, st.p, st.mouth, st.look, st.f = pos, dir, t, p, mouth, look, FrameNumber()
end

function S.Draw(ply)
	local st = ply.hgSmoke
	if not st or not st.pos or st.f ~= FrameNumber() then return end
	local tip = S.DrawCig(st.pos, st.dir, st.t / S.LEN, 0.12 + 0.88 * st.pull)
	local now = CurTime()
	if not tip or EyePos():DistToSqr(tip) > 900 * 900 or (st.next or 0) > now then return end
	st.next = now + 0.05
	Puff(st, tip, Vector(sin(now * 2) * 1.5, 0, 9), 44, 0.18, 1.6, 1.5)
	if st.p > 2.35 and st.p < 3.7 then
		local k = 1 - (st.p - 2.35) / 1.35
		for _ = 1, 2 do Puff(st, st.mouth + st.look * 2, st.look * (22 + 34 * k) - vector_up * 4 + VectorRand(-5, 5) + ply:GetVelocity(), 70 * k + 14, 0.7, math.Rand(7, 13), math.Rand(1.2, 2.2)) end
	end
end