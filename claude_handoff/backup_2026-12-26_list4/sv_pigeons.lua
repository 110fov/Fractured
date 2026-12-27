-- Pigeons. A flock comes down out of the sky, takes one person by the arms and legs,
-- carries them up and takes them apart. The birds themselves are only drawn (cl_pigeons.lua):
-- one message starts them, a tiny one goes out for every tug, nothing else is sent.
-- Used by Homicide Fractured (autorun/sh_frac_chaos.lua), the F6 menu and the ULX vote.
--
-- hg.Pigeons(ply, by)       by: who gets the kill (optional)
-- pigeons_test [name]       admins

hg = hg or {}
util.AddNetworkString("hg_pigeons")

local LIST = {}
hg.PigeonList = LIST
local MOST = 3 -- people at once
local GRAB, UP = 2.4, 2.0 -- they are on you; you are up there

-- which limb hangs on which bones; the second row of numbers is where it is pulled to
-- (right, forward, up from the chest)
local PARTS = {
	{ limb = "larm", bone = "L_Hand", also = "L_Forearm", at = Vector(-27, 4, 15) },
	{ limb = "rarm", bone = "R_Hand", also = "R_Forearm", at = Vector(27, 4, 15) },
	{ limb = "lleg", bone = "L_Foot", also = "L_Calf", at = Vector(-19, 0, -30) },
	{ limb = "rleg", bone = "R_Foot", also = "R_Calf", at = Vector(19, 0, -30) },
}

local function Have(list)
	local out = {}
	for _, p in ipairs(list) do if file.Exists("sound/" .. p, "GAME") then out[#out + 1] = p end end
	return out
end
local GHOSTS = Have({
	"ambient/creatures/town_moan1.wav", "ambient/creatures/town_child_scream1.wav", "ambient/creatures/town_zombie_call1.wav",
	"ambient/creatures/town_scared_sob1.wav", "ambient/creatures/town_scared_sob2.wav", "ambient/creatures/town_muffled_cry1.wav",
	"npc/stalker/stalker_scream1.wav", "npc/stalker/stalker_scream2.wav", "npc/stalker/stalker_scream3.wav", "npc/stalker/go_alert2a.wav",
	"ambient/levels/citadel/strange_talk3.wav", "ambient/levels/citadel/strange_talk8.wav", "hallucination/scream1.wav", "hallucination/lurker_scream.wav",
	"ambient/voices/squeal1.wav", "npc/crow/pain1.wav", "npc/crow/die2.wav",
})

local TELL = { start = 0, peck = 1, tug = 2, torn = 3, stop = 4 }
local function Tell(s, what, n)
	net.Start("hg_pigeons", what == "peck")
	net.WriteUInt(TELL[what], 3)
	net.WriteUInt(s.id, 8)
	if what == "start" then
		net.WriteEntity(s.ply)
		net.WriteFloat(s.at)
		net.WriteVector(s.hold)
	else
		net.WriteUInt(n or 0, 3)
	end
	net.SendPVS(s.hold)
end

-- their body, before and after they have died in the air
local function Body(s)
	local ply = s.ply
	if IsValid(ply) and not s.newLife then
		local rag = ply.FakeRagdoll
		if not IsValid(rag) and not ply:Alive() then rag = ply:GetNWEntity("RagdollDeath") end
		if IsValid(rag) then s.rag = rag end
	end
	return IsValid(s.rag) and s.rag or nil
end

local function Phys(rag, name)
	local b = rag:LookupBone("ValveBiped.Bip01_" .. name)
	local n = b and rag:TranslateBoneToPhysBone(b)
	local p = n and n >= 0 and rag:GetPhysicsObjectNum(n)
	return IsValid(p) and p or nil
end

local function Org(s, rag)
	return IsValid(s.ply) and not s.newLife and s.ply:Alive() and s.ply.organism or IsValid(rag) and rag.organism or IsValid(s.ply) and not s.newLife and s.ply.organism or nil
end

local function Blood(pos, dir, scale)
	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal(dir)
	fx:SetScale(scale)
	fx:SetMagnitude(1)
	util.Effect("BloodImpact", fx, true, true)
end

local PECKED = { "Head1", "Spine2", "Spine", "Pelvis", "L_UpperArm", "R_UpperArm", "L_Thigh", "R_Thigh" }
local function Peck(s, rag, hard)
	local name = PECKED[math.random(#PECKED)]
	local p = Phys(rag, name)
	if not p then return end
	local dir = VectorRand():GetNormalized()
	p:AddVelocity(dir * (hard and 260 or 130))
	p:AddAngleVelocity(VectorRand() * (hard and 420 or 180))
	Blood(p:GetPos() + dir * 4, dir, hard and 1.6 or 0.8)
	rag:EmitSound(GHOSTS[math.random(#GHOSTS)], 78, math.random(65, 150), 0.65, CHAN_AUTO)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", p:GetPos(), 78, math.random(95, 130), 0.8)
	local org = Org(s, rag)
	if org and org.wounds and IsValid(org.owner) then
		pcall(hg.organism.AddWoundManual, org.owner, hard and 22 or 9, VectorRand(-2, 2), Angle(), "ValveBiped.Bip01_" .. name, CurTime())
		org.painadd = (org.painadd or 0) + (hard and 14 or 7)
		org.fearadd = (org.fearadd or 0) + 0.3
	end
	Tell(s, "peck", math.random(0, 4))
end

local function Scream(s, rag, now)
	local ply = s.ply
	if s.newLife or not IsValid(ply) or not ply:Alive() or now < s.nextScream then return end
	s.nextScream = now + math.Rand(1.1, 1.9)
	rag:EmitSound("zcitysnd/" .. (ThatPlyIsFemale(ply) and "female" or "male") .. "/burn/death_burn" .. math.random(10) .. ".mp3", 88, hg.VoicePitch and hg.VoicePitch(ply) or 100, 1, CHAN_VOICE)
end

local function Tear(s, rag, n)
	local part = PARTS[n]
	local org = Org(s, rag)
	if not org or org[part.limb .. "amputated"] then return end
	local p = Phys(rag, part.also) or Phys(rag, part.bone)
	local at = p and p:GetPos() or rag:WorldSpaceCenter()
	local ok, err = pcall(hg.organism.AmputateLimb, org, part.limb)
	if not ok then ErrorNoHalt("[pigeons] " .. tostring(err) .. "\n") end
	local out = (at - rag:WorldSpaceCenter()):GetNormalized()
	if hg.BloodMist then hg.BloodMist(NULL, at, out, 22, false, 4) end
	for i = 1, 5 do Blood(at + VectorRand() * 5, (out + VectorRand() * 0.5):GetNormalized(), math.Rand(1.2, 2.4)) end
	sound.Play("physics/flesh/flesh_bloody_break.wav", at, 95, math.random(80, 105), 1)
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", at, 90, math.random(80, 105), 1)
	rag:EmitSound(GHOSTS[math.random(#GHOSTS)], 88, math.random(60, 85), 1, CHAN_AUTO)
	-- what was pulling on it lets the rest swing away
	local chest = Phys(rag, "Spine2")
	if chest then chest:AddVelocity(out * -210) chest:AddAngleVelocity(VectorRand() * 350) end
	s.gone[n] = true
	s.nextScream = 0
	Tell(s, "torn", n)
end

local function Finish(s)
	if s.done then return end
	s.done = true
	Tell(s, "stop")
	local ply = s.ply
	if IsValid(ply) then ply.hgPigeons = nil end
	timer.Simple(6, function()
		if IsValid(ply) and not s.newLife and ply:Alive() then ply:Kill() end
	end)
end

local function Step(s, now, dt)
	local t = now - s.at
	local ply = s.ply
	if t < GRAB then
		if not IsValid(ply) or not ply:Alive() then return false end
		-- they follow whoever runs
		local want = ply:GetPos()
		s.base = want
		return true
	end
	if not s.taken then
		s.taken = true
		if ply:InVehicle() then ply:ExitVehicle() end
		if hg.CancelGetup then hg.CancelGetup(ply) end
		hg.ForceDown(ply, 60, "pigeons")
		-- as high as there is room for it
		local from = ply:WorldSpaceCenter()
		local tr = util.TraceHull({ start = from, endpos = from + Vector(0, 0, 190), mins = Vector(-14, -14, 0), maxs = Vector(14, 14, 4), mask = MASK_SOLID_BRUSHONLY })
		s.from = from
		s.hold = from + Vector(0, 0, math.max(tr.Fraction * 190 - 42, 6))
		s.yaw = ply:EyeAngles().y
		Tell(s, "start")
	end
	local rag = Body(s)
	if not rag then return t < GRAB + 0.5 end
	if not s.panic then
		s.panic = true
		if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "pigeons") end
		if hg.Motor then pcall(hg.Motor.Start, rag, "panic", { time = 12, prio = 20 }) end
	end

	local h = t - GRAB
	if h > s.drop then Finish(s) return false end
	Scream(s, rag, now)

	-- held up by whatever is still there
	local rise = math.Clamp(h / UP, 0, 1)
	rise = rise * rise * (3 - 2 * rise)
	local mid = LerpVector(rise, s.from, s.hold) + Vector(math.sin(now * 2.3) * 5, math.cos(now * 1.7) * 5, math.sin(now * 5.1) * 3)
	local yaw = Angle(0, s.yaw + math.sin(now * 0.7) * 25, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local g = -physenv.GetGravity() * dt
	local function Pull(p, to, k, most)
		p:Wake()
		local d = (to - p:GetPos()) * k
		local l = d:Length()
		if l > most then d:Mul(most / l) end
		p:SetVelocity(LerpVector(0.4, p:GetVelocity(), d) + g)
	end
	local chest = Phys(rag, "Spine2")
	if chest then Pull(chest, mid, 6, 330) end
	for n, part in ipairs(PARTS) do
		if not s.gone[n] then
			local p = Phys(rag, part.bone) or Phys(rag, part.also)
			if p then
				local tug = s.tug == n and 1 or 0
				local at = part.at * (1 + 0.75 * tug)
				local shake = VectorRand() * (3 + 9 * tug)
				Pull(p, mid + r * at.x + f * at.y + Vector(0, 0, at.z) + shake, 9 + 6 * tug, 420 + 300 * tug)
			end
		end
	end

	if now >= s.nextPeck and h > 0.4 then
		s.nextPeck = now + math.Rand(0.22, 0.5) * s.pace
		Peck(s, rag, math.random() < 0.3)
	end

	local step = s.plan[s.n]
	if step and h >= step.at - 0.55 and s.tug ~= step.part then
		s.tug = step.part
		Tell(s, "tug", step.part)
	end
	if step and h >= step.at then
		s.tug = nil
		s.n = s.n + 1
		Tear(s, rag, step.part)
	end
	if s.head and h >= s.head then
		s.head = nil
		pcall(hg.ExplodeHead, rag, Vector(0, 0, 1), true)
	end
	return true
end

local last = 0
hook.Add("Think", "hg_pigeons", function()
	if #LIST == 0 then last = CurTime() return end
	local now = CurTime()
	local dt = math.Clamp(now - last, 0, 0.1)
	last = now
	for i = #LIST, 1, -1 do
		local s = LIST[i]
		local ok, on = pcall(Step, s, now, dt)
		if not ok then ErrorNoHalt("[pigeons] " .. tostring(on) .. "\n") end
		if not ok or not on then
			table.remove(LIST, i)
			Finish(s)
		end
	end
end)

local ids = 0
function hg.Pigeons(ply, by)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply.hgPigeons or ply.hgImploding or #LIST >= MOST then return false end
	ids = ids % 250 + 1
	local s = { id = ids, ply = ply, at = CurTime(), hold = ply:WorldSpaceCenter(), gone = {}, n = 1, nextPeck = 0, nextScream = 0, plan = {}, pace = 1 }
	-- which way it goes: everything comes off, or they mostly peck, and take one or two
	local order = { 1, 2, 3, 4 }
	for i = 4, 2, -1 do local j = math.random(i) order[i], order[j] = order[j], order[i] end
	local many = math.random() < 0.7 and 4 or math.random(2)
	if many < 4 then s.pace = 0.45 end
	local at = UP + (many < 4 and 2.4 or 0.7)
	for i = 1, many do
		s.plan[i] = { at = at, part = order[i] }
		at = at + math.Rand(0.75, 1.25)
	end
	if many < 4 or math.random() < 0.4 then s.head = at + 0.2 at = at + 0.5 end
	s.drop = at + 0.4
	ply.hgPigeons = s
	if IsValid(by) and by ~= ply and ply.organism then ply.organism.lastAttacker = by end
	LIST[#LIST + 1] = s
	Tell(s, "start")
	return true
end

hook.Add("PlayerSpawn", "hg_pigeons", function(ply)
	if OverrideSpawn then return end
	for _, s in ipairs(LIST) do if s.ply == ply then s.newLife = true end end
	ply.hgPigeons = nil
end)
hook.Add("PreCleanupMap", "hg_pigeons", function()
	for i = #LIST, 1, -1 do Tell(LIST[i], "stop") LIST[i].done = true LIST[i] = nil end
	for _, p in player.Iterator() do p.hgPigeons = nil end
end)

concommand.Add("pigeons_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[1] and args[1] ~= "" then
		target = nil
		for _, v in player.Iterator() do
			if string.find(string.lower(v:Nick()), string.lower(args[1]), 1, true) then target = v break end
		end
	end
	if not hg.Pigeons(target, ply) and IsValid(ply) then ply:ChatPrint("[pigeons] no living player found") end
end)