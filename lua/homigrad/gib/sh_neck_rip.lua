-- A head that is pulled hard enough comes off, little by little (the waist does the same, sv_rip.lua).
-- What counts is what the neck really has to hold: a body that just slides along behind the hands
-- pulls at nothing. It is hard work when somebody else holds on to the rest of it, when the head is
-- wrenched about, or when whoever has it plants their feet and pulls (hold SHIFT while standing).
-- What has torn already stays torn: next time it goes on from there.
--
-- hg.NeckPull(body, physnum, dir, len, force, power, who)   somebody's hand is on it
-- hg.TearHead(body, attacker)                               straight away
-- hg_neckrip 0/1, hg_rip_strength (shared with the waist), hg_rip_debug 1

local B = "ValveBiped.Bip01_"

if SERVER then
	local on = CreateConVar("hg_neckrip", 1, FCVAR_ARCHIVE, "A head that is pulled hard enough is torn off", 0, 1)

	local FREE = 15      -- this much strain does nothing (a body hanging or dragged by its head)
	local FULL = 45      -- and this is as hard as one person can pull
	local TIME = 3.4     -- seconds of a full pull
	local STEPS = { 0.12, 0.34, 0.58, 0.8 }
	local tears = { "physics/flesh/flesh_squishy_impact_hard2.wav", "physics/flesh/flesh_squishy_impact_hard3.wav", "physics/flesh/flesh_squishy_impact_hard4.wav", "physics/flesh/flesh_bloody_break.wav" }
	local says = {
		"My neck! Let go of my head!", "Something in my neck just popped!",
		"It's tearing! They're pulling my head off!", "My head's coming o-",
	}
	local necks = {}

	local function PhysOf(rag, name)
		local bone = rag:LookupBone(B .. name)
		local num = bone and rag:TranslateBoneToPhysBone(bone)
		if not num or num < 0 then return end
		local phys = rag:GetPhysicsObjectNum(num)
		if IsValid(phys) then return phys, num end
	end

	local function OwnerOf(rag)
		local ply = rag.ply
		if IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == rag then return ply end
	end

	local function Neck(rag)
		if necks[rag] then return necks[rag] end
		local _, head = PhysOf(rag, "Head1")
		local _, chest = PhysOf(rag, "Spine2")
		if not head or not chest or head == chest then return end
		necks[rag] = { head = head, chest = chest, load = 0, kept = 0, said = 0, pulls = {} }
		return necks[rag]
	end

	-- feet planted, both hands on it
	local function Braced(ply)
		return ply:KeyDown(IN_SPEED) and ply:IsOnGround() and not ply:InVehicle() and not IsValid(ply.FakeRagdoll) and ply:GetVelocity():Length2D() < 70
	end

	function hg.NeckPull(rag, num, dir, len, force, power, who)
		if not on:GetBool() or rag:GetClass() ~= "prop_ragdoll" or rag.noHead or rag.headexploded then return end
		local n = Neck(rag)
		if not n or n.head ~= num then return end
		local head, chest = rag:GetPhysicsObjectNum(n.head), rag:GetPhysicsObjectNum(n.chest)
		if not IsValid(head) or not IsValid(chest) then return end
		local axis = (head:GetPos() - chest:GetPos()):GetNormalized()
		-- what is left of the pull once the body comes along with it
		local strain = math.max(dir:Dot(axis) * len - math.max(head:GetVelocity():Dot(dir), 0) / 3, 0)
		if Braced(who) then
			-- a foot against the shoulders: the head is dragged away from them, the rest stays
			local f = axis * math.min(head:GetMass() * 170, 1500)
			head:ApplyForceCenter(f)
			chest:ApplyForceCenter(-f - axis * math.max(force:Dot(axis), 0) * 0.8)
			strain = strain + 34
			who.hgNeckTill = CurTime() + 0.2
			if not who.hgNeckOn then who.hgNeckOn = true who:SetNWBool("hgNeckPull", true) end
			local org = who.organism
			if org and org.stamina and org.stamina.subadd then org.stamina.subadd = org.stamina.subadd + 0.12 / (org.superfighter and 4 or 1) end
		elseif not who.hgNeckTold then
			who.hgNeckTold = true
			if who.Notify then who:Notify("Stand still and hold SHIFT to pull the head with everything you've got.", 4, "hg_neck_how", 0) end
		end
		n.pulls[who] = { math.min(strain, FULL * 1.3), power, CurTime() }
	end

	local function Spill(rag, n, k)
		local p = rag:GetBonePosition(rag:LookupBone(B .. "Neck1") or rag:LookupBone(B .. "Head1"))
		if not p then return end
		local fx = EffectData()
		fx:SetOrigin(p)
		fx:SetNormal((VectorRand() + vector_up * 0.3):GetNormalized())
		fx:SetScale(0.4 + k)
		fx:SetMagnitude(1)
		util.Effect("BloodImpact", fx, true, true)
		if math.random() < k then util.Decal("Blood", p + vector_up * 4, p - vector_up * 80, rag) end
	end

	local function Step(rag, n, step)
		n.said = step
		rag:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 66 + step * 4, math.random(76, 92), 0.35 + step * 0.15)
		if step > 1 then rag:EmitSound(tears[math.random(3)], 68 + step * 3, math.random(70, 90), 0.3 + step * 0.15, CHAN_BODY) end
		if step > 1 then for i = 1, step do Spill(rag, n, step / 4) end end
		local ply = OwnerOf(rag)
		local org = ply and ply.organism
		if not org then return end
		org.painadd = math.min((org.painadd or 0) + 9 * step, 150)
		if step > 1 and hg.organism.AddWoundManual then
			hg.organism.AddWoundManual(ply, 14 * step, Vector(0, 0, 0) + VectorRand(-1.5, 1.5), AngleRand(-20, 20), B .. "Neck1", CurTime())
		end
		if not org.otrub and ply.Notify then ply:Notify(says[step], 2.2, "hg_neck", 0, nil, Color(255, 120, 100)) end
	end

	function hg.TearHead(rag, by)
		if not IsValid(rag) or rag.noHead or rag.headexploded then return false end
		local ply = OwnerOf(rag)
		if ply and ply.organism and ply.organism.superfighter then return false end
		local n = Neck(rag)
		local head, chest = PhysOf(rag, "Head1"), PhysOf(rag, "Spine2")
		if not n or not head or not chest then return false end
		local pos = head:GetPos()
		local axis = (pos - chest:GetPos()):GetNormalized()
		necks[rag] = nil
		rag:SetNWFloat("hgNeck", 0)

		-- it counts as theirs
		if IsValid(by) and by:IsPlayer() and ply and by ~= ply then
			local dmg = DamageInfo()
			dmg:SetDamage(30)
			dmg:SetDamageType(DMG_CLUB)
			dmg:SetAttacker(by)
			dmg:SetInflictor(by)
			dmg:SetDamagePosition(chest:GetPos())
			dmg:SetDamageForce(vector_up)
			rag:TakeDamageInfo(dmg)
			if not IsValid(rag) or rag.noHead or rag.headexploded then return true end
		end

		for i = 1, 5 do Spill(rag, n, 1) end
		if hg.SpawnBloodCloud then hg.SpawnBloodCloud(pos - axis * 4, axis) end
		rag:EmitSound(tears[4], 88, 95, 1)
		rag:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 86, math.random(80, 95), 1, CHAN_ITEM)

		-- whoever had it by the head has the head now
		local hands = IsValid(by) and by:IsPlayer() and by:GetActiveWeapon()
		local had = IsValid(hands) and hands.SetCarrying and hands.CarryEnt == rag and hands.CarryBone == n.head
		for _, p in player.Iterator() do
			local h = p:GetActiveWeapon()
			if IsValid(h) and h.SetCarrying and h.CarryEnt == rag and h.CarryBone == n.head then h:SetCarrying() end
		end
		local old = {}
		for _, e in ipairs(ents.FindByClass("ent_hg_head")) do old[e] = true end
		-- pulled off, not cut: the neck comes out with it, sometimes the whole spine
		hg.HeadBonesForced = math.random(3, 5)
		hg.HeadSpineForced = math.random() < 0.35 or nil
		hg.ExplodeHead(rag, axis, true)
		hg.HeadBonesForced, hg.HeadSpineForced = nil, nil
		if had and hg.TakeHead then
			for _, e in ipairs(ents.FindByClass("ent_hg_head")) do
				if not old[e] then hg.TakeHead(by, e) break end
			end
		end
		hook.Run("HG_HeadTornOff", ply, rag, by)
		return true
	end

	local puller = {}
	hook.Add("Tick", "hg_neck_rip", function()
		if not next(necks) and not next(puller) then return end
		local now, dt = CurTime(), engine.TickInterval()
		local hold = GetConVar("hg_rip_strength"):GetFloat()
		local dbg = GetConVar("hg_rip_debug"):GetBool()
		for rag, n in pairs(necks) do
			if not IsValid(rag) or rag.noHead or rag.headexploded then necks[rag] = nil continue end
			local sum, who, most = 0, nil, 0
			for ply, p in pairs(n.pulls) do
				if not IsValid(ply) or now - p[3] > 0.15 then n.pulls[ply] = nil continue end
				if ply.hgNeckOn then puller[ply] = true end
				local v = math.max(p[1] - FREE, 0) / (FULL - FREE) * p[2]
				sum = sum + v
				if v >= most then who, most = ply, v end
			end
			local owner = OwnerOf(rag)
			if owner and owner.organism and owner.organism.superfighter then sum = 0 end
			if sum > 0 then
				n.load = n.load + sum / TIME / hold * dt
			else
				n.load = math.max(n.load - dt * 0.1, n.kept)
			end
			if dbg and (n.told or 0) < now then
				n.told = now + 0.25
				print(string.format("[neck] %d load %.2f pull %.2f", rag:EntIndex(), n.load, sum))
			end
			if n.load >= 1 then hg.TearHead(rag, who) continue end
			local step = 0
			for i, at in ipairs(STEPS) do if n.load >= at then step = i end end
			if step > n.said then
				Step(rag, n, step)
				if step > 1 then n.kept = STEPS[step] * 0.7 end
			elseif n.load < (STEPS[n.said] or 0) - 0.12 then
				n.said = step
			end
			if step > 1 and sum > 0 and (n.drip or 0) < now then
				n.drip = now + 0.34 - step * 0.05
				Spill(rag, n, step / 5)
			end
			local shown = math.Round(n.load * 20) / 20
			if n.shown ~= shown then n.shown = shown rag:SetNWFloat("hgNeck", shown) end
			if n.load <= 0 and not next(n.pulls) then necks[rag] = nil end
		end
		for ply in pairs(puller) do
			if not IsValid(ply) then puller[ply] = nil
			elseif (ply.hgNeckTill or 0) < now then
				puller[ply], ply.hgNeckOn = nil, nil
				ply:SetNWBool("hgNeckPull", false)
			end
		end
	end)

	concommand.Add("hg_neckrip_test", function(ply)
		if not IsValid(ply) or not ply:IsAdmin() then return end
		local e = ply:GetEyeTrace().Entity
		ply:ChatPrint(IsValid(e) and e:IsRagdoll() and hg.TearHead(e, ply) and "Torn off." or "Look at a body with a head on it.")
	end)
	return
end

---------------------------------------------------------------------------
-- the one who pulls: feet planted wide, hips back and down, the whole back and the head thrown
-- into it, arms straight, all of it shaking with the effort
---------------------------------------------------------------------------
local ZERO = Vector(0, 0, 0)
local cvThird

function hg.NeckPullPose(ent, ply)
	if ent ~= ply then return end
	local want = ply:GetNWBool("hgNeckPull", false) and 1 or 0
	local k = ply.hgNeckK or 0
	if want == 0 and k <= 0 then return end
	local now = RealTime()
	if ply.hgNeckAt ~= now then
		k = math.Approach(k, want, math.min(now - (ply.hgNeckAt or now), 0.05) * 3.2)
		ply.hgNeckAt, ply.hgNeckK = now, k
	end
	k = k * k * (3 - 2 * k)
	local T = hg.PoseTools
	if k <= 0 or not T or not hg.ReachLimb then return end
	cvThird = cvThird or GetConVar("hg_thirdperson")
	if ply == LocalPlayer() and not (cvThird and cvThird:GetBool()) then return end
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local t = CurTime() + ply:EntIndex() * 3.1
	local heave = math.sin(t * 3.4) * 0.5 + 0.5       -- pull, breathe, pull
	local shake = math.sin(t * 41) * 0.5 + math.sin(t * 57) * 0.5
	local feet, hands = {}, {}
	for _, n in ipairs({ "L", "R" }) do
		feet[n], hands[n] = T.PosOf(ent, B .. n .. "_Foot"), T.PosOf(ent, B .. n .. "_Hand")
	end
	local hip = T.PosOf(ent, B .. "Pelvis")
	if hip and feet.L and feet.R then
		T.TurnBone(ent, B .. "Pelvis", hip, r, (5 + 4 * heave) * k, 0, (f * -(5 + 3 * heave) - Vector(0, 0, 5.5 + 1.5 * heave)) * k, nil, f, shake * 0.5 * k)
		for _, n in ipairs({ "L", "R" }) do
			local s = n == "R" and 1 or -1
			hg.ReachLimb(ent, B .. n .. "_Thigh", B .. n .. "_Calf", B .. n .. "_Foot", feet[n] + (r * (s * 3.5) + f * (n == "L" and 7 or -5)) * k, f + r * (s * 0.35), 0.998)
		end
	end
	for i, b in ipairs({ "Spine", "Spine2", "Neck1" }) do
		local at = T.PosOf(ent, B .. b)
		if at then T.TurnBone(ent, B .. b, at, r, ((i == 3 and 9 or 6) + 5 * heave + shake * 0.7) * k, 0, ZERO, false, f, shake * k) end
	end
	-- the hands stay on it
	for _, n in ipairs({ "L", "R" }) do
		if hands[n] then
			local s = n == "R" and 1 or -1
			hg.ReachLimb(ent, B .. n .. "_UpperArm", B .. n .. "_Forearm", B .. n .. "_Hand", hands[n] + VectorRand(-0.12, 0.12) * k, r * (0.6 * s) - f * 0.4 - Vector(0, 0, 0.6))
		end
	end
end