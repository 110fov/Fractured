-- Arms and legs come off by hand (called from sh_neck_rip.lua: feet planted, SHIFT held, both
-- hands on it, everything they have). Held by the hand or the forearm it goes at the elbow, by the
-- foot or the shin at the knee, by the upper arm at the shoulder, by the thigh at the hip. What has
-- torn already stays torn. hg_neckrip switches it off, hg_rip_strength and hg_rip_debug count here too.
--
-- hg.LimbPull(body, physnum, dir, len, force, power, who)   somebody's hand is on it
-- hg.TearLimb(body, which, attacker)                        "larm", "rthigh"...: straight away

local B = "ValveBiped.Bip01_"
local FREE, FULL = 15, 45
-- what is held -> what comes off, from what it is pulled away, seconds of a full pull
local HELD = {
	Hand = { "%sarm", "UpperArm", 9 }, Forearm = { "%sarm", "UpperArm", 9 }, UpperArm = { "%sshoulder", "Spine2", 13 },
	Foot = { "%sleg", "Thigh", 14 }, Calf = { "%sleg", "Thigh", 14 }, Thigh = { "%sthigh", "Pelvis", 19 },
}
local NAMES = { arm = "arm", shoulder = "arm", leg = "leg", thigh = "leg" }
local STEPS = { 0.14, 0.38, 0.62, 0.84 }
local TEARS = { "physics/flesh/flesh_squishy_impact_hard2.wav", "physics/flesh/flesh_squishy_impact_hard3.wav", "physics/flesh/flesh_squishy_impact_hard4.wav" }
local SAYS = {
	arm = { "Let go of my arm!", "My arm just popped out!", "It's tearing! My arm is tearing!", "Please, my arm, please-" },
	leg = { "Let go of my leg!", "Something in my leg just popped!", "It's tearing! They're pulling my leg off!", "My leg, my leg, my-" },
}
local bodies, pullers = {}, {}

local function PhysOf(rag, name)
	local bone = rag:LookupBone(B .. name)
	local num = bone and rag:TranslateBoneToPhysBone(bone)
	local phys = num and num >= 0 and rag:GetPhysicsObjectNum(num)
	if IsValid(phys) then return phys, num, bone end
end
local function OwnerOf(rag)
	local ply = rag.ply
	if IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == rag then return ply end
end
local function OrgOf(rag)
	local ply = OwnerOf(rag)
	return ply and ply.organism or rag.organism
end
local function Braced(ply)
	return ply:KeyDown(IN_SPEED) and ply:IsOnGround() and not ply:InVehicle() and not IsValid(ply.FakeRagdoll) and ply:GetVelocity():Length2D() < 70
end

local function Which(rag, num)
	local name = rag:GetBoneName(rag:TranslatePhysBoneToBone(num)) or ""
	local side, part = string.match(name, "Bip01_([LR])_(%a+)$")
	local h = part and HELD[part]
	if not h then return end
	return string.format(h[1], string.lower(side)), (h[2] == "UpperArm" or h[2] == "Thigh") and side .. "_" .. h[2] or h[2], h[3], name
end

local function Spill(pos, k)
	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal((VectorRand() + vector_up * 0.3):GetNormalized())
	fx:SetScale(0.4 + k)
	fx:SetMagnitude(1)
	util.Effect("BloodImpact", fx, true, true)
end

function hg.LimbPull(rag, num, dir, len, force, power, who)
	local what, from, secs, name = Which(rag, num)
	if not what then return end
	local org = OrgOf(rag)
	local limb = hg.LimbOfHigh[what] or what
	if not org or org.superfighter or org[limb .. "amputated"] and (not org[limb .. "cut"] or string.find(name, "_Hand", 1, true) or string.find(name, "_Foot", 1, true)) and not (hg.LimbOfHigh[what] and not org[limb .. "high"]) then return end
	local held, anchor = rag:GetPhysicsObjectNum(num), (PhysOf(rag, from))
	if not IsValid(held) or not IsValid(anchor) then return end
	if not Braced(who) then
		if not who.hgLimbTold then
			who.hgLimbTold = true
			if who.Notify then who:Notify("Stand still and hold SHIFT to pull it off with everything you've got.", 4, "hg_limb_how", 0) end
		end
		return
	end
	local axis = (held:GetPos() - anchor:GetPos()):GetNormalized()
	local f = axis * math.min(held:GetMass() * 150, 1100)
	held:ApplyForceCenter(f)
	anchor:ApplyForceCenter(-f - axis * math.max(force:Dot(axis), 0) * 0.8)
	local strain = math.max(dir:Dot(axis) * len - math.max(held:GetVelocity():Dot(dir), 0) / 3, 0) + 32
	who.hgNeckTill = CurTime() + 0.2
	if not who.hgNeckOn then who.hgNeckOn = true who:SetNWBool("hgNeckPull", true) end
	pullers[who] = true
	local st = who.organism and who.organism.stamina
	if st and st.subadd then st.subadd = st.subadd + 0.12 / (who.organism.superfighter and 4 or 1) end
	if st and st[1] and st[1] < 12 then strain = 0 end
	local b = bodies[rag] or {}
	bodies[rag] = b
	local n = b[what] or { load = 0, kept = 0, said = 0, pulls = {}, secs = secs }
	b[what], n.num = n, num
	n.pulls[who] = { math.min(strain, FULL * 1.3), power, CurTime() }
end

local JOINT = { arm = "Forearm", shoulder = "UpperArm", leg = "Calf", thigh = "Thigh" }
local function JointOf(what) return string.upper(string.sub(what, 1, 1)) .. "_" .. JOINT[string.sub(what, 2)] end

local function Step(rag, n, what, step)
	n.said = step
	local pos = rag:GetBonePosition(rag:LookupBone(B .. JointOf(what)) or 0) or rag:GetPos()
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", pos, 66 + step * 4, math.random(78, 96), math.min(0.35 + step * 0.15, 1))
	if step > 1 then
		sound.Play(TEARS[math.random(3)], pos, 68 + step * 3, math.random(74, 94), math.min(0.3 + step * 0.15, 1))
		for _ = 1, step do Spill(pos, step / 4) end
	end
	local ply = OwnerOf(rag)
	local org = ply and ply.organism
	if not org then return end
	local kind = NAMES[string.sub(what, 2)]
	local limb = hg.LimbOfHigh[what] or what
	org.painadd = math.min((org.painadd or 0) + 8 * step, 150)
	-- it comes out of its socket first
	if step == 2 and org[limb .. "dislocation"] ~= nil then org[limb .. "dislocation"] = true end
	if step > 1 and hg.organism.AddWoundManual then
		hg.organism.AddWoundManual(ply, 11 * step, VectorRand(-1.5, 1.5), AngleRand(-20, 20), B .. JointOf(what), CurTime())
	end
	if not org.otrub and ply.Notify then ply:Notify(SAYS[kind][step], 2.2, "hg_limb", 0, nil, Color(255, 120, 100)) end
end

function hg.TearLimb(rag, what, by)
	if not IsValid(rag) then return false end
	local org, ply = OrgOf(rag), OwnerOf(rag)
	if not org or org.superfighter or not hg.organism.AmputateLimb then return false end
	local joint = PhysOf(rag, JointOf(what))
	local pos = IsValid(joint) and joint:GetPos() or rag:GetPos()
	if bodies[rag] then bodies[rag][what] = nil end
	-- it counts as theirs
	if IsValid(by) and by:IsPlayer() and ply and by ~= ply then
		local dmg = DamageInfo()
		dmg:SetDamage(12)
		dmg:SetDamageType(DMG_CLUB)
		dmg:SetAttacker(by)
		dmg:SetInflictor(by)
		dmg:SetDamagePosition(pos)
		dmg:SetDamageForce(vector_up)
		rag:TakeDamageInfo(dmg)
		if not IsValid(rag) then return true end
	end
	hg.LastLimbGib = nil
	hg.organism.AmputateLimb(org, what)
	for _ = 1, 4 do Spill(pos, 1) end
	sound.Play("physics/flesh/flesh_bloody_break.wav", pos, 84, 98, 1)
	-- whoever had it by the arm has the arm now
	local gib = hg.LastLimbGib
	for _, p in player.Iterator() do
		local h = p:GetActiveWeapon()
		if IsValid(h) and h.SetCarrying and h.CarryEnt == rag then
			local held = string.match(rag:GetBoneName(rag:TranslatePhysBoneToBone(h.CarryBone or 0)) or "", "Bip01_([LR])_%a+$")
			if held and string.lower(held) == string.sub(what, 1, 1) then
				h:SetCarrying()
				p:ViewPunch(Angle(-5, math.Rand(-2, 2), 0))
				if p == by and IsValid(gib) and IsValid(gib:GetPhysicsObject()) then
					local dist = h.CarryDist or 40
					timer.Simple(0, function()
						if IsValid(h) and IsValid(gib) and IsValid(p) and p:GetActiveWeapon() == h then h:SetCarrying(gib, 0, gib:WorldSpaceCenter(), dist) end
					end)
				end
			end
		end
	end
	hook.Run("HG_LimbTornOff", ply, rag, what, by)
	return true
end

hook.Add("Tick", "hg_limb_rip", function()
	if not next(bodies) and not next(pullers) then return end
	local now, dt = CurTime(), engine.TickInterval()
	local hold = GetConVar("hg_rip_strength"):GetFloat()
	for rag, set in pairs(bodies) do
		if not IsValid(rag) then bodies[rag] = nil continue end
		for what, n in pairs(set) do
			local sum, who, most = 0, nil, 0
			for ply, p in pairs(n.pulls) do
				if not IsValid(ply) or now - p[3] > 0.15 then n.pulls[ply] = nil continue end
				local v = math.max(p[1] - FREE, 0) / (FULL - FREE) * p[2]
				sum = sum + v
				if v >= most then who, most = ply, v end
			end
			if sum > 0 then n.load = n.load + sum / n.secs / hold * dt
			else n.load = math.max(n.load - dt * 0.1, n.kept) end
			if n.load >= 1 then hg.TearLimb(rag, what, who) continue end
			local step = 0
			for i, at in ipairs(STEPS) do if n.load >= at then step = i end end
			if step > n.said then
				Step(rag, n, what, step)
				if step > 1 then n.kept = STEPS[step] * 0.7 end
			end
			if n.load <= 0 and not next(n.pulls) then set[what] = nil end
		end
		if not next(set) then bodies[rag] = nil end
	end
	for ply in pairs(pullers) do
		if not IsValid(ply) then pullers[ply] = nil
		elseif (ply.hgNeckTill or 0) < now then
			pullers[ply], ply.hgNeckOn = nil, nil
			ply:SetNWBool("hgNeckPull", false)
		end
	end
end)

concommand.Add("hg_limbrip_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	local e = ply:GetEyeTrace().Entity
	ply:ChatPrint(IsValid(e) and e:IsRagdoll() and hg.TearLimb(e, args[1] or "larm", ply) and "Torn off." or "Look at a body.")
end)